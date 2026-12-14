# The switches of a run: the keyword constructor (defaults, time resolution, model options as
# keywords), copies with changes, and the switch files and output_switches tables read back.

using Test
using GENeSYSMOD
const CSV = GENeSYSMOD.CSV   # a dependency of the package, not of the tests
const G = GENeSYSMOD

# a Switch in which every field differs from its default, so that a swapped or dropped field shows
distinctive() = Switch(; year=2020, model_region="europe", data_base_region="FR", data_file="RegularParameters_x",
    hourly_data_file="Timeseries_x", threads=7, emissionPathway="Trinity", emissionScenario="NECP",
    socialdiscountrate=0.031, inputdir="C:\\data\\in put\\", resultdir="C:/res/it's here",
    switch_infeasibility_tech=WithInfeasibilityTechs(), switch_investLimit=0, switch_ccs=0, switch_ramping=1,
    switch_weighted_emissions=0, set_symmetric_transmission=0.87, switch_hydrogen_blending_share=0.37,
    set_storagelevelstart_up=0.71, set_storagelevelstart_down=0.29, E2P_ratio_deviation_factor=2.3,
    switch_intertemporal=1, switch_base_year_bounds=0, switch_base_year_bounds_debugging=1,
    switch_peaking_capacity=0, set_peaking_slack=0.93, set_peaking_minrun_share=0.17, set_peaking_res_cf=0.47,
    set_peaking_min_thermal=0.23, set_peaking_startyear=2035, switch_peaking_with_storages=0,
    switch_peaking_with_trade=0, switch_peaking_minrun=1, switch_employment_calculation=1,
    switch_endogenous_employment=1, employment_data_file="emp \"q\".xlsx", switch_dispatch=TwoNodes("NO"),
    elmod_daystep=10, elmod_hourstep=2, elmod_starthour=3, elmod_dunkelflaute=1,
    switch_raw_results=TXTandCSV("raw"), switch_processed_results=1, write_reduced_timeserie=0,
    load_reduced_timeserie=1, switch_LCOE_calc=1, extr_str_results="inv", extr_str_dispatch="disp",
    switch_reserve=1, switch_errorcheck=1, switch_results_db=1, switch_endogenous_specifieddemandforecasting=0,
    project_scenario="man0euvre", historic_capacity_lock_year=2025)

# the keyword defaults declared in the source of a function (literals and constructor calls)
function declared_defaults(file, fname)
    found = Dict{Symbol,Any}[]
    walk(ex) = ex isa Expr && (foreach(walk, ex.args);
        if ex.head === :function && ex.args[1] isa Expr && ex.args[1].head === :call && ex.args[1].args[1] === fname &&
                length(ex.args[1].args) >= 2 && ex.args[1].args[2] isa Expr && ex.args[1].args[2].head === :parameters &&
                length(ex.args[1].args) == 2
            d = Dict{Symbol,Any}()
            for p in ex.args[1].args[2].args
                p isa Expr && p.head === :kw && (d[p.args[1]] = Core.eval(GENeSYSMOD, p.args[2]))
            end
            push!(found, d)
        end)
    walk(Meta.parseall(read(file, String)))
    length(found) == 1 || error("expected one keyword-only method $(fname) in $(file), found $(length(found))")
    return only(found)
end

@testset "switches" begin
    @testset "defaults are those of genesysmod" begin
        # one default per field, under the keyword name
        @test Set(keys(G.SWITCH_DEFAULTS)) == Set(G._kwname.(fieldnames(Switch)))
        src = joinpath(pkgdir(GENeSYSMOD), "src", "genesysmod_main.jl")
        for fname in (:genesysmod, :genesysmod_build_model)
            d = declared_defaults(src, fname)
            for (k, v) in pairs(G.SWITCH_DEFAULTS)
                haskey(d, k) || continue
                @test isequal(d[k], v) || (k, d[k], v)
            end
        end
        # what the investment build forces
        @test Switch(; elmod_nthhour=244).switch_dispatch isa G.NoDispatch
    end

    @testset "time resolution as genesysmod_build_model sets it" begin
        s = Switch(; elmod_daystep=10, elmod_hourstep=4)
        @test (s.elmod_nthhour, s.elmod_daystep, s.elmod_hourstep) == (244, 10, 4)
        s = Switch(; elmod_nthhour=122)
        @test (s.elmod_nthhour, s.elmod_daystep, s.elmod_hourstep) == (122, 5, 2)
        s = @test_logs (:warn, r"elmod_nthhour will be ignored") Switch(; elmod_nthhour=122, elmod_daystep=1, elmod_hourstep=0)
        @test (s.elmod_nthhour, s.elmod_daystep, s.elmod_hourstep) == (24, 1, 0)
        s = @test_logs (:warn, r"are 0") Switch()
        @test (s.elmod_nthhour, s.elmod_daystep, s.elmod_hourstep) == (0, 0, 0)
    end

    @testset "model options as keywords" begin
        base = (; elmod_nthhour=244)
        cases = [
            :ramping => [NoRamping(), Ramping()], :invest_limit => [NoInvestLimit(), InvestLimit()],
            :ccs => [NoCCS(), WithCCS()], :emissions => [UnweightedEmissions(), WeightedEmissions()],
            :activity => [PerTimesliceActivity(), IntertemporalActivity()],
            :h2_blending => [NoBlending(), PartialBlending(Float16(0.37)), FullBlending(), NoPipelineAccounting()],
            :base_year_bounds => [NoBaseYearBounds(), BaseYearBounds(), SoftBaseYearBounds(), G.DebugSlackOnly(1000.0)],
            :peaking => [NoPeaking(), Peaking(), Peaking(; slack=Float16(0.93), minrun_share=Float16(0.17),
                res_cf=Float16(0.47), min_thermal=Float16(0.23), startyear=2035, with_storages=false,
                with_trade=false, minrun=true)],
            :reserve => [NoReserve(), ReserveMargin()],
            :employment => [NoEmployment(), Employment("emp.xlsx"), Employment("e"; calculation=false, endogenous=true)],
        ]
        for (k, opts) in cases, o in opts
            s = Switch(; base..., k => o)
            got = getfield(model_options(s), k)
            # the option read back from the Switch is the one given (values at the Switch precision)
            @test typeof(got) == typeof(o)
            @test all(f -> isequal(getfield(got, f), convert(typeof(getfield(got, f)), getfield(o, f))), fieldnames(typeof(o)))
            # and the legacy switches are those legacy_switches gives
            for (f, v) in pairs(legacy_switches(o))
                @test isequal(getfield(s, f), convert(fieldtype(Switch, f), v))
            end
            # the same Switch as from the legacy keywords
            @test s == Switch(; base..., legacy_switches(o)...)
        end
        # the defaults of Peaking() are those of the legacy keywords
        @test Switch(; base..., peaking=Peaking()) == Switch(; base...)
    end

    @testset "invalid keywords are refused" begin
        @test_throws ArgumentError Switch(; ramping=Ramping(), switch_ramping=1)
        @test_throws ArgumentError Switch(; peaking=NoPeaking(), set_peaking_slack=0.5)
        @test_throws ArgumentError Switch(; employment=NoEmployment(), employment_data_file="x")
        @test_throws ArgumentError Switch(; ramping=NoCCS())
        @test_throws ArgumentError Switch(; switch_rampin=1)
        @test_throws ArgumentError Switch(; h2_blending=PartialBlending(1.5))
        @test_throws ArgumentError Switch(; h2_blending=PartialBlending(0))
        @test_throws ArgumentError Switch(; base_year_bounds=SoftBaseYearBounds(500.0))
        @test_throws ArgumentError Switch(; employment=Employment("e"; calculation=false))
    end

    @testset "copies with changes" begin
        s = distinctive()
        c = Switch(s; switch_ramping=0)
        @test c.switch_ramping == 0
        @test all(f -> f === :switch_ramping || isequal(G._switch_field(getfield(c, f)), G._switch_field(getfield(s, f))),
            fieldnames(Switch))
        @test Switch(s) == s
        # the result directory of a copy is its own (a dispatch run changes it in place)
        c.resultdir[] = "elsewhere"
        @test s.resultdir[] == "C:/res/it's here"
        # a new time resolution replaces the old one entirely
        c = Switch(s; elmod_nthhour=122)
        @test (c.elmod_nthhour, c.elmod_daystep, c.elmod_hourstep) == (122, 5, 2)
        c = Switch(s; ramping=NoRamping(), switch_dispatch=G.NoDispatch())
        @test c.switch_ramping == 0 && c.switch_dispatch isa G.NoDispatch
    end

    @testset "equality" begin
        @test distinctive() == distinctive() && hash(distinctive()) == hash(distinctive())
        @test distinctive() != Switch(distinctive(); threads=8)
        @test hash(distinctive()) != hash(Switch(distinctive(); threads=8))
    end

    dir = mktempdir()
    variants = [Switch(; elmod_nthhour=244), distinctive(),
        Switch(distinctive(); switch_dispatch=OneNodeSimple("DE"), switch_raw_results=CSVResult()),
        Switch(distinctive(); switch_dispatch=OneNodeStorage("FR"), switch_raw_results=TXTResult()),
        Switch(distinctive(); switch_dispatch=PowerSectorDispatch(co2_price=85.0, priceQuantityCurves="h2",
            priceQuantity_quantity=1.5, hydro_energy_budget=true), switch_raw_results=NoRawResult()),
        Switch(distinctive(); switch_dispatch=PowerSectorDispatch(), set_symmetric_transmission=0.1,
            socialdiscountrate=1/3, inputdir="ünïcødé\tdir")]

    @testset "switch files read back to the same Switch" begin
        for (i, s) in enumerate(variants)
            path = write_switches(joinpath(dir, "s$(i).toml"), s; comment="variant $(i)")
            r = @test_logs min_level=Base.CoreLogging.Warn read_switches(path)
            @test r == s
        end
        # the solver is not stored: it is given when reading
        s = Switch(; elmod_nthhour=244, DNLPsolver=String)
        path = write_switches(joinpath(dir, "solver.toml"), s)
        @test read_switches(path; DNLPsolver=String) == s
        @test read_switches(path).DNLPsolver === nothing
    end

    @testset "older or edited files" begin
        s = distinctive()
        lines = readlines(write_switches(joinpath(dir, "full.toml"), s))
        write(joinpath(dir, "old.toml"), join(filter(l -> !startswith(l, "historic_capacity_lock_year"), lines), "\n"))
        r = @test_logs (:warn, r"missing.*historic_capacity_lock_year") match_mode=:any read_switches(joinpath(dir, "old.toml"))
        @test r == Switch(s; historic_capacity_lock_year=0)
        write(joinpath(dir, "extra.toml"), join(vcat(lines, "switch_from_the_future = 3"), "\n"))
        r = @test_logs (:warn, r"unknown.*switch_from_the_future") match_mode=:any read_switches(joinpath(dir, "extra.toml"))
        @test r == s
    end

    @testset "output_switches tables read back" begin
        for (i, s) in enumerate(variants)
            path = joinpath(dir, "output_switches_$(i).csv")
            CSV.write(path, G.switches_table(s))
            @test read_switches(path) == s
        end
        # values written with the module name, as `string` gives them when the type is not exported
        df = G.switches_table(distinctive())
        df.Value[df.Switch .== "switch_dispatch"] .= "GENeSYSMOD.TwoNodes(\"NO\")"
        CSV.write(joinpath(dir, "qualified.csv"), df)
        @test read_switches(joinpath(dir, "qualified.csv")) == distinctive()
        # a dispatch run records its subfolder as result directory; reading gives the folder of the run
        s = Switch(distinctive(); switch_dispatch=OneNodeSimple("DE"), resultdir=joinpath("C:/res", "run"))
        df = G.switches_table(s)
        df.Value[df.Switch .== "resultdir"] .= joinpath("C:/res", "run", "OneNodeSimple(DE)")
        CSV.write(joinpath(dir, "dispatch.csv"), df)
        @test read_switches(joinpath(dir, "dispatch.csv")) == s
        # the results database
        db = joinpath(dir, "genesysmod_db.duckdb")
        con = G._db_connect(db)
        for (scn, s) in (("inv_run", distinctive()), ("other", variants[1]))
            G._db_write_scenario!(con, "output_switches", G._with_run_context(G.switches_table(s), s, scn), scn)
        end
        @test read_switches(db; scenario="inv_run") == distinctive()
        @test read_switches(db; scenario="other", model_region="minimal") == variants[1]
        @test_throws ArgumentError read_switches(db; scenario="nope")
        @test_throws ArgumentError read_switches(db)
        release_dbs()
    end

    @testset "only literal constructor calls are read" begin
        T = G.AbstractDispatchType
        @test G._parse_ctor("OneNodeSimple(\"DE\")", T) == OneNodeSimple("DE")
        @test G._parse_ctor("PowerSectorDispatch(nothing, \"none\", \"AT\", 0.0, \"export\", true, false, false, false, false)", T) ==
            PowerSectorDispatch()
        for bad in ("run(`echo x`)", "OneNodeSimple(rm(\"x\"))", "Base.rm(\"x\")", "Main.OneNodeSimple(\"DE\")",
                "NoRawResult()", "AbstractDispatchType()", "OneNodeSimple(\"DE\", \"FR\")", "OneNodeSimple",
                "OneNodeSimple(x=\"DE\")", "Switch()")
            @test_throws ArgumentError G._parse_ctor(bad, T)
        end
    end
end
