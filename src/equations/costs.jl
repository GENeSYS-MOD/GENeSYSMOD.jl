# Constraint blocks moved verbatim from genesysmod_equ.jl (see genesysmod_equ for the order).

"""
CC1, CC2: capital investments.
"""
function add_capital_costs!(ctx::ModelContext, d, cs)
  @unpack_model ctx
  (; LoopSetOutput, LoopSetInput, SumCapacityFactor, StorageDummies_techs, techs_by_sector, pairs_by_fuel,
     fuel_rr_by_r1, charge_tm, discharge_tm, CanFuelBeUsedOrDemanded, CanFuelBeProduced, TagTimeIndependentFuel) = d
  (; cap_is_fixed, cap_fix_val, cap_has_ub, cap_ub, CanBuildTechnology) = cs
  ############### Capital Costs #############

  start=Dates.now()
  for y ∈ 𝓨 for t ∈ 𝓣 for r ∈ 𝓡
    @constraint(model, Params.CapitalCost[r,t,y] * Vars.NewCapacity[y,t,r] == Vars.CapitalInvestment[y,t,r], base_name="CC1_UndiscountedCapitalInvestments|$(y)|$(t)|$(r)")
    @constraint(model, Vars.CapitalInvestment[y,t,r]/((1+Settings.TechnologyDiscountRate[r,t])^(y-Switch.StartYear)) == Vars.DiscountedCapitalInvestment[y,t,r], base_name="CC2_DiscountedCapitalInvestments|$(y)|$(t)|$(r)")
  end end end
  print("Cstr: Cap. Cost. : ",Dates.now()-start,"\n")

  return nothing
end

"""
SV1-SV4, SV1b: salvage values.
"""
function add_salvage_value!(ctx::ModelContext, d, cs)
  @unpack_model ctx
  (; LoopSetOutput, LoopSetInput, SumCapacityFactor, StorageDummies_techs, techs_by_sector, pairs_by_fuel,
     fuel_rr_by_r1, charge_tm, discharge_tm, CanFuelBeUsedOrDemanded, CanFuelBeProduced, TagTimeIndependentFuel) = d
  (; cap_is_fixed, cap_fix_val, cap_has_ub, cap_ub, CanBuildTechnology) = cs
  ############### Salvage Value #############

  for y ∈ 𝓨 for r ∈ 𝓡
    for t ∈ 𝓣
      if Settings.DepreciationMethod[r]==1 && ((y + Params.OperationalLife[t] - 1 > max(𝓨...)) && (Settings.TechnologyDiscountRate[r,t] > 0))
        @constraint(model,
        Vars.SalvageValue[y,t,r] == Params.CapitalCost[r,t,y]*Vars.NewCapacity[y,t,r]*(1-(((1+Settings.TechnologyDiscountRate[r,t])^(max(𝓨...) - y + 1 ) -1)/((1+Settings.TechnologyDiscountRate[r,t])^Params.OperationalLife[t]-1))),
        base_name="SV1_SalvageValueAtEndOfPeriod1|$(y)|$(t)|$(r)")
      end

      if (((y + Params.OperationalLife[t]-1 > max(𝓨...)) && (Settings.TechnologyDiscountRate[r,t] == 0)) || (Settings.DepreciationMethod[r]==2 && (y + Params.OperationalLife[t]-1 > max(𝓨...))))
        @constraint(model,
        Vars.SalvageValue[y,t,r] == Params.CapitalCost[r,t,y]*Vars.NewCapacity[y,t,r]*(1-(max(𝓨...)- y+1)/Params.OperationalLife[t]),
        base_name="SV2_SalvageValueAtEndOfPeriod2|$(y)|$(t)|$(r)")
      end
      if y + Params.OperationalLife[t]-1 <= max(𝓨...)
        @constraint(model,
        Vars.SalvageValue[y,t,r] == 0,
        base_name="SV3_SalvageValueAtEndOfPeriod3|$(y)|$(t)|$(r)")
      end

      @constraint(model,
      Vars.DiscountedSalvageValue[y,t,r] == Vars.SalvageValue[y,t,r]/((1+Settings.TechnologyDiscountRate[r,t])^(1+max(𝓨...) - Switch.StartYear)),
      base_name="SV4_SalvageValueDiscToStartYr|$(y)|$(t)|$(r)")
    end
    set_fuel_region2 = get(fuel_rr_by_r1, r, Tuple{String,String}[])
    if ((Settings.DepreciationMethod[r]==1) && ((y + 40) > max(𝓨...)))
      @constraint(model,
      Vars.DiscountedSalvageValueTransmission[y,r] == sum(Params.TradeCapacityGrowthCosts[r,rr,f]*Params.TradeRoute[r,rr,f,y]*Vars.NewTradeCapacity[y,f,r,rr]*(1-(((1+Settings.GeneralDiscountRate[r])^(max(𝓨...) - y+1)-1)/((1+Settings.GeneralDiscountRate[r])^40))) for (f,rr) ∈ set_fuel_region2)/((1+Settings.GeneralDiscountRate[r])^(1+max(𝓨...) - min(𝓨...))),
      base_name="SV1b_SalvageValueAtEndOfPeriod1|$(y)|$(r)")
    elseif Settings.DepreciationMethod[r]==1
        JuMP.fix(Vars.DiscountedSalvageValueTransmission[y,r],0; force=true)
    end
  end end

  return nothing
end

"""
OC1-OC4: operating costs.
"""
function add_operating_costs!(ctx::ModelContext, d, cs)
  @unpack_model ctx
  (; LoopSetOutput, LoopSetInput, SumCapacityFactor, StorageDummies_techs, techs_by_sector, pairs_by_fuel,
     fuel_rr_by_r1, charge_tm, discharge_tm, CanFuelBeUsedOrDemanded, CanFuelBeProduced, TagTimeIndependentFuel) = d
  (; cap_is_fixed, cap_fix_val, cap_has_ub, cap_ub, CanBuildTechnology) = cs
  ############### Operating Costs #############

  start=Dates.now()
  for y ∈ 𝓨 for t ∈ 𝓣 for r ∈ 𝓡
    varcost_active = (any(x->x!=0, Params.VariableCost[r,t,:,y])) && (CanBuildTechnology[y,t,r] > 0)
    if varcost_active
      @constraint(model, sum((Vars.TotalAnnualTechnologyActivityByMode[y,t,m,r]*Params.VariableCost[r,t,m,y]) for m ∈ Maps.Tech_MO[t]) == Vars.AnnualVariableOperatingCost[y,t,r], base_name="OC1_OperatingCostsVariable|$(y)|$(t)|$(r)")
    else
      JuMP.fix(Vars.AnnualVariableOperatingCost[y,t,r],0; force=true)
    end

    fixcost_active = (Params.FixedCost[r,t,y] > 0) & (CanBuildTechnology[y,t,r] > 0)
    if fixcost_active
      @constraint(model, sum(Vars.NewCapacity[yy,t,r]*Params.FixedCost[r,t,yy] for yy ∈ 𝓨 if (y-yy < Params.OperationalLife[t]) && (y-yy >= 0)) + Params.ResidualCapacity[r,t,y]*Params.FixedCost[r,t,y] == Vars.AnnualFixedOperatingCost[y,t,r], base_name="OC2_OperatingCostsFixedAnnual|$(y)|$(t)|$(r)")
    else
      JuMP.fix(Vars.AnnualFixedOperatingCost[y,t,r],0; force=true)
    end

    opcost_active = varcost_active || fixcost_active
    if opcost_active
      @constraint(model, (Vars.AnnualFixedOperatingCost[y,t,r] + Vars.AnnualVariableOperatingCost[y,t,r])*YearlyDifferenceMultiplier(y,Sets) == Vars.OperatingCost[y,t,r], base_name="OC3_OperatingCostsTotalAnnual|$(y)|$(t)|$(r)")
      @constraint(model, Vars.OperatingCost[y,t,r]/((1+Settings.TechnologyDiscountRate[r,t])^(y-Switch.StartYear+0.5)) == Vars.DiscountedOperatingCost[y,t,r], base_name="OC4_DiscountedOperatingCostsTotalAnnual|$(y)|$(t)|$(r)")
    else
      JuMP.fix(Vars.OperatingCost[y,t,r],0; force=true)
      JuMP.fix(Vars.DiscountedOperatingCost[y,t,r],0; force=true)
    end
  end end end
  print("Cstr: Op. Cost. : ",Dates.now()-start,"\n")

  return nothing
end

"""
TDC1, TDC2: total discounted costs.
"""
function add_total_discounted_costs!(ctx::ModelContext, d, cs)
  @unpack_model ctx
  (; LoopSetOutput, LoopSetInput, SumCapacityFactor, StorageDummies_techs, techs_by_sector, pairs_by_fuel,
     fuel_rr_by_r1, charge_tm, discharge_tm, CanFuelBeUsedOrDemanded, CanFuelBeProduced, TagTimeIndependentFuel) = d
  (; cap_is_fixed, cap_fix_val, cap_has_ub, cap_ub, CanBuildTechnology) = cs
 ############### Total Discounted Costs #############

  start=Dates.now()
  for y ∈ 𝓨 for r ∈ 𝓡
    for t ∈ 𝓣
      @constraint(model,
      Vars.DiscountedOperatingCost[y,t,r]+Vars.DiscountedCapitalInvestment[y,t,r]+Vars.DiscountedTechnologyEmissionsPenalty[y,t,r]-Vars.DiscountedSalvageValue[y,t,r]
      + ramping_cost(ctx.opts.ramping, Vars, y, t, r)
      == Vars.TotalDiscountedCostByTechnology[y,t,r],
      base_name="TDC1_TotalDiscountedCostByTechnology|$(y)|$(t)|$(r)")
    end
    @constraint(model, sum(Vars.TotalDiscountedCostByTechnology[y,t,r] for t ∈ 𝓣)+sum(Vars.TotalDiscountedStorageCost[s,y,r] for s ∈ 𝓢) == Vars.TotalDiscountedCost[y,r]
    ,base_name="TDC2_TotalDiscountedCost|$(y)|$(r)")
  end end
    print("Cstr: Tot. Disc. Cost 2 : ",Dates.now()-start,"\n")

  return nothing
end

"""
CC1, CC2 (curtailment): curtailment costs.
"""
function add_curtailment_costs!(ctx::ModelContext, d, cs)
  @unpack_model ctx
  (; LoopSetOutput, LoopSetInput, SumCapacityFactor, StorageDummies_techs, techs_by_sector, pairs_by_fuel,
     fuel_rr_by_r1, charge_tm, discharge_tm, CanFuelBeUsedOrDemanded, CanFuelBeProduced, TagTimeIndependentFuel) = d
  (; cap_is_fixed, cap_fix_val, cap_has_ub, cap_ub, CanBuildTechnology) = cs
  ############### Curtailment && Curtailment Costs #############
  start=Dates.now()
  for y ∈ 𝓨 for f ∈ 𝓕 for r ∈ 𝓡
    @constraint(model,
    Vars.CurtailedEnergyAnnual[y,f,r]*Params.CurtailmentCostFactor[r,f,y] == Vars.AnnualCurtailmentCost[y,f,r],
    base_name="CC1_AnnualCurtailmentCosts|$(y)|$(f)|$(r)")
    @constraint(model,
    Vars.AnnualCurtailmentCost[y,f,r]/((1+Settings.GeneralDiscountRate[r])^(y-Switch.StartYear+0.5)) == Vars.DiscountedAnnualCurtailmentCost[y,f,r],
    base_name="CC2_DiscountedAnnualCurtailmentCosts|$(y)|$(f)|$(r)")
  end end end

  print("Cstr: Curtailment : ",Dates.now()-start,"\n")

  return nothing
end

"""Discounted ramping cost of technology `t` in TDC1: only with `Ramping`."""
ramping_cost(::NoRamping, Vars, y, t, r) = 0
ramping_cost(::Ramping, Vars, y, t, r) = Vars.DiscountedAnnualProductionChangeCost[y,t,r]
