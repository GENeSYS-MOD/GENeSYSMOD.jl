# Constraint blocks moved verbatim from genesysmod_equ.jl (see genesysmod_equ for the order).

"""
S1-S7, SI1-SI5: storage levels, investments and salvage values.
"""
function add_storage!(ctx::ModelContext, d, cs)
  @unpack_model ctx
  (; LoopSetOutput, LoopSetInput, SumCapacityFactor, StorageDummies_techs, techs_by_sector, pairs_by_fuel,
     fuel_rr_by_r1, charge_tm, discharge_tm, CanFuelBeUsedOrDemanded, CanFuelBeProduced, TagTimeIndependentFuel) = d
  (; cap_is_fixed, cap_fix_val, cap_has_ub, cap_ub, CanBuildTechnology) = cs
  ######### Short-Term Storage Constraints #############
  start=Dates.now()

  for r ∈ 𝓡 for s ∈ 𝓢 for y ∈ 𝓨
    @constraint(model,
    Vars.StorageLevelYearStart[s,y,r] <= Switch.set_storagelevelstart_up * Vars.TotalStorageCapacityAnnual[s,y,r], base_name="S1a_StorageLevelYearStartUpperLimit|$(r)|$(s)|$(y)")

    @constraint(model,
    Vars.StorageLevelYearStart[s,y,r] >= Switch.set_storagelevelstart_down * Vars.TotalStorageCapacityAnnual[s,y,r], base_name="S1b_StorageLevelYearStartLowerLimit|$(r)|$(s)|$(y)")
  end end end

  for r ∈ 𝓡 for s ∈ 𝓢 for i ∈ eachindex(𝓨)
    @constraint(model,
    sum((sum(Vars.RateOfActivity[𝓨[i],l,t,m,r] * Params.TechnologyToStorage[t,s,m,𝓨[i]] * Params.YearSplit[l,𝓨[i]] for (t,m) ∈ charge_tm[s] if Params.TechnologyToStorage[t,s,m,𝓨[i]]>0)
              - sum(Vars.RateOfActivity[𝓨[i],l,t,m,r] / Params.TechnologyFromStorage[t,s,m,𝓨[i]] * Params.YearSplit[l,𝓨[i]] for (t,m) ∈ discharge_tm[s] if Params.TechnologyFromStorage[t,s,m,𝓨[i]]>0)) for l ∈ 𝓛)
              - sum(trade_storage_ratio(Switch.switch_dispatch, storage_ratio, s, f, 𝓨[i], r) for f ∈ 𝓕 if Params.Tags.TagCanFuelBeTraded[f] != 0) == 0,
              base_name="S3_StorageRefilling|$(r)|$(s)|$(𝓨[i])")

    @constraint(model, Vars.StorageLevelYearStart[s,𝓨[i],r] + sum(trade_storage_ratio(Switch.switch_dispatch, storage_ratio, s, f, 𝓨[i], r) for f ∈ 𝓕 if Params.Tags.TagCanFuelBeTraded[f] != 0) ==  Vars.StorageLevelYearFinish[s,𝓨[i],r],
    base_name="S4_StorageLevelYearFinish|$(s)|$(𝓨[i])|$(r)")

    for j ∈ eachindex(𝓛)
      @constraint(model,
      (j>1 ? Vars.StorageLevelTSStart[s,𝓨[i],𝓛[j-1],r] +
      (sum((Params.TechnologyToStorage[t,s,m,𝓨[i]]>0 ? Vars.RateOfActivity[𝓨[i],𝓛[j-1],t,m,r] * Params.TechnologyToStorage[t,s,m,𝓨[i]] : 0) for (t,m) ∈ charge_tm[s]; init=0)
        - sum((Params.TechnologyFromStorage[t,s,m,𝓨[i]]>0 ? Vars.RateOfActivity[𝓨[i],𝓛[j-1],t,m,r] / Params.TechnologyFromStorage[t,s,m,𝓨[i]] : 0 ) for (t,m) ∈ discharge_tm[s]; init=0)) * Params.YearSplit[𝓛[j-1],𝓨[i]] : 0)
        + (j == 1 ? Vars.StorageLevelYearStart[s,𝓨[i],r] : 0)   == Vars.StorageLevelTSStart[s,𝓨[i],𝓛[j],r],
        base_name="S2_StorageLevelTSStart|$(r)|$(s)|$(𝓨[i])|$(𝓛[j])")
      @constraint(model,
      Vars.TotalStorageCapacityAnnual[s,𝓨[i],r]
      >= Vars.StorageLevelTSStart[s,𝓨[i],𝓛[j],r],
      base_name="S5b_StorageChargeUpperLimit|$(s)|$(𝓨[i])|$(𝓛[j])|$(r)")
    end
    @constraint(model,
    Params.CapitalCostStorage[r,s,𝓨[i]] * Vars.NewStorageCapacity[s,𝓨[i],r] == Vars.CapitalInvestmentStorage[s,𝓨[i],r],
    base_name="SI1_UndiscountedCapitalInvestmentStorage|$(s)|$(𝓨[i])|$(r)")
    @constraint(model,
    Vars.CapitalInvestmentStorage[s,𝓨[i],r]/((1+Settings.GeneralDiscountRate[r])^(𝓨[i]-Switch.StartYear+0.5)) == Vars.DiscountedCapitalInvestmentStorage[s,𝓨[i],r],
    base_name="SI2_DiscountingCapitalInvestmentStorage|$(s)|$(𝓨[i])|$(r)")
    if ((𝓨[i]+Params.OperationalLifeStorage[s]-1) <= 𝓨[end] )
      @constraint(model,
      Vars.SalvageValueStorage[s,𝓨[i],r] == 0,
      base_name="SI3a_SalvageValueStorageAtEndOfPeriod1|$(s)|$(𝓨[i])|$(r)")
    end
    if ((Settings.DepreciationMethod[r]==1 && (𝓨[i]+Params.OperationalLifeStorage[s]-1) > 𝓨[end] && Settings.GeneralDiscountRate[r]==0) || (Settings.DepreciationMethod[r]==2 && (𝓨[i]+Params.OperationalLifeStorage[s]-1) > 𝓨[end] && Settings.GeneralDiscountRate[r]==0))
      @constraint(model,
      Vars.CapitalInvestmentStorage[s,𝓨[i],r]*(1- 𝓨[end] - 𝓨[i]+1)/Params.OperationalLifeStorage[s] == Vars.SalvageValueStorage[s,𝓨[i],r],
      base_name="SI3b_SalvageValueStorageAtEndOfPeriod2|$(s)|$(𝓨[i])|$(r)")
    end
    if (Settings.DepreciationMethod[r]==1 && ((𝓨[i]+Params.OperationalLifeStorage[s]-1) > 𝓨[end] && Settings.GeneralDiscountRate[r]>0))
      @constraint(model,
      Vars.CapitalInvestmentStorage[s,𝓨[i],r]*(1-(((1+Settings.GeneralDiscountRate[r])^(𝓨[end] - 𝓨[i]+1)-1)/((1+Settings.GeneralDiscountRate[r])^Params.OperationalLifeStorage[s]-1))) == Vars.SalvageValueStorage[s,𝓨[i],r],
      base_name="SI3c_SalvageValueStorageAtEndOfPeriod3|$(s)|$(𝓨[i])|$(r)")
    end
    @constraint(model,
    Vars.SalvageValueStorage[s,𝓨[i],r]/((1+Settings.GeneralDiscountRate[r])^(1+max(𝓨...) - Switch.StartYear)) == Vars.DiscountedSalvageValueStorage[s,𝓨[i],r],
    base_name="SI4_SalvageValueStorageDiscountedToStartYear|$(s)|$(𝓨[i])|$(r)")
    @constraint(model,
    Vars.DiscountedCapitalInvestmentStorage[s,𝓨[i],r]-Vars.DiscountedSalvageValueStorage[s,𝓨[i],r] == Vars.TotalDiscountedStorageCost[s,𝓨[i],r],
    base_name="SI5_TotalDiscountedCostByStorage|$(s)|$(𝓨[i])|$(r)")
  end end end
  for s ∈ 𝓢 for i ∈ eachindex(𝓨)
    for r ∈ 𝓡
      if Params.MinStorageCharge[r,s,𝓨[i]] > 0
        for j ∈ eachindex(𝓛)
          @constraint(model,
          Params.MinStorageCharge[r,s,𝓨[i]]*Vars.TotalStorageCapacityAnnual[s,𝓨[i],r]
          <= Vars.StorageLevelTSStart[s,𝓨[i],𝓛[j],r],
          base_name="S5a_StorageChargeLowerLimit|$(s)|$(𝓨[i])|$(𝓛[j])|$(r)")
        end
      end
    end
    for (t,m) ∈ discharge_tm[s]
      if Params.TechnologyFromStorage[t,s,m,𝓨[i]]>0
        for r ∈ 𝓡 for j ∈ eachindex(𝓛)
          @constraint(model,
          Vars.RateOfActivity[𝓨[i],𝓛[j],t,m,r]/Params.TechnologyFromStorage[t,s,m,𝓨[i]]*Params.YearSplit[𝓛[j],𝓨[i]] <= Vars.StorageLevelTSStart[s,𝓨[i],𝓛[j],r],
          base_name="S6_StorageActivityLimit|$(s)|$(t)|$(𝓨[i])|$(𝓛[j])|$(r)|$(m)")
        end end
      end
    end
    add_storage_capacity_links!(Switch.switch_dispatch, ctx, s, i, charge_tm)
  end end
  print("Cstr: Storage 1 : ",Dates.now()-start,"\n")

  return nothing
end

"""
S1_jl, S7a, S7b, S8, S9: storage capacity from its vintages, the energy-to-power ratio band and the data's duration limits of storage `s` in model year `i`, investment runs only (`NoDispatch`); dispatch runs fix the storage capacities instead.
"""
add_storage_capacity_links!(::AbstractDispatchType, ::ModelContext, _, _, _) = nothing
function add_storage_capacity_links!(::NoDispatch, ctx::ModelContext, s, i, charge_tm)
  @unpack_model ctx
        for r ∈ 𝓡
            @constraint(model, Vars.TotalStorageCapacityAnnual[s,𝓨[i],r] == (sum(Vars.NewStorageCapacity[s,yy,r] for yy ∈ 𝓨 if (Params.OperationalLifeStorage[s] >= 𝓨[i]-yy && 𝓨[i]-yy >= 0)) + Params.ResidualStorageCapacity[r,s,𝓨[i]]),
            base_name="S1_jl_TotalStorageCapacityAnnual|$(s)|$(𝓨[i])|$(r)")
            @constraint(model, Vars.TotalStorageCapacityAnnual[s,𝓨[i],r] <= sum(Vars.TotalCapacityAnnual[𝓨[i],t,r] * Params.StorageE2PRatio[s]* 0.0036 * Switch.E2P_ratio_deviation_factor for (t,m) ∈ charge_tm[s] if Params.TechnologyToStorage[t,s,m,𝓨[i]]!=0),
            base_name="S7a_Add_E2PRatio_up|$(s)|$(𝓨[i])|$(r)")
            @constraint(model, Vars.TotalStorageCapacityAnnual[s,𝓨[i],r] >= sum(Vars.TotalCapacityAnnual[𝓨[i],t,r] * Params.StorageE2PRatio[s]* 0.0036 *(1/Switch.E2P_ratio_deviation_factor) for (t,m) ∈ charge_tm[s] if Params.TechnologyToStorage[t,s,m,𝓨[i]]!=0),
            base_name="S7b_Add_E2PRatio_low|$(s)|$(𝓨[i])|$(r)")
            # S8/S9: minimum / maximum duration (hours of charging capacity) where the data sets
            # one. The storage capacity is spelled out as in S1_jl.
            if Params.StorageMinDuration[r,s] > 0 || Params.StorageMaxDuration[r,s] < 999999
                storage_cap = sum(Vars.NewStorageCapacity[s,yy,r] for yy ∈ 𝓨
                                  if (Params.OperationalLifeStorage[s] >= 𝓨[i]-yy && 𝓨[i]-yy >= 0); init=0) +
                              Params.ResidualStorageCapacity[r,s,𝓨[i]]
                charge_cap = sum(Vars.TotalCapacityAnnual[𝓨[i],t,r] for (t,m) ∈ charge_tm[s]
                                 if Params.TechnologyToStorage[t,s,m,𝓨[i]] != 0; init=0)
                if Params.StorageMinDuration[r,s] > 0
                    @constraint(model, storage_cap >= charge_cap * Params.StorageMinDuration[r,s] * 0.0036,
                    base_name="S8_StorageMinDuration|$(s)|$(𝓨[i])|$(r)")
                end
                if Params.StorageMaxDuration[r,s] < 999999
                    @constraint(model, storage_cap <= charge_cap * Params.StorageMaxDuration[r,s] * 0.0036,
                    base_name="S9_StorageMaxDuration|$(s)|$(𝓨[i])|$(r)")
                end
            end
        end
  return nothing
end

"""
Trade-storage term of storage `s` and fuel `f` in S3 and S4: the OneNodeStorage dispatch adds the
region's net trade of `f` as a storage ratio to `S_Trade_Storage_<f>`; 0 in every other run.
"""
trade_storage_ratio(::OneNodeStorage, storage_ratio, s, f, y, r) = s == "S_Trade_Storage_$f" ? storage_ratio[y,f,r] : 0
trade_storage_ratio(::AbstractDispatchType, storage_ratio, s, f, y, r) = 0
