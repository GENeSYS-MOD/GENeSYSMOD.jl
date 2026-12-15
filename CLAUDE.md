# CLAUDE.md

Guidance for Claude Code when working in this repository.

## Project

GENeSYS-MOD.jl — a Julia/JuMP linear-optimization model of energy systems.
It reads scenario data (Excel or CSV, from GENeSYS_MOD.data), builds a large LP, solves it
(HiGHS / Gurobi / CPLEX), and writes results.

## Running

- **Tests:** `julia --project -e 'using Pkg; Pkg.test()'` (or `]test`).
  Test scripts live in `test/` (`test.jl`, `test_middleearth.jl`,
  `test_europe.jl`). `runtests.jl` must not call `Pkg.develop` — CI runs in a
  sandboxed test environment where `Pkg` is not available.
- **Entry point:** `genesysmod(; elmod_daystep, elmod_hourstep, solver,
  DNLPsolver, ...)` in `src/genesysmod_main.jl`. `genesysmod_build_model(...)`
  builds the model without solving.
- **Inputs:** `RegularParameters_<scenario>.xlsx` + `Timeseries_<scenario>.xlsx` in
  `inputdir`, or the CSV output of the data pipeline (`<sheet>_<scenario>.csv`), read through
  `open_input` / `read_table` (`genesysmod_input.jl`).

## Architecture (`src/`)

- `genesysmod_main.jl` — entry points + run pipeline (build → solve → results);
  prints a build/solve/results time breakdown.
- `genesysmod_input.jl` — input sources (`XLSXInput`, `CSVInput`): `open_input`,
  `read_table`, `has_table`.
- `genesysmod_dataload.jl` — reads the input data; `make_mapping`, `read_sets`.
- `genesysmod_dec.jl` — JuMP variable declarations.
- `genesysmod_equ.jl` — constraint generation: the ordered list of the blocks in
  `equations/*.jl` (`add_*!(ctx, d, cs)`). Prints per-section timings (`Cstr: ...`).
- `equations/derived.jl`, `equations/conditions.jl` — conditions and subsets that several
  blocks test, computed once per build: `d.TechAvailable`, `d.TechVintages`,
  `d.StorageVintages`, `cs.CapAllowed` (the capacity snapshot after CA1/CA2) and the
  `SubsetCache` accessors (`techs_producing`, `producing_tagged`, `fuels_tagged`, ...). Use them
  instead of writing the expression out again; `test/test_conditions.jl` checks each one against
  the expression it replaced. Keep distinct conditions distinct (`AF < 1`, `== 0` vs `!(> 0)`,
  `TechnologyToStorage > 0` vs `!= 0`).
- `genesysmod_bounds.jl`, `genesysmod_settings.jl` — bounds and run settings.
- `genesysmod_variable_parameter.jl`, `genesysmod_results.jl`,
  `genesysmod_results_raw.jl` — post-solve result processing.
- `genesysmod_db.jl` — DuckDB result + input-data databases (writers, `Scenario`
  keying, handle release/retry).
- `genesysmod_errorcheck.jl` — input-data validation (port of
  `genesysmod_errorcheck.gms`).
- `projects/genesysmod_scenariodata_<name>.jl` — optional project scenario overlays
  (module `ScenarioData<Name>`), selected with `project_scenario` and applied after the
  region scenario data. None ship at the moment: scenario data lives in the input data.
- `datastructures.jl` — `Sets`, `Parameters`, `Variables`, `Maps`, `Settings`,
  `Variable_Parameters` structs.
- `utils.jl` — `create_daa` (builds parameter `DenseAxisArray`s),
  `convert_jump_container_to_df`.

## Outputs, databases & input checks

- **Result CSVs** are written when `switch_processed_results = 1`. Processed
  outputs are rounded to 4 digits (GAMS parity).
- **DuckDB database** (`switch_results_db = 1`): one file, `genesysmod_db.duckdb`
  in `resultdir` (results + input data merged) — processed tables (`output_*`),
  raw variables (`raw_*`), `Variable_Parameters` intermediates (`varpar_*`) and
  selected duals (`duals_*`). Every table carries a `Scenario` column
  (= `extr_str_results`): re-running a scenario first purges its rows from every
  table, a new scenario name appends. Independent of the CSV switch.
- **Run configuration** is recorded with the results: every `Switch` field is
  written to an `output_switches` table/CSV, and every run writes
  `switches_<region>_<pathway>_<scenario>_<extr_str>.toml` (`write_switches`, `src/switch.jl`).
  `read_switches` reads any of them back into a `Switch`; `genesysmod(switch; solver)` runs it.
- **Direct mode** (`direct_mode = true` on `genesysmod` / `genesysmod_dispatch`, `optimizer` on the
  build functions): the model is built straight into the solver with `direct_model`, which saves
  the Julia copy of the model (about 1.5–2 GiB at nthhour 488). Off by default; tests and the parity
  suite use the default mode. The results read the EB2/EB3 duals from rows kept at build time
  (`keep_row!`, `row_by_name` in `genesysmod_results_raw.jl`), never by scanning constraint names:
  in direct mode every name read is a call into the solver.
- **Switch construction:** `Switch(; ...)` (defaults in `SWITCH_DEFAULTS`, equal to those of
  `genesysmod`; a test checks it). The entry points build their Switch with it; model options
  can be given as types (`OPTION_KEYWORDS`, `legacy_switches`), `model_options` derives them.
- **Input-data dump**: `switch_test_data_load = 1` dumps the fully processed
  input parameters into the same file as `input_*` tables (one per parameter
  and per set, real dimension names, `Params.Tags` included) and stops before
  the solve; `switch_dump_input_data = 1` writes the same dump and continues.
- Raw dumps and DB tables use **real dimension names** (Region, Technology, Fuel,
  Year, …), not `x1..xN`.
- DB handles are released at run end (`release_dbs()`, exported); a write blocked
  by an external reader holding the file is queued and flushed via
  `retry_db_writes()` (exported) rather than crashing the run.
- **Input-data checks** (`genesysmod_errorcheck.jl`, run after bounds /
  scenario data): `switch_errorcheck` — `0` skip, `1` report-only, `2` (default)
  abort on hard checks. Full offender lists go to `Errorcheck_<nthhour>_<date>.txt`.

## Conventions & gotchas

- `𝓨` (`Sets.Year`) must be **sorted ascending** — intertemporal logic uses
  positional `𝓨[i-1]` / `𝓨[i+1]`. `read_sets` sorts it.
- Input parameters are used as they are read: no value is inherited from the
  `data_base_region` or from `World` (the data pipeline fills the regions, and GAMS
  reads the files the same way). An explicit 0 in the data stays 0.
- `Vars.RateOfActivity` is a **`SparseAxisArray`** declared over
  `(t,m) ∈ Maps.Set_Tech_MO`. Index only valid `(t,m)` pairs — iterate
  `m ∈ Maps.Tech_MO[t]`, never all modes — or you get a `KeyError`.
- `Variable_Parameters.RateOfProductionByTechnologyByMode` /
  `RateOfUseByTechnologyByMode` are sparse `Dict`s keyed `(y,l,t,m,f,r)`;
  read with `get(d, key, 0.0)`.
- Year-keyed settings (`PhaseIn` / `PhaseOut` in `genesysmod_settings.jl`) are
  interpolated to every modelled year via `_fill_year_dict`, so the model runs
  at any time resolution.
- Code uses Unicode set aliases: `𝓨` year, `𝓡` region, `𝓣` technology,
  `𝓕` fuel, `𝓜` mode, `𝓛` timeslice, `𝓢` storage, `𝓔` emission. 2-space indent
  inside functions.
- `switch_endogenous_specifieddemandforecasting` (default 1) forecasts later-year
  demand from the base year via `SpecifiedDemandDevelopment`; set 0 to use the
  per-year values in `Par_SpecifiedAnnualDemand` directly.

## Performance

- The build and results phases have been optimized; `optimize!` (the solver)
  dominates total runtime. Micro-optimizing build/results has diminishing
  returns — solve time needs model-size reduction or solver tuning.
- The storage constraint block in `genesysmod_equ.jl` is the largest single
  constraint contributor and is the next structural target.

## Reference implementation (GAMS)

This package is a port of the original GAMS model in the separate
**`GENeSYS_MOD.gms`** repository.

- `genesysmod_equ.jl` mirrors `genesysmod_equ.gms`; constraint names match.
  GAMS `$` conditions map to Julia `if` / guarded loops (`not X` → `== 0`);
  parameter index order must match exactly.
- Scenario data belongs in GENeSYS_MOD.data, not in model code. What the Europe
  scenario file and the Man0EUvRE overlay used to set is now read from the data
  (`Par_CurtailmentCostFactor`, `Par_TotalAnnualMax/MinProduction`,
  `Par_MaxProductionShareOfDemand`, `Par_PeakingMarginAdd`, `Par_StorageMin/MaxDuration`,
  `Par_TradeCapConvergenceYear`, `Par_CapacityLockExemption`; these sheets are required,
  see `SCENARIO_DATA_SHEETS`) and turned into generic constraints (AAC4-AAC6, S8/S9, TrC8),
  built for the investment model only. The 2025 historic-capacity lock is the switch
  `historic_capacity_lock_year` (`historic_capacity_lock!` in `genesysmod_bounds.jl`), a
  `NewCapacity` upper bound (GAMS `.up`).
- The general bounds overwrite some data after reading it: with `switch_ccs = 1` the
  AvailabilityFactor of every CCS technology (DAC included) comes from the CCS rule, and a
  `TotalAnnualMaxCapacity` of 0 means "no limit" for fossil, CHP, transport and import
  technologies. To switch such a technology off in the data, use `Par_AnnualMaxNewCapacity`
  = 0 (with no residual capacity).
- `src/projects/*.jl` (none ship now) would mirror `projects/*.gms`, selected with
  `project_scenario`.

## Input data

The input Excel files are generated from the separate **`GENeSYS_MOD.data`**
repository: per-parameter CSVs → combined Excel via the Python tools in
`Conversion Script/`. That data repo is not part of this repository.
