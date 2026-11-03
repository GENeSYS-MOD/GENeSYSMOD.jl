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
