Release Notes
=============

## Unreleased
- **Direct mode, to reduce memory.** `genesysmod`, `genesysmod_dispatch` and their Switch methods
  take `direct_mode = false`; with `true` the model is built straight into the solver (JuMP's
  `direct_model`) and no Julia copy of it is kept next to the solver's during the solve. On the
  Europe NECP model at `elmod_nthhour = 488` this saved about 1.5 GiB of peak memory with CPLEX
  and 2.1 GiB with HiGHS, and the 18–28 s copy into the solver. The build functions take the
  solver as `optimizer`. The power sector dispatch keeps the default mode. The results now find
  the EB2/EB3 balances whose duals they read from references kept when the rows are built,
  instead of reading the name of every constraint of the model.
- **Switches as a value, model options as types, switch files.** `Switch(; ...)` builds the
  switches of a run from the keywords of `genesysmod`, with the same defaults, and
  `Switch(s; ...)` copies one with changes. The model options can be given as types instead of
  their integer switches: `ramping=Ramping()`, `invest_limit`, `ccs`, `emissions`, `activity`,
  `h2_blending=PartialBlending(0.37)`, `base_year_bounds=SoftBaseYearBounds()`,
  `peaking=Peaking(; startyear=2035)`, `reserve`, `employment` (an option and one of its integer
  switches cannot be given together); `model_options(s)` gives them back. `genesysmod`,
  `genesysmod_build_model`, `genesysmod_dispatch` and `genesysmod_build_model_dispatch` take a
  Switch as well as the keywords, which keep working unchanged.
  Every run writes its switches to `switches_<region>_<pathway>_<scenario>_<extr_str>.toml` in
  the result directory; `read_switches` reads such a file, the `output_switches` CSV of a run or
  the `output_switches` table of the results database back into a Switch, and
  `write_switches` saves one. The NLP solver is not stored. When `elmod_daystep` and
  `elmod_hourstep` are given, the solver log and IIS files of a run started from a Switch are
  named after the resulting `elmod_nthhour` (the keyword entry points keep the value given).
- New dispatch type `PowerSectorDispatch()`: port of `genesysmod_dispatch.gms`, an hourly
  dispatch of the power sector only, for all regions at once (the other dispatch types cover
  all sectors of one region). It builds its own LP from the investment results and the hourly
  time series, and writes `Output_dispatch_*`, `Output_stor_oper_*` and
  `Output_marginalcosts_*` CSVs to `<resultdir>/PowerSectorDispatch/`. The investment results
  are read from the raw CSV files, the database or the TXT file, whichever exists. The
  equations keep their GAMS names; the h2 and transmission price/quantity curves are ported.
  Differences to GAMS: the storage power and energy capacities and the start level come from
  the investment run (GAMS: power × fixed hours × 8760, start level /10), and the CO2 costs
  are converted to €/MWh like the fuel costs (GAMS leaves them in M€/PJ).
  Optional improvements over the GAMS formulation (off by default): `hydro_energy_budget`,
  `chp_heat_coupling`, `storage_from_investment` and `transmission_costs_and_losses`.
- `genesysmod_dispatch` takes `switch_results_db`, for all dispatch types.
- New manual page "Dispatch runs" describing the four dispatch types and when to use them.
- The fuel costs used by that dispatch come from the duals of the energy balances (EB2
  weighted by YearSplit, EB3 for time-independent fuels), undiscounted to the model year.
  Every investment run now writes them (`ResourceCosts_*.csv`) together with the availability
  factors used in the run (`AvailabilityFactor_*.csv`), whatever `switch_raw_results` is; both
  also go to the database when `switch_results_db = 1`.
- **CSV input.** The model reads the CSV output of the data pipeline (GENeSYS_MOD.data,
  `output_file_format = "csv"`: one file `<sheet>_<scenario>.csv` per sheet) as well as the
  Excel workbooks, with the same `data_file` / `hourly_data_file` names
  (`RegularParameters_<scenario>`, `Timeseries_<scenario>`): `<data_file>.xlsx` in `inputdir`
  if it exists, otherwise the CSV files. This covers the investment model, the classic
  dispatch and the power sector dispatch. Sets are read by column name instead of by column
  letter. `update_and_process_data` has an `output_file_format` argument ("excel" or "csv").
  One `create_daa(...; default)` replaces `create_daa_init` and the separate Excel and
  DataFrame versions; four unused Excel time-series readers are removed.
- **Input data are used as they are read.** Parameters no longer take values from the
  `data_base_region` or from `World` when they are read: `inherit_base_world`, `copy_world`
  and the base-region `EmissionsPenalty` override are removed, also in the power sector
  dispatch. The data pipeline (GENeSYS_MOD.data) fills the regions before it writes the input
  files, and the GAMS model reads them as they are. With the current data the read-time fill
  only overwrote explicit zeros in `Par_AvailabilityFactor` (87 entries of the test data, 640
  of the Man0EUvRE NECP workbook), which now stay 0. Results change where those
  technologies were used.
- **Scenario data moved into the input data.** `genesysmod_scenariodata_europe.jl` and the
  `man0euvre` project overlay are removed; what they set at run time now comes from
  GENeSYS_MOD.data, which must be a release with the new sheets (the model stops otherwise):
  - New input sheets: `Par_TotalAnnualMaxProduction`, `Par_TotalAnnualMinProduction` and
    `Par_MaxProductionShareOfDemand` (limits on the annual production of a fuel by a
    technology, new constraints AAC4-AAC6), `Par_StorageMinDuration` / `Par_StorageMaxDuration`
    (S8/S9), `Par_TradeCapConvergenceYear` (equal trade capacity in both directions from that
    year, TrC8), `Par_CurtailmentCostFactor` (0.1 where not given, as before) and
    `Par_PeakingMarginAdd` (read into `PeakingSlackAdd`). The new constraints are built for the
    investment model only.
  - New switch `historic_capacity_lock_year` (default 0 = off): in that year no new PowerSupply
    capacity is built unless the data sets a minimum for it or exempts it
    (`Par_CapacityLockExemption`). The Europe scenario file applied it for 2025; Europe runs now
    pass `historic_capacity_lock_year=2025`.
  - `project_scenario = "man0euvre"` no longer exists: use `"none"` with the EnVis data.
  - The EnVis runs give the same model as before. Differences: ETS can no longer be traded
    structurally (the tag is in the data, so the ETS trade rows are not built, as in GAMS); DAC,
    the DE CCS technologies and PT coal are switched off by `AnnualMaxNewCapacity = 0` instead of
    their availability or a fixed capacity; some values computed at run time before (oil-boiler
    minimum, road modal split) differ in the last digit after the data pipeline.
  - Europe runs outside the EnVis pathways now get the Europe items (DAC off, waste CHP limits,
    heat pump and geothermal shares, oil-boiler minimum, curtailment cost 45), as in GAMS; before,
    Julia applied them to the EnVis pathways only.
  - The classic dispatch now sees the same data as the investment run (the scenario file was never
    applied to it); the TwoNodes region "Rest" takes the base region's curtailment cost.

## v4.5.0
Compatible with GENeSYS_MOD.data v1.2.x and GENeSYS_MOD.gms v4.1.x (the Man0EUvRE 2.0
releases: data v1.2.0, GAMS v4.1.0).

Mirrors GENeSYS_MOD.gms PR #42 (GAMS v4.1.0):
- **Project scenario overlays.** New `project_scenario` switch (default `"none"`) loads
  `src/projects/genesysmod_scenariodata_<name>.jl` after the region scenario data;
  requesting an overlay that does not exist aborts the run. First overlay: `man0euvre`
  (Man0EUvRE country case studies). It now holds the per-pathway HHI scrap-EAF caps,
  road modal-split decrement, ETS trading tag and the NECP capacity plans that used to
  live in the Europe scenario data.
- **Peaking:** `PeakingSlack` is a parameter per region and year (initialised from
  `set_peaking_slack`), plus a region-specific `PeakingSlackAdd` that scenario data can
  set. PC3, PC3b and PC4 now bind from `set_peaking_startyear` itself (`>=`, was `>`).
- **District heating:** the DH limits and sector split moved from the Europe scenario
  data into the core equations as DH1a / DH1b / DH2. They now apply to every region and
  pathway whose data sets `DistrictHeatDemand` / `DistrictHeatSplit`, and to dispatch
  runs: there the annual bands are scaled to the share of the year being modelled
  (`dispatch_week`), and the TwoNodes "Rest" region gets a district-heat-demand-weighted
  split and `X_Convert_HD` ratio.
- **CSP:** the capacity factor is derived from `P_PV_Utility_Tracking` instead of
  `P_PV_Utility_Opt`. This changes CSP results wherever CSP is built.
- **Group capacity limits:** explicit zero `GroupTotalAnnualMaxCapacity` values are
  treated as unset (999999) instead of a hard zero cap. Technologies with a 2025 group
  minimum are exempt from the Europe 2025 historic-capacity lock, which is now a
  `NewCapacity` upper bound rather than a constraint.
- **Storage daily reset** now matches the GAMS rule: the timeslice index was off by one,
  so with `elmod_starthour = 0` the first timeslice was emptied, which pinned the year-start
  level of the battery storages to 0 and made any forced battery capacity infeasible (S1b).
  `S_CAES` now resets every 48 h, and the heat tanks (`S_HB_Tank_Small`,
  `S_HLI_Tank_Large`) are reset at all; they were listed under names absent from the data.
- **Input checks:** new warning `TotalAnnualMinCapacityTooHigh` (TotalAnnualMaxCapacity
  below the 2025 TotalAnnualMinCapacity). The cap is raised to that minimum in
  `genesysmod_errorcheck` for every region (previously only in the Europe scenario
  data), also when `switch_errorcheck = 0`.

Other changes:
- `fetch_data_release` downloads data v1.2.0 by default (`LATEST_DATA_VERSION`, was
  v1.0.5).
- Fix: the storage rows of `output_technology_costs_detailed` (`Levelized Costs [Total]`,
  MEUR/PJ and EUR/MWh) had the `Fuel` and `Year` columns swapped. `lc_tot_st` is now
  built with the year as the last dimension (Region, Technology, Fuel, Year), the order
  it is written in.
- One DuckDB file: the results database and the input-data dump database are merged
  into a single `genesysmod_db.duckdb` (result tables `output_*`/`raw_*`/`varpar_*`/
  `duals_*`, input dumps as `input_*` tables). Runs made before the merge are still
  found: readers fall back to the old `genesysmod_results_db.duckdb` name.
- New `Scripts/manage_results_db.py`: interactive manager for the results database
  (list scenarios, rename, split into a separate file, purge, compact).
- New group annual-addition limit `Par_GroupTotalAnnualMaxNewCap` (TCC5): caps the
  summed annual NewCapacity of a technology subset x region subset from input data,
  complementing the TCC3/TCC4 level limits.
- SC2 (annual RE-additions cap) now floors at the min-capacity increment, so a
  dataset whose capacity ceiling hugs a steeply rising exogenous minimum stays
  feasible under switch_investLimit.

## v4.4.1
- Emission-limit constraints (E8/E9/E10/E13) are only generated when a real limit is
  set (`< 999999`) instead of always adding a toothless `<= ~1e6` row; dual lookups
  for these limits (endogenous CO2 price, `CarbonPrice`) return 0 when the constraint
  is absent instead of erroring.
- Results (and dispatch) are written on any feasible primal solution
  (`primal_status == FEASIBLE_POINT`), not only a certified `OPTIMAL` — a
  crossover-free barrier solution is no longer silently dropped.
- `TagTimeIndependentFuel` is now read from the input data
  (`Par_TagTimeIndependentFuel` sheet) instead of a hard-coded fuel list.
- Base-year debug slack variables (`BaseYearBounds_*`, `HeatingSlack`) are only built
  when `switch_base_year_bounds_debugging == 1` (leaner production LP); the BigM
  penalty is lowered 9999 → 1000.
- Group capacity limits (TCC3/TCC4) are only built on the investment path; ramping
  limits are scaled by `elmod_hourstep`; `CapacityFactor` values below 0.01 are zeroed
  after timeseries reduction; Gurobi runs with `NumericFocus=1` and `ScaleFlag=2`.
- The input-data database dump now also includes `Params.Tags`.
- Fixes: `df_total_capacity` no longer drops technologies via a stray subset;
  `read_emissions` reads `AnnualEmissions_*.csv` (was the storage-capacity file); the
  empty-trade dummy uses an existing fuel; empty per-technology sums use `init=0.0`.
- HiGHS now requires `1.22` (needed for the bitmask `iis_strategy`).

## v4.4.0
- **DuckDB result + input databases.** With `switch_results_db = 1`, all outputs
  (processed result tables, raw variables, `Variable_Parameters` intermediates) are
  written to a single `genesysmod_results_db.duckdb` in the result directory. Every
  table carries a `Scenario` column (= `extr_str_results`): re-running a scenario first
  purges its rows from *every* table, a new scenario name appends — multi-run
  comparisons become a SQL query instead of CSV merging. `switch_processed_results`
  now gates only the CSV files; the database is independent. Database handles are
  released at the end of each run (`release_dbs()`, exported); writes blocked by an
  external reader (Tableau, DBeaver) no longer crash the run — they are queued and
  flushed via `retry_db_writes()` (exported) after closing the file. For Tableau via
  the DuckDB JDBC/taco connector, a `.tdc` with `CAP_CREATE_TEMP_TABLES=no` /
  `CAP_SELECT_INTO=no` avoids temp-table errors when creating 3+ groups.
- `switch_test_data_load = 1` dumps the fully processed input parameters (one table
  per parameter, real dimension names) to `genesysmod_inputdata_db.duckdb` and stops
  before the solve; `switch_dump_input_data = 1` writes the same dump but continues
  into the solve.
- Raw CSV dumps and database tables now use real dimension names (Region, Technology,
  Fuel, Year, ...) instead of `x1..xN` / `dim1..dimN`, derived automatically from the
  model sets.
- **Input-data error checks** (port of `genesysmod_errorcheck.gms`), run after
  bounds/scenariodata: hard checks abort the run (missing sector tags /
  OperationalLife / CapacityToActivityUnit / CapacityFactor, trade inconsistencies,
  ModalSplit sums > 1, demand without producer, min > max bounds, emission limit below
  exogenous floor, demand-profile/YearSplit normalization, storage link orphans,
  negative values, base-year group-capacity cone), soft checks warn. Full offender
  lists go to `Errorcheck_<nthhour>_<date>.txt`. `switch_errorcheck`: 0 = skip,
  1 = report-only, 2 (default) = abort on hard errors.
- Processed result tables are rounded to 4 digits (GAMS parity), removing the e-09
  noise rows produced by barrier runs without crossover. Fixed `output_model` writing
  literal `:Col => value` Pair strings into every cell; elapsed time is now numeric
  seconds.
- New `switch_endogenous_specifieddemandforecasting` (default 1 = unchanged legacy
  behaviour: demand for later years is forecast from the base year via
  `SpecifiedDemandDevelopment` growth). Set to 0 to use the per-year values from
  `Par_SpecifiedAnnualDemand` directly — for datasets that provide explicit demand
  trajectories per year.
- `load_reduced_timeserie = 1` skips the timeseries-reduction NLP and loads a
  previously written reduced timeseries from `inputdir` (pairs with
  `write_reduced_timeserie`).
- Further build-pipeline performance work (dataload parameter fills, smoothing
  window, SumCapacityFactor): model formulation untouched, MPS-verified identical.
- Selected duals can be written to the DuckDB results database: with
  `switch_results_db = 1`, `genesysmod_getspecifiedduals` / `genesysmod_getdualsbyname`
  also write their (constraint, dual) frames to `duals_<label>` tables, keyed by
  scenario like the other result tables.
- The exact run configuration is recorded with the results: a new `output_switches`
  table maps every `Switch` field to its value (processed-result CSVs and the DuckDB).
- Additional input-data error checks: cost year-gaps (a cost parameter nonzero in
  some modelled years but zero in an intermediate year, which `create_daa` does not
  interpolate — effectively free to build in the gap); and, with
  `switch_base_year_bounds`, base-year production exceeding the residual fleet's
  maximum generation (hard) or the fuel's demand (warning).

## v4.3.0
- Added a new tag ``TagRegionToSubsets``, two new parameters ``GroupTotalAnnualMaxCapacity`` and ``GroupTotalAnnualMinCapacity``, as well as two new constraints ``TCC3`` and ``TCC4``. These are fully optional, but allow for flexible creation of aggregated upper and lower bounds for installed capacities.
- Improved iis handling behavior, especially with the open HiGHS solver.
- Fixed an issue with old technology names in ramping bounds. 

## v4.2.0
- Major performance and memory-efficiency improvements to the model run pipeline (build and results processing). On the Europe test case: total runtime ~-39%, peak RAM ~-39%, results-processing phase ~-94%. The optimization model is unchanged — solver objective values are identical before/after.
- Results processing: the 6-D `RateOfProductionByTechnologyByMode` and `RateOfUseByTechnologyByMode` containers in `Variable_Parameters` are now sparse `Dict`s instead of dense `DenseAxisArray`s. Downstream code indexing these must use `get(d, key, 0.0)`.
- Constraint generation: hoisted repeated computations and cached JuMP bound queries; `CA3c` guarded by `CanBuildTechnology`; storage constraints iterate precomputed `(tech, mode)` pairs.
- Data loading: single-pass `make_mapping`; faster `create_daa` hierarchy fill.
- `convert_jump_container_to_df` rewritten to iterate only non-zero entries; added a `Dict` method.
- Added a build/solve/results time-breakdown printout to model runs.
- Fix calculation of resource costs when using duals (not using LCOE_calc switch) for fuels that are time independant.
- Implementing changes of [PR 38 of the GAMS version](https://github.com/GENeSYS-MOD/GENeSYS_MOD.gms/pull/38) to be aligned between both.

## v4.1.1
- Fixed an issue with the testing scripts when installing via package 

## v4.1.0
- Add function to retrieve updated datafiles from the data repository via cloning, pulling and processing using custom filter file and corresponding tests.
- Add function to retrieve generic datafiles from releases of the data repository and corresponding tests.
- Fix missing definition of AnnualMaxNewCapacity for Dummy Technologies.
- change of julia minimun requirements
- Various fixes to Dispatch
- Possibility to pass argeument to solver through a dictionary in solver_attr and to activate logging via solver_log
  
## v4.0.0
- First registered release
- Feature parity with the GAMS version of GENeSYS-MOD (GENeSYS_MOD.gms) v4.0.2
- Compatible with data from the GENeSYS_MOD.data in v1.0.4
