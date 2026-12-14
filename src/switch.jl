# The switches of a run (`Switch`): a keyword constructor with the defaults of `genesysmod`, the
# model options as keywords, and a file format to save the switches of a run and read them back.

"""
Defaults of the keywords of `Switch(; ...)`: those of `genesysmod` (an investment run). The
keywords are named as in `genesysmod`; only `year` differs from its field (`StartYear`).
The dispatch entry points have their own defaults for some of them.
"""
const SWITCH_DEFAULTS = (
    year = 2018,
    DNLPsolver = nothing,
    model_region = "minimal",
    data_base_region = "DE",
    data_file = "Data_Europe_openENTRANCE_technoFriendly_combined_v00_kl_21_03_2022_new",
    hourly_data_file = "Hourly_Data_Europe_v09_kl_23_02_2022",
    threads = 4,
    emissionPathway = "MinimalExample",
    emissionScenario = "globalLimit",
    socialdiscountrate = 0.05,
    inputdir = "Inputdata\\",
    resultdir = "Results\\",
    switch_infeasibility_tech = NoInfeasibilityTechs(),
    switch_investLimit = 1,
    switch_ccs = 1,
    switch_ramping = 0,
    switch_weighted_emissions = 1,
    set_symmetric_transmission = 0.9,
    switch_hydrogen_blending_share = 1,
    set_storagelevelstart_up = 0.75,
    set_storagelevelstart_down = 0.25,
    E2P_ratio_deviation_factor = 2,
    switch_intertemporal = 0,
    switch_base_year_bounds = 1,
    switch_base_year_bounds_debugging = 0,
    switch_peaking_capacity = 1,
    set_peaking_slack = 1.0,
    set_peaking_minrun_share = 0.15,
    set_peaking_res_cf = 0.5,
    set_peaking_min_thermal = 0.25,
    set_peaking_startyear = 2030,
    switch_peaking_with_storages = 1,
    switch_peaking_with_trade = 1,
    switch_peaking_minrun = 0,
    switch_employment_calculation = 0,
    switch_endogenous_employment = 0,
    employment_data_file = "",
    switch_dispatch = NoDispatch(),
    elmod_nthhour = 0,
    elmod_starthour = 8,
    elmod_dunkelflaute = 0,
    elmod_daystep = 0,
    elmod_hourstep = 0,
    switch_raw_results = NoRawResult(),
    switch_processed_results = 0,
    write_reduced_timeserie = 1,
    load_reduced_timeserie = 0,
    switch_LCOE_calc = 0,
    extr_str_results = "inv_run",
    extr_str_dispatch = "dispatch_run",
    switch_reserve = 0,
    switch_errorcheck = 2,
    switch_results_db = 0,
    switch_endogenous_specifieddemandforecasting = 1,
    project_scenario = "none",
    historic_capacity_lock_year = 0,
)

# keyword of a Switch field, and field of a keyword
_kwname(f::Symbol) = f === :StartYear ? :year : f
_fieldname(k::Symbol) = k === :year ? :StartYear : k

"""
The model options that `Switch(; ...)` takes as keywords, with the abstract type each must have
and the legacy switches each one sets. A keyword of this table and any of its legacy switches
cannot be given together.
"""
const OPTION_KEYWORDS = (
    ramping = (AbstractRamping, (:switch_ramping,)),
    invest_limit = (AbstractInvestLimit, (:switch_investLimit,)),
    ccs = (AbstractCCSOption, (:switch_ccs,)),
    emissions = (AbstractEmissionAccounting, (:switch_weighted_emissions,)),
    activity = (AbstractActivityFormulation, (:switch_intertemporal,)),
    h2_blending = (AbstractH2Blending, (:switch_hydrogen_blending_share,)),
    base_year_bounds = (AbstractBaseYearBounds, (:switch_base_year_bounds, :switch_base_year_bounds_debugging)),
    peaking = (AbstractPeaking, (:switch_peaking_capacity, :set_peaking_slack, :set_peaking_minrun_share,
        :set_peaking_res_cf, :set_peaking_min_thermal, :set_peaking_startyear, :switch_peaking_with_storages,
        :switch_peaking_with_trade, :switch_peaking_minrun)),
    reserve = (AbstractReserve, (:switch_reserve,)),
    employment = (AbstractEmployment, (:switch_employment_calculation, :switch_endogenous_employment,
        :employment_data_file)),
)

"""
    legacy_switches(option) -> NamedTuple

The legacy switches that represent a model option, the inverse of `model_options`:
`model_options(Switch(; legacy_switches(o)...))` gives back `o` (with the values stored at the
precision of the Switch fields, e.g. Float16 for the peaking settings).
"""
legacy_switches(::NoRamping) = (switch_ramping = 0,)
legacy_switches(::Ramping) = (switch_ramping = 1,)
legacy_switches(::NoInvestLimit) = (switch_investLimit = 0,)
legacy_switches(::InvestLimit) = (switch_investLimit = 1,)
legacy_switches(::NoCCS) = (switch_ccs = 0,)
legacy_switches(::WithCCS) = (switch_ccs = 1,)
legacy_switches(::UnweightedEmissions) = (switch_weighted_emissions = 0,)
legacy_switches(::WeightedEmissions) = (switch_weighted_emissions = 1,)
legacy_switches(::PerTimesliceActivity) = (switch_intertemporal = 0,)
legacy_switches(::IntertemporalActivity) = (switch_intertemporal = 1,)
legacy_switches(::NoBlending) = (switch_hydrogen_blending_share = 0,)
function legacy_switches(o::PartialBlending)
    0 < o.share < 1 || throw(ArgumentError("PartialBlending needs a share strictly between 0 and 1, got $(o.share)"))
    return (switch_hydrogen_blending_share = o.share,)
end
legacy_switches(::FullBlending) = (switch_hydrogen_blending_share = 1,)
# any value other than 0, 1 or a share in between: 2 is the value used for it
legacy_switches(::NoPipelineAccounting) = (switch_hydrogen_blending_share = 2,)
legacy_switches(::NoBaseYearBounds) = (switch_base_year_bounds = 0, switch_base_year_bounds_debugging = 0)
legacy_switches(::BaseYearBounds) = (switch_base_year_bounds = 1, switch_base_year_bounds_debugging = 0)
function _check_bigM(o)
    o.bigM == 1000 || throw(ArgumentError("$(nameof(typeof(o))) supports only bigM = 1000 (the value of the " *
        "legacy switches), got $(o.bigM)"))
end
legacy_switches(o::SoftBaseYearBounds) = (_check_bigM(o); (switch_base_year_bounds = 1, switch_base_year_bounds_debugging = 1))
legacy_switches(o::DebugSlackOnly) = (_check_bigM(o); (switch_base_year_bounds = 0, switch_base_year_bounds_debugging = 1))
legacy_switches(::NoPeaking) = (switch_peaking_capacity = 0,)
legacy_switches(o::Peaking) = (switch_peaking_capacity = 1, set_peaking_slack = o.slack,
    set_peaking_minrun_share = o.minrun_share, set_peaking_res_cf = o.res_cf, set_peaking_min_thermal = o.min_thermal,
    set_peaking_startyear = o.startyear, switch_peaking_with_storages = Int(o.with_storages),
    switch_peaking_with_trade = Int(o.with_trade), switch_peaking_minrun = Int(o.minrun))
legacy_switches(::NoReserve) = (switch_reserve = 0,)
legacy_switches(::ReserveMargin) = (switch_reserve = 1,)
legacy_switches(::NoEmployment) = (switch_employment_calculation = 0, switch_endogenous_employment = 0)
function legacy_switches(o::Employment)
    o.calculation || o.endogenous || throw(ArgumentError("Employment needs calculation or endogenous; use NoEmployment()"))
    return (switch_employment_calculation = Int(o.calculation), switch_endogenous_employment = Int(o.endogenous),
        employment_data_file = o.file)
end

"""
    Switch(; kwargs...)

The switches of a run, from keywords named as in `genesysmod` (defaults: `SWITCH_DEFAULTS`).
The time resolution is set as in `genesysmod`: either `elmod_nthhour`, or `elmod_daystep` and
`elmod_hourstep`.

The model options can be given as types instead of their legacy integer switches, e.g.
`Switch(; ramping=Ramping(), peaking=Peaking(; startyear=2035), h2_blending=PartialBlending(0.37))`;
see `OPTION_KEYWORDS` for the keywords. An option and one of its legacy switches cannot be given
together. `model_options(switch)` gives the options of a Switch.

    Switch(switch; kwargs...)

A copy of `switch` with the given keywords changed (the same keywords as above).

Use `genesysmod(switch; solver=...)` to run the model with a Switch, and `write_switches` /
`read_switches` to save it to a file and read it back.
"""
function Switch(; kwargs...)
    vals = Dict{Symbol,Any}(pairs(SWITCH_DEFAULTS))
    return _make_switch(vals, Dict{Symbol,Any}(kwargs); normalize_time=true)
end

function Switch(s::Switch; kwargs...)
    vals = _switch_kwargs(s)
    given = Dict{Symbol,Any}(kwargs)
    time_given = any(k -> haskey(given, k), (:elmod_nthhour, :elmod_daystep, :elmod_hourstep))
    if time_given   # the time resolution is set anew from the keywords given
        vals[:elmod_nthhour] = 0; vals[:elmod_daystep] = 0; vals[:elmod_hourstep] = 0
    end
    return _make_switch(vals, given; normalize_time=time_given)
end

# the field values of a Switch, keyed by keyword (the result directory as a String)
_switch_kwargs(s::Switch) = Dict{Symbol,Any}(_kwname(f) => (v = getfield(s, f); v isa Base.RefValue ? v[] : v)
    for f in fieldnames(Switch))

function _make_switch(vals::Dict{Symbol,Any}, given::Dict{Symbol,Any}; normalize_time::Bool)
    unknown = [k for k in keys(given) if !haskey(vals, k) && !haskey(OPTION_KEYWORDS, k)]
    isempty(unknown) || throw(ArgumentError("unknown Switch keyword(s): $(join(sort(string.(unknown)), ", "))"))
    for (k, (T, owned)) in pairs(OPTION_KEYWORDS)
        haskey(given, k) || continue
        clash = [f for f in owned if haskey(given, f)]
        isempty(clash) || throw(ArgumentError("give either `$(k)` or $(join(string.("`", clash, "`"), ", ")), not both"))
        opt = given[k]
        opt isa T || throw(ArgumentError("`$(k)` must be a $(T), got $(repr(opt))"))
        for (f, v) in pairs(legacy_switches(opt))
            vals[f] = v
        end
    end
    for (k, v) in given
        haskey(OPTION_KEYWORDS, k) || (vals[k] = v)
    end
    if normalize_time
        vals[:elmod_nthhour], vals[:elmod_daystep], vals[:elmod_hourstep] =
            _time_steps(vals[:elmod_nthhour], vals[:elmod_daystep], vals[:elmod_hourstep])
    end
    return _switch_from_kwargs(vals)
end

# the positional constructor, in field order; it converts each value to the field type
_switch_from_kwargs(vals) = Switch((vals[_kwname(f)] for f in fieldnames(Switch))...)

# the time resolution as genesysmod_build_model has always set it, warnings included
function _time_steps(elmod_nthhour, elmod_daystep, elmod_hourstep)
    if elmod_nthhour != 0 && (elmod_daystep !=0 || elmod_hourstep !=0)
        @warn "Both elmod_nthhour and elmod_daystep/elmod_hourstep are defined.
         elmod_nthhour will be ignored. To use it, change elmod_daystep/elmod_hourstep to 0"
    elseif elmod_nthhour == 0 && elmod_daystep ==0 && elmod_hourstep ==0
        @warn "Both elmod_nthhour and elmod_daystep/elmod_hourstep are 0.
         Set a value to at least one of them."
    elseif elmod_nthhour != 0 && elmod_daystep ==0 && elmod_hourstep ==0
        elmod_daystep = elmod_nthhour ÷ 24
        elmod_hourstep = elmod_nthhour % 24
    elseif elmod_nthhour == 0
        elmod_nthhour = elmod_daystep*24 + elmod_hourstep
    end
    elmod_nthhour = Int(elmod_daystep * 24 + elmod_hourstep)
    return elmod_nthhour, elmod_daystep, elmod_hourstep
end

# Switch values compare by content (the result directory by its path), so that a Switch read
# back from a file equals the one written.
_switch_field(v::Base.RefValue) = v[]
_switch_field(v) = v
Base.:(==)(a::Switch, b::Switch) =
    all(f -> isequal(_switch_field(getfield(a, f)), _switch_field(getfield(b, f))), fieldnames(Switch))
Base.hash(s::Switch, h::UInt) =
    foldl((h, f) -> hash(_switch_field(getfield(s, f)), h), fieldnames(Switch); init=hash(:GENeSYSMODSwitch, h))

# ---------------------------------------------------------------------------------------------
# Switch files
# ---------------------------------------------------------------------------------------------

# a value of an option-like field as the call that constructs it, e.g. OneNodeSimple("DE")
_ctor_string(x) = string(nameof(typeof(x)), "(", join((repr(getfield(x, f)) for f in fieldnames(typeof(x))), ", "), ")")

function _toml_string(s::AbstractString)
    if !occursin('\'', s) && !any(c -> iscntrl(c), s)
        return "'" * s * "'"      # literal string: no escapes, so Windows paths stay readable
    end
    io = IOBuffer()
    print(io, '"')
    for c in s
        if c == '"' || c == '\\'
            print(io, '\\', c)
        elseif iscntrl(c)
            print(io, "\\u", string(UInt32(c); base=16, pad=4))
        else
            print(io, c)
        end
    end
    print(io, '"')
    return String(take!(io))
end

function _toml_value(f::Symbol, v)
    f === :DNLPsolver && return _toml_string(string(v))
    v isa Base.RefValue && return _toml_string(string(v[]))
    v isa AbstractString && return _toml_string(v)
    v isa Bool && return string(v)
    v isa Integer && return string(Int(v))
    if v isa AbstractFloat
        isfinite(v) || throw(ArgumentError("switch $(f) = $(v) cannot be written"))
        s = string(v)             # the shortest representation that reads back to the same value
        return occursin(r"[.eE]", s) ? s : s * ".0"
    end
    return _toml_string(_ctor_string(v))
end

"""
    write_switches(path, switch; comment="") -> path

Write the switches of a run to a TOML file, one line `field = value` per field of `Switch`, in
field order. `read_switches(path)` reads it back to an equal Switch. Values that are types
(dispatch type, infeasibility techs, raw result format) are written as the call that constructs
them, e.g. `switch_dispatch = 'OneNodeSimple("DE")'`. The NLP solver is written for information
only; it is not read back. `genesysmod` and `genesysmod_dispatch` write this file into the result
directory at the start of each run.
"""
function write_switches(path::AbstractString, s::Switch; comment::AbstractString="")
    open(path, "w") do io
        println(io, "# Switches of a GENeSYS-MOD run, written by GENeSYSMOD.jl $(pkgversion(GENeSYSMOD)) on ",
            Dates.format(Dates.now(), "yyyy-mm-dd HH:MM:SS"), ".")
        println(io, "# Read back with GENeSYSMOD.read_switches(path). The DNLPsolver line is for information only.")
        for l in split(comment, '\n'; keepempty=false)
            println(io, "# ", l)
        end
        for f in fieldnames(Switch)
            println(io, f, " = ", _toml_value(f, getfield(s, f)))
        end
    end
    return path
end

"""
    switches_table(switch) -> DataFrame

The switches as the `output_switches` table of the results: one row per field, the value as a
string. `read_switches` reads this table back from the CSV file or the results database.
"""
function switches_table(s::Switch)
    df = DataFrame(Switch=String[], Value=String[])
    for fn in fieldnames(typeof(s))
        v = getfield(s, fn)
        push!(df, (string(fn), v isa Base.RefValue ? string(v[]) : string(v)))
    end
    return df
end

# the file name genesysmod writes the switches of a run to, next to the output_*.csv files
_switch_file(s::Switch, extr_str) = joinpath(s.resultdir[],
    "switches_$(s.model_region)_$(s.emissionPathway)_$(s.emissionScenario)_$(extr_str).toml")

# write the switches of a run into its result directory; a failure only warns
function _write_run_switches(s::Switch, extr_str)
    try
        isdir(s.resultdir[]) || mkpath(s.resultdir[])
        write_switches(_switch_file(s, extr_str), s)
    catch e
        @warn "Could not write the switch file of the run." exception=e
    end
    return
end

# Parse the call written for an option-like field (`_ctor_string`, or the `string` of the value in
# the output_switches table, which may carry the module name). Only a call of a concrete subtype
# of `T` defined in GENeSYSMOD with literal arguments is accepted; nothing is evaluated.
function _parse_ctor(str::AbstractString, ::Type{T}) where {T}
    ex = Meta.parse(str; raise=false)
    bad() = throw(ArgumentError("cannot read $(repr(str)) as a $(T)"))
    (ex isa Expr && ex.head === :call) || bad()
    name = ex.args[1]
    if name isa Expr && name.head === :. && name.args[1] === :GENeSYSMOD && name.args[2] isa QuoteNode
        name = name.args[2].value
    end
    (name isa Symbol && isdefined(GENeSYSMOD, name)) || bad()
    S = getfield(GENeSYSMOD, name)
    (S isa DataType && isconcretetype(S) && S <: T) || bad()
    args = Any[_parse_literal(a, str) for a in ex.args[2:end]]
    length(args) == fieldcount(S) || bad()
    return S(args...)
end

const _LITERAL_NUMBER_TYPES = (Float16=Float16, Float32=Float32, Float64=Float64, Int8=Int8, Int16=Int16,
    Int32=Int32, Int64=Int64)

function _parse_literal(a, str)
    (a isa Union{AbstractString,Number,Bool}) && return a
    a === :nothing && return nothing
    if a isa Expr && a.head === :call && length(a.args) == 2 && a.args[1] isa Symbol &&
            haskey(_LITERAL_NUMBER_TYPES, a.args[1]) && a.args[2] isa Number
        return _LITERAL_NUMBER_TYPES[a.args[1]](a.args[2])
    end
    throw(ArgumentError("cannot read $(repr(str)): only literal arguments are allowed"))
end

# one value of a switch file or output_switches table, converted for the field `f`
function _read_switch_value(f::Symbol, x)
    T = fieldtype(Switch, f)
    x === missing && (x = "")
    if T === Ref{String} || T === String
        x isa AbstractString || throw(ArgumentError("switch $(f): expected a string, got $(repr(x))"))
        return String(x)
    elseif T <: Integer
        x isa AbstractString && (x = parse(Int, strip(x)))
        (x isa Real && isinteger(x)) || throw(ArgumentError("switch $(f): expected an integer, got $(repr(x))"))
        return Int(x)
    elseif T <: AbstractFloat
        x isa AbstractString && (x = parse(Float64, strip(x)))
        x isa Real || throw(ArgumentError("switch $(f): expected a number, got $(repr(x))"))
        return x
    else
        x isa AbstractString || throw(ArgumentError("switch $(f): expected a string, got $(repr(x))"))
        return _parse_ctor(strip(x), T)
    end
end

"""
    read_switches(path; DNLPsolver=nothing, scenario=nothing, model_region=nothing, pathway_scenario=nothing) -> Switch

Read the switches of a run back into a Switch, from
- a switch file written by `write_switches` (`.toml`; every run writes one into its result
  directory),
- an `output_switches_*.csv` file of a run with processed results, or
- the results database `genesysmod_db.duckdb` (table `output_switches`): give the `scenario`
  (`extr_str_results` or `extr_str_dispatch` of the run), and `model_region` /
  `pathway_scenario` if several runs share that scenario name.

The NLP solver is not stored: give `DNLPsolver` if the run computes its reduced time series.
Fields missing from the source (older versions) get their default with a warning; unknown
entries are ignored with a warning. In the output_switches of a dispatch run, the result
directory is the dispatch subfolder; it is set back to the directory the run was given.
"""
function read_switches(path::AbstractString; DNLPsolver=nothing, scenario=nothing, model_region=nothing,
        pathway_scenario=nothing)
    ext = lowercase(splitext(path)[2])
    if ext == ".toml"
        entries = Dict{String,Any}(TOML.parsefile(path))
        from_table = false
    elseif ext == ".csv"
        df = CSV.read(path, DataFrame; types=String)
        entries = _entries_from_table(df, path)
        from_table = true
    elseif ext == ".duckdb"
        scenario === nothing && throw(ArgumentError("give the scenario to read from $(path)"))
        entries = _entries_from_db(path, scenario, model_region, pathway_scenario)
        from_table = true
    else
        throw(ArgumentError("read_switches reads .toml, .csv or .duckdb files, got $(path)"))
    end
    return _switch_from_entries(entries, path; DNLPsolver=DNLPsolver, from_table=from_table)
end

function _entries_from_table(df::DataFrame, source)
    (hasproperty(df, :Switch) && hasproperty(df, :Value)) ||
        throw(ArgumentError("$(source) has no Switch/Value columns"))
    entries = Dict{String,Any}()
    for (k, v) in zip(df.Switch, df.Value)
        k = String(k)
        haskey(entries, k) && throw(ArgumentError("$(source) holds switch $(k) more than once; " *
            "select one run (model_region / pathway_scenario)"))
        entries[k] = v === missing ? "" : String(v)
    end
    return entries
end

function _entries_from_db(path, scenario, model_region, pathway_scenario)
    isfile(path) || throw(ArgumentError("no database at $(path)"))
    con = _db_connect(path)
    _table_exists(con, "output_switches") || throw(ArgumentError("$(path) has no output_switches table"))
    q = "SELECT Switch, Value FROM output_switches WHERE Scenario = ?"
    params = Any[String(scenario)]
    model_region === nothing || (q *= " AND ModelRegion = ?"; push!(params, String(model_region)))
    pathway_scenario === nothing || (q *= " AND PathwayScenario = ?"; push!(params, String(pathway_scenario)))
    df = DataFrame(DBInterface.execute(con, q, params))
    isempty(df) && throw(ArgumentError("no switches of scenario $(repr(scenario)) in $(path)"))
    return _entries_from_table(df, path)
end

function _switch_from_entries(entries::Dict{String,Any}, source; DNLPsolver=nothing, from_table=false)
    fields = fieldnames(Switch)
    unknown = setdiff(keys(entries), string.(fields))
    isempty(unknown) || @warn "Ignoring unknown switch(es) in $(source): $(join(sort(collect(unknown)), ", "))"
    vals = Dict{Symbol,Any}()
    missing_fields = Symbol[]
    for f in fields
        k = _kwname(f)
        if f === :DNLPsolver
            vals[k] = DNLPsolver
        elseif haskey(entries, string(f))
            vals[k] = _read_switch_value(f, entries[string(f)])
        else
            push!(missing_fields, f)
            vals[k] = SWITCH_DEFAULTS[k]
        end
    end
    isempty(missing_fields) ||
        @warn "Switch(es) missing in $(source), set to their default: $(join(string.(missing_fields), ", "))"
    if from_table && !(vals[:switch_dispatch] isa NoDispatch)
        # a dispatch run writes its outputs into a subfolder named after the dispatch type and
        # records that folder; the run itself was given the folder above it
        d = vals[:switch_dispatch]
        sub = (replace(_ctor_string(d), '"' => ""), replace("GENeSYSMOD." * _ctor_string(d), '"' => ""),
            replace(string(d), '"' => ""))
        dir = rstrip(vals[:resultdir], ['/', '\\'])
        if basename(dir) in sub
            vals[:resultdir] = dirname(dir)
            @info "Result directory of the dispatch run set back to $(vals[:resultdir]) (the outputs were in its subfolder $(basename(dir)))."
        end
    end
    s = _switch_from_kwargs(vals)
    if DNLPsolver === nothing && s.load_reduced_timeserie != 1
        @info "No DNLPsolver given: give one to read_switches if the run computes its reduced time series."
    end
    return s
end
