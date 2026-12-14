model, data = genesysmod(;elmod_daystep = 80, elmod_hourstep = 4, solver=solver, DNLPsolver = Ipopt.Optimizer, threads=0,
inputdir = joinpath(pkgdir(GENeSYSMOD),"test","TestData","Inputs"),
resultdir = joinpath(pkgdir(GENeSYSMOD),"test","TestData","Results"),
data_file="RegularParameters_testdata",
hourly_data_file = "Timeseries_testdata",
switch_infeasibility_tech = NoInfeasibilityTechs(),
switch_investLimit=1,
switch_ccs=1,
switch_ramping=0,
switch_weighted_emissions=1,
switch_intertemporal=0,
switch_base_year_bounds = 0,
switch_peaking_capacity = 0,
set_peaking_slack = 0,
set_peaking_minrun_share = 0,
set_peaking_res_cf = 0,
set_peaking_startyear = 2025,
switch_peaking_with_storages = 0,
switch_peaking_with_trade = 0,
switch_peaking_minrun = 0,
switch_employment_calculation = 0,
switch_endogenous_employment = 0,
employment_data_file = "",
elmod_starthour = 0,
elmod_dunkelflaute= 0,
#switch_raw_results = CSVResult(),
switch_raw_results = TXTandCSV("result_test"),
switch_processed_results = 1,
write_reduced_timeserie = 1,
model_region="europe",
solver_log=false
);

@test termination_status(model) == MOI.OPTIMAL

# the switch file of the run and its output_switches table read back to the switches of the run
let res = joinpath(pkgdir(GENeSYSMOD),"test","TestData","Results")
    @test read_switches(joinpath(res, "switches_europe_MinimalExample_globalLimit_inv_run.toml");
        DNLPsolver=Ipopt.Optimizer) == data["Switch"]
    @test read_switches(joinpath(res, "output_switches_europe_MinimalExample_globalLimit_inv_run.csv");
        DNLPsolver=Ipopt.Optimizer) == data["Switch"]
end
