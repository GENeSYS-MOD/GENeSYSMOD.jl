# Constraint blocks moved verbatim from genesysmod_equ.jl (see genesysmod_equ for the order).

"""
Objective function (and, in dispatch runs, the emission slack variable it penalises).
"""
function add_objective!(ctx::ModelContext)
  @unpack_model ctx
  ######################
  # Objective Function #
  ######################

  declare_emission_slack!(Switch.switch_dispatch, ctx)

  start=Dates.now()

  @objective(model, MOI.MIN_SENSE, sum(Vars.TotalDiscountedCost[y,r] for y ∈ 𝓨 for r ∈ 𝓡)
  + sum(Vars.DiscountedAnnualTotalTradeCosts[y,r] for y ∈ 𝓨 for r ∈ 𝓡)
  + sum(Vars.DiscountedNewTradeCapacityCosts[y,f,r,rr] for y ∈ 𝓨 for (f,r,rr) ∈ Maps.Set_Fuel_Regions)
  + sum(Vars.DiscountedAnnualCurtailmentCost[y,f,r] for y ∈ 𝓨 for f ∈ 𝓕 for r ∈ 𝓡)
  + (Switch.switch_base_year_bounds_debugging == 1 ? sum(Vars.BaseYearBounds_TooHigh[r,t,f,y]*1000 for y ∈ 𝓨 for r ∈ 𝓡 for (t,f) ∈ Maps.Set_Tech_FuelOut) : 0)
  + (Switch.switch_base_year_bounds_debugging == 1 ? sum(Vars.BaseYearBounds_TooLow[r,t,f,y]*1000 for y ∈ 𝓨 for r ∈ 𝓡 for (t,f) ∈ Maps.Set_Tech_FuelOut) : 0)
  + (Switch.switch_base_year_bounds_debugging == 1 ? sum(Vars.HeatingSlack[r,y]*1000 for r ∈ 𝓡 for y ∈ 𝓨) : 0)
  - sum(Vars.DiscountedSalvageValueTransmission[y,r] for y ∈ 𝓨 for r ∈ 𝓡)
  + emission_slack_cost(Switch.switch_dispatch, model, 𝓨, 𝓡, 𝓔))
  print("Cstr: Cost : ",Dates.now()-start,"\n")


  return nothing
end

# Emission slack of the dispatch runs: a variable DummyEmissionInfeasibility[y,e,r], penalised in
# the objective and subtracted from the annual emissions (E6). Investment runs have none.
"""Declare the emission slack variable (dispatch runs only)."""
declare_emission_slack!(::NoDispatch, ::ModelContext) = nothing
function declare_emission_slack!(::AbstractDispatchType, ctx::ModelContext)
  @unpack_model ctx
    DummyEmissionInfeasibility = @variable(model, DummyEmissionInfeasibility[𝓨,𝓔,𝓡] >=0, container=DenseArray)
  return nothing
end
"""Objective term of the emission slack: 0 in investment runs."""
emission_slack_cost(::NoDispatch, model, 𝓨, 𝓡, 𝓔) = 0
emission_slack_cost(::AbstractDispatchType, model, 𝓨, 𝓡, 𝓔) =
  sum(model[:DummyEmissionInfeasibility][y,e,r] * 99999 for y ∈ 𝓨 for r ∈ 𝓡 for e ∈ 𝓔)
"""The emission slack in E6: 0 in investment runs."""
emission_slack(::NoDispatch, DummyEmissionInfeasibility, y, e, r) = 0
emission_slack(::AbstractDispatchType, DummyEmissionInfeasibility, y, e, r) = DummyEmissionInfeasibility[y,e,r]
