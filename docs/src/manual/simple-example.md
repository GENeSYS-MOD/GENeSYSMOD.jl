# Example: comparing two runs

This example continues [Getting started](@ref) on the test data of the package. It runs the model
twice, with and without the peaking constraints, keeps both runs in the results database,
compares their power capacities, and simulates the operation of Germany in 2050 hour by hour
(for one week only, to keep the example short). It needs the packages DuckDB and DataFrames in
addition (`pkg> add DuckDB DataFrames`) and takes about ten minutes with HiGHS.

## Two runs

The settings shared by both runs go in a named tuple, and each run adds its own name and
options:

```julia
using GENeSYSMOD, HiGHS, Ipopt

common = (;
    solver = HiGHS.Optimizer, DNLPsolver = Ipopt.Optimizer,
    elmod_daystep = 80, elmod_hourstep = 4,
    inputdir = joinpath(pkgdir(GENeSYSMOD), "test", "TestData", "Inputs"),
    data_file = "RegularParameters_testdata", hourly_data_file = "Timeseries_testdata",
    resultdir = joinpath(pwd(), "Results"), model_region = "testdata",
    switch_base_year_bounds = 0, write_reduced_timeserie = 0,
    switch_results_db = 1,               # all results in Results/genesysmod_db.duckdb
    switch_raw_results = CSVResult())    # read by the dispatch run below

genesysmod(; common..., extr_str_results = "peaking")
genesysmod(; common..., extr_str_results = "nopeaking", switch_peaking_capacity = 0)
```

`extr_str_results` names each run: it ends the names of the result files and is the `Scenario`
of its rows in the database, so the second run does not overwrite the first.

## Comparing the results

Both runs are in the same database, so one query compares them:

```julia
using DuckDB, DataFrames

con = DBInterface.connect(DuckDB.DB, joinpath("Results", "genesysmod_db.duckdb"))
cap = DataFrame(DBInterface.execute(con, """
    SELECT Scenario, Technology, Value FROM output_capacity
    WHERE Type = 'TotalCapacity' AND Sector = 'Power' AND Region = 'DE' AND Year = 2050
    ORDER BY Technology, Scenario"""))
DBInterface.close!(con)

unstack(cap, :Technology, :Scenario, :Value)
```

This gives the power capacities of Germany in 2050, in GW (GENeSYSMOD.jl 4.5 with HiGHS 1.29;
the numbers change with the versions of the model, the data and the solver):

| Technology | nopeaking | peaking |
|:---|:---|:---|
| P_Biomass | 6.84 | 6.84 |
| P_Coal_Hardcoal | 7.7624 | 7.7624 |
| P_Coal_Lignite | 12.498 | 12.498 |
| P_Geothermal | 0.054 | 0.054 |
| P_Hydro_Reservoir | 1.44 | 1.44 |
| P_Hydro_RoR | 3.86 | 3.86 |
| P_Oil | 1.8422 | 1.8422 |
| P_PV_Rooftop_Commercial | 4.9076 | missing |
| P_PV_Utility_Avg | 76.601 | 76.601 |
| P_PV_Utility_Opt | 69.5572 | 69.5572 |
| P_Wind_Offshore_Shallow | 11.8349 | 4.2057 |
| P_Wind_Offshore_Transitional | 2.056 | 2.056 |
| P_Wind_Onshore_Avg | 37.7925 | 37.7925 |
| P_Wind_Onshore_Opt | 73.6757 | 76.3662 |

`missing` means no capacity: rows with the value 0 are not written. In this small dataset the
peaking constraints change little: the total discounted cost (`Objective Value` in
`output_model`) is 0.04 % higher, and Germany has less offshore wind and rooftop PV and more
onshore wind in 2050.

## Hour by hour: a dispatch run

The investment runs see five timeslices a year. A dispatch run takes the capacities of one model
year from an investment run and simulates the whole year hour by hour (8760 hours). Here it takes
the capacities of 2050 from the run `"peaking"`, for Germany alone, and `dispatch_week = 1`
restricts it to the first week of the year so that the example stays short; without
`dispatch_week` the same call dispatches the whole year:

```julia
model, data = genesysmod_dispatch(; solver = HiGHS.Optimizer, DNLPsolver = Ipopt.Optimizer,
    inputdir = joinpath(pkgdir(GENeSYSMOD), "test", "TestData", "Inputs"),
    data_file = "RegularParameters_testdata", hourly_data_file = "Timeseries_testdata",
    resultdir = joinpath(pwd(), "Results"), model_region = "testdata",
    extr_str_results = "peaking", year = 2050,
    switch_dispatch = OneNodeSimple("DE"),
    dispatch_week = 1)   # first week only; leave it out to dispatch the whole year
```

The results go to `Results/OneNodeSimple(DE)`, with the name of the dispatch run
(`extr_str_dispatch`, by default `"dispatch_run"`) at the end of the file names; in
`output_production_*` the timeslices are now hours: the 168 hours of the week here, all 8760 for
a whole year. The full-sector dispatch adds a technology `Infeasibility_<fuel>` for each demand,
which covers what the capacities cannot. Here they produce nothing, so the capacities of the run
cover that week in Germany.

See [Dispatch runs](@ref) for the other dispatch types, and [Results](@ref) for the files and
tables.
