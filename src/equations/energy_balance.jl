# Constraint blocks moved verbatim from genesysmod_equ.jl (see genesysmod_equ for the order).

"""
EB1, EB4 (trade balances), EB2 (energy balance per timeslice; its names are the considered duals), EB6, EB7.
"""
function add_energy_balance_timeslice!(ctx::ModelContext, d, cs)
  @unpack_model ctx
  (; LoopSetOutput, LoopSetInput, SumCapacityFactor, StorageDummies_techs, techs_by_sector, pairs_by_fuel,
     fuel_rr_by_r1, charge_tm, discharge_tm, CanFuelBeUsedOrDemanded, CanFuelBeProduced, TagTimeIndependentFuel) = d
  (; cap_is_fixed, cap_fix_val, cap_has_ub, cap_ub, CanBuildTechnology) = cs
  ############### Energy Balance A #############

  start=Dates.now()
  region2s_map = Dict{Tuple{String,String}, Vector{String}}()
  for (f_r,r1,r2) ∈ Maps.Set_Fuel_Regions
      push!(get!(region2s_map, (f_r,r1), String[]), r2)
  end
  for y ∈ 𝓨 for f ∈ 𝓕 for r ∈ 𝓡
    region2s = get(region2s_map, (f,r), String[])
    if !isempty(region2s)
        for rr ∈ region2s
            for l ∈ 𝓛
                @constraint(model, Vars.Import[y,l,f,r,rr] == Vars.Export[y,l,f,rr,r], base_name="EB1_TradeBalanceEachTS|$(y)|$(l)|$(f)|$(r)|$(rr)")
            end
        end

        if (sum(Params.TradeRoute[r,rr,f,y] for rr ∈ region2s) == 0) || (Params.Tags.TagCanFuelBeTraded[f] == 0)
            JuMP.fix.(Vars.NetTrade[y,:,f,r], 0; force=true)
        else
            for l ∈ 𝓛
                @constraint(model, sum(Vars.Export[y,l,f,r,rr]*(1+Params.TradeLossBetweenRegions[r,rr,f,y]) - Vars.Import[y,l,f,r,rr] for rr ∈ region2s) == Vars.NetTrade[y,l,f,r],
                base_name="EB4_NetTradeBalance|$(y)|$(l)|$(f)|$(r)")
            end
        end
    else
        JuMP.fix.(Vars.NetTrade[y,:,f,r], 0; force=true)
    end
  end end end

  keep_family!(model, "EB2_EnergyBalanceEachTS")
  for y ∈ 𝓨 for f ∈ 𝓕 for r ∈ 𝓡
    if TagTimeIndependentFuel[y,f,r] == 0
        for l ∈ 𝓛
            nm = "EB2_EnergyBalanceEachTS|$(y)|$(l)|$(f)|$(r)"
            c = @constraint(model,sum(Vars.RateOfActivity[y,l,t,m,r]*Params.OutputActivityRatio[r,t,f,m,y] for (t,m) ∈ LoopSetOutput[(r,f,y)])* Params.YearSplit[l,y] ==
        (Params.Demand[y,l,f,r] + sum(Vars.RateOfActivity[y,l,t,m,r]*Params.InputActivityRatio[r,t,f,m,y]*Params.TimeDepEfficiency[r,t,l,y] for (t,m) ∈ LoopSetInput[(r,f,y)])*Params.YearSplit[l,y] + Vars.NetTrade[y,l,f,r]),
            base_name=nm)
            push!(considered_duals, nm)
            keep_row!(model, "EB2_EnergyBalanceEachTS", nm, c)
        end
    end
  end end end

  print("Cstr: Energy Balance A1 : ",Dates.now()-start,"\n")
  start=Dates.now()
  for y ∈ 𝓨 for f ∈ 𝓕 for r ∈ 𝓡
    @constraint(model, Vars.CurtailedEnergyAnnual[y,f,r] == sum(Vars.CurtailedCapacity[r,l,t,y] * Params.OutputActivityRatio[r,t,f,m,y] * Params.YearSplit[l,y] * Params.CapacityToActivityUnit[t] for l ∈ 𝓛 for (t,m) ∈ LoopSetOutput[(r,f,y)]),
    base_name="EB6_AnnualEnergyCurtailment|$(y)|$(f)|$(r)")

    if Params.SelfSufficiency[r,f,y] != 0
      @constraint(model, sum(Vars.RateOfActivity[y,l,t,m,r]*Params.OutputActivityRatio[r,t,f,m,y]*Params.YearSplit[l,y] for l ∈ 𝓛 for (t,m) ∈ LoopSetOutput[(r,f,y)]) ==
      (Params.SpecifiedAnnualDemand[r,f,y] + sum(Vars.RateOfActivity[y,l,t,m,r]*Params.InputActivityRatio[r,t,f,m,y]*Params.TimeDepEfficiency[r,t,l,y]*Params.YearSplit[l,y] for l ∈ 𝓛 for (t,m) ∈ LoopSetInput[(r,f,y)]))*Params.SelfSufficiency[r,f,y],
      base_name="EB7_AnnualSelfSufficiency|$(y)|$(f)|$(r)")
    end
  end end end
  print("Cstr: Energy Balance A2 : ",Dates.now()-start,"\n")

  return nothing
end

"""
EB5, EB3: annual net trade and the annual balance of time-independent fuels.
"""
function add_energy_balance_annual!(ctx::ModelContext, d, cs)
  @unpack_model ctx
  (; LoopSetOutput, LoopSetInput, SumCapacityFactor, StorageDummies_techs, techs_by_sector, pairs_by_fuel,
     fuel_rr_by_r1, charge_tm, discharge_tm, CanFuelBeUsedOrDemanded, CanFuelBeProduced, TagTimeIndependentFuel) = d
  (; cap_is_fixed, cap_fix_val, cap_has_ub, cap_ub, CanBuildTechnology) = cs
  ############### Energy Balance B #############

  start=Dates.now()
  keep_family!(model, "EB3_EnergyBalanceEachYear")
  for y ∈ 𝓨 for f ∈ 𝓕 for r ∈ 𝓡
    if (sum(Params.TradeRoute[r,rr,f,y] for rr ∈ 𝓡) > 0) && (Params.Tags.TagCanFuelBeTraded[f] != 0)
      @constraint(model, sum(Vars.NetTrade[y,l,f,r] for l ∈ 𝓛) == Vars.NetTradeAnnual[y,f,r], base_name="EB5_AnnualNetTradeBalance|$(y)|$(f)|$(r)")
    else
      JuMP.fix(Vars.NetTradeAnnual[y,f,r],0; force=true)
    end

    if TagTimeIndependentFuel[y,f,r] != 0
      nm = "EB3_EnergyBalanceEachYear|$(y)|$(f)|$(r)"
      c = @constraint(model, sum(Vars.RateOfActivity[y,l,t,m,r]*Params.OutputActivityRatio[r,t,f,m,y]*Params.YearSplit[l,y] for l ∈ 𝓛 for (t,m) ∈ LoopSetOutput[(r,f,y)]) >=
      sum( Vars.RateOfActivity[y,l,t,m,r]*Params.InputActivityRatio[r,t,f,m,y]*Params.TimeDepEfficiency[r,t,l,y]*Params.YearSplit[l,y] for l ∈ 𝓛 for (t,m) ∈ LoopSetInput[(r,f,y)]) + Vars.NetTradeAnnual[y,f,r],
      base_name=nm)
      keep_row!(model, "EB3_EnergyBalanceEachYear", nm, c)
    end
  end end end
  print("Cstr: Energy Balance B : ",Dates.now()-start,"\n")



  return nothing
end
