"""
Build the model without running it. For information about the switches, refer to the datastructure documentation.
"""
function genesysmod_build_model(;elmod_daystep, elmod_hourstep, solver=nothing, DNLPsolver, year=2018,
    model_region="minimal", data_base_region="DE",
    data_file="Data_Europe_openENTRANCE_technoFriendly_combined_v00_kl_21_03_2022_new",
    hourly_data_file = "Hourly_Data_Europe_v09_kl_23_02_2022",
    threads=4, emissionPathway="MinimalExample", emissionScenario="globalLimit",
    socialdiscountrate=0.05,  inputdir="Inputdata\\", resultdir="Results\\",
    switch_infeasibility_tech = NoInfeasibilityTechs(), switch_investLimit=1, switch_ccs=1,
    switch_ramping=0,switch_weighted_emissions=1,set_symmetric_transmission=0.9, switch_hydrogen_blending_share = 1,
    set_storagelevelstart_up = 0.75, set_storagelevelstart_down = 0.25, E2P_ratio_deviation_factor = 2,
    switch_intertemporal=0, switch_base_year_bounds = 1,switch_peaking_capacity = 1, set_peaking_slack =1.0,
    set_peaking_minrun_share =0.15, set_peaking_res_cf=0.5, set_peaking_min_thermal=0.25, set_peaking_startyear = 2030,
    switch_peaking_with_storages = 1, switch_peaking_with_trade = 1,switch_peaking_minrun = 0,
    switch_employment_calculation = 0, switch_endogenous_employment = 0,
    employment_data_file = "", elmod_nthhour = 0, elmod_starthour = 8,
    elmod_dunkelflaute = 0, switch_raw_results = NoRawResult(), switch_processed_results = 0, write_reduced_timeserie = 1, load_reduced_timeserie = 0, switch_LCOE_calc=0,
    switch_reserve=0,switch_base_year_bounds_debugging=0, switch_errorcheck=2, switch_results_db=0,
    switch_endogenous_specifieddemandforecasting=1,
    extr_str_results = "inv_run", extr_str_dispatch="dispatch_run",switch_iis=1,
    project_scenario="none", historic_capacity_lock_year=0, direct_mode=false)

    switch = Switch(; year=year, DNLPsolver=DNLPsolver, model_region=model_region,
        data_base_region=data_base_region, data_file=data_file, hourly_data_file=hourly_data_file,
        threads=threads, emissionPathway=emissionPathway, emissionScenario=emissionScenario,
        socialdiscountrate=socialdiscountrate, inputdir=inputdir, resultdir=resultdir,
        switch_infeasibility_tech=switch_infeasibility_tech, switch_investLimit=switch_investLimit,
        switch_ccs=switch_ccs, switch_ramping=switch_ramping, switch_weighted_emissions=switch_weighted_emissions,
        set_symmetric_transmission=set_symmetric_transmission,
        switch_hydrogen_blending_share=switch_hydrogen_blending_share,
        set_storagelevelstart_up=set_storagelevelstart_up, set_storagelevelstart_down=set_storagelevelstart_down,
        E2P_ratio_deviation_factor=E2P_ratio_deviation_factor, switch_intertemporal=switch_intertemporal,
        switch_base_year_bounds=switch_base_year_bounds,
        switch_base_year_bounds_debugging=switch_base_year_bounds_debugging,
        switch_peaking_capacity=switch_peaking_capacity, set_peaking_slack=set_peaking_slack,
        set_peaking_minrun_share=set_peaking_minrun_share, set_peaking_res_cf=set_peaking_res_cf,
        set_peaking_min_thermal=set_peaking_min_thermal, set_peaking_startyear=set_peaking_startyear,
        switch_peaking_with_storages=switch_peaking_with_storages, switch_peaking_with_trade=switch_peaking_with_trade,
        switch_peaking_minrun=switch_peaking_minrun, switch_employment_calculation=switch_employment_calculation,
        switch_endogenous_employment=switch_endogenous_employment, employment_data_file=employment_data_file,
        switch_dispatch=NoDispatch(), elmod_nthhour=elmod_nthhour, elmod_starthour=elmod_starthour,
        elmod_dunkelflaute=elmod_dunkelflaute, elmod_daystep=elmod_daystep, elmod_hourstep=elmod_hourstep,
        switch_raw_results=switch_raw_results, switch_processed_results=switch_processed_results,
        write_reduced_timeserie=write_reduced_timeserie, load_reduced_timeserie=load_reduced_timeserie,
        switch_LCOE_calc=switch_LCOE_calc, extr_str_results=extr_str_results, extr_str_dispatch=extr_str_dispatch,
        switch_reserve=switch_reserve, switch_errorcheck=switch_errorcheck, switch_results_db=switch_results_db,
        switch_endogenous_specifieddemandforecasting=switch_endogenous_specifieddemandforecasting,
        project_scenario=project_scenario, historic_capacity_lock_year=historic_capacity_lock_year)
    direct_mode && solver === nothing && throw(ArgumentError("direct_mode = true needs the solver"))
    return genesysmod_build_model(switch; optimizer = direct_mode ? solver : nothing)
end

"""
    genesysmod_build_model(switch::Switch; optimizer=nothing) -> (model, case)

Build the model of the investment run described by `switch` (see `Switch`, `read_switches`)
without solving it. With an `optimizer` (e.g. `CPLEX.Optimizer`) the model is built in JuMP's direct
mode, straight into an instance of that solver, with no copy of the model kept in Julia; see
`direct_mode` in `genesysmod`.
"""
function genesysmod_build_model(switch::Switch; optimizer=nothing)
    switch.switch_dispatch isa NoDispatch || throw(ArgumentError("this Switch is for a dispatch run " *
        "($(switch.switch_dispatch)); build it with genesysmod_build_model_dispatch"))
    model, Sets, Params, Emp_Sets, Maps, Vars, Settings, _tb = _build_inputs(switch; optimizer=optimizer)

    #
    # ####### Including Equations #############
    #

    considered_duals = genesysmod_equ(model,Sets,Params,Vars,Emp_Sets,Settings,switch,Maps)
    println("Build: equ : ", Dates.now()-_tb)

    return model, Dict("Sets" => Sets, "Params" => Params,
     "Switch" => switch, "Vars" => Vars, "Maps" => Maps, "Settings" => Settings, "ConsideredDuals" => considered_duals)
end

"""
    _new_model(optimizer)

An empty JuMP model: the default (Julia keeps the model and copies it into the solver at
`optimize!`) for `optimizer === nothing`, else JuMP's direct mode, in which every variable and
constraint goes straight into an instance of `optimizer` as it is created. Direct mode needs no
second copy of the model during the solve; the solver is fixed when the build starts, and every
query of the model (names, bounds) is a call into the solver.
"""
_new_model(optimizer) = optimizer === nothing ? JuMP.Model() : JuMP.direct_model(MOI.instantiate(optimizer))

# a model built in direct mode already has its solver
_is_direct(model) = !(JuMP.backend(model) isa MOI.Utilities.CachingOptimizer)

# The investment build up to the equations: data, variables, settings, bounds, scenario data and
# the input checks. Returns the time of its last step, from which the equations are timed.
function _build_inputs(switch::Switch; optimizer=nothing)
    if !isdir(switch.resultdir[])
        mkdir(switch.resultdir[])
    end

    model= _new_model(optimizer)

    #
    # ####### Load data from provided excel files and declarations #############
    #

    _tb = Dates.now()
    Sets, Params, Emp_Sets = genesysmod_dataload(switch);
    println("Build: dataload : ", Dates.now()-_tb); _tb = Dates.now()
    Maps = make_mapping(Sets,Params)
    println("Build: make_mapping : ", Dates.now()-_tb); _tb = Dates.now()
    Vars=genesysmod_dec(model,Sets,Params,switch,Maps)
    println("Build: dec : ", Dates.now()-_tb); _tb = Dates.now()
    #
    # ####### Settings for model run (Years, Regions, etc) #############
    #

    Settings=genesysmod_settings(Sets, Params, switch.socialdiscountrate)
    println("Build: settings : ", Dates.now()-_tb); _tb = Dates.now()

    #end
    #
    # ####### apply general model bounds #############
    #

    genesysmod_bounds(model,Sets,Params,Vars,Settings,switch,Maps)
    println("Build: bounds : ", Dates.now()-_tb); _tb = Dates.now()

    #
    # ####### optional scenario data for the model region #############
    # The scenario data now lives in the input data (GENeSYS_MOD.data); a region file
    # src/genesysmod_scenariodata_<model_region>.jl is still applied if one exists.
    #

    scn_file = "genesysmod_scenariodata_$(switch.model_region).jl"
    scn_path = joinpath(pkgdir(GENeSYSMOD),"src", scn_file)
    if isfile(scn_path)
        modname = Symbol("ScenarioData", uppercasefirst(switch.model_region))
        scenario_module = getfield(GENeSYSMOD, modname)
        scenario_module.genesysmod_scenariodata(model,Sets,Params,Maps,Vars,switch)
        println("Build: scenariodata : ", Dates.now()-_tb); _tb = Dates.now()
    end

    #
    # ####### load an optional project-specific scenario overlay #############
    #

    if switch.project_scenario != "none"
        prj_file = "genesysmod_scenariodata_$(switch.project_scenario).jl"
        prj_path = joinpath(pkgdir(GENeSYSMOD),"src","projects", prj_file)
        modname = Symbol("ScenarioData", uppercasefirst(switch.project_scenario))
        if !isfile(prj_path) || !isdefined(GENeSYSMOD, modname)
            error("project_scenario $(switch.project_scenario) requested but $(prj_path) was not found")
        end
        project_module = getfield(GENeSYSMOD, modname)
        project_module.genesysmod_scenariodata(model,Sets,Params,Maps,Vars,switch)
        println("Build: project scenario : ", Dates.now()-_tb); _tb = Dates.now()
    end

    #
    # ####### Input-data error checks (port of genesysmod_errorcheck.gms) #############
    # Runs after bounds + scenariodata, like the GAMS include order, so the
    # programmatic parameter fills (ImportTechnology OperationalLife,
    # Solar_Thermal CapacityFactor copies, ...) are already in place.
    #

    genesysmod_errorcheck(Sets, Params, switch)
    println("Build: errorcheck : ", Dates.now()-_tb); _tb = Dates.now()

    return model, Sets, Params, Emp_Sets, Maps, Vars, Settings, _tb
end

"""
Run the whole model. It runs the whole process from input data reading to
result processing. For information about the switches, refer to the datastructure documentation.

`direct_mode = true` builds the model straight into `solver` to reduce the memory the run needs
(no second copy of the model during the solve); see "Reducing memory: direct mode" in the manual.
"""
function genesysmod(;elmod_daystep, elmod_hourstep, solver, DNLPsolver, year=2018,
    model_region="minimal", data_base_region="DE",
    data_file="Data_Europe_openENTRANCE_technoFriendly_combined_v00_kl_21_03_2022_new",
    hourly_data_file = "Hourly_Data_Europe_v09_kl_23_02_2022",
    threads=4, emissionPathway="MinimalExample", emissionScenario="globalLimit",
    socialdiscountrate=0.05,  inputdir="Inputdata\\", resultdir="Results\\",
    switch_infeasibility_tech = NoInfeasibilityTechs(), switch_investLimit=1, switch_ccs=1,
    switch_ramping=0,switch_weighted_emissions=1,set_symmetric_transmission=0.9, switch_hydrogen_blending_share = 1,
    set_storagelevelstart_up = 0.75, set_storagelevelstart_down = 0.25, E2P_ratio_deviation_factor = 2,
    switch_intertemporal=0, switch_base_year_bounds = 1,switch_peaking_capacity = 1, set_peaking_slack =1.0,
    set_peaking_minrun_share =0.15, set_peaking_res_cf=0.5, set_peaking_min_thermal=0.25, set_peaking_startyear = 2030,
    switch_peaking_with_storages = 1, switch_peaking_with_trade = 1,switch_peaking_minrun = 0,
    switch_employment_calculation = 0, switch_endogenous_employment = 0,
    employment_data_file = "", elmod_nthhour = 0, elmod_starthour = 8,
    elmod_dunkelflaute = 0, switch_raw_results = NoRawResult(), switch_processed_results = 0, write_reduced_timeserie = 1, load_reduced_timeserie = 0, switch_LCOE_calc=0,
    switch_reserve=0,switch_base_year_bounds_debugging=0, switch_errorcheck=2, switch_results_db=0,
    switch_endogenous_specifieddemandforecasting=1,
    extr_str_results = "inv_run", extr_str_dispatch="dispatch_run",switch_iis=1, solver_log=true, solver_attr=Dict(),
    switch_test_data_load=0, switch_dump_input_data=0, project_scenario="none",
    historic_capacity_lock_year=0, direct_mode=false)

    starttime = Dates.now()

    model, case = genesysmod_build_model(;elmod_daystep=elmod_daystep, elmod_hourstep=elmod_hourstep, solver=solver, DNLPsolver=DNLPsolver,
    year=year, model_region=model_region, data_base_region=data_base_region,
    data_file=data_file, hourly_data_file = hourly_data_file,
    threads=threads, emissionPathway=emissionPathway, emissionScenario=emissionScenario,
    socialdiscountrate=socialdiscountrate,  inputdir=inputdir, resultdir=resultdir,
    switch_infeasibility_tech = switch_infeasibility_tech,
    switch_investLimit=switch_investLimit, switch_ccs=switch_ccs,
    switch_ramping=switch_ramping, switch_weighted_emissions=switch_weighted_emissions,
    set_symmetric_transmission=set_symmetric_transmission, switch_hydrogen_blending_share = switch_hydrogen_blending_share,
    set_storagelevelstart_up = set_storagelevelstart_up, set_storagelevelstart_down = set_storagelevelstart_down,
    E2P_ratio_deviation_factor = E2P_ratio_deviation_factor,
    switch_intertemporal=switch_intertemporal, switch_base_year_bounds = switch_base_year_bounds,
    switch_base_year_bounds_debugging = switch_base_year_bounds_debugging,
    switch_peaking_capacity = switch_peaking_capacity, set_peaking_slack = set_peaking_slack,
    set_peaking_minrun_share = set_peaking_minrun_share, set_peaking_res_cf=set_peaking_res_cf,
    set_peaking_min_thermal=set_peaking_min_thermal, set_peaking_startyear = set_peaking_startyear,
    switch_peaking_with_storages = switch_peaking_with_storages, switch_peaking_with_trade = switch_peaking_with_trade,
    switch_peaking_minrun = switch_peaking_minrun,
    switch_employment_calculation = switch_employment_calculation,
    switch_endogenous_employment = switch_endogenous_employment,
    employment_data_file = employment_data_file, elmod_nthhour = elmod_nthhour, elmod_starthour = elmod_starthour,
    elmod_dunkelflaute = elmod_dunkelflaute, switch_raw_results = switch_raw_results,
    switch_processed_results = switch_processed_results, write_reduced_timeserie = write_reduced_timeserie, load_reduced_timeserie = load_reduced_timeserie,
    switch_LCOE_calc=switch_LCOE_calc,
    switch_reserve=switch_reserve, switch_errorcheck=switch_errorcheck, switch_results_db=switch_results_db,
    switch_endogenous_specifieddemandforecasting=switch_endogenous_specifieddemandforecasting,
    extr_str_results = extr_str_results, extr_str_dispatch=extr_str_dispatch,
    switch_iis=switch_iis, project_scenario=project_scenario,
    historic_capacity_lock_year=historic_capacity_lock_year, direct_mode=direct_mode);
    t_build_end = Dates.now()
    return _solve_model(model, case, starttime, t_build_end; solver=solver, switch_iis=switch_iis,
        solver_log=solver_log, solver_attr=solver_attr, switch_test_data_load=switch_test_data_load,
        switch_dump_input_data=switch_dump_input_data, log_nthhour=elmod_nthhour)
end

"""
    genesysmod(switch::Switch; solver, switch_iis=1, solver_log=true, solver_attr=Dict(),
        switch_test_data_load=0, switch_dump_input_data=0, direct_mode=false)

Run the investment model described by `switch` (see `Switch`, `read_switches`): build, solve
and write the results, as `genesysmod(; ...)` does with the same settings.

`direct_mode = true` builds the model straight into the solver (JuMP's `direct_model`): no copy of
the model is kept in Julia, which saves its memory during the solve, at the price of a solver fixed
before the build. The model is the same; `genesysmod(; ...)` takes the same keyword.
"""
function genesysmod(switch::Switch; solver, switch_iis=1, solver_log=true, solver_attr=Dict(),
    switch_test_data_load=0, switch_dump_input_data=0, direct_mode=false)
    starttime = Dates.now()
    model, case = genesysmod_build_model(switch; optimizer = direct_mode ? solver : nothing)
    t_build_end = Dates.now()
    return _solve_model(model, case, starttime, t_build_end; solver=solver, switch_iis=switch_iis,
        solver_log=solver_log, solver_attr=solver_attr, switch_test_data_load=switch_test_data_load,
        switch_dump_input_data=switch_dump_input_data, log_nthhour=switch.elmod_nthhour)
end

# The solve and result steps of an investment run.
function _solve_model(model, case, starttime, t_build_end; solver, switch_iis, solver_log, solver_attr,
    switch_test_data_load, switch_dump_input_data, log_nthhour)
    # the run settings these steps use, under the names of the keywords of genesysmod
    switch = case["Switch"]
    resultdir = switch.resultdir[]
    elmod_nthhour = log_nthhour     # the value given to genesysmod, used in the names of log files
    threads = Int(switch.threads)
    model_region = switch.model_region
    data_base_region = switch.data_base_region
    data_file = switch.data_file
    switch_processed_results = switch.switch_processed_results
    _write_run_switches(switch, switch.extr_str_results)

    Sets = case["Sets"]
    Params = case["Params"]
    Vars = case["Vars"]
    Maps = case["Maps"]
    Settings = case["Settings"]
    considered_duals = case["ConsideredDuals"]
    switch = case["Switch"]

    # switch_test_data_load: dump the processed input parameters to DuckDB
    # (input_* tables in genesysmod_db.duckdb) for inspection, then stop before solver
    # setup / optimize! (mirrors the GAMS switch_test_data_load behaviour).
    # The data in case["Params"] here is post-interpolation/aggregation, so
    # this verifies the full read + process.
    if switch_test_data_load == 1
        println("switch_test_data_load active: dumping input data to DuckDB, skipping solve.")
        dump_inputs_db(case, switch)
        release_dbs()
        return model, case
    end

    # switch_dump_input_data: same input dump as switch_test_data_load
    # (input_* tables in genesysmod_db.duckdb), but the run continues into the solve.
    if switch_dump_input_data == 1
        _db_attempt(() -> dump_inputs_db(case, switch), "input data dump")
    end

    #
    # ####### CPLEX Options #############
    #

    _is_direct(model) || set_optimizer(model, solver)

    if solver_name(model) == "Gurobi"
        set_optimizer_attribute(model, "Threads", threads)
        #set_optimizer_attribute(model, "Names", "no")
        set_optimizer_attribute(model, "Method", 2)
        set_optimizer_attribute(model, "BarHomogeneous", 1)
        set_optimizer_attribute(model, "NumericFocus", 1)   # mild numeric care for ill-conditioned matrices
        set_optimizer_attribute(model, "ScaleFlag", 2)      # aggressive geometric scaling to absorb a wide coefficient range
        set_optimizer_attribute(model, "Crossover", 0)
        set_optimizer_attribute(model, "GURO_PAR_DUMP", 0)
        if solver_log
            set_optimizer_attribute(model, "LogFile", joinpath(resultdir,"Run_$(elmod_nthhour)_$(today()).log"))
        end
    elseif solver_name(model) == "CPLEX"
        set_optimizer_attribute(model, "CPX_PARAM_THREADS", threads)
        set_optimizer_attribute(model, "CPX_PARAM_PARALLELMODE", -1)
        set_optimizer_attribute(model, "CPX_PARAM_LPMETHOD", 4)
        set_optimizer_attribute(model, "CPX_PARAM_SOLUTIONTYPE", 2)
        #env = model.moi_backend.optimizer.model.env
        #CPLEX.CPXsetlogfilename(env, joinpath(resultdir,"Run_$(elmod_nthhour)_$(today()).log"), "w+")
        #set_optimizer_attribute(model, "CPX_PARAM_BAROBJRNG", 1e+075)
    elseif solver_name(model) == "HiGHS"
        set_optimizer_attribute(model, "solver", "ipm")
        #set_optimizer_attribute(model, "solver", "pdlp")
        set_optimizer_attribute(model, "run_crossover", "on")
        # IIS strategy: bit2 (elastic IS) | bit8 (true IIS) = 10. Set here,
        # pre-solve, so it never dirties the model after optimize!. Consumed by
        # HiGHS native IIS; the MathOptIIS fallback used by current HiGHS.jl
        # ignores it, but it is harmless and future-proofs the native path.
        set_optimizer_attribute(model, "iis_strategy", 10)
        if solver_log
            set_optimizer_attribute(model, "log_file", joinpath(resultdir,"Run_$(elmod_nthhour)_$(today()).log"))
        end
    end

    for (k,v) in solver_attr
        try
            set_optimizer_attribute(model, k, v)
        catch e
            println("Warning: Could not set solver attribute $k to $v. Error: $e")
        end
    end

    println("model_region = $model_region")
    println("data_base_region = $data_base_region")
    println("data_file = $data_file")
    println("solver = $solver")

    optimize!(model)
    t_solve_end = Dates.now()

    elapsed = (Dates.now() - starttime)#24#3600;

    #
    # ####### Creating Result Files #############
    #
    if occursin("INFEASIBLE",string(termination_status(model)))
        if switch_iis == 1
            println("Termination status:", termination_status(model), ". Computing IIS")
            try
                # MathOptIIS (what current HiGHS.jl uses for compute_conflict!)
                # modifies the model internally while running its elastic filter, so
                # JuMP flags the model "modified since optimize!" and a normal
                # get_attribute(model, ConflictStatus()) throws OptimizeNotCalled.
                # Query the MOI backend directly to bypass that guard. This path
                # also works for Gurobi/CPLEX native IIS, so all solvers share it.
                compute_conflict!(model)
                cstatus = MOI.get(JuMP.backend(model), MOI.ConflictStatus())
                if cstatus == MOI.CONFLICT_FOUND
                    println("Saving IIS to file")
                    print_iis(model; filename=joinpath(resultdir,"IIS_$(elmod_nthhour)_$(today())"))
                else
                    println("No conflict found: ", cstatus)
                end
            catch e
                # Older HiGHS.jl (< 1.19) does not expose MathOptIIS, so the
                # call above errors. Fall back to the legacy `violations`
                # writer for HiGHS. Any other solver should surface the error.
                if occursin("HiGHS", string(solver))
                    println("IIS query failed ($(typeof(e).name.name)) — falling back to violations writer.")
                    res = violations(model)
                    open(joinpath(resultdir,"IIS_$(elmod_nthhour)_$(today()).txt"), "w") do f
                        for line in res
                            println(f, line)
                        end
                    end
                else
                    rethrow(e)
                end
            end
        else
            error("Model infeasible. Turn on 'switch_iis' to compute and write the iis file")
        end

    elseif primal_status(model) == MOI.FEASIBLE_POINT
        # Write results whenever a feasible primal solution exists — not only on a
        # certified MOI.OPTIMAL. Gurobi barrier without crossover can stop at a
        # near-optimal "sub-optimal termination" (numerically uncertified) that is
        # still a perfectly usable solution; the strict ==OPTIMAL gate silently
        # dropped those (no CSV, no DB). INFEASIBLE/UNBOUNDED are handled above and
        # have no FEASIBLE_POINT, so they still skip results.
        termination_status(model) == MOI.OPTIMAL ||
            @warn "Solver did not certify optimality ($(termination_status(model))); writing results from the feasible solution. For a certified-optimal solve, enable crossover."
        _tr = Dates.now()
        VarPar = genesysmod_variable_parameter(model, Sets, Params, Vars,Maps)
        println("  Results: variable_parameter : ", Dates.now()-_tr); _tr = Dates.now()
        # Switch semantics: switch_processed_results controls the CSV files,
        # switch_results_db controls the database — independently. The
        # processed tables are computed when either consumer wants them
        # (CSV/DB gating happens inside genesysmod_results).
        if switch.switch_results_db == 1
            # purge the scenario across ALL tables once, so a re-run that
            # writes fewer tables leaves no stale rows of this scenario
            _db_attempt(() -> db_purge_scenario(switch, switch.extr_str_results),
                "scenario purge '$(switch.extr_str_results)'")
        end
        if switch_processed_results == 1 || switch.switch_results_db == 1
            genesysmod_results(model, Sets, Params, VarPar, Vars, switch,
             Settings, Maps, elapsed, switch.extr_str_results)
            println("  Results: processed : ", Dates.now()-_tr); _tr = Dates.now()
        end
        genesysmod_results_raw(model, VarPar, Params, Sets, switch,switch.extr_str_results, switch.switch_raw_results)
        println("  Results: raw : ", Dates.now()-_tr); _tr = Dates.now()
        if switch.switch_results_db == 1
            _db_attempt(() -> write_raw_results_db(model, VarPar, Params, Sets, switch, switch.extr_str_results),
                "raw results (scenario '$(switch.extr_str_results)')")
            println("  Results: db : ", Dates.now()-_tr); _tr = Dates.now()
        end
        genesysmod_getspecifiedduals(model,switch,switch.extr_str_results, considered_duals)
        println("  Results: specified_duals : ", Dates.now()-_tr); _tr = Dates.now()
        # inputs of the PowerSectorDispatch, written whatever result export was chosen
        try
            write_dispatch_inputs(model, Sets, Params, Settings, switch, switch.extr_str_results)
        catch e
            @warn "Could not write the inputs of the PowerSectorDispatch." exception=e
        end
        println("  Results: dispatch inputs : ", Dates.now()-_tr)
    else
        println("Termination status:", termination_status(model), ".")
    end

    # Release the DuckDB handles: checkpoints the .wal and frees the file
    # lock so the databases can be opened externally without ending Julia.
    release_dbs()

    t_results_end = Dates.now()
    build_ms   = Dates.value(t_build_end   - starttime)
    solve_ms   = Dates.value(t_solve_end   - t_build_end)
    results_ms = Dates.value(t_results_end - t_solve_end)
    total_ms   = Dates.value(t_results_end - starttime)
    pct(x) = total_ms == 0 ? 0.0 : round(100*x/total_ms, digits=1)
    println("==================== Time Breakdown ====================")
    println("Build (data load + model build) : $(round(build_ms/1000,   digits=2)) s ($(pct(build_ms))%)")
    println("Solve (optimize!)               : $(round(solve_ms/1000,   digits=2)) s ($(pct(solve_ms))%)")
    println("Results (VarPar + writers)      : $(round(results_ms/1000, digits=2)) s ($(pct(results_ms))%)")
    println("Total                           : $(round(total_ms/1000,   digits=2)) s")
    println("========================================================")

    return model, Dict("Sets" => Sets, "Params" => Params,
     "Switch" => switch)
end
