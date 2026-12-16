# Results

A run writes its results to `resultdir`, as CSV files, a text file and a DuckDB database,
depending on the switches. The names of the result files end in

```
_<model_region>_<emissionPathway>_<emissionScenario>_<extr_str_results>.csv
```

so that runs with different names can share a folder; a run with the same names overwrites the
files of the previous one. [`genesysmod`](@ref) also returns the solved JuMP model, so the
results can be read directly in Julia:

```julia
using JuMP
model, data = genesysmod(; ...)
termination_status(model)        # OPTIMAL
objective_value(model)           # discounted total system cost
value.(model[:TotalCapacityAnnual])[2050, :, "DE"]    # capacities in 2050 in DE (GW)
```

The variables are registered in the model under their names (`model[:NewCapacity]`,
`model[:ProductionByTechnologyAnnual]`, ...); `data["Sets"]`, `data["Params"]` and
`data["Switch"]` hold the sets, the parameters and the switches of the run.

## Files of every run

| File | Content |
|:---|:---|
| `Run_<elmod_nthhour>_<date>.log` | Log of the solver (Gurobi and HiGHS), with `solver_log = true`. `<elmod_nthhour>` is the keyword value: 0 when the time step is given by `elmod_daystep` and `elmod_hourstep`. |
| `Errorcheck_<nthhour>_<date>.txt` | Problems found in the input data by `switch_errorcheck`, with full lists, if there are any. |
| `IIS_<elmod_nthhour>_<date>.txt` | If the model is infeasible: an irreducible infeasible set of constraints (`switch_iis = 1`). |
| `Selected_Duals_*.csv` | Duals of the energy balance of each timeslice (EB2): the marginal value of each fuel per region, year and timeslice, discounted. |
| `ResourceCosts_*.csv` | Fuel costs per region and year from the duals of the energy balances, undiscounted; read by the power sector dispatch. |
| `AvailabilityFactor_*.csv` | Availability factors used in the run; read by the power sector dispatch. |

With `write_reduced_timeserie = 1` the reduced time series is written to **`inputdir`** (see
[Switches](@ref)). Results are written whenever the solver returns a feasible solution, also
without a certificate of optimality (e.g. a barrier solve without crossover); a warning says so.

## Processed results

With `switch_processed_results = 1`, the processed tables are written as CSV files. They are
rounded to 4 digits, and rows with the value 0 are left out. `PathwayScenario` is
`<emissionPathway>_<emissionScenario>`, and `Type` says which quantity a row holds.

| Table | Columns | Content |
|:---|:---|:---|
| `output_production` | Region, Sector, Technology, Mode_of_operation, Fuel, Timeslice, Type, Unit, PathwayScenario, Year, Value | Production and use of every fuel by every technology, imports and exports, per timeslice (`Type` `Production`, `Use`, `Import`, `Export`). |
| `output_annual_production` | Region, Sector, Technology, Fuel, Type, Unit, PathwayScenario, Year, Value | The same per year. |
| `output_capacity` | Region, Sector, Technology, Type, PathwayScenario, Year, Value | Capacities per technology (`TotalCapacity`, `NewCapacity`, `ResidualCapacity`, `PeakCapacity`). |
| `output_emission` | Region, Sector, Emission, Technology, Type, PathwayScenario, Year, Value | Emissions per technology (`Emissions`), and the exogenous emissions. |
| `output_trade` | Region, Region2, Fuel, Type, Year, Value | Trade between regions: imports, exports, transmission capacities and their expansion costs. |
| `output_technology_costs_detailed` | Region, Technology, Fuel, Type, Unit, Year, Value | Capital, fixed, variable and levelised costs per technology and fuel. |
| `output_exogenous_costs` | Region, Technology, Type, Year, Value | The capital, fixed and variable costs of the technologies in the input data. |
| `output_energydemandstatistics` | Type, Sector, Region, Fuel, Year, Value | Final energy demand, primary energy, electricity generation and mix, import share of primary energy. |
| `output_other` | Type, Region, Dim1, Dim2, Year, Value | Indicators: final energy consumption, electricity share of final energy, electrification rate, self-sufficiency rate. |
| `output_model` | Type, PathwayScenario, Pathway, EmissionScenario, Value | Objective value and elapsed time of the run. |
| `output_switches` | Switch, Value | The switches of the run, to record how the results were made. |

The fuel costs of the levelised costs come from the duals of the energy balances, written to
`EB2_EnergyBalanceEachTS_*.csv` (per timeslice) and `EB3_EnergyBalanceEachYear_*.csv` (fuels
balanced over the year), with the constraint name and the dual. With `switch_LCOE_calc = 1`,
a separate calculation (`genesysmod_levelizedcosts`) computes the levelised and fuel costs
instead, and writes `output_costs_*.csv`, `output_fuelcosts_*.csv` and `output_emissions_*.csv`.

## Raw results

`switch_raw_results` writes the values of all the variables:

- `CSVResult()`: one CSV file per variable, `<Variable>_*.csv`, with one column per index, named
  after its set (`Year`, `Technology`, `Region`, ...), and the value. Also the intermediate results
  computed after the solve (`ProductionByTechnology`, `UseByTechnology`, ...) and the demands
  `RateOfDemand` and `Demand`.
- `TXTResult("name")`: one text file `name_<extr_str_results>.txt` with the objective value and one
  line `Variable[indices] = value` per non-zero value.
- `TXTandCSV("name")`: both.

The full-sector dispatch runs read the capacities, the emissions and the net trade of the
investment run from these files (see [Dispatch runs](@ref)).

## Results database

With `switch_results_db = 1`, all results go to one DuckDB file, `genesysmod_db.duckdb` in
`resultdir`, whatever the CSV switches:

| Tables | Content |
|:---|:---|
| `output_*` | the processed tables above |
| `raw_*` | the values of the variables |
| `varpar_*` | the intermediate results computed after the solve |
| `duals_Selected`, `duals_EB2_EnergyBalanceEachTS`, `duals_EB3_EnergyBalanceEachYear` | the duals of the CSV files of the same names (columns `Constraint`, `Dual`) |
| `ResourceCosts`, `AvailabilityFactor` | the inputs of the power sector dispatch |

The result tables have the columns `Scenario` (= `extr_str_results`), `ModelRegion`, `Pathway`
and `PathwayScenario`. A new run name adds its rows; a run with a name already in the file first
deletes all the rows of that name. Several runs can therefore be compared with one query, for
example with [DuckDB.jl](https://duckdb.org/docs/api/julia):

```julia
using DuckDB, DataFrames
con = DBInterface.connect(DuckDB.DB, "Results/genesysmod_db.duckdb")
DataFrame(DBInterface.execute(con, """
    SELECT Scenario, Year, SUM(Value) AS capacity
    FROM output_capacity
    WHERE Type = 'TotalCapacity' AND Sector = 'Power'
    GROUP BY Scenario, Year ORDER BY Scenario, Year"""))
DBInterface.close!(con)
```

With `switch_test_data_load = 1` or `switch_dump_input_data = 1`, the processed input data go to
the same file: one table `input_<Parameter>` per parameter, `input_SET_<Set>` per set and one per
tag, with the names of the sets as column names. These tables hold the last dump only: each dump
replaces them, and leaves the result tables alone.

The run releases the file when it ends. If another program (DBeaver, Tableau, ...) holds the file
open, the writes that fail are kept: close that program and call [`retry_db_writes`](@ref).
[`release_dbs`](@ref) closes the handles of the package. The script
`Scripts/manage_results_db.py` of the repository lists, renames, splits, deletes and compacts the
runs of a database.

## Dispatch results

The dispatch runs write their results to a subfolder of `resultdir` named after the dispatch type,
e.g. `OneNodeSimple(DE)` or `PowerSectorDispatch`, with the name of the dispatch run
(`extr_str_dispatch`) at the end of the file names; see [Dispatch runs](@ref).
