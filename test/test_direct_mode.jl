# direct_mode builds the model straight into the solver. It must be the same model as the default
# build, and the run must work with it: solve, and read the balance duals from the kept rows.
const G_direct = GENeSYSMOD

@testset "Direct mode" begin
    kw = (elmod_daystep = 80, elmod_hourstep = 4, DNLPsolver = Ipopt.Optimizer, threads=1,
        inputdir = joinpath(pkgdir(GENeSYSMOD),"test","TestData","Inputs"), resultdir = mktempdir(),
        data_file="RegularParameters_testdata", hourly_data_file = "Timeseries_testdata", model_region="europe",
        switch_base_year_bounds = 0, switch_peaking_capacity = 0, write_reduced_timeserie = 0)
    m0, case0 = genesysmod_build_model(; kw...)
    m1, case1 = genesysmod_build_model(; kw..., solver=HiGHS.Optimizer, direct_mode=true)

    @test !G_direct._is_direct(m0)
    @test G_direct._is_direct(m1) && JuMP.backend(m1) isa HiGHS.Optimizer
    @test_throws ArgumentError genesysmod_build_model(; kw..., direct_mode=true)   # needs the solver

    # the same model: counts per constraint type, objective, and a sample of rows term by term
    @test num_variables(m1) == num_variables(m0)
    @test Set(list_of_constraint_types(m1)) == Set(list_of_constraint_types(m0))
    for (F, S) in list_of_constraint_types(m0)
        @test num_constraints(m1, F, S) == num_constraints(m0, F, S)
    end
    @test case1["ConsideredDuals"] == case0["ConsideredDuals"]
    terms(f) = Dict(name(v) => c for (v, c) in f.terms if c != 0)
    @test terms(objective_function(m1)) == terms(objective_function(m0))
    sampled = 0; same = 0
    for (F, S) in list_of_constraint_types(m1)
        F == VariableRef && continue
        for (i, c1) in enumerate(all_constraints(m1, F, S))
            i % 25 == 0 || continue
            o1 = constraint_object(c1); o0 = constraint_object(constraint_by_name(m0, name(c1)))
            sampled += 1
            same += (o1.set == o0.set && terms(o1.func) == terms(o0.func) && o1.func.constant == o0.func.constant)
        end
    end
    @test sampled > 1000 && same == sampled

    # the run in direct mode: solve, and the duals of the balances come from the kept rows
    set_attribute(m1, "solver", "ipm"); set_attribute(m1, "run_crossover", "off"); set_silent(m1)
    optimize!(m1)
    @test termination_status(m1) == MOI.OPTIMAL
    kept = G_direct._kept_rows(m1, "EB2_EnergyBalanceEachTS")
    @test kept !== nothing && length(kept) == length(case1["ConsideredDuals"])
    @test all(first.(kept) .== case1["ConsideredDuals"])
    @test any(c -> dual(last(c)) != 0, kept)
end
