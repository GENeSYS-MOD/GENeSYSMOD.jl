# Constraint blocks moved from genesysmod_equ.jl (see genesysmod_equ for the order).

"""
RM1-RM3: reserve margin, for investment runs (`NoDispatch`) with the `ReserveMargin` option.
"""
add_reserve_margin!(ctx::ModelContext, d, cs) =
  add_reserve_margin!(ctx.Switch.switch_dispatch, ctx.opts.reserve, ctx, d, cs)
add_reserve_margin!(::AbstractDispatchType, ::AbstractReserve, ::ModelContext, _, _) = nothing
#TODO should this be enabled for dispatch?
function add_reserve_margin!(::NoDispatch, ::ReserveMargin, ctx::ModelContext, d, cs)
  @unpack_model ctx
  (; LoopSetOutput) = d
  ############### Reserve Margin Constraint ############## NTS: Should change demand for production

  for r ∈ 𝓡, y ∈ 𝓨, l ∈ 𝓛
    @constraint(model,
      sum((Vars.RateOfActivity[y,l,t,m,r]*Params.OutputActivityRatio[r,t,f,m,y] *
           Params.YearSplit[l,y] * Params.ReserveMarginTagTechnology[r,t,y] *
           Params.ReserveMarginTagFuel[r,f,y])
          for f ∈ 𝓕 for (t,m) ∈ LoopSetOutput[(r,f,y)]) ==
        Vars.TotalActivityInReserveMargin[r,y,l],
      base_name="RM1_ReserveMargin_TechologiesIncluded_In_Activity_Units|$y|$l|$r")

    @constraint(model,
      sum((sum(Vars.RateOfActivity[y,l,t,m,r]*Params.OutputActivityRatio[r,t,f,m,y]
               for (t,m) ∈ LoopSetOutput[(r,f,y)] if t ∈ Maps.Fuel_Tech[f]) *
           Params.YearSplit[l,y] * Params.ReserveMarginTagFuel[r,f,y]) for f ∈ 𝓕) ==
        Vars.DemandNeedingReserveMargin[y,l,r],
      base_name="RM2_ReserveMargin_FuelsIncluded|$y|$l|$r")

    if Params.ReserveMargin[r,y] > 0
      @constraint(model,
        Vars.DemandNeedingReserveMargin[y,l,r] * Params.ReserveMargin[r,y] <=
          Vars.TotalActivityInReserveMargin[r,y,l],
        base_name="RM3_ReserveMargin_Constraint|$y|$l|$r")
    end
  end

  return nothing
end

"""
RE1-RE3: renewable production targets.
"""
function add_re_targets!(ctx::ModelContext, d, cs)
  @unpack_model ctx
  (; LoopSetOutput) = d
  ############### RE Production Target ############## NTS: Should change demand for production

  start=Dates.now()
  for i ∈ eachindex(𝓨) for f ∈ 𝓕 for r ∈ 𝓡
    y = 𝓨[i]
    if Params.REMinProductionTarget[r,f,y] > 0
      @constraint(model,
        sum(Vars.ProductionByTechnologyAnnual[y,t,f,r]
            for t ∈ producing_tagged(d.Subsets, f, "Renewables")) ==
          Vars.TotalREProductionAnnual[y,r,f],
        base_name="RE1_ComputeTotalAnnualREProduction|$y|$r|$f")

      @constraint(model,
        Params.REMinProductionTarget[r,f,y]*
          sum(Vars.RateOfActivity[y,l,t,m,r]*Params.OutputActivityRatio[r,t,f,m,y]*
              Params.YearSplit[l,y] for l ∈ 𝓛 for (t,m) ∈ LoopSetOutput[(r,f,y)])*
          Params.Tags.RETagFuel[r,f,y] <=
          Vars.TotalREProductionAnnual[y,r,f],
        base_name="RE2_AnnualREProductionLowerLimit|$y|$r|$f")

      add_re_target_path!(Switch.switch_dispatch, ctx, i, f, r)
    end
  end end end
  print("Cstr: RE target : ",Dates.now()-start,"\n")

  return nothing
end

"""
RE3: the renewable production of fuel `f` in region `r` follows its demand growth from model year
`i-1` to `i`, investment runs only (`NoDispatch`).
"""
add_re_target_path!(::AbstractDispatchType, ::ModelContext, _, _, _) = nothing
function add_re_target_path!(::NoDispatch, ctx::ModelContext, i, f, r)
  @unpack_model ctx
  y = 𝓨[i]
  if (y > Switch.StartYear) && (Params.SpecifiedAnnualDemand[r,f,y]>0) &&
      (Params.SpecifiedAnnualDemand[r,f,𝓨[i-1]]>0)
    @constraint(model,
      Vars.TotalREProductionAnnual[y,r,f] >=
        Vars.TotalREProductionAnnual[𝓨[i-1],r,f]*
        (Params.SpecifiedAnnualDemand[r,f,y]/Params.SpecifiedAnnualDemand[r,f,𝓨[i-1]]),
      base_name="RE3_RETargetPath|$y|$r|$f")
  end
  return nothing
end
