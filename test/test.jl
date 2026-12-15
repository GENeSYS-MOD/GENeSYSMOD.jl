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

# The dispatch runs read the investment results back from the raw result files. The TXT file must
# give the same values as the CSV files, negative ones included (net imports, negative emissions).
@testset "Raw results: TXT and CSV agree" begin
    Sets, Switch = data["Sets"], data["Switch"]
    rf = Sets.Region_full
    txt, csv, both = TXTResult("result_test"), CSVResult(), TXTandCSV("result_test")
    same(a, b) = axes(a) == axes(b) && a.data == b.data
    nettrade = GENeSYSMOD.read_nettrade(Sets, Switch, rf, csv)
    @test any(<(0), nettrade.data)  # so the checks below cover negative values
    for s in (txt, both)
        @test same(GENeSYSMOD.read_nettrade(Sets, Switch, rf, s), nettrade)
        @test same(GENeSYSMOD.read_emissions(Sets, Switch, s), GENeSYSMOD.read_emissions(Sets, Switch, csv))
        @test same(GENeSYSMOD.read_emissions(Sets, Switch, rf, s), GENeSYSMOD.read_emissions(Sets, Switch, rf, csv))
        @test all(same.(GENeSYSMOD.read_investments(Sets, Switch, s), GENeSYSMOD.read_investments(Sets, Switch, csv)))
        @test all(same.(GENeSYSMOD.read_investments(Sets, Switch, rf, s), GENeSYSMOD.read_investments(Sets, Switch, rf, csv)))
    end
    # without a TXT file, TXTandCSV reads the CSV files; without raw results, the readers say so
    @test same(GENeSYSMOD.read_nettrade(Sets, Switch, rf, TXTandCSV("no_such_file")), nettrade)
    @test_throws ErrorException GENeSYSMOD.read_emissions(Sets, Switch, NoRawResult())
end
