# Constraint blocks moved verbatim from genesysmod_equ.jl (see genesysmod_equ for the order).

"""
BYB1, BYB2: base-year production bounds, selected by the base-year option: strict
(`BaseYearBounds`) or with penalised slack (`SoftBaseYearBounds`); none otherwise.
"""
add_base_year_bounds!(ctx::ModelContext, d, cs) = add_base_year_bounds!(ctx.opts.base_year_bounds, ctx, d, cs)
add_base_year_bounds!(::Union{NoBaseYearBounds,DebugSlackOnly}, ::ModelContext, _, _) = nothing
function add_base_year_bounds!(opt::Union{BaseYearBounds,SoftBaseYearBounds}, ctx::ModelContext, d, cs)
  @unpack_model ctx
  (; LoopSetOutput, LoopSetInput, SumCapacityFactor, StorageDummies_techs, techs_by_sector, pairs_by_fuel,
     fuel_rr_by_r1, charge_tm, discharge_tm, CanFuelBeUsedOrDemanded, CanFuelBeProduced, TagTimeIndependentFuel) = d
  (; cap_is_fixed, cap_fix_val, cap_has_ub, cap_ub, CanBuildTechnology) = cs

   ############### General BaseYear Limits && trajectories #############
   start=Dates.now()
    # Strict bounds (BaseYearBounds): slack vars don't
    # exist. SoftBaseYearBounds: slack vars carry a
    # BigM penalty in the objective so an infeasible base-year floor shows softly.
    for y ∈ 𝓨 for (t,f) ∈ Maps.Set_Tech_FuelOut for r ∈ 𝓡
        if Params.RegionalBaseYearProduction[r,t,f,y] != 0
          @constraint(model,
          Vars.ProductionByTechnologyAnnual[y,t,f,r] >= Params.RegionalBaseYearProduction[r,t,f,y]*(1-Settings.BaseYearSlack[f]) - base_year_slack(opt, Vars.BaseYearBounds_TooHigh, r, t, f, y),
          base_name="BYB1_RegionalBaseYearProductionLowerBound|$(y)|$(r)|$(t)|$(f)")
        end

        if Params.RegionalBaseYearProduction[r,t,f,y] != 0
          @constraint(model,
          Vars.ProductionByTechnologyAnnual[y,t,f,r] <= Params.RegionalBaseYearProduction[r,t,f,y] + base_year_slack(opt, Vars.BaseYearBounds_TooLow, r, t, f, y),
          base_name="BYB2_RegionalBaseYearProductionUpperBound|$(y)|$(r)|$(t)|$(f)")
        end
    end end end
    print("Cstr: Baseyear : ",Dates.now()-start,"\n")

  return nothing
end

"""Slack of a base-year bound: the slack variable with `SoftBaseYearBounds`, 0 for strict bounds."""
base_year_slack(::BaseYearBounds, slack, r, t, f, y) = 0
base_year_slack(::SoftBaseYearBounds, slack, r, t, f, y) = slack[r,t,f,y]
