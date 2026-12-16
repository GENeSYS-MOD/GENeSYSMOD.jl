# Constraint blocks moved from genesysmod_equ.jl (see genesysmod_equ for the order).

"""
SC1-SC5 (investment smoothing, phase-in/out) and the CCS limits (CCS1, CCS2), each selected by
the dispatch type and its option: only investment runs (`NoDispatch`) get them, with
`InvestLimit` and `WithCCS` respectively.
"""
function add_investment_limits_and_ccs!(ctx::ModelContext, d, cs)
  ############### Investment & Capacity Limits / Smoothing Constraints #############
  add_investment_limits!(ctx.Switch.switch_dispatch, ctx.opts.invest_limit, ctx, d)
  ############## CCS-specific constraints #############
  add_ccs_limits!(ctx.Switch.switch_dispatch, ctx.opts.ccs, ctx, d)
  return nothing
end

add_investment_limits!(::AbstractDispatchType, ::AbstractInvestLimit, ::ModelContext, _) = nothing
function add_investment_limits!(::NoDispatch, ::InvestLimit, ctx::ModelContext, d)
  @unpack_model ctx
  for i ∈ eachindex(𝓨)
    y = 𝓨[i]
    if y > Switch.StartYear
      @constraint(model,
        sum(Vars.CapitalInvestment[y,t,r] for t ∈ 𝓣 for r ∈ 𝓡) <=
          1/(max(𝓨...)-Switch.StartYear)*YearlyDifferenceMultiplier(𝓨[i-1],Sets) *
          Settings.InvestmentLimit *
          sum(Vars.CapitalInvestment[yy,t,r] for yy ∈ 𝓨 for t ∈ 𝓣 for r ∈ 𝓡),
        base_name="SC1_SpreadCapitalInvestmentsAcrossTime|$y")
      for r ∈ 𝓡
        for t ∈ techs_tagged(d.Subsets, "Renewables")
          if y > 2025
            # SC2 must never cap below the new-build needed to stay on the
            # TotalAnnualMinCapacity path: a tight TotalAnnualMaxCapacity
            # (max ~ min) makes f*max alone starve a steep exogenous min ->
            # infeasible under switch_investLimit. min_inc is a constant
            # from input params (min, residual); keeps the model linear.
            rr_y  = max(0.0, Params.TotalAnnualMinCapacity[r,t,y] - Params.ResidualCapacity[r,t,y])
            rr_ym = max(0.0, Params.TotalAnnualMinCapacity[r,t,𝓨[i-1]] - Params.ResidualCapacity[r,t,𝓨[i-1]])
            min_inc = max(0.0, rr_y - rr_ym)
            @constraint(model,
              Vars.NewCapacity[y,t,r] <=
                max(YearlyDifferenceMultiplier(𝓨[i-1],Sets)*Settings.NewRESCapacity *
                    Params.TotalAnnualMaxCapacity[r,t,y], min_inc),
              base_name="SC2_LimitAnnualCapacityAdditions|$y|$r|$t")
          end
        end
        for (t,f) ∈ Maps.Set_Tech_FuelOut
          if Params.SpecifiedAnnualDemand[r,f,𝓨[i-1]] != 0
            if tech_has_tag(d.Subsets, t, "PhaseInSet") && f != "Heat_District"
              @constraint(model,
                Vars.ProductionByTechnologyAnnual[y,t,f,r] >=
                  Vars.ProductionByTechnologyAnnual[𝓨[i-1],t,f,r]*Settings.PhaseIn[y] *
                  (Params.SpecifiedAnnualDemand[r,f,𝓨[i-1]] > 0 ?
                    Params.SpecifiedAnnualDemand[r,f,y]/Params.SpecifiedAnnualDemand[r,f,𝓨[i-1]] : 1),
                base_name="SC3_SmoothingRenewableIntegration|$y|$r|$t|$f")
            end

            if tech_has_tag(d.Subsets, t, "PhaseOutSet")
              @constraint(model,
                Vars.ProductionByTechnologyAnnual[y,t,f,r] <=
                  Vars.ProductionByTechnologyAnnual[𝓨[i-1],t,f,r]*Settings.PhaseOut[y] *
                  (Params.SpecifiedAnnualDemand[r,f,𝓨[i-1]] > 0 ?
                    Params.SpecifiedAnnualDemand[r,f,y]/Params.SpecifiedAnnualDemand[r,f,𝓨[i-1]] : 1),
                base_name="SC3_SmoothingFossilPhaseOuts|$y|$r|$t|$f")
            end
          end
        end
        for f ∈ produced_fuels(d.Subsets)
          techs=techs_producing(d.Subsets, f)
          if Params.ProductionGrowthLimit[f,y]>0
            if !fuel_has_tag(d.Subsets, f, "TransportFuels")
              @constraint(model,
                sum(Vars.ProductionByTechnologyAnnual[y,t,f,r]-Vars.ProductionByTechnologyAnnual[𝓨[i-1],t,f,r]
                    for t ∈ techs if (Params.Tags.RETagTechnology[r,t,y] == 1)) <=
                  YearlyDifferenceMultiplier(𝓨[i-1],Sets)*Params.ProductionGrowthLimit[f,y] *
                  sum(Vars.ProductionByTechnologyAnnual[𝓨[i-1],t,f,r] for t ∈ techs) -
                  sum(Vars.ProductionByTechnologyAnnual[𝓨[i-1],t,f,r]
                      for t ∈ producing_tagged(d.Subsets, f, "StorageDummies")),
                base_name="SC4a_RelativeTechnologyPhaseInLimit|$y|$r|$f")
            elseif y > 2025
              # GAMS guards SC4b with TagModalTypeToModalGroups(mt,'TransportModes'):
              # only the parent transport modaltypes, NOT the RE/CONV subgroups.
              # Without this, the limit also caps RE-subgroup (e.g. MT_PSNG_ROAD_RE)
              # growth, throttling BEV/H2 and forcing PHEV.
              for mt ∈ 𝓜𝓽
                if Params.Tags.TagModalTypeToModalGroups[mt,"TransportModes"] == 1
                  @constraint(model,
                    sum(Vars.ProductionByTechnologyAnnual[y,t,f,r]-Vars.ProductionByTechnologyAnnual[𝓨[i-1],t,f,r]
                        for t ∈ techs if (Params.Tags.RETagTechnology[r,t,y] == 1) &&
                          (Params.Tags.TagTechnologyToModalType[t,1,mt] == 1)) <=
                      YearlyDifferenceMultiplier(𝓨[i-1],Sets)*Params.ProductionGrowthLimit[f,y] *
                      sum(Vars.ProductionByTechnologyAnnual[𝓨[i-1],t,f,r]
                          for t ∈ techs if Params.Tags.TagTechnologyToModalType[t,1,mt] == 1),
                    base_name="SC4b_RelativeTechnologyPhaseInLimit_Transport|$y|$r|$f|$mt")
                end
              end
            end
            @constraint(model,
              sum(Vars.ProductionByTechnologyAnnual[y,t,f,r]-Vars.ProductionByTechnologyAnnual[𝓨[i-1],t,f,r]
                  for t ∈ producing_tagged(d.Subsets, f, "StorageDummies")) <=
                YearlyDifferenceMultiplier(𝓨[i-1],Sets) *
                (Params.ProductionGrowthLimit[f,y]+Settings.StorageLimitOffset) *
                sum(Vars.ProductionByTechnologyAnnual[𝓨[i-1],t,f,r] for t ∈ techs),
              base_name="SC5_AnnualStorageChangeLimit|$y|$r|$f")
          end
        end
      end
    end
  end
  return nothing
end

add_ccs_limits!(::AbstractDispatchType, ::AbstractCCSOption, ::ModelContext, _) = nothing
function add_ccs_limits!(::NoDispatch, ::WithCCS, ctx::ModelContext, d)
  @unpack_model ctx
  for r ∈ 𝓡
    for i ∈ 2:length(𝓨) for f ∈ setdiff(𝓕,["DAC_Dummy"])
      y = 𝓨[i]
      techs=techs_producing(d.Subsets, f)
      @constraint(model,
        sum(Vars.ProductionByTechnologyAnnual[y,t,f,r]-Vars.ProductionByTechnologyAnnual[𝓨[i-1],t,f,r]
            for t ∈ producing_tagged(d.Subsets, f, "CCS")) <=
          YearlyDifferenceMultiplier(𝓨[i-1],Sets)*Params.ProductionGrowthLimit["Air",y] *
          sum(Vars.ProductionByTechnologyAnnual[𝓨[i-1],t,f,r] for t ∈ techs),
        base_name="CCS1_CCSAdditionLimit|$y|$r|$f")
    end end

    if sum(Params.RegionalCCSLimit[r] for r ∈ 𝓡)>0
      @constraint(model,
        sum(sum(Vars.TotalAnnualTechnologyActivityByMode[y,t,m,r]*Params.EmissionContentPerFuel[f,e] *
                Params.InputActivityRatio[r,t,f,m,y]*YearlyDifferenceMultiplier(y,Sets) *
                ((Params.EmissionActivityRatio[r,t,m,e,y]>0 ?
                    (1-Params.EmissionActivityRatio[r,t,m,e,y]) : 0) +
                  (Params.EmissionActivityRatio[r,t,m,e,y] < 0 ?
                    (-1)*Params.EmissionActivityRatio[r,t,m,e,y] : 0))
                for f ∈ Maps.Tech_Fuel[t] for m ∈ Maps.Tech_MO[t] for e ∈ 𝓔)
            for y ∈ 𝓨 for t ∈ techs_tagged(d.Subsets, "CCS")) <=
          Params.RegionalCCSLimit[r],
        base_name="CCS2_MaximumCCStorageLimit|$r")
    end
  end
  return nothing
end
