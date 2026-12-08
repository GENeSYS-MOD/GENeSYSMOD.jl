# Constraint blocks moved verbatim from genesysmod_equ.jl (see genesysmod_equ for the order).

"""
TCC1-TCC5: total and group capacity limits.
"""
function add_total_capacity_limits!(ctx::ModelContext, d, cs)
  @unpack_model ctx
  (; LoopSetOutput, LoopSetInput, SumCapacityFactor, StorageDummies_techs, techs_by_sector, pairs_by_fuel,
     fuel_rr_by_r1, charge_tm, discharge_tm, CanFuelBeUsedOrDemanded, CanFuelBeProduced, TagTimeIndependentFuel) = d
  (; cap_is_fixed, cap_fix_val, cap_has_ub, cap_ub, CanBuildTechnology) = cs
  ############### Total Capacity Constraints ##############

  start=Dates.now()
  for y ∈ 𝓨 for t ∈ 𝓣 for r ∈ 𝓡
    if (Params.TotalAnnualMaxCapacity[r,t,y] < 999999) && (Params.TotalAnnualMaxCapacity[r,t,y] > 0)
      @constraint(model, Vars.TotalCapacityAnnual[y,t,r] <= Params.TotalAnnualMaxCapacity[r,t,y], base_name="TCC1_TotalAnnualMaxCapacityConstraint|$(y)|$(t)|$(r)")
    elseif Params.TotalAnnualMaxCapacity[r,t,y] == 0
      JuMP.fix(Vars.TotalCapacityAnnual[y,t,r],0; force=true)
    end

    if Params.TotalAnnualMinCapacity[r,t,y]>0
      @constraint(model, Vars.TotalCapacityAnnual[y,t,r] >= Params.TotalAnnualMinCapacity[r,t,y], base_name="TCC2_TotalAnnualMinCapacityConstraint|$(y)|$(t)|$(r)")
    end
  end end end

  # TCC3 / TCC4: aggregated upper / lower limit on TotalCapacityAnnual summed
  # over a technology subset (Tags.TagTechnologyToSubsets) intersected with a
  # region subset (Tags.TagRegionToSubsets), per year. Use 999999 sentinel for
  # "no upper limit" (matches TCC1 convention); 0 lower limit is inert.
  # Group limits only bind investment runs; in a region-restricted dispatch they
  # can be spuriously infeasible, so skip them outside the NoDispatch path.
  add_group_capacity_limits!(Switch.switch_dispatch, ctx)
  print("Cstr: Tot. Cap. : ",Dates.now()-start,"\n")

  return nothing
end

"""
TCC3-TCC5: group capacity limits, investment runs only (`NoDispatch`): in a region-restricted dispatch they can be spuriously infeasible.
"""
add_group_capacity_limits!(::AbstractDispatchType, ::ModelContext) = nothing
function add_group_capacity_limits!(::NoDispatch, ctx::ModelContext)
  @unpack_model ctx
  for (ts, techs) ∈ Params.Tags.TagTechnologyToSubsets
    techs_in_subset = intersect(techs, 𝓣)
    isempty(techs_in_subset) && continue
    for (rs, regs) ∈ Params.Tags.TagRegionToSubsets
      regs_in_subset = intersect(regs, 𝓡)
      isempty(regs_in_subset) && continue
      for y ∈ 𝓨
        if Params.GroupTotalAnnualMaxCapacity[ts,rs,y] < 999999
          @constraint(model,
            sum(Vars.TotalCapacityAnnual[y,t,r] for t ∈ techs_in_subset for r ∈ regs_in_subset)
              <= Params.GroupTotalAnnualMaxCapacity[ts,rs,y],
            base_name="TCC3_GroupMaxCapacityConstraint|$(y)|$(ts)|$(rs)")
        end
        # TCC5: aggregated upper limit on NewCapacity (annual additions) summed over
        # the same subset x region subset -> smooths a tech group's build path
        # from data, no per-tech/region hardcode. 999999 = no limit.
        if Params.GroupTotalAnnualMaxNewCapacity[ts,rs,y] < 999999
          @constraint(model,
            sum(Vars.NewCapacity[y,t,r] for t ∈ techs_in_subset for r ∈ regs_in_subset)
              <= Params.GroupTotalAnnualMaxNewCapacity[ts,rs,y],
            base_name="TCC5_GroupMaxNewCapacityConstraint|$(y)|$(ts)|$(rs)")
        end
        if Params.GroupTotalAnnualMinCapacity[ts,rs,y] > 0
          @constraint(model,
            sum(Vars.TotalCapacityAnnual[y,t,r] for t ∈ techs_in_subset for r ∈ regs_in_subset)
              >= Params.GroupTotalAnnualMinCapacity[ts,rs,y],
            base_name="TCC4_GroupMinCapacityConstraint|$(y)|$(ts)|$(rs)")
        end
      end
    end
  end
  return nothing
end

"""
NCC1-NCC4: new capacity and investment limits.
"""
function add_new_capacity_limits!(ctx::ModelContext, d, cs)
  @unpack_model ctx
  (; LoopSetOutput, LoopSetInput, SumCapacityFactor, StorageDummies_techs, techs_by_sector, pairs_by_fuel,
     fuel_rr_by_r1, charge_tm, discharge_tm, CanFuelBeUsedOrDemanded, CanFuelBeProduced, TagTimeIndependentFuel) = d
  (; cap_is_fixed, cap_fix_val, cap_has_ub, cap_ub, CanBuildTechnology) = cs
  ############### New Capacity Constraints ##############

  for y ∈ 𝓨 for t ∈ 𝓣 for r ∈ 𝓡
    if Params.AnnualMaxNewCapacity[r,t,y] < 999999
      @constraint(model,
      Vars.NewCapacity[y,t,r] <= Params.AnnualMaxNewCapacity[r,t,y],
      base_name="NCC1_AnnualMaxNewCapacityConstraint|$(y)|$(t)|$(r)")
    end
    if Params.AnnualMinNewCapacity[r,t,y] > 0
      @constraint(model,
      Vars.NewCapacity[y,t,r] >= Params.AnnualMinNewCapacity[r,t,y],
      base_name="NCC2_AnnualMinNewCapacityConstraint|$(y)|$(t)|$(r)")
    end
    if (y > Params.NewCapacityExpansionStop[r,t]) && (Params.NewCapacityExpansionStop[r,t] != 0) &&
        (Params.TotalAnnualMinCapacity[r,t,y] == 0) && (Params.AnnualMinNewCapacity[r,t,y] == 0)
      JuMP.fix(Vars.NewCapacity[y,t,r],0; force=true)
    end
    if Params.TotalAnnualMaxCapacityInvestment[r,t,y] < 999999
      @constraint(model,
      Vars.CapitalInvestment[y,t,r] <= Params.TotalAnnualMaxCapacityInvestment[r,t,y],
      base_name="NCC3_TotalAnnualMaxInvestmentConstraint|$(y)|$(t)|$(r)")
    end
    if Params.TotalAnnualMinCapacityInvestment[r,t,y] > 0
      @constraint(model,
      Vars.CapitalInvestment[y,t,r] >= Params.TotalAnnualMinCapacityInvestment[r,t,y],
      base_name="NCC4_TotalAnnualMinInvestmentConstraint|$(y)|$(t)|$(r)")
    end
  end end end

  return nothing
end

"""
AAC1-AAC3: annual activity; AAC4-AAC6 via add_production_limits!.
"""
function add_annual_activity_limits!(ctx::ModelContext, d, cs)
  @unpack_model ctx
  (; LoopSetOutput, LoopSetInput, SumCapacityFactor, StorageDummies_techs, techs_by_sector, pairs_by_fuel,
     fuel_rr_by_r1, charge_tm, discharge_tm, CanFuelBeUsedOrDemanded, CanFuelBeProduced, TagTimeIndependentFuel) = d
  (; cap_is_fixed, cap_fix_val, cap_has_ub, cap_ub, CanBuildTechnology) = cs
  ################ Annual Activity Constraints ##############

  start=Dates.now()
  for y ∈ 𝓨 for t ∈ 𝓣 for r ∈ 𝓡
    fuels = [y for (x,y) ∈ Maps.Set_Tech_FuelOut if x == t]
    if (CanBuildTechnology[y,t,r] > 0) &&
      (any(x->x>0, [JuMP.has_upper_bound(Vars.ProductionByTechnologyAnnual[y,t,f,r]) ? JuMP.upper_bound(Vars.ProductionByTechnologyAnnual[y,t,f,r]) : ((JuMP.is_fixed(Vars.ProductionByTechnologyAnnual[y,t,f,r])) && (JuMP.fix_value(Vars.ProductionByTechnologyAnnual[y,t,f,r]) == 0)) ? 0 : 999999 for f ∈ fuels]))
      @constraint(model, sum(Vars.ProductionByTechnologyAnnual[y,t,f,r] for f ∈ fuels) == Vars.TotalTechnologyAnnualActivity[y,t,r], base_name= "AAC1_TotalAnnualTechnologyActivity|$(y)|$(t)|$(r)")
    else
      JuMP.fix(Vars.TotalTechnologyAnnualActivity[y,t,r],0; force=true)
    end

    if Params.TotalTechnologyAnnualActivityUpperLimit[r,t,y] < 999999
      @constraint(model, Vars.TotalTechnologyAnnualActivity[y,t,r] <= Params.TotalTechnologyAnnualActivityUpperLimit[r,t,y], base_name= "AAC2_TotalAnnualTechnologyActivityUpperLimit|$(y)|$(t)|$(r)")
    end

    if Params.TotalTechnologyAnnualActivityLowerLimit[r,t,y] > 0 # AAC3_TotalAnnualTechnologyActivityLowerLimit
      @constraint(model, Vars.TotalTechnologyAnnualActivity[y,t,r] >= Params.TotalTechnologyAnnualActivityLowerLimit[r,t,y], base_name= "AAC3_TotalAnnualTechnologyActivityLowerLimit|$(y)|$(t)|$(r)")
    end
  end end end

  add_production_limits!(Switch.switch_dispatch, ctx)
  print("Cstr: Annual. Activity : ",Dates.now()-start,"\n")

  return nothing
end

"""
AAC4-AAC6: limits on the annual production of one fuel by one technology, wherever the data sets
one (an absolute maximum or minimum, or a maximum share of the region's demand for that fuel).
Investment runs only (`NoDispatch`), as the scenario code they replace.
"""
add_production_limits!(::AbstractDispatchType, ::ModelContext) = nothing
function add_production_limits!(::NoDispatch, ctx::ModelContext)
  @unpack_model ctx
  for (r,t,f,y) ∈ _entries(<(999999), Params.TotalAnnualMaxProduction)
    @constraint(model, Vars.ProductionByTechnologyAnnual[y,t,f,r] <= Params.TotalAnnualMaxProduction[r,t,f,y],
    base_name="AAC4_TotalAnnualMaxProduction|$(y)|$(t)|$(f)|$(r)")
  end
  for (r,t,f,y) ∈ _entries(>(0), Params.TotalAnnualMinProduction)
    @constraint(model, Vars.ProductionByTechnologyAnnual[y,t,f,r] >= Params.TotalAnnualMinProduction[r,t,f,y],
    base_name="AAC5_TotalAnnualMinProduction|$(y)|$(t)|$(f)|$(r)")
  end
  for (r,t,f,y) ∈ _entries(<(999999), Params.MaxProductionShareOfDemand)
    @constraint(model, Vars.ProductionByTechnologyAnnual[y,t,f,r] <= Params.SpecifiedAnnualDemand[r,f,y]*Params.MaxProductionShareOfDemand[r,t,f,y],
    base_name="AAC6_MaxProductionShareOfDemand|$(y)|$(t)|$(f)|$(r)")
  end
  return nothing
end

"""
TAC1-TAC3: model-period activity.
"""
function add_total_activity_limits!(ctx::ModelContext, d, cs)
  @unpack_model ctx
  (; LoopSetOutput, LoopSetInput, SumCapacityFactor, StorageDummies_techs, techs_by_sector, pairs_by_fuel,
     fuel_rr_by_r1, charge_tm, discharge_tm, CanFuelBeUsedOrDemanded, CanFuelBeProduced, TagTimeIndependentFuel) = d
  (; cap_is_fixed, cap_fix_val, cap_has_ub, cap_ub, CanBuildTechnology) = cs
  ################ Total Activity Constraints ##############

  start=Dates.now()
  for t ∈ 𝓣 for r ∈ 𝓡
    @constraint(model, sum(Vars.TotalTechnologyAnnualActivity[y,t,r]*YearlyDifferenceMultiplier(y,Sets) for y ∈ 𝓨) == Vars.TotalTechnologyModelPeriodActivity[t,r], base_name="TAC1_TotalModelHorizonTechnologyActivity|$(t)|$(r)")
    if Params.TotalTechnologyModelPeriodActivityUpperLimit[r,t] < 999999
      @constraint(model, Vars.TotalTechnologyModelPeriodActivity[t,r] <= Params.TotalTechnologyModelPeriodActivityUpperLimit[r,t], base_name= "TAC2_TotalModelHorizonTechnologyActivityUpperLimit|$(t)|$(r)")
    end
    if Params.TotalTechnologyModelPeriodActivityLowerLimit[r,t] > 0
      @constraint(model, Vars.TotalTechnologyModelPeriodActivity[t,r] >= Params.TotalTechnologyModelPeriodActivityLowerLimit[r,t], base_name= "TAC3_TotalModelHorizonTechnologyActivityLowerLimit|$(t)|$(r)")
    end
  end end
  print("Cstr: Tot. Activity : ",Dates.now()-start,"\n")

  return nothing
end
