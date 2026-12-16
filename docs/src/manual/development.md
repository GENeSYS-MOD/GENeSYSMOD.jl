# Developing GENeSYSMOD.jl

This page is for working on the code of the model: changing equations, adding parameters or
switches, fixing bugs. Contributions go through pull requests on
[GitHub](https://github.com/GENeSYS-MOD/GENeSYSMOD.jl).

## Setup

Clone the repository and make your working environment use it instead of the registered
package:

```
git clone https://github.com/GENeSYS-MOD/GENeSYSMOD.jl.git
```

```julia
pkg> activate path/to/your/project
pkg> dev path/to/GENeSYSMOD.jl
pkg> add HiGHS Ipopt Revise
```

`dev` is done once, in the package manager; it does not belong in the run scripts. With
[Revise](https://timholy.github.io/Revise.jl/stable/) loaded before `using GENeSYSMOD`, changes to
the source are picked up without restarting Julia.

## Tests

```julia
pkg> activate path/to/GENeSYSMOD.jl
pkg> test
```

The tests (`test/runtests.jl`) check the documentation of the switches, run an investment model
and the four dispatch types on the test data in `test/TestData/Inputs` with HiGHS, and download
and process data with [`fetch_data_release`](@ref) and [`update_and_process_data`](@ref). The
last ones need network access and clone GENeSYS_MOD.data: set the environment variable
`GENESYSMOD_DATADIR` to an existing clone to reuse it. The CI runs the tests with HiGHS, so they
must not need a commercial solver.

`test/test_docs.jl` compares the keywords of [`genesysmod`](@ref),
[`genesysmod_build_model`](@ref) and [`genesysmod_dispatch`](@ref), with their defaults, with the
tables of the [Switches](@ref) page: a new keyword, a removed one or a changed default fails there
until the page is updated.

## Documentation

This site is built with [Documenter](https://documenter.juliadocs.org/stable/) from `docs/src`
and the docstrings of the package. To build it locally:

```
julia --project=docs -e 'using Pkg; Pkg.develop(path="."); Pkg.instantiate()'
julia --project=docs docs/make.jl
```

and open `docs/build/index.html`. The build fails on broken references (`[...](@ref)`) and on
docstrings that no page includes. The CI builds the site for every pull request and deploys it
from `main` (the `dev` version) and from the release tags (`stable`). The release notes page is
`NEWS.md`, copied at build time.

Model content shared with the GAMS version (sets, parameters, variables, equations, units)
belongs in the [GENeSYS-MOD documentation](https://genesysmod.readthedocs.io/en/latest/), from
the repository GENeSYS_MOD.readthedocs; this site documents the Julia package.

## Code layout

| File (`src/`) | Content |
|:---|:---|
| `GENeSYSMOD.jl` | the module: includes and exports |
| `genesysmod_main.jl` | the entry points `genesysmod` and `genesysmod_build_model`: build, solve, results |
| `datastructures.jl` | the types: `Switch`, `Sets`, `Parameters`, `Variables`, `Settings`, `Maps`, the dispatch and result types |
| `genesysmod_dataload.jl` | reading the parameter workbook: `read_sets`, `read_tags`, `read_params`, `make_mapping` |
| `genesysmod_timeseries_reduction.jl` | reading the time-series workbook and reducing it to timeslices |
| `genesysmod_dec.jl` | declaration of the variables |
| `genesysmod_settings.jl` | discount rates and other run settings |
| `genesysmod_bounds.jl` | bounds and the rules that overwrite parameters (CCS, capacity lock, ...) |
| `genesysmod_errorcheck.jl` | checks of the input data |
| `genesysmod_equ.jl` | the constraints and the objective |
| `genesysmod_variable_parameter.jl` | intermediate results computed after the solve |
| `genesysmod_results.jl`, `genesysmod_results_raw.jl`, `genesysmod_levelizedcosts.jl` | result tables and files |
| `genesysmod_db.jl` | the DuckDB database |
| `genesysmod_dispatch.jl` | the full-sector dispatch types |
| `genesysmod_dispatch_power.jl` | the power sector dispatch |
| `genesysmod_employment.jl` | the employment module (not functional, see [Switches](@ref)) |
| `fetch_inputdata.jl` | `fetch_data_release` and `update_and_process_data` |
| `utils.jl` | helpers, e.g. `create_daa`, which reads a parameter sheet |

A run of [`genesysmod_build_model`](@ref) goes through: `genesysmod_dataload` (sets, tags,
parameters, time-series reduction), `make_mapping`, `genesysmod_dec`, `genesysmod_settings`,
`genesysmod_bounds`, the optional scenario code, `genesysmod_errorcheck` and `genesysmod_equ`.
[`genesysmod`](@ref) then solves the model and writes the results.

## Conventions

- GENeSYSMOD.jl is a port of the GAMS model and the two are kept equivalent. The constraints have
  the names of their GAMS equations (`E7_ModelPeriodEmissionsAccounting|<indices>`), and a change
  of the formulation is made in both repositories.
- The indices of a parameter are in the same order as in GAMS and in the data.
- The sets have Unicode aliases in the code: `𝓨` years, `𝓡` regions, `𝓣` technologies, `𝓕`
  fuels, `𝓜` modes, `𝓛` timeslices, `𝓢` storages, `𝓔` emissions. `𝓨` is sorted: the
  intertemporal constraints use `𝓨[i-1]` and `𝓨[i+1]`.
- `RateOfActivity` is a sparse variable over the valid (technology, mode) pairs: loop over
  `m ∈ Maps.Tech_MO[t]`, not over all modes.
- Scenario data belong in the input data (GENeSYS_MOD.data), not in the model code.

## Adding a parameter

1. Add the parameter to the data: a CSV file in GENeSYS_MOD.data, so that the pipeline writes a
   sheet `Par_<Name>`, and its GAMS counterpart.
2. Read it in `read_params` (`genesysmod_dataload.jl`) with `create_daa`, or `create_daa_init`
   if its default is not 0, and add it to the `Parameters` type (`datastructures.jl`).
3. Use it in the constraints, and check it in `genesysmod_errorcheck.jl` if wrong values are
   likely.
4. Describe it in the parameters page of the
   [GENeSYS-MOD documentation](https://genesysmod.readthedocs.io/en/latest/mathematical_formulation/parameters.html),
   and in `NEWS.md`. If the model cannot run without it, the data release that brings it goes in
   `COMPATIBILITY.md` and in `LATEST_DATA_VERSION`.

## Adding a switch

1. Add the keyword with its default to [`genesysmod`](@ref) and [`genesysmod_build_model`](@ref),
   and to the dispatch entry points if it applies there, and the field to `Switch`, in the same
   position as in the constructor calls.
2. Describe it on the [Switches](@ref) page; `test/test_docs.jl` fails until then.
3. Add an entry to `NEWS.md`.

## Pull requests

The template of a pull request lists what to check: tests, `NEWS.md` (under "Unreleased"), the
version number for a release, the compatible versions of the data and the GAMS model in
`COMPATIBILITY.md` and the README, and the documentation, including the GENeSYS-MOD documentation
when sets, parameters or equations change. Releases follow the version in `Project.toml`: after
the version bump is merged, `@JuliaRegistrator register` on the merge commit registers the
version, and TagBot tags it.
