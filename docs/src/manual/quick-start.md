# Getting started

## Installation

1. Install Julia 1.12 or later, for example with [juliaup](https://julialang.org/downloads/).
   [Visual Studio Code](https://code.visualstudio.com/) with its Julia extension is a convenient
   editor, but any will do.
2. Create a folder for your runs, start Julia there, and add the package and two solvers to a
   new environment (type `]` to enter the package manager):

   ```julia
   pkg> activate .
   pkg> add GENeSYSMOD HiGHS Ipopt
   ```

   [HiGHS](https://highs.dev/) is an open-source LP solver. [Ipopt](https://coin-or.github.io/Ipopt/)
   solves the small nonlinear program of the time-series reduction.
3. The first `using GENeSYSMOD` takes a few minutes: besides compiling, it installs through
   CondaPkg the Python environment used to process the data (see [Input data](@ref)).

For models of real size, a commercial solver is much faster than HiGHS: add
[Gurobi.jl](https://github.com/jump-dev/Gurobi.jl) or [CPLEX.jl](https://github.com/jump-dev/CPLEX.jl)
and their licence, and pass `Gurobi.Optimizer` or `CPLEX.Optimizer` as `solver`.

## A first run

The package comes with a small test dataset (five European countries, nine model years). This
script runs it with one timeslice every 80 days and 4 hours, which is coarse but takes only a few
minutes:

```julia
using GENeSYSMOD, HiGHS, Ipopt

model, data = genesysmod(;
    solver = HiGHS.Optimizer,
    DNLPsolver = Ipopt.Optimizer,
    elmod_daystep = 80, elmod_hourstep = 4,
    inputdir = joinpath(pkgdir(GENeSYSMOD), "test", "TestData", "Inputs"),
    data_file = "RegularParameters_testdata",
    hourly_data_file = "Timeseries_testdata",
    resultdir = joinpath(pwd(), "Results"),
    model_region = "testdata",
    switch_base_year_bounds = 0,     # the test data are not calibrated to the statistics
    write_reduced_timeserie = 0,     # would write into inputdir, here the installed package
    switch_processed_results = 1)    # write the result tables as CSV
```

The run reads the two workbooks, reduces the hourly series to timeslices with Ipopt, builds the
linear program (the build steps are printed with their duration), checks the input data, solves
with HiGHS and writes the results. It ends with a breakdown of the time spent.

Then look at the results, in Julia:

```julia
using JuMP
termination_status(model)                              # OPTIMAL
objective_value(model)                                 # discounted total system cost
value.(model[:TotalCapacityAnnual])[2050, :, "DE"]     # capacities in Germany in 2050 (GW)
```

or in the folder `Results`, where `output_capacity_testdata_MinimalExample_globalLimit_inv_run.csv`
and the other `output_*` files hold the capacities, production, emissions, costs and trade (see
[Results](@ref)).

## Next steps

- Run the model on real data: [Input data](@ref) shows how to get the workbooks of a data release
  or build your own selection.
- Choose the time resolution and the options of the model: [Switches](@ref) lists every keyword.
- Compare runs and look at their results: [Example: comparing two runs](@ref) and
  [Results](@ref).
- Simulate the operation of the system hour by hour: [Dispatch runs](@ref).
- Change the model itself: [Developing GENeSYSMOD.jl](@ref).
