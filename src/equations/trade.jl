# Constraint blocks moved verbatim from genesysmod_equ.jl (see genesysmod_equ for the order).

"""
TrC1-TrC7: trade capacities and investments.
"""
function add_trade_capacities!(ctx::ModelContext, d, cs)
  @unpack_model ctx
  (; LoopSetOutput, LoopSetInput, SumCapacityFactor, StorageDummies_techs, techs_by_sector, pairs_by_fuel,
     fuel_rr_by_r1, charge_tm, discharge_tm, CanFuelBeUsedOrDemanded, CanFuelBeProduced, TagTimeIndependentFuel) = d
  (; cap_is_fixed, cap_fix_val, cap_has_ub, cap_ub, CanBuildTechnology) = cs
  ############### Trade Capacities & Investments #############


  for i ∈ eachindex(𝓨)
    for (f,r,rr) ∈ Maps.Set_Fuel_Regions
      if f == "Power"
        for l ∈ 𝓛
          @constraint(model, (Vars.Import[𝓨[i],l,"Power",r,rr]) <= Vars.TotalTradeCapacity[𝓨[i],"Power",rr,r]*Params.YearSplit[l,𝓨[i]]*31.536 , base_name="TrC1_TradeCapacityPowerLinesImport|$(𝓨[i])|$(l)_Power|$(r)|$(rr)")
        end
      end
      if Params.TradeCapacityGrowthCosts[r,rr,f] != 0
        @constraint(model, Vars.NewTradeCapacity[𝓨[i],f,r,rr]*Params.TradeCapacityGrowthCosts[r,rr,f]*Params.TradeRoute[r,rr,f,𝓨[i]] == Vars.NewTradeCapacityCosts[𝓨[i],f,r,rr], base_name="TrC4_NewTradeCapacityCosts|$(𝓨[i])|$(f)|$(r)|$(rr)")
        @constraint(model, Vars.NewTradeCapacityCosts[𝓨[i],f,r,rr]/((1+Settings.GeneralDiscountRate[r])^(𝓨[i]-Switch.StartYear+0.5)) == Vars.DiscountedNewTradeCapacityCosts[𝓨[i],f,r,rr], base_name="TrC5_DiscountedNewTradeCapacityCosts|$(𝓨[i])|$(f)|$(r)|$(rr)")
      end
    end
    #= for f ∈ 𝓕
      if Params.TradeRoute[r,rr,f,𝓨[i]] != 0 && Params.TradeCapacityGrowthCosts[r,rr,f] == 0
        JuMP.fix(Vars.DiscountedNewTradeCapacityCosts[𝓨[i],f,r,rr],0; force=true)
      end
    end =#

    add_trade_capacity_accumulation!(Switch.switch_dispatch, ctx, i)

    ### Trade Capacities for H2 and Natural Gas, when initially no capacities existed, so that the model has the ability to build additional capacities
    if i > 1
      for (r,rr) ∈ get(pairs_by_fuel, "Gas_Natural", Tuple{String,String}[])
        @constraint(model, (Params.TradeCapacity[r,rr,"Gas_Natural",𝓨[i]] == 0 ? 100 : 0)+(Params.GrowthRateTradeCapacity[r,rr,"Gas_Natural",𝓨[i]]*YearlyDifferenceMultiplier(𝓨[i],Sets))*Vars.TotalTradeCapacity[𝓨[i-1],"Gas_Natural",r,rr] >= Vars.NewTradeCapacity[𝓨[i],"Gas_Natural",r,rr],
        base_name="TrC4a_NewTradeCapacityLimitNatGas|$(𝓨[i])|Gas_Natural|$(r)|$(rr)")
      end
      for (r,rr) ∈ get(pairs_by_fuel, "H2", Tuple{String,String}[])
        @constraint(model, (Params.TradeCapacity[r,rr,"H2",𝓨[i]] == 0 ? 50 : 0)+(Params.GrowthRateTradeCapacity[r,rr,"H2",𝓨[i]]*YearlyDifferenceMultiplier(𝓨[i],Sets))*Vars.TotalTradeCapacity[𝓨[i-1],"H2",r,rr] >= Vars.NewTradeCapacity[𝓨[i],"H2",r,rr],
        base_name="TrC5a_NewTradeCapacityLimitH2|$(𝓨[i])|H2|$(r)|$(rr)")
      end
    else
      # first modelled year: cap new trade capacity where none existed.
      # only build at i == 1, otherwise these (𝓨[1]) rows duplicate every year.
      for (r,rr) ∈ get(pairs_by_fuel, "Gas_Natural", Tuple{String,String}[])
          @constraint(model, (Params.TradeCapacity[r,rr,"Gas_Natural",𝓨[1]] == 0 ? 100 : 0) >= Vars.NewTradeCapacity[𝓨[1],"Gas_Natural",r,rr],
          base_name="TrC4a_NewTradeCapacityLimitNatGas|$(𝓨[1])|Gas_Natural|$(r)|$(rr)")
      end
      for (r,rr) ∈ get(pairs_by_fuel, "H2", Tuple{String,String}[])
          @constraint(model, (Params.TradeCapacity[r,rr,"H2",𝓨[1]] == 0 ? 50 : 0) >= Vars.NewTradeCapacity[𝓨[1],"H2",r,rr],
          base_name="TrC5a_NewTradeCapacityLimitH2|$(𝓨[1])|H2|$(r)|$(rr)")
      end
    end
    for (f,r,rr) ∈ Maps.Set_Fuel_Regions
      if Params.TradeCapacityGrowthCosts[r,rr,f] > 0 && f != "Power"
        @constraint(model, sum(Vars.Import[𝓨[i],l,f,rr,r] for l ∈ 𝓛) <= Vars.TotalTradeCapacity[𝓨[i],f,r,rr],
        base_name="TrC7_TradeCapacityLimitNonPower$(𝓨[i])|$(f)|$(r)|$(rr)")
      end
      if Params.TradeRoute[r,rr,"Power",𝓨[i]] > 0 && f == "Power"
        @constraint(model, Vars.NewTradeCapacity[𝓨[i],"Power",r,rr] >= Vars.NewTradeCapacity[𝓨[i],"Power",rr,r] * Switch.set_symmetric_transmission,
        base_name="TrC6_SymmetricalTransmissionExpansion|$(𝓨[i])|$(r)|$(rr)")
      end
    end

    for (f,r,rr) ∈ Maps.Set_Fuel_Regions
        if Params.TradeRoute[r,rr,f,𝓨[i]] != 0 && (Params.Tags.TagCanFuelBeTraded[f] != 0) && (Params.GrowthRateTradeCapacity[r,rr,f,𝓨[i]] == 0 || i == 1)
            JuMP.fix(Vars.NewTradeCapacity[𝓨[i],f,r,rr],0; force=true)
        end
    end
  #=     for f ∈ 𝓕
      if f != "Power"
        JuMP.fix(Vars.NewTradeCapacity[𝓨[i],f,r,rr],0; force=true)
      end
      if Params.TradeRoute[r,rr,f,𝓨[i]] == 0 || f != "Power"
        JuMP.fix(Vars.DiscountedNewTradeCapacityCosts[𝓨[i],f,r,rr],0; force=true)
      end
    end =#
  end


  return nothing
end

"""
TrC2a, TrC2b, TrC3: trade capacity accumulation and power-line growth limit of model year `i`, investment runs only (`NoDispatch`); dispatch runs fix the trade capacities instead.
"""
add_trade_capacity_accumulation!(::AbstractDispatchType, ::ModelContext, _) = nothing
function add_trade_capacity_accumulation!(::NoDispatch, ctx::ModelContext, i)
  @unpack_model ctx
      for (f,r,rr) ∈ Maps.Set_Fuel_Regions
        if 𝓨[i] == Switch.StartYear
          @constraint(model, Vars.TotalTradeCapacity[𝓨[i],f,r,rr] == Params.TradeCapacity[r,rr,f,𝓨[i]], base_name="TrC2a_TotalTradeCapacityStartYear|$(𝓨[i])|$(f)|$(r)|$(rr)")
        elseif 𝓨[i] > Switch.StartYear
          @constraint(model, Vars.TotalTradeCapacity[𝓨[i],f,r,rr] == Vars.TotalTradeCapacity[𝓨[i-1],f,r,rr] + Vars.NewTradeCapacity[𝓨[i],f,r,rr] + Params.CommissionedTradeCapacity[r,rr,f,𝓨[i]],
          base_name="TrC2b_TotalTradeCapacity|$(𝓨[i])|$(f)|$(r)|$(rr)")
        end
        if f == "Power" && i > 1 && Params.GrowthRateTradeCapacity[r,rr,f,𝓨[i]] > 0
          @constraint(model, (Params.GrowthRateTradeCapacity[r,rr,f,𝓨[i]]*YearlyDifferenceMultiplier(𝓨[i],Sets))*Vars.TotalTradeCapacity[𝓨[i-1],f,r,rr] >= Vars.NewTradeCapacity[𝓨[i],f,r,rr],
          base_name="TrC3_NewTradeCapacityLimitPowerLines|$(𝓨[i])|Power|$(r)|$(rr)")
        end
        # TrC8: from the year the data gives on, the trade capacity r -> rr equals rr -> r
        # (one direction per pair is enough; a pair given both ways with the same year is built once)
        y0 = Params.TradeCapConvergenceYear[r,rr,f]
        if y0 > 0 && 𝓨[i] >= y0 && !(rr < r && Params.TradeCapConvergenceYear[rr,r,f] == y0) &&
            (f,rr,r) ∈ Maps.Set_Fuel_Regions
          @constraint(model, Vars.TotalTradeCapacity[𝓨[i],f,r,rr] == Vars.TotalTradeCapacity[𝓨[i],f,rr,r],
          base_name="TrC8_TradeCapacityConvergence|$(𝓨[i])|$(f)|$(r)|$(rr)")
        end
      end
  return nothing
end

"""
TrPl1aa/aaa, TrPA1a-d (pipeline accounting by H2 blending mode), TrPA2a/b (flat gas imports).
"""
function add_pipeline_accounting!(ctx::ModelContext, d, cs)
  @unpack_model ctx
  (; LoopSetOutput, LoopSetInput, SumCapacityFactor, StorageDummies_techs, techs_by_sector, pairs_by_fuel,
     fuel_rr_by_r1, charge_tm, discharge_tm, CanFuelBeUsedOrDemanded, CanFuelBeProduced, TagTimeIndependentFuel) = d
  (; cap_is_fixed, cap_fix_val, cap_has_ub, cap_ub, CanBuildTechnology) = cs
  ############## Pipeline-specific Capacity Accounting #############
  # H2 / LH2 dedicated trade-capacity limits (GAMS TrPl1aa, TrPl1aaa)
  for y ∈ 𝓨 for l ∈ 𝓛 for (f,r,rr) ∈ Maps.Set_Fuel_Regions
    if f == "H2"
      @constraint(model, Vars.Import[y,l,"H2",rr,r] <= Vars.TotalTradeCapacity[y,"H2",r,rr]*Params.YearSplit[l,y],
      base_name="TrPl1aa_TradeCapacityPipelinesLines|$(y)|$(l)|$(r)|$(rr)")
    elseif f == "LH2"
      @constraint(model, Vars.Import[y,l,"LH2",rr,r] <= Vars.TotalTradeCapacity[y,"LH2",r,rr]*Params.YearSplit[l,y],
      base_name="TrPl1aaa_TradeCapacityTrucks|$(y)|$(l)|$(r)|$(rr)")
    end
  end end end

  # one (r,rr) per gas-trade pair: Set_Fuel_Regions has a triple per gas fuel,
  # so dropping the fuel repeats each pair -> unique() avoids duplicate TrPA1* rows.
  set_regions = unique([(y,z) for (x,y,z) ∈ Maps.Set_Fuel_Regions if x in fuels_tagged(d.Subsets, "GasFuels")])
  # the gas fuels traded between each pair, in the order of Set_Fuel_Regions (the same for every y and l)
  pair_fuels = Dict((r,rr) => [x for (x,y,z) ∈ Maps.Set_Fuel_Regions if (y == r) && (z == rr) && (x in fuels_tagged(d.Subsets, "GasFuels"))]
    for (r,rr) ∈ set_regions)
  for y ∈ 𝓨 for l ∈ 𝓛 for (r,rr) ∈ set_regions
    fuels= pair_fuels[(r,rr)]
    add_pipeline_row!(ctx.opts.h2_blending, model, Vars, Params, y, l, r, rr, fuels)
  end end end

  ######## Gas-specific import restrictions over the year

  for y ∈ 𝓨 for l ∈ 𝓛 for r ∈ 𝓡
    @constraint(model, Vars.RateOfActivity[y,l,"Z_Import_H2",1,r] <= sum(Vars.RateOfActivity[y,ll,"Z_Import_H2",1,r] for ll ∈ 𝓛)*Params.YearSplit[l,y]*1.05,
    base_name= "TrPA2a_FlatH2Imports|$(y)|$(l)|$(r)")
    @constraint(model, Vars.RateOfActivity[y,l,"Z_Import_Gas",1,r] <= sum(Vars.RateOfActivity[y,ll,"Z_Import_Gas",1,r] for ll ∈ 𝓛)*Params.YearSplit[l,y]*1.05,
    base_name= "TrPA2b_FlatGasImports|$(y)|$(l)|$(r)")
  end end end
  return nothing
end

# TrPA1 rows of one (year, timeslice, region pair), by H2 blending option
"""TrPA1a: gas pipelines carry no H2 blend (`NoBlending`)."""
function add_pipeline_row!(::NoBlending, model, Vars, Params, y, l, r, rr, fuels)
        @constraint(model, sum(Vars.Import[y,l,f,rr,r] for f ∈ setdiff(fuels,["H2_Blend"])) <= Vars.TotalTradeCapacity[y,"Gas_Natural",r,rr]*Params.YearSplit[l,y],
        base_name="TrPA1a_TradeCapacityPipelineAccounting|$(y)|$(l)|$(r)|$(rr)")
  return nothing
end
"""TrPA1b + TrPA1c: blend limited to the share (`PartialBlending`)."""
function add_pipeline_row!(opt::PartialBlending, model, Vars, Params, y, l, r, rr, fuels)
        dedicated_h2 = opt.share
        @constraint(model, sum(Vars.Import[y,l,f,rr,r] for f ∈ fuels if f != "H2_Blend") + Vars.Import[y,l,"H2_Blend",rr,r]*(11.4/3.0) <= Vars.TotalTradeCapacity[y,"Gas_Natural",r,rr]*Params.YearSplit[l,y],
        base_name="TrPA1b_TradeCapacityPipelineAccountingGasFuels|$(y)|$(l)|$(r)|$(rr)")
        @constraint(model, Vars.Import[y,l,"H2_Blend",rr,r] <= (dedicated_h2/((1-dedicated_h2)*(11.4/3.0))) * sum(Vars.Import[y,l,f,rr,r] for f ∈ fuels if f != "H2_Blend"),
        base_name="TrPA1c_TradeCapacityPipelineAccountingH2Blend|$(y)|$(l)|$(r)|$(rr)")
  return nothing
end
"""TrPA1d: combined pipeline accounting (`FullBlending`)."""
function add_pipeline_row!(::FullBlending, model, Vars, Params, y, l, r, rr, fuels)
        @constraint(model, sum(Vars.Import[y,l,f,rr,r] for f ∈ fuels if f != "H2_Blend") + Vars.Import[y,l,"H2_Blend",rr,r]*(11.4/3.0) <= Vars.TotalTradeCapacity[y,"Gas_Natural",r,rr]*Params.YearSplit[l,y],
        base_name="TrPA1d_TradeCapacityPipelineAccountingCombined|$(y)|$(l)|$(r)|$(rr)")
  return nothing
end
"""No TrPA1 row (`NoPipelineAccounting`, legacy share values outside [0, 1])."""
add_pipeline_row!(::NoPipelineAccounting, model, Vars, Params, y, l, r, rr, fuels) = nothing

"""
TC1, TC2: trade costs.
"""
function add_trade_costs!(ctx::ModelContext, d, cs)
  @unpack_model ctx
  (; LoopSetOutput, LoopSetInput, SumCapacityFactor, StorageDummies_techs, techs_by_sector, pairs_by_fuel,
     fuel_rr_by_r1, charge_tm, discharge_tm, CanFuelBeUsedOrDemanded, CanFuelBeProduced, TagTimeIndependentFuel) = d
  (; cap_is_fixed, cap_fix_val, cap_has_ub, cap_ub, CanBuildTechnology) = cs
  ############### Trading Costs #############

  for y ∈ 𝓨 for r ∈ 𝓡
    set_fuel_region2 = get(fuel_rr_by_r1, r, Tuple{String,String}[])
    if !isempty(set_fuel_region2) && sum(Params.TradeRoute[r,rr,f,y] for (f,rr) ∈ set_fuel_region2) > 0
      @constraint(model, sum(Vars.Import[y,l,f,r,rr] * Params.TradeCosts[r,f,y,rr] for (f,rr) ∈ set_fuel_region2 for l ∈ 𝓛) == Vars.AnnualTotalTradeCosts[y,r], base_name="TC1_AnnualTradeCosts|$(y)|$(r)")
    else
      JuMP.fix(Vars.AnnualTotalTradeCosts[y,r], 0; force=true)
    end
    @constraint(model, Vars.AnnualTotalTradeCosts[y,r]/((1+Settings.GeneralDiscountRate[r])^(y-Switch.StartYear+0.5)) == Vars.DiscountedAnnualTotalTradeCosts[y,r], base_name="TC2_DiscountedAnnualTradeCosts|$(y)|$(r)")
  end end

  return nothing
end
