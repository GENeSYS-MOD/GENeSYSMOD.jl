"""
Internal function used in the run process to define the model constraints.
"""
function genesysmod_equ(model,Sets,Params, Vars,Emp_Sets,Settings,Switch, Maps; storage_ratio=0, Params_full=nothing, Region_Full=nothing)
  ctx = ModelContext(model, Sets, Params, Vars, Emp_Sets, Settings, Switch, Maps,
    storage_ratio, Params_full, Region_Full, model_options(Switch), String[])

  # The order matters: later blocks read bound states that earlier blocks set (the capacity
  # snapshot after CA1/CA2, the ACC2 fixes read by AAC1), and add_peaking! updates
  # Params.PeakingSlack.
  add_objective!(ctx)
  d = compute_derived(ctx)
  add_capacity_accumulation!(ctx, d)
  cs = capacity_state(ctx, d)
  add_activity_fixes!(ctx, d, cs)
  add_capacity_factor_activity!(ctx, d, cs)
  add_capacity_adequacy!(ctx, d, cs)
  add_energy_balance_timeslice!(ctx, d, cs)
  add_energy_balance_annual!(ctx, d, cs)
  add_trade_capacities!(ctx, d, cs)
  add_pipeline_accounting!(ctx, d, cs)
  add_trade_costs!(ctx, d, cs)
  add_production_accounting!(ctx, d, cs)
  add_capital_costs!(ctx, d, cs)
  add_investment_limits_and_ccs!(ctx, d, cs)
  add_salvage_value!(ctx, d, cs)
  add_operating_costs!(ctx, d, cs)
  add_total_discounted_costs!(ctx, d, cs)
  add_total_capacity_limits!(ctx, d, cs)
  add_new_capacity_limits!(ctx, d, cs)
  add_annual_activity_limits!(ctx, d, cs)
  add_total_activity_limits!(ctx, d, cs)
  add_reserve_margin!(ctx, d, cs)
  add_re_targets!(ctx, d, cs)
  add_emissions!(ctx, d, cs)
  add_sectoral_emissions!(ctx, d, cs)
  add_storage!(ctx, d, cs)
  add_district_heating!(ctx, d, cs)
  add_transport!(ctx, d, cs)
  add_ramping!(ctx, d, cs)
  add_curtailment_costs!(ctx, d, cs)
  add_base_year_bounds!(ctx, d, cs)
  add_peaking!(ctx, d, cs)
  add_employment!(ctx, d, cs)
  return ctx.considered_duals
end
