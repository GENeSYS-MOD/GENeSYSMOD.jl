model, data = genesysmod_dispatch(; solver=solver, DNLPsolver = Ipopt.Optimizer, threads=0,
inputdir = joinpath(pkgdir(GENeSYSMOD),"test","TestData","Inputs"),
resultdir = TEST_RESULTS_DIR,
data_file="RegularParameters_testdata",
hourly_data_file = "Timeseries_testdata",
year=2050,
switch_raw_results = CSVResult(),
switch_dispatch = PowerSectorDispatch(),
model_region="europe",
dispatch_week=1,
solver_log=false
);

@test termination_status(model) == MOI.OPTIMAL
# resource costs from the duals of the investment run: positive for the imported natural gas
@test maximum(data["ResourceCosts"][:,"Gas_Natural",2050]) > 0
@test isfile(joinpath(TEST_RESULTS_DIR, "PowerSectorDispatch",
    "Output_dispatch_2050_europe_MinimalExample_globalLimit_dispatch_run.csv"))

# h2 price/quantity curve: baseline flows computed by a first solve, then 1 GW extra demand
model, data = genesysmod_dispatch(; solver=solver, DNLPsolver = Ipopt.Optimizer, threads=0,
inputdir = joinpath(pkgdir(GENeSYSMOD),"test","TestData","Inputs"),
resultdir = TEST_RESULTS_DIR,
data_file="RegularParameters_testdata",
hourly_data_file = "Timeseries_testdata",
year=2050,
switch_raw_results = CSVResult(),
switch_dispatch = PowerSectorDispatch(priceQuantityCurves="h2", priceQuantity_quantity=1.0,
    priceQuantity_use_base_file=false),
model_region="europe",
dispatch_week=1,
solver_log=false,
switch_results_db=1
);

@test termination_status(model) == MOI.OPTIMAL
@test isfile(joinpath(TEST_RESULTS_DIR, "PowerSectorDispatch", "01_Baseline_2050_europe_MinimalExample_globalLimit.csv"))
@test isfile(joinpath(TEST_RESULTS_DIR, "PowerSectorDispatch", "genesysmod_db.duckdb"))

# improvements over the GAMS dispatch
model, data = genesysmod_dispatch(; solver=solver, DNLPsolver = Ipopt.Optimizer, threads=0,
inputdir = joinpath(pkgdir(GENeSYSMOD),"test","TestData","Inputs"),
resultdir = TEST_RESULTS_DIR,
data_file="RegularParameters_testdata",
hourly_data_file = "Timeseries_testdata",
year=2050,
switch_raw_results = CSVResult(),
switch_dispatch = PowerSectorDispatch(hydro_energy_budget=true, chp_heat_coupling=true,
    storage_from_investment=true, transmission_costs_and_losses=true),
model_region="europe",
dispatch_week=1,
extr_str_dispatch="dispatch_run_improved",
solver_log=false
);

@test termination_status(model) == MOI.OPTIMAL
