# Constraint blocks moved verbatim from genesysmod_equ.jl (see genesysmod_equ for the order).

"""
PC1-PC4: peaking capacity, selected by the peaking option (`Peaking` / `NoPeaking`).
`Peaking` updates Params.PeakingSlack.
"""
function add_peaking!(ctx::ModelContext, d, cs)
  ######### Peaking Equations #############
  start=Dates.now()
  add_peaking!(ctx.opts.peaking, ctx, d, cs)
  print("Cstr: Peaking : ",Dates.now()-start,"\n")
  return nothing
end
add_peaking!(::NoPeaking, ::ModelContext, _, _) = nothing
function add_peaking!(::Peaking, ctx::ModelContext, d, cs)
  @unpack_model ctx
  (; LoopSetOutput, LoopSetInput, SumCapacityFactor, StorageDummies_techs, techs_by_sector, pairs_by_fuel,
     fuel_rr_by_r1, charge_tm, discharge_tm, CanFuelBeUsedOrDemanded, CanFuelBeProduced, TagTimeIndependentFuel) = d
  (; cap_is_fixed, cap_fix_val, cap_has_ub, cap_ub, CanBuildTechnology) = cs
    GWh_to_PJ = 0.0036
    # apply region-specific peaking slack additions set by scenario data (no-op if none)
    for r ∈ 𝓡, y ∈ 𝓨
      if y >= Switch.set_peaking_startyear && Params.PeakingSlackAdd[r] > 0
        Params.PeakingSlack[r,y] += Params.PeakingSlackAdd[r]
      end
    end
    MinRunShare = Switch.set_peaking_minrun_share
    RenewableCapacityFactorReduction = Switch.set_peaking_res_cf
    MinThermalShare = Switch.set_peaking_min_thermal
    for y ∈ 𝓨 for r ∈ 𝓡
      techs = [x for (x,y) ∈ Maps.Set_Tech_FuelIn if y == "Power"]
      @constraint(model,
      Vars.PeakingDemand[y,r] ==
        sum(Vars.UseByTechnologyAnnual[y,t,"Power",r]/GWh_to_PJ*Params.x_peakingDemand[r,se]/8760
          #Demand per Year in PJ             to Gwh     Highest peak hour value   /number hours per year
        for se ∈ 𝓢𝓮 for t ∈ setdiff(techs,Params.Tags.TagTechnologyToSubsets["StorageDummies"]) if Params.x_peakingDemand[r,se] != 0 && Params.Tags.TagTechnologyToSector[t,se] != 0)
      + Params.SpecifiedAnnualDemand[r,"Power",y]/GWh_to_PJ*Params.x_peakingDemand[r,"Power"]/8760,
      base_name="PC1_PowerPeakingDemand|$(y)|$(r)")

      @constraint(model,
      Vars.PeakingCapacity[y,r] ==
        sum((SumCapacityFactor[r,t,y] < length(𝓛) ? Vars.TotalCapacityAnnual[y,t,r]*Params.AvailabilityFactor[r,t,y]*RenewableCapacityFactorReduction*(SumCapacityFactor[r,t,y]/length(𝓛)) : 0)
        + (SumCapacityFactor[r,t,y] >= length(𝓛) ? Vars.TotalCapacityAnnual[y,t,r]*Params.AvailabilityFactor[r,t,y] : 0)
        for t ∈ setdiff(𝓣,Params.Tags.TagTechnologyToSubsets["StorageDummies"]) if ((t,"Power") in Maps.Set_Tech_FuelOut && sum(Params.OutputActivityRatio[r,t,"Power",m,y] for m ∈ Maps.Tech_MO[t]) != 0)),
        base_name="PC2_PowerPeakingCapacity|$(y)|$(r)")

      if y >= Switch.set_peaking_startyear
        @constraint(model,
        Vars.PeakingCapacity[y,r] + (Switch.switch_peaking_with_trade == 1 ? sum(Vars.TotalTradeCapacity[y,"Power",rr,r] for rr ∈ [z for (f,x,z) in Maps.Set_Fuel_Regions if f == "Power" && x == r]) : 0)
        + (Switch.switch_peaking_with_storages == 1 ? sum(Vars.TotalCapacityAnnual[y,t,r] for t ∈ StorageDummies_techs if (sum(Params.OutputActivityRatio[r,t,"Power",m,y] for m ∈ Maps.Tech_MO[t];init=0) != 0 && sum(sum(Params.TechnologyToStorage[t,:,m,y]) for m ∈ Maps.Tech_MO[t];init=0) != 0)) : 0)
        >= Vars.PeakingDemand[y,r]*Params.PeakingSlack[r,y],
        base_name="PC3_PeakingConstraint|$(y)|$(r)")
      end

      if Switch.switch_peaking_with_storages == 1
        if y >= Switch.set_peaking_startyear
            @constraint(model, Vars.PeakingCapacity[y,r] >= MinThermalShare*Vars.PeakingDemand[y,r]*Params.PeakingSlack[r,y],
            base_name="PC3b_PeakingConstraint_Thermal|$(y)|$(r)")
        end
      end

      if Switch.switch_peaking_minrun == 1
        for t ∈ 𝓣
          if (Params.Tags.TagTechnologyToSector[t,"Power"]==1 && Params.AvailabilityFactor[r,t,y]<=1 &&
            Params.Tags.TagDispatchableTechnology[t]==1 && Params.AvailabilityFactor[r,t,y] > 0 &&
            Params.TotalAnnualMaxCapacity[r,t,y] > 0 && Params.TotalTechnologyModelPeriodActivityUpperLimit[r,t] > 0 &&
            ((cap_has_ub[y,t,r] && cap_ub[y,t,r] > 0) ||
            (!cap_has_ub[y,t,r] && !cap_is_fixed[y,t,r]) ||
            (cap_is_fixed[y,t,r] && cap_fix_val[y,t,r] > 0)) &&
            y >= Switch.set_peaking_startyear)
            @constraint(model,
            sum(sum(Vars.RateOfActivity[y,l,t,m,r] for m ∈ Maps.Tech_MO[t])*Params.YearSplit[l,y] for l ∈ 𝓛 ) >=
            sum(Vars.TotalCapacityAnnual[y,t,r]*Params.CapacityFactor[r,t,l,y]*Params.YearSplit[l,y]*Params.AvailabilityFactor[r,t,y]*Params.CapacityToActivityUnit[t] for l ∈ 𝓛 )*MinRunShare,
            base_name="PC4_MinRunConstraint|$(y)|$(t)|$(r)")
          end
        end
      end
    end end

  return nothing
end
