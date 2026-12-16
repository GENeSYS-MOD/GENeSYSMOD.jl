# Constraint blocks moved from genesysmod_equ.jl (see genesysmod_equ for the order).

"""
S1-S7, SI1-SI5: storage levels, investments and salvage values.
"""
function add_storage!(ctx::ModelContext, d, cs)
  @unpack_model ctx
  (; charge_tm, discharge_tm) = d
  ######### Short-Term Storage Constraints #############
  start=Dates.now()

  for r ∈ 𝓡 for s ∈ 𝓢 for y ∈ 𝓨
    @constraint(model,
      Vars.StorageLevelYearStart[s,y,r] <=
        Switch.set_storagelevelstart_up * Vars.TotalStorageCapacityAnnual[s,y,r],
      base_name="S1a_StorageLevelYearStartUpperLimit|$r|$s|$y")

    @constraint(model,
      Vars.StorageLevelYearStart[s,y,r] >=
        Switch.set_storagelevelstart_down * Vars.TotalStorageCapacityAnnual[s,y,r],
      base_name="S1b_StorageLevelYearStartLowerLimit|$r|$s|$y")
  end end end

  for r ∈ 𝓡 for s ∈ 𝓢 for i ∈ eachindex(𝓨)
    y = 𝓨[i]
    @constraint(model,
      sum((sum(Vars.RateOfActivity[y,l,t,m,r] * Params.TechnologyToStorage[t,s,m,y] * Params.YearSplit[l,y]
               for (t,m) ∈ charge_tm[s] if Params.TechnologyToStorage[t,s,m,y]>0) -
           sum(Vars.RateOfActivity[y,l,t,m,r] / Params.TechnologyFromStorage[t,s,m,y] * Params.YearSplit[l,y]
               for (t,m) ∈ discharge_tm[s] if Params.TechnologyFromStorage[t,s,m,y]>0))
          for l ∈ 𝓛) -
        sum(trade_storage_ratio(Switch.switch_dispatch, storage_ratio, s, f, y, r)
            for f ∈ tradable_fuels(d.Subsets)) == 0,
      base_name="S3_StorageRefilling|$r|$s|$y")

    @constraint(model,
      Vars.StorageLevelYearStart[s,y,r] +
        sum(trade_storage_ratio(Switch.switch_dispatch, storage_ratio, s, f, y, r)
            for f ∈ tradable_fuels(d.Subsets)) ==
        Vars.StorageLevelYearFinish[s,y,r],
      base_name="S4_StorageLevelYearFinish|$s|$y|$r")

    for j ∈ eachindex(𝓛)
      @constraint(model,
        (j>1 ? Vars.StorageLevelTSStart[s,y,𝓛[j-1],r] +
          (sum((Params.TechnologyToStorage[t,s,m,y]>0 ?
                  Vars.RateOfActivity[y,𝓛[j-1],t,m,r] * Params.TechnologyToStorage[t,s,m,y] : 0)
               for (t,m) ∈ charge_tm[s]; init=0) -
           sum((Params.TechnologyFromStorage[t,s,m,y]>0 ?
                  Vars.RateOfActivity[y,𝓛[j-1],t,m,r] / Params.TechnologyFromStorage[t,s,m,y] : 0)
               for (t,m) ∈ discharge_tm[s]; init=0)) * Params.YearSplit[𝓛[j-1],y] : 0) +
          (j == 1 ? Vars.StorageLevelYearStart[s,y,r] : 0) ==
          Vars.StorageLevelTSStart[s,y,𝓛[j],r],
        base_name="S2_StorageLevelTSStart|$r|$s|$y|$(𝓛[j])")
      @constraint(model,
        Vars.TotalStorageCapacityAnnual[s,y,r] >= Vars.StorageLevelTSStart[s,y,𝓛[j],r],
        base_name="S5b_StorageChargeUpperLimit|$s|$y|$(𝓛[j])|$r")
    end
    @constraint(model,
      Params.CapitalCostStorage[r,s,y] * Vars.NewStorageCapacity[s,y,r] ==
        Vars.CapitalInvestmentStorage[s,y,r],
      base_name="SI1_UndiscountedCapitalInvestmentStorage|$s|$y|$r")
    discounting = (1+Settings.GeneralDiscountRate[r])^(y-Switch.StartYear+0.5)
    @constraint(model,
      Vars.CapitalInvestmentStorage[s,y,r]/discounting ==
        Vars.DiscountedCapitalInvestmentStorage[s,y,r],
      base_name="SI2_DiscountingCapitalInvestmentStorage|$s|$y|$r")
    if ((y+Params.OperationalLifeStorage[s]-1) <= 𝓨[end])
      @constraint(model,
        Vars.SalvageValueStorage[s,y,r] == 0,
        base_name="SI3a_SalvageValueStorageAtEndOfPeriod1|$s|$y|$r")
    end
    if ((Settings.DepreciationMethod[r]==1 &&
          (y+Params.OperationalLifeStorage[s]-1) > 𝓨[end] &&
          Settings.GeneralDiscountRate[r]==0) ||
        (Settings.DepreciationMethod[r]==2 &&
          (y+Params.OperationalLifeStorage[s]-1) > 𝓨[end] &&
          Settings.GeneralDiscountRate[r]==0))
      @constraint(model,
        Vars.CapitalInvestmentStorage[s,y,r]*(1- 𝓨[end] - y+1)/Params.OperationalLifeStorage[s] ==
          Vars.SalvageValueStorage[s,y,r],
        base_name="SI3b_SalvageValueStorageAtEndOfPeriod2|$s|$y|$r")
    end
    if (Settings.DepreciationMethod[r]==1 &&
        ((y+Params.OperationalLifeStorage[s]-1) > 𝓨[end] && Settings.GeneralDiscountRate[r]>0))
      @constraint(model,
        Vars.CapitalInvestmentStorage[s,y,r]*
          (1-(((1+Settings.GeneralDiscountRate[r])^(𝓨[end] - y+1)-1)/
            ((1+Settings.GeneralDiscountRate[r])^Params.OperationalLifeStorage[s]-1))) ==
          Vars.SalvageValueStorage[s,y,r],
        base_name="SI3c_SalvageValueStorageAtEndOfPeriod3|$s|$y|$r")
    end
    discounting_end = (1+Settings.GeneralDiscountRate[r])^(1+max(𝓨...) - Switch.StartYear)
    @constraint(model,
      Vars.SalvageValueStorage[s,y,r]/discounting_end == Vars.DiscountedSalvageValueStorage[s,y,r],
      base_name="SI4_SalvageValueStorageDiscountedToStartYear|$s|$y|$r")
    @constraint(model,
      Vars.DiscountedCapitalInvestmentStorage[s,y,r]-Vars.DiscountedSalvageValueStorage[s,y,r] ==
        Vars.TotalDiscountedStorageCost[s,y,r],
      base_name="SI5_TotalDiscountedCostByStorage|$s|$y|$r")
  end end end
  for s ∈ 𝓢 for i ∈ eachindex(𝓨)
    y = 𝓨[i]
    for r ∈ 𝓡
      if Params.MinStorageCharge[r,s,y] > 0
        for j ∈ eachindex(𝓛)
          @constraint(model,
            Params.MinStorageCharge[r,s,y]*Vars.TotalStorageCapacityAnnual[s,y,r] <=
              Vars.StorageLevelTSStart[s,y,𝓛[j],r],
            base_name="S5a_StorageChargeLowerLimit|$s|$y|$(𝓛[j])|$r")
        end
      end
    end
    for (t,m) ∈ discharge_tm[s]
      if Params.TechnologyFromStorage[t,s,m,y]>0
        for r ∈ 𝓡 for j ∈ eachindex(𝓛)
          @constraint(model,
            Vars.RateOfActivity[y,𝓛[j],t,m,r]/Params.TechnologyFromStorage[t,s,m,y]*
              Params.YearSplit[𝓛[j],y] <=
              Vars.StorageLevelTSStart[s,y,𝓛[j],r],
            base_name="S6_StorageActivityLimit|$s|$t|$y|$(𝓛[j])|$r|$m")
        end end
      end
    end
    add_storage_capacity_links!(Switch.switch_dispatch, ctx, s, i, d)
  end end
  print("Cstr: Storage 1 : ",Dates.now()-start,"\n")

  return nothing
end

"""
S1_jl, S7a, S7b, S8, S9: storage capacity from its vintages, the energy-to-power ratio band and
the data's duration limits of storage `s` in model year `i`, investment runs only (`NoDispatch`);
dispatch runs fix the storage capacities instead.
"""
add_storage_capacity_links!(::AbstractDispatchType, ::ModelContext, _, _, _) = nothing
function add_storage_capacity_links!(::NoDispatch, ctx::ModelContext, s, i, d)
  @unpack_model ctx
  charge_tm = d.charge_tm
  y = 𝓨[i]
  for r ∈ 𝓡
    @constraint(model,
      Vars.TotalStorageCapacityAnnual[s,y,r] ==
        (sum(Vars.NewStorageCapacity[s,yy,r] for yy ∈ d.StorageVintages[(s,y)]) +
         Params.ResidualStorageCapacity[r,s,y]),
      base_name="S1_jl_TotalStorageCapacityAnnual|$s|$y|$r")
    @constraint(model,
      Vars.TotalStorageCapacityAnnual[s,y,r] <=
        sum(Vars.TotalCapacityAnnual[y,t,r] * Params.StorageE2PRatio[s] * 0.0036 *
              Switch.E2P_ratio_deviation_factor
            for (t,m) ∈ charge_tm[s] if Params.TechnologyToStorage[t,s,m,y]!=0),
      base_name="S7a_Add_E2PRatio_up|$s|$y|$r")
    @constraint(model,
      Vars.TotalStorageCapacityAnnual[s,y,r] >=
        sum(Vars.TotalCapacityAnnual[y,t,r] * Params.StorageE2PRatio[s] * 0.0036 *
              (1/Switch.E2P_ratio_deviation_factor)
            for (t,m) ∈ charge_tm[s] if Params.TechnologyToStorage[t,s,m,y]!=0),
      base_name="S7b_Add_E2PRatio_low|$s|$y|$r")
    # S8/S9: minimum / maximum duration (hours of charging capacity) where the data sets
    # one. The storage capacity is spelled out as in S1_jl.
    if Params.StorageMinDuration[r,s] > 0 || Params.StorageMaxDuration[r,s] < 999999
      storage_cap = sum(Vars.NewStorageCapacity[s,yy,r] for yy ∈ d.StorageVintages[(s,y)]; init=0) +
                    Params.ResidualStorageCapacity[r,s,y]
      charge_cap = sum(Vars.TotalCapacityAnnual[y,t,r] for (t,m) ∈ charge_tm[s]
                       if Params.TechnologyToStorage[t,s,m,y] != 0; init=0)
      if Params.StorageMinDuration[r,s] > 0
        @constraint(model,
          storage_cap >= charge_cap * Params.StorageMinDuration[r,s] * 0.0036,
          base_name="S8_StorageMinDuration|$s|$y|$r")
      end
      if Params.StorageMaxDuration[r,s] < 999999
        @constraint(model,
          storage_cap <= charge_cap * Params.StorageMaxDuration[r,s] * 0.0036,
          base_name="S9_StorageMaxDuration|$s|$y|$r")
      end
    end
  end
  return nothing
end

"""
Trade-storage term of storage `s` and fuel `f` in S3 and S4: the OneNodeStorage dispatch adds the
region's net trade of `f` as a storage ratio to `S_Trade_Storage_<f>`; 0 in every other run.
"""
trade_storage_ratio(::OneNodeStorage, storage_ratio, s, f, y, r) =
  s == "S_Trade_Storage_$f" ? storage_ratio[y,f,r] : 0
trade_storage_ratio(::AbstractDispatchType, storage_ratio, s, f, y, r) = 0
