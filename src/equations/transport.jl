# Constraint blocks moved verbatim from genesysmod_equ.jl (see genesysmod_equ for the order).

"""
T1-T3: modal split of transport (TwoNodes or default).
"""
function add_transport!(ctx::ModelContext, d, cs)
  @unpack_model ctx
  (; LoopSetOutput, LoopSetInput, SumCapacityFactor, StorageDummies_techs, techs_by_sector, pairs_by_fuel,
     fuel_rr_by_r1, charge_tm, discharge_tm, CanFuelBeUsedOrDemanded, CanFuelBeProduced, TagTimeIndependentFuel) = d
  (; cap_is_fixed, cap_fix_val, cap_has_ub, cap_ub, CanBuildTechnology) = cs
  ######### Transportation Equations #############
  start=Dates.now()
  add_modal_split!(Switch.switch_dispatch, ctx, d)

  print("Cstr: transport: ",Dates.now()-start,"\n")
  return nothing
end

"""
T1-T3 for the TwoNodes dispatch: the demand split of the "Rest" region is the sum over all other
regions (from `Params_full`).
"""
function add_modal_split!(::TwoNodes, ctx::ModelContext, d)
  @unpack_model ctx
  (; LoopSetOutput, LoopSetInput, SumCapacityFactor, StorageDummies_techs, techs_by_sector, pairs_by_fuel,
     fuel_rr_by_r1, charge_tm, discharge_tm, CanFuelBeUsedOrDemanded, CanFuelBeProduced, TagTimeIndependentFuel) = d
    for y ∈ 𝓨
      for f ∈ intersect(Sets.Fuel, Params.Tags.TagFuelToSubsets["TransportFuels"])
          for l ∈ 𝓛 for mt ∈ 𝓜𝓽
            demand_split = sum(Params_full.SpecifiedAnnualDemand[r,f,y]*Params_full.ModalSplitByFuelAndModalType[r,f,y,mt]*Params_full.SpecifiedDemandProfile[r,f,l,y] for r in Region_Full if r!=𝓡[1])
            @constraint(model,
            demand_split == Vars.DemandSplitByModalType[mt,l,𝓡[2],f,y],
            base_name="T1_SpecifiedAnnualDemandByModalSplit|$(mt)|$(l)_ROE|$(f)|$(y)")
            @constraint(model,
            Params_full.SpecifiedAnnualDemand[𝓡[1],f,y]*Params_full.ModalSplitByFuelAndModalType[𝓡[1],f,y,mt]*Params_full.SpecifiedDemandProfile[𝓡[1],f,l,y] == Vars.DemandSplitByModalType[mt,l,𝓡[1],f,y],
            base_name="T1_SpecifiedAnnualDemandByModalSplit|$(mt)|$(l)|$(𝓡[1])|$(f)|$(y)")
          end end

        for mt ∈ 𝓜𝓽 for r ∈ 𝓡
          if sum(Params.Tags.TagTechnologyToModalType[:,:,mt]) != 0 && sum(Params.OutputActivityRatio[r,:,f,:,y]) != 0
            for l ∈ 𝓛
              @constraint(model,
              sum(Params.Tags.TagTechnologyToModalType[t,m,mt]*Vars.RateOfActivity[y,l,t,m,r]*Params.OutputActivityRatio[r,t,f,m,y]*Params.YearSplit[l,y] for (t,m) ∈ LoopSetOutput[(r,f,y)]) == Vars.ProductionSplitByModalType[mt,l,r,f,y],
              base_name="T2_ProductionOfTechnologyByModalSplit|$(mt)|$(l)|$(r)|$(f)|$(y)")
              @constraint(model,
              Vars.ProductionSplitByModalType[mt,l,r,f,y] >= Vars.DemandSplitByModalType[mt,l,r,f,y],
              base_name="T3_ModalSplitBalance|$(mt)|$(l)|$(r)|$(f)|$(y)")
            end
          end
        end end
      end

      for l ∈ 𝓛 for r ∈ 𝓡
        JuMP.fix(Vars.ProductionSplitByModalType["MT_FRT_SHIP_RE",l,r,"Mobility_Passenger",y], 0; force=true)
        JuMP.fix(Vars.ProductionSplitByModalType["MT_FRT_ROAD_RE",l,r,"Mobility_Passenger",y], 0; force=true)
        JuMP.fix(Vars.ProductionSplitByModalType["MT_FRT_RAIL_RE",l,r,"Mobility_Passenger",y], 0; force=true)
        JuMP.fix(Vars.ProductionSplitByModalType["MT_FRT_SHIP_CONV",l,r,"Mobility_Passenger",y], 0; force=true)
        JuMP.fix(Vars.ProductionSplitByModalType["MT_FRT_ROAD_CONV",l,r,"Mobility_Passenger",y], 0; force=true)
        JuMP.fix(Vars.ProductionSplitByModalType["MT_FRT_RAIL_CONV",l,r,"Mobility_Passenger",y], 0; force=true)
        JuMP.fix(Vars.ProductionSplitByModalType["MT_PSNG_AIR_RE",l,r,"Mobility_Freight",y], 0; force=true)
        JuMP.fix(Vars.ProductionSplitByModalType["MT_PSNG_ROAD_RE",l,r,"Mobility_Freight",y], 0; force=true)
        JuMP.fix(Vars.ProductionSplitByModalType["MT_PSNG_RAIL_RE",l,r,"Mobility_Freight",y], 0; force=true)
        JuMP.fix(Vars.ProductionSplitByModalType["MT_PSNG_AIR_CONV",l,r,"Mobility_Freight",y], 0; force=true)
        JuMP.fix(Vars.ProductionSplitByModalType["MT_PSNG_ROAD_CONV",l,r,"Mobility_Freight",y], 0; force=true)
        JuMP.fix(Vars.ProductionSplitByModalType["MT_PSNG_RAIL_CONV",l,r,"Mobility_Freight",y], 0; force=true)
      end end
    end
  return nothing
end

"""
T1-T3: modal split of the transport demand by region (every run but TwoNodes).
"""
function add_modal_split!(::AbstractDispatchType, ctx::ModelContext, d)
  @unpack_model ctx
  (; LoopSetOutput, LoopSetInput, SumCapacityFactor, StorageDummies_techs, techs_by_sector, pairs_by_fuel,
     fuel_rr_by_r1, charge_tm, discharge_tm, CanFuelBeUsedOrDemanded, CanFuelBeProduced, TagTimeIndependentFuel) = d
    for r ∈ 𝓡 for y ∈ 𝓨
      for f ∈ intersect(Sets.Fuel, Params.Tags.TagFuelToSubsets["TransportFuels"])
        if Params.SpecifiedAnnualDemand[r,f,y] != 0
          for l ∈ 𝓛 for mt ∈ 𝓜𝓽
            @constraint(model,
            Params.SpecifiedAnnualDemand[r,f,y]*Params.ModalSplitByFuelAndModalType[r,f,y,mt]*Params.SpecifiedDemandProfile[r,f,l,y] == Vars.DemandSplitByModalType[mt,l,r,f,y],
            base_name="T1_SpecifiedAnnualDemandByModalSplit|$(mt)|$(l)|$(r)|$(f)|$(y)")
          end end
        end

        for mt ∈ 𝓜𝓽
          if sum(Params.Tags.TagTechnologyToModalType[:,:,mt]) != 0 && sum(Params.OutputActivityRatio[r,:,f,:,y]) != 0
            for l ∈ 𝓛
              @constraint(model,
              sum(Params.Tags.TagTechnologyToModalType[t,m,mt]*Vars.RateOfActivity[y,l,t,m,r]*Params.OutputActivityRatio[r,t,f,m,y]*Params.YearSplit[l,y] for (t,m) ∈ LoopSetOutput[(r,f,y)]) == Vars.ProductionSplitByModalType[mt,l,r,f,y],
              base_name="T2_ProductionOfTechnologyByModalSplit|$(mt)|$(l)|$(r)|$(f)|$(y)")
              @constraint(model,
              Vars.ProductionSplitByModalType[mt,l,r,f,y] >= Vars.DemandSplitByModalType[mt,l,r,f,y],
              base_name="T3_ModalSplitBalance|$(mt)|$(l)|$(r)|$(f)|$(y)")
            end
          end
        end
      end

      for l ∈ 𝓛
        JuMP.fix(Vars.ProductionSplitByModalType["MT_FRT_SHIP_RE",l,r,"Mobility_Passenger",y], 0; force=true)
        JuMP.fix(Vars.ProductionSplitByModalType["MT_FRT_ROAD_RE",l,r,"Mobility_Passenger",y], 0; force=true)
        JuMP.fix(Vars.ProductionSplitByModalType["MT_FRT_RAIL_RE",l,r,"Mobility_Passenger",y], 0; force=true)
        JuMP.fix(Vars.ProductionSplitByModalType["MT_FRT_SHIP_CONV",l,r,"Mobility_Passenger",y], 0; force=true)
        JuMP.fix(Vars.ProductionSplitByModalType["MT_FRT_ROAD_CONV",l,r,"Mobility_Passenger",y], 0; force=true)
        JuMP.fix(Vars.ProductionSplitByModalType["MT_FRT_RAIL_CONV",l,r,"Mobility_Passenger",y], 0; force=true)
        JuMP.fix(Vars.ProductionSplitByModalType["MT_PSNG_AIR_RE",l,r,"Mobility_Freight",y], 0; force=true)
        JuMP.fix(Vars.ProductionSplitByModalType["MT_PSNG_ROAD_RE",l,r,"Mobility_Freight",y], 0; force=true)
        JuMP.fix(Vars.ProductionSplitByModalType["MT_PSNG_RAIL_RE",l,r,"Mobility_Freight",y], 0; force=true)
        JuMP.fix(Vars.ProductionSplitByModalType["MT_PSNG_AIR_CONV",l,r,"Mobility_Freight",y], 0; force=true)
        JuMP.fix(Vars.ProductionSplitByModalType["MT_PSNG_ROAD_CONV",l,r,"Mobility_Freight",y], 0; force=true)
        JuMP.fix(Vars.ProductionSplitByModalType["MT_PSNG_RAIL_CONV",l,r,"Mobility_Freight",y], 0; force=true)
      end
    end end
  return nothing
end
