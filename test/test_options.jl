# Translation of the legacy integer switches into option types (model_options), and dispatch
# hygiene of the constraint blocks: every option type has a method, no ambiguities.

using Test
using GENeSYSMOD
using InteractiveUtils: subtypes
const G = GENeSYSMOD

# the legacy fields model_options reads, with the package defaults
legacy(; kw...) = merge((switch_ramping=0, switch_investLimit=1, switch_ccs=1,
    switch_weighted_emissions=1,
    switch_intertemporal=0, switch_hydrogen_blending_share=Float16(1), switch_base_year_bounds=1,
    switch_base_year_bounds_debugging=0, switch_peaking_capacity=1, set_peaking_slack=1.0,
    set_peaking_minrun_share=0.15, set_peaking_res_cf=0.5, set_peaking_min_thermal=0.25,
    set_peaking_startyear=Int16(2030), switch_peaking_with_storages=1, switch_peaking_with_trade=1,
    switch_peaking_minrun=0, switch_reserve=0, switch_employment_calculation=0,
    switch_endogenous_employment=0, employment_data_file=""), (; kw...))
opts(; kw...) = G.model_options(legacy(; kw...))

@testset "model options" begin
    @testset "legacy translation" begin
        o = opts()
        @test o.ramping isa G.NoRamping && o.invest_limit isa G.InvestLimit && o.reserve isa G.NoReserve
        @test o.ccs isa G.WithCCS
        @test o.emissions isa G.WeightedEmissions && o.activity isa G.PerTimesliceActivity
        @test o.base_year_bounds isa G.BaseYearBounds && o.employment isa G.NoEmployment
        @test o.peaking isa G.Peaking && o.peaking.with_storages && o.peaking.with_trade && !o.peaking.minrun

        # only 1 means on: any other legacy value is off, as in the old `== 1` checks
        for v in (0, 2, -1)
            o = opts(switch_ramping=v, switch_investLimit=v, switch_ccs=v, switch_weighted_emissions=v,
                switch_intertemporal=v, switch_reserve=v, switch_peaking_capacity=v)
            @test o.ramping isa G.NoRamping && o.invest_limit isa G.NoInvestLimit && o.ccs isa G.NoCCS
            @test o.emissions isa G.UnweightedEmissions && o.activity isa G.PerTimesliceActivity
            @test o.reserve isa G.NoReserve && o.peaking isa G.NoPeaking
        end
        o = opts(switch_ramping=1, switch_intertemporal=1, switch_reserve=1, switch_weighted_emissions=1)
        @test o.ramping isa G.Ramping && o.activity isa G.IntertemporalActivity && o.reserve isa G.ReserveMargin

        # H2 blending: three modes, plus no accounting for any other value; the share keeps its type
        @test opts(switch_hydrogen_blending_share=Float16(0)).h2_blending isa G.NoBlending
        @test opts(switch_hydrogen_blending_share=Float16(1)).h2_blending isa G.FullBlending
        p = opts(switch_hydrogen_blending_share=Float16(0.37)).h2_blending
        @test p isa G.PartialBlending{Float16} && p.share === Float16(0.37)
        @test opts(switch_hydrogen_blending_share=Float16(2)).h2_blending isa G.NoPipelineAccounting
        @test opts(switch_hydrogen_blending_share=Float16(-0.5)).h2_blending isa G.NoPipelineAccounting

        # base-year bounds: four states of the two legacy flags
        @test opts(switch_base_year_bounds=0, switch_base_year_bounds_debugging=0).base_year_bounds isa G.NoBaseYearBounds
        @test opts(switch_base_year_bounds=1, switch_base_year_bounds_debugging=0).base_year_bounds isa G.BaseYearBounds
        @test opts(switch_base_year_bounds=1, switch_base_year_bounds_debugging=1).base_year_bounds isa G.SoftBaseYearBounds
        @test opts(switch_base_year_bounds=0, switch_base_year_bounds_debugging=1).base_year_bounds isa G.DebugSlackOnly

        # peaking sub-flags and values keep the legacy values and types
        o = opts(switch_peaking_with_storages=0, switch_peaking_with_trade=0, switch_peaking_minrun=1,
            set_peaking_minrun_share=Float16(0.17))
        @test !o.peaking.with_storages && !o.peaking.with_trade && o.peaking.minrun
        @test o.peaking.minrun_share === Float16(0.17)

        # employment
        o = opts(switch_endogenous_employment=1, employment_data_file="emp")
        @test o.employment isa G.Employment && o.employment.endogenous && o.employment.file == "emp"
    end

    @testset "dispatch hygiene" begin
        concrete(T) = isabstracttype(T) ? reduce(vcat, concrete.(subtypes(T)); init=Type[]) : [T]
        ctx = G.ModelContext
        for (f, T) in [(G.add_ramping!, G.AbstractRamping), (G.add_peaking!, G.AbstractPeaking),
                       (G.add_base_year_bounds!, G.AbstractBaseYearBounds)]
            for S in concrete(T)
                @test hasmethod(f, Tuple{S, ctx, Any, Any})
            end
        end
        for S in concrete(G.AbstractActivityFormulation)
            @test hasmethod(G.add_activity_capacity_link!, Tuple{S, ctx, Any, Any})
        end
        for S in concrete(G.AbstractEmissionAccounting)
            @test hasmethod(G.add_model_period_emissions!, Tuple{S, ctx})
        end
        for S in concrete(G.AbstractH2Blending)
            @test hasmethod(G.add_pipeline_row!, Tuple{S, Vararg{Any, 8}})
        end
        for D in concrete(G.AbstractDispatchType)
            for S in concrete(G.AbstractReserve)
                @test hasmethod(G.add_reserve_margin!, Tuple{D, S, ctx, Any, Any})
            end
            for S in concrete(G.AbstractInvestLimit)
                @test hasmethod(G.add_investment_limits!, Tuple{D, S, ctx, Any})
            end
            for S in concrete(G.AbstractCCSOption)
                @test hasmethod(G.add_ccs_limits!, Tuple{D, S, ctx, Any})
            end
        end
        # blocks and terms selected by the dispatch type alone
        for D in concrete(G.AbstractDispatchType)
            @test hasmethod(G.add_group_capacity_limits!, Tuple{D, ctx})
            @test hasmethod(G.add_production_limits!, Tuple{D, ctx})
            @test hasmethod(G.add_trade_capacity_accumulation!, Tuple{D, ctx, Any})
            @test hasmethod(G.add_re_target_path!, Tuple{D, ctx, Any, Any, Any})
            @test hasmethod(G.add_storage_capacity_links!, Tuple{D, ctx, Any, Any, Any})
            @test hasmethod(G.add_modal_split!, Tuple{D, ctx, Any})
            @test hasmethod(G.declare_emission_slack!, Tuple{D, ctx})
            @test hasmethod(G.emission_slack_cost, Tuple{D, Any, Any, Any, Any})
            @test hasmethod(G.emission_slack, Tuple{D, Any, Any, Any, Any})
            @test hasmethod(G.trade_storage_ratio, Tuple{D, Vararg{Any, 5}})
            @test hasmethod(G.dh_period_share, Tuple{D, Vararg{Any, 5}})
        end
        # variable declarations, bounds and objective/constraint terms selected by an option
        for D in concrete(G.AbstractDispatchType), S in concrete(G.AbstractReserve)
            @test hasmethod(G.declare_reserve_variables, Tuple{D, S, Vararg{Any, 4}})
        end
        for D in concrete(G.AbstractDispatchType)
            @test hasmethod(G.fix_start_year_investments!, Tuple{D, Vararg{Any, 7}})
            @test hasmethod(G.reset_short_term_storage!, Tuple{D, Vararg{Any, 6}})
        end
        for S in concrete(G.AbstractPeaking); @test hasmethod(G.declare_peaking_variables, Tuple{S, Vararg{Any, 3}}); end
        for S in concrete(G.AbstractRamping)
            @test hasmethod(G.declare_ramping_variables, Tuple{S, Vararg{Any, 7}})
            @test hasmethod(G.ramping_bounds!, Tuple{S, Vararg{Any, 7}})
            @test hasmethod(G.ramping_cost, Tuple{S, Vararg{Any, 4}})
        end
        for S in concrete(G.AbstractActivityFormulation)
            @test hasmethod(G.declare_intertemporal_variables, Tuple{S, Vararg{Any, 5}})
        end
        for S in concrete(G.AbstractBaseYearBounds)
            @test hasmethod(G.declare_base_year_slack_variables, Tuple{S, Vararg{Any, 6}})
            @test hasmethod(G.base_year_slack_cost, Tuple{S, Vararg{Any, 4}})
        end
        for S in (G.BaseYearBounds, G.SoftBaseYearBounds)   # the bounds themselves exist only for these
            @test hasmethod(G.base_year_slack, Tuple{S, Vararg{Any, 5}})
        end
        for S in concrete(G.AbstractCCSOption); @test hasmethod(G.ccs_bounds!, Tuple{S, Vararg{Any, 7}}); end
        for S in concrete(G.AbstractEmployment); @test hasmethod(G.add_employment!, Tuple{S, ctx, Any, Any}); end
        amb = Test.detect_ambiguities(GENeSYSMOD; recursive=true)
        @test isempty(filter(a -> parentmodule(a[1]) === GENeSYSMOD || parentmodule(a[2]) === GENeSYSMOD, amb))
    end
end
