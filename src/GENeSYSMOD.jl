"""
Main module for `GENeSYSMOD.jl`.

This module provides the means to run GENeSYS-MOD in julia. It is a translation of the
GAMS version of the model.
"""
module GENeSYSMOD

using DataFrames
using DuckDB
using DBInterface
using Dates
using JuMP
using XLSX
using CSV
using Statistics
using CondaPkg
using PythonCall
using LibGit2
using Downloads
using TOML

const DenseArray = JuMP.Containers.DenseAxisArray

const LATEST_DATA_VERSION = "v1.2.0"

include("datastructures.jl")
include("options.jl")
include("switch.jl")
include("genesysmod_input.jl")
include("utils.jl")
include("genesysmod_db.jl")
include("genesysmod_errorcheck.jl")
include("fetch_inputdata.jl")
include("genesysmod_main.jl")
include("genesysmod_dec.jl")
include("genesysmod_timeseries_reduction.jl")
include("genesysmod_dataload.jl")
include("genesysmod_settings.jl")
include("genesysmod_bounds.jl")
include("equations/context.jl")
include("equations/conditions.jl")
include("equations/objective.jl")
include("equations/derived.jl")
include("equations/capacity.jl")
include("equations/energy_balance.jl")
include("equations/trade.jl")
include("equations/accounting.jl")
include("equations/costs.jl")
include("equations/investment_limits.jl")
include("equations/limits.jl")
include("equations/policy.jl")
include("equations/emissions.jl")
include("equations/storage.jl")
include("equations/district_heating.jl")
include("equations/transport.jl")
include("equations/ramping.jl")
include("equations/base_year.jl")
include("equations/peaking.jl")
include("equations/employment.jl")
include("genesysmod_equ.jl")
include("genesysmod_employment.jl")
include("genesysmod_variable_parameter.jl")
include("genesysmod_results_raw.jl")
include("genesysmod_results.jl")
include("genesysmod_levelizedcosts.jl")
include("genesysmod_emissionintensity.jl")
include("genesysmod_dispatch.jl")
include("genesysmod_dispatch_power.jl")
# Optional scenario code: src/genesysmod_scenariodata_<model_region>.jl and project overlays in
# src/projects/ (none ship at the moment: the scenario data lives in GENeSYS_MOD.data).
include.(filter(f-> occursin(r".jl$",f) && occursin("scenariodata",f), readdir(joinpath(pkgdir(GENeSYSMOD,"src")))))
let projects = joinpath(pkgdir(GENeSYSMOD), "src", "projects")
    isdir(projects) && include.(joinpath.("projects", filter(f-> occursin(r".jl$",f) && occursin("scenariodata",f), readdir(projects))))
end

export genesysmod, genesysmod_dispatch
export genesysmod_build_model, genesysmod_build_model_dispatch
export NoInfeasibilityTechs, WithInfeasibilityTechs # for use with the switch infeasibility_techs
export OneNodeSimple, TwoNodes, OneNodeStorage, PowerSectorDispatch
export NoRawResult, CSVResult, TXTResult, TXTandCSV
export Switch, read_switches, write_switches, model_options, legacy_switches # the switches of a run
export NoRamping, Ramping, NoInvestLimit, InvestLimit, NoCCS, WithCCS # model options, for use with Switch
export UnweightedEmissions, WeightedEmissions, PerTimesliceActivity, IntertemporalActivity
export NoBlending, PartialBlending, FullBlending, NoPipelineAccounting
export NoBaseYearBounds, BaseYearBounds, SoftBaseYearBounds, DebugSlackOnly
export NoPeaking, Peaking, NoReserve, ReserveMargin, NoEmployment, Employment
export update_and_process_data, fetch_data_release
export release_dbs, retry_db_writes

end
