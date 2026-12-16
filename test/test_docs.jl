# The manual page docs/src/manual/switches.md documents every keyword of the entry points with its
# default. Julia cannot report the default of a keyword argument, so these tests read the defaults
# from the source of the functions and compare them with the tables of the page. A new or changed
# keyword fails here until the page describes it.

const SWITCHES_PAGE = joinpath(pkgdir(GENeSYSMOD), "docs", "src", "manual", "switches.md")

# the `function fname(; ...)` expression in `ex`, or nothing
function find_function(ex, fname)
    ex isa Expr || return nothing
    if ex.head == :function && ex.args[1] isa Expr && ex.args[1].head == :call &&
       ex.args[1].args[1] == fname
        return ex
    end
    for a in ex.args
        found = find_function(a, fname)
        found === nothing || return found
    end
    return nothing
end

# keyword => default as it is written in the source (nothing for a required keyword)
function keyword_defaults(file, fname)
    ex = find_function(Meta.parseall(read(joinpath(pkgdir(GENeSYSMOD), "src", file), String)), fname)
    ex === nothing && error("function $(fname) not found in $(file)")
    params = ex.args[1].args[2]
    params.head == :parameters || error("$(fname) has no keyword arguments")
    kw = Dict{Symbol,Union{Nothing,String}}()
    for p in params.args
        if p isa Symbol
            kw[p] = nothing
        else
            name, default = p.args
            kw[name] = default isa String ? repr(default) : string(default)
        end
    end
    return kw
end

# keyword => default of the tables of the page, separately for the section "Dispatch keywords"
function documented_keywords(page)
    general = Dict{Symbol,Union{Nothing,String}}()
    dispatch = Dict{Symbol,Union{Nothing,String}}()
    duplicates = Symbol[]
    section = ""
    for line in eachline(page)
        startswith(line, "## ") && (section = strip(line[4:end]))
        m = match(r"^\| `(\w+)` \| (required|`(.+?)`) \| ", line)
        m === nothing && continue
        table = section == "Dispatch keywords" ? dispatch : general
        name = Symbol(m.captures[1])
        haskey(table, name) && push!(duplicates, name)
        table[name] = m.captures[2] == "required" ? nothing : m.captures[3]
    end
    return general, dispatch, duplicates
end

# the names in backticks of the paragraph of the page that starts with `start`
function names_in_paragraph(page, start)
    paragraphs = split(read(page, String), r"\n\s*\n")
    i = findfirst(p -> startswith(p, start), paragraphs)
    i === nothing && error("no paragraph starting with $(start) in $(page)")
    return Set(Symbol(m.captures[1]) for m in eachmatch(r"`(\w+)`", paragraphs[i]))
end

@testset "Switches page" begin
    general, dispatch, duplicates = documented_keywords(SWITCHES_PAGE)
    @test isempty(duplicates)

    @testset "genesysmod" begin
        kw = keyword_defaults("genesysmod_main.jl", :genesysmod)
        @test isempty(setdiff(keys(kw), keys(general)))   # undocumented keywords
        @test isempty(setdiff(keys(general), keys(kw)))   # documented keywords that do not exist
        for (k, v) in kw
            haskey(general, k) && @test general[k] == v
        end
    end

    @testset "genesysmod_dispatch" begin
        kw = keyword_defaults("genesysmod_dispatch.jl", :genesysmod_dispatch)
        @test isempty(setdiff(keys(dispatch), keys(kw)))
        for (k, v) in kw
            @test get(dispatch, k, get(general, k, "undocumented")) == v
        end
        not_taken = setdiff(keys(general), keys(kw))
        @test not_taken == setdiff(names_in_paragraph(SWITCHES_PAGE, "`genesysmod_dispatch` does not take"),
                                   [:genesysmod_dispatch])
    end

    @testset "genesysmod_build_model" begin
        kw = keyword_defaults("genesysmod_main.jl", :genesysmod_build_model)
        not_taken = setdiff(keys(general), keys(kw))
        @test isempty(setdiff(keys(kw), keys(general)))
        @test not_taken == intersect(names_in_paragraph(SWITCHES_PAGE, "[`genesysmod_build_model`](@ref)"),
                                     keys(general))
        for (k, v) in kw
            k == :solver ? (@test v == "nothing") : (@test general[k] == v)
        end
    end

    @testset "Switch fields" begin
        # every field of a run's Switch is a documented keyword (StartYear is the keyword year)
        fields = Set(fieldnames(GENeSYSMOD.Switch))
        @test isempty(setdiff(fields, union(keys(general), keys(dispatch), [:StartYear])))
    end
end
