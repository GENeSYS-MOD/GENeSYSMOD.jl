# Constraint blocks moved from genesysmod_equ.jl (see genesysmod_equ for the order).

"""
ACC1-ACC3: annual activity by mode, production and use by technology.
"""
function add_production_accounting!(ctx::ModelContext, d, cs)
  @unpack_model ctx
  (; CanBuildTechnology) = cs
  ############### Accounting Technology Production/Use #############

  start=Dates.now()
  for y ∈ 𝓨 for t ∈ 𝓣 for r ∈ 𝓡 for m ∈ Maps.Tech_MO[t]
    if CanBuildTechnology[y,t,r] > 0
      @constraint(model,
        sum(Vars.RateOfActivity[y,l,t,m,r]*Params.YearSplit[l,y] for l ∈ 𝓛) ==
          Vars.TotalAnnualTechnologyActivityByMode[y,t,m,r],
        base_name="ACC1_ComputeTotalAnnualRateOfActivity|$y|$t|$m|$r")
    else
      JuMP.fix(Vars.TotalAnnualTechnologyActivityByMode[y,t,m,r],0; force=true)
    end
  end end end end

  for i ∈ eachindex(𝓨) for r ∈ 𝓡
    y = 𝓨[i]
    for (t,f) ∈ Maps.Set_Tech_FuelOut
      if sum(Params.OutputActivityRatio[r,t,f,m,y] for m ∈ 𝓜) > 0 &&
          d.TechAvailable[r,t,y] && cs.CapAllowed[y,t,r]
        @constraint(model,
          sum(sum(Vars.RateOfActivity[y,l,t,m,r]*Params.OutputActivityRatio[r,t,f,m,y]
                  for m ∈ Maps.Tech_MO[t] if Params.OutputActivityRatio[r,t,f,m,y] != 0) *
              Params.YearSplit[l,y] for l ∈ 𝓛) ==
            Vars.ProductionByTechnologyAnnual[y,t,f,r],
          base_name="ACC2_FuelProductionByTechnologyAnnual|$y|$t|$f|$r")
      else
        JuMP.fix(Vars.ProductionByTechnologyAnnual[y,t,f,r],0;force=true)
      end
    end
    for (t,f) ∈ Maps.Set_Tech_FuelIn
      if sum(Params.InputActivityRatio[r,t,f,m,y] for m ∈ 𝓜) > 0 &&
          d.TechAvailable[r,t,y] && cs.CapAllowed[y,t,r]
        @constraint(model,
          sum(sum(Vars.RateOfActivity[y,l,t,m,r]*Params.InputActivityRatio[r,t,f,m,y]
                  for m ∈ Maps.Tech_MO[t] if Params.InputActivityRatio[r,t,f,m,y] != 0) *
              Params.YearSplit[l,y] for l ∈ 𝓛) ==
            Vars.UseByTechnologyAnnual[y,t,f,r],
          base_name="ACC3_FuelUseByTechnologyAnnual|$y|$t|$f|$r")
      else
        JuMP.fix(Vars.UseByTechnologyAnnual[y,t,f,r],0;force=true)
      end
    end
  end end

  print("Cstr: Acc. Tech. 1 : ",Dates.now()-start,"\n")

  return nothing
end
