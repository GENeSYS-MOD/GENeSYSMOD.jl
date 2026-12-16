# Switches

A run is defined by the keyword arguments of [`genesysmod`](@ref): the input files, the time
resolution, the solver, and the switches that turn parts of the model on or off. This page lists
all of them with their defaults. Integer switches take `0` (off) or `1` (on) unless stated
otherwise. The values of a run are kept in its `Switch` and written with the results
(`output_switches`, see [Results](@ref)).

Four keywords have no default and must always be given:

```julia
model, data = genesysmod(;
    solver = HiGHS.Optimizer,        # LP solver
    DNLPsolver = Ipopt.Optimizer,    # solver of the time-series reduction
    elmod_daystep = 5, elmod_hourstep = 2,   # one timeslice every 5 days and 2 hours (122 h)
    inputdir = "Inputdata", resultdir = "Results",
    data_file = "RegularParameters_Europe_EnVis_Green",
    hourly_data_file = "Timeseries_Europe_EnVis_Green")
```

The default `data_file` and `hourly_data_file` are names of historic files: always set them.

## Input files and naming

| Keyword | Default | Description |
|:---|:---|:---|
| `inputdir` | `"Inputdata\\"` | Folder of the input workbooks. |
| `data_file` | `"Data_Europe_openENTRANCE_technoFriendly_combined_v00_kl_21_03_2022_new"` | Name of the parameter workbook in `inputdir`, without `.xlsx`, e.g. `"RegularParameters_Europe_EnVis_Green"`. See [Input data](@ref). |
| `hourly_data_file` | `"Hourly_Data_Europe_v09_kl_23_02_2022"` | Name of the time-series workbook in `inputdir`, without `.xlsx`. |
| `resultdir` | `"Results\\"` | Folder of the results. It is created if it does not exist (its parent must exist). |
| `model_region` | `"minimal"` | Name of the modelled system, used in the names of the result files. If a file `src/genesysmod_scenariodata_<model_region>.jl` exists in the package, its scenario code is applied; none ships with the package. |
| `emissionPathway` | `"MinimalExample"` | Name of the pathway, used in the names of the result files and in their `PathwayScenario` column. |
| `emissionScenario` | `"globalLimit"` | Second part of the scenario name, used like `emissionPathway`. |
| `extr_str_results` | `"inv_run"` | Name of the run: the last part of the result file names and the `Scenario` key in the results database. A dispatch run reads the investment run of this name. |
| `extr_str_dispatch` | `"dispatch_run"` | Name of a dispatch run in its result files and in the database (dispatch runs only). |
| `data_base_region` | `"DE"` | Reference region. The input data are used as they are read, so it fills nothing in the investment model. The power sector dispatch takes the emission factors, storage efficiencies and CO2 price of this region for every region, and the `TwoNodes` dispatch gives the aggregated region "Rest" its technology data. |
| `project_scenario` | `"none"` | Name of a project scenario overlay, `src/projects/genesysmod_scenariodata_<project_scenario>.jl`, applied after the region scenario code. No overlay ships with the package (the scenario data are in the input data), so leave it at `"none"`; any other value stops the run. |

## Time resolution

The model does not run on all 8760 hours of the year: the time-series reduction picks one hour
every `24 × elmod_daystep + elmod_hourstep` hours as a timeslice. A small nonlinear program then
rescales the smoothed values of each series (capacity factors, demand profiles) so that the
timeslices keep the yearly average and the range of the full series.

| Keyword | Default | Description |
|:---|:---|:---|
| `elmod_daystep` | required | Days between two timeslices. |
| `elmod_hourstep` | required | Hours between two timeslices, in addition to `elmod_daystep`. Common choices: `elmod_daystep = 5, elmod_hourstep = 2` (every 122 h, 72 timeslices) for studies, `80` and `4` (every 1924 h, 5 timeslices) for tests. |
| `elmod_nthhour` | `0` | Step in hours, an alternative to `elmod_daystep`/`elmod_hourstep`. It is used only if both of them are 0; otherwise it is ignored with a warning. |
| `elmod_starthour` | `8` | Offset of the timeslices: hour `h` of the year is a timeslice if `h - elmod_starthour` is a multiple of the step. |
| `elmod_dunkelflaute` | `0` | `1` lowers the solar (to 50 %) and wind (to 10 %) profiles of some timeslices at the start of the year, to test the system against a dark, windless period. |
| `DNLPsolver` | required | Solver of the nonlinear program of the time-series reduction, e.g. `Ipopt.Optimizer`. |
| `write_reduced_timeserie` | `1` | Writes the reduced series (capacity factors, demand profiles, `YearSplit`, peak factors) to `input_reduced_timeserie_<model_region>_<emissionPathway>_<emissionScenario>_<elmod_nthhour>.xlsx` in **`inputdir`**, which must be writable. |
| `load_reduced_timeserie` | `0` | `1` skips the reduction and reads that file from `inputdir` instead, so that several runs, or two versions of the model, use exactly the same timeslices. |

## Solver

| Keyword | Default | Description |
|:---|:---|:---|
| `solver` | required | Optimizer of the linear program, e.g. `HiGHS.Optimizer`, `Gurobi.Optimizer` or `CPLEX.Optimizer`. For these three the run sets its own options: the barrier method, without crossover for Gurobi and CPLEX and with crossover for HiGHS. |
| `threads` | `4` | Threads of Gurobi and CPLEX; `0` lets the solver choose. HiGHS keeps its default. |
| `solver_attr` | `Dict()` | Further solver options, set after the defaults above, e.g. `Dict("Crossover" => 1)` for Gurobi. An option the solver rejects is reported and skipped. |
| `solver_log` | `true` | Writes the solver log to `Run_<elmod_nthhour>_<date>.log` in `resultdir` (Gurobi and HiGHS). |
| `switch_iis` | `1` | If the model is infeasible, computes an irreducible infeasible set and writes it to `IIS_<elmod_nthhour>_<date>.txt` in `resultdir`. With `0` an infeasible run stops with an error. |

## Model horizon and costs

| Keyword | Default | Description |
|:---|:---|:---|
| `year` | `2018` | First model year (the `StartYear`): it must be the first year of the `Year` set of the input data. Costs are discounted to this year. |
| `socialdiscountrate` | `0.05` | Discount rate of the emission penalty costs. The other costs are discounted at 5 % (set in `genesysmod_settings`). |

## Model features

| Keyword | Default | Description |
|:---|:---|:---|
| `switch_base_year_bounds` | `1` | Calibration to the statistics: the annual production of a technology lies between `RegionalBaseYearProduction` × (1 − the `BaseYearSlack` of its fuel) and `RegionalBaseYearProduction`, wherever the data set it (BYB1, BYB2). |
| `switch_investLimit` | `1` | Investment limits of the investment model (SC1–SC5): the investment of a period is limited to a share of the total investment (SC1); the annual additions of a renewable after 2025 to a share of its maximum capacity (SC2); the phase-in of renewables and the phase-out of fossil technologies are smoothed (SC3), the production growth of renewables is limited by `ProductionGrowthLimit` (SC4a, SC4b for transport) and so is the change of storage use (SC5). Turn off only for debugging. |
| `switch_ccs` | `1` | `1` overwrites the data of the CCS technologies (subset `CCS`): from 2021 they are available (availability 0.95) in the regions with a `RegionalCCSLimit` and switched off in the others; the growth of their production and the stored CO2 are limited (CCS1, CCS2). `0` keeps the data of the CCS technologies as they are, without these constraints. |
| `switch_ramping` | `0` | Ramping limits and production-change costs for the dispatchable technologies (`TagDispatchableTechnology`), from `RampingUpFactor`, `RampingDownFactor` and `ProductionChangeCost`. |
| `switch_reserve` | `0` | Reserve margin constraints (RM1–RM3) from `ReserveMargin`, `ReserveMarginTagTechnology` and `ReserveMarginTagFuel`, in investment runs. Independent of the peaking constraints below. |
| `switch_weighted_emissions` | `1` | How the years between two model years count in the emissions of the model period (E7): `1` interpolates linearly between the two model years, `0` counts the emissions of a model year until the next model year. Matters for emission budgets. |
| `switch_intertemporal` | `0` | `1` gives capacity the capacity factor of the year it was built in (vintages; CA3a, CA4) instead of that of the current year (CA3b). Makes the model larger. |
| `set_symmetric_transmission` | `0.9` | New power transmission capacity from one region to another is at least this share of the new capacity in the other direction (TrC6): `0` leaves the directions independent, `1` makes them symmetric. |
| `switch_hydrogen_blending_share` | `1` | Hydrogen in the gas pipelines (`H2_Blend`). `0`: the pipeline capacity limits the other gas fuels only (TrPA1a). Between 0 and 1: hydrogen counts 11.4/3 times its energy against the capacity (TrPA1b) and is at most this share of the transported volume (TrPA1c). `1`: as before, without the share limit (TrPA1d). |
| `set_storagelevelstart_up` | `0.75` | Highest storage level at the start of a year, as a share of the storage capacity (S1a). |
| `set_storagelevelstart_down` | `0.25` | Lowest storage level at the start of a year, as a share of the storage capacity (S1b). |
| `E2P_ratio_deviation_factor` | `2` | The energy capacity of a storage lies between `StorageE2PRatio` / f and `StorageE2PRatio` × f times the capacity of the technologies charging it (S7a, S7b; investment runs). |
| `switch_endogenous_specifieddemandforecasting` | `1` | `1`: the demand of the years after the start year is the start-year value grown by `SpecifiedDemandDevelopment`. `0`: the values of `Par_SpecifiedAnnualDemand` are used for every year; data without rows for the later years then have no demand in those years. |
| `historic_capacity_lock_year` | `0` | Year in which no new PowerSupply capacity is built beyond what the data ask for: a technology gets new capacity in a region only if the data set a minimum for it there (`AnnualMinNewCapacity`, `TotalAnnualMinCapacity`, or a `GroupTotalAnnualMinCapacity` of a subset holding it) or exempt it (`Par_CapacityLockExemption`). `0` is off; the Europe runs use `2025`. |

## Peaking constraints

The timeslices miss the hours of highest demand, so the peaking constraints (PC1–PC4) require
enough firm capacity in each region to cover its peak power demand, estimated from the full hourly
series.

| Keyword | Default | Description |
|:---|:---|:---|
| `switch_peaking_capacity` | `1` | Turns the peaking constraints on. |
| `set_peaking_startyear` | `2030` | First year in which PC3, PC3b and PC4 apply. |
| `set_peaking_slack` | `1.0` | Share of the peak demand the firm capacity must cover (PC3): `1` all of it, `0.9` 90 %. From the start year, a region's `Par_PeakingMarginAdd` in the data is added to it. |
| `set_peaking_res_cf` | `0.5` | Variable renewables (average capacity factor below 1) count with their capacity × availability × average capacity factor × this factor. |
| `switch_peaking_with_trade` | `1` | Import capacity counts toward the peak (PC3). |
| `switch_peaking_with_storages` | `1` | The discharge capacity of power storages counts toward the peak (PC3), and PC3b applies. |
| `set_peaking_min_thermal` | `0.25` | With `switch_peaking_with_storages = 1`: the firm capacity of the region itself, without trade and storages, covers at least this share of the peak (PC3b). |
| `switch_peaking_minrun` | `0` | Dispatchable power plants produce at least `set_peaking_minrun_share` of their available production every year from the start year (PC4). |
| `set_peaking_minrun_share` | `0.15` | The share used by `switch_peaking_minrun`. |

## Checks and debugging

| Keyword | Default | Description |
|:---|:---|:---|
| `switch_errorcheck` | `2` | Checks of the input data after reading them. `0` skips them, `1` reports the problems and continues, `2` stops the run on hard errors (missing sector tags or `CapacityToActivityUnit`, demand without producer, minimum above maximum, profiles not summing to 1, ...). Soft problems only give a warning. The full lists go to `Errorcheck_<elmod_nthhour>_<date>.txt` in `resultdir`. |
| `switch_infeasibility_tech` | `NoInfeasibilityTechs()` | `WithInfeasibilityTechs()` adds a technology `Infeasibility_<fuel>` for power and for every heat and transport fuel, which can produce without limit at a very high cost. An infeasible model then solves, and the production of these technologies shows where supply is missing. |
| `switch_base_year_bounds_debugging` | `0` | `1` adds penalised slacks to the base-year bounds (`BaseYearBounds_TooHigh`, `BaseYearBounds_TooLow`, `HeatingSlack`, at a cost of 1000 per unit), so that base-year data the model cannot meet show up in the results instead of making it infeasible. |
| `switch_test_data_load` | `0` | `1` reads and processes the input data, writes them to the results database (`input_*` tables, see [Results](@ref)) and stops before the solve. |
| `switch_dump_input_data` | `0` | Writes the same `input_*` tables as `switch_test_data_load`, then solves. |

## Result files

| Keyword | Default | Description |
|:---|:---|:---|
| `switch_processed_results` | `0` | `1` writes the processed result tables (`output_*.csv`) to `resultdir`. |
| `switch_raw_results` | `NoRawResult()` | The values of all variables: `CSVResult()` writes one CSV file per variable, `TXTResult("name")` one text file `name_<extr_str_results>.txt`, `TXTandCSV("name")` both. The dispatch runs read these files. |
| `switch_results_db` | `0` | `1` writes all results (processed tables, raw variables, intermediates, selected duals) to the DuckDB database `genesysmod_db.duckdb` in `resultdir`, independently of the two switches above. |
| `switch_LCOE_calc` | `0` | `1` computes the levelised costs of the technologies and writes `output_costs_*`, `output_fuelcosts_*` and `output_emissions_*` CSV files. |

See [Results](@ref) for the files and tables.

## Employment

!!! warning
    The employment module of the GAMS model is only partly ported: `switch_employment_calculation`
    reads the employment data but computes no results, and `switch_endogenous_employment = 1`
    does not work. Leave both at 0.

| Keyword | Default | Description |
|:---|:---|:---|
| `switch_employment_calculation` | `0` | Reads the employment data file. |
| `switch_endogenous_employment` | `0` | Adds the jobs to the optimisation. Not functional. |
| `employment_data_file` | `""` | Name of the employment workbook in `inputdir`, without `.xlsx`. |

## Dispatch keywords

[`genesysmod_dispatch`](@ref) takes the keywords above with the same defaults, except for these
keywords of its own and different defaults:

| Keyword | Default | Description |
|:---|:---|:---|
| `switch_dispatch` | `OneNodeSimple("DE")` | Dispatch type: `OneNodeSimple(region)`, `TwoNodes(region)`, `OneNodeStorage(region)` or `PowerSectorDispatch(...)`. See [Dispatch runs](@ref). |
| `dispatch_week` | `nothing` | Dispatches only week `n` (hours `168(n-1)+1` to `168n`) instead of the whole year. |
| `elmod_nthhour` | `1` | Step in hours of the dispatch: every hour by default. |
| `elmod_starthour` | `1` | Offset of the dispatched hours. |
| `switch_base_year_bounds` | `0` | Off: the capacities come from the investment run. |
| `switch_raw_results` | `CSVResult()` | Raw results of the dispatch run. |
| `switch_processed_results` | `1` | Processed results of the dispatch run. |

`genesysmod_dispatch` does not take `elmod_daystep`, `elmod_hourstep`, `switch_infeasibility_tech`,
`write_reduced_timeserie`, `load_reduced_timeserie`, `switch_errorcheck`,
`switch_endogenous_specifieddemandforecasting`, `switch_test_data_load`, `switch_dump_input_data`,
`project_scenario` or `historic_capacity_lock_year`: the full-sector dispatch types always use the
infeasibility technologies, and the capacities come from the investment run.

## Building without solving

[`genesysmod_build_model`](@ref) takes the same keywords as `genesysmod`, except `solver_log`,
`solver_attr`, `switch_test_data_load` and `switch_dump_input_data`, and the solver is optional
there. It returns the JuMP model and the run data (sets, parameters, variables, ...) without
solving, e.g. to inspect constraints. [`genesysmod_build_model_dispatch`](@ref) does the same for a
dispatch run.
