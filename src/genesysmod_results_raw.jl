"""
Return all variables in the model
"""
function _registered_variables(model)
    collect(keys(object_dictionary(model)))
end

"""
Write the values of each variable in the model to CSV files.
"""
# rowtable with real dimension names where derivable (see genesysmod_db.jl);
# falls back to JuMP's default x1..xN header when the axes match no known set.
function _named_rowtable(container, name::Symbol, Sets)
    header = _rowtable_header(container, name, Sets)
    return header === nothing ? JuMP.Containers.rowtable(value, container) :
                                JuMP.Containers.rowtable(value, container; header=header)
end

function genesysmod_results_raw(model, VarPar, Params, Sets, Switch,extr_str, s_rawresults::CSVResult)
    vars = _registered_variables(model)
    Threads.@threads for v in vars
        if v ∉ [:cost, :z]
            @debug "Saving " v
            fn = joinpath(Switch.resultdir[], string(v) * "_" * Switch.model_region * "_"
             * Switch.emissionPathway * "_" * Switch.emissionScenario * "_" * extr_str * ".csv")
            CSV.write(fn, _named_rowtable(model[v], v, Sets))
        end
    end
    for field in fieldnames(typeof(VarPar))
        daa = getfield(VarPar, field)
        if isa(daa, DenseArray)
            fn = joinpath(Switch.resultdir[], string(field) * "_" * Switch.model_region * "_" *
                          Switch.emissionPathway * "_" * Switch.emissionScenario * "_" * extr_str * ".csv")
            CSV.write(fn, _named_rowtable(daa, field, Sets))
        end
    end
    fn = joinpath(Switch.resultdir[], "RateOfDemand_" * Switch.model_region * "_" *
                          Switch.emissionPathway * "_" * Switch.emissionScenario * "_" * extr_str * ".csv")
    CSV.write(fn, _named_rowtable(Params.RateOfDemand, :RateOfDemand, Sets))
    fn = joinpath(Switch.resultdir[], "Demand_" * Switch.model_region * "_" *
            Switch.emissionPathway * "_" * Switch.emissionScenario * "_" * extr_str * ".csv")
    CSV.write(fn, _named_rowtable(Params.Demand, :Demand, Sets))
end

function genesysmod_results_raw(model, VarPar, Params, Sets, Switch,extr_str, s_rawresults::NoRawResult)
end

function genesysmod_results_raw(model, VarPar, Params, Sets, Switch, extr_str, s_rawresults::TXTResult)
    open(joinpath(Switch.resultdir[], "$(s_rawresults.filename)_$(extr_str).txt"), "w") do file
        objective = objective_value(model)
        println(file, "Objective = $objective")
        # every non-zero value is written, negative ones too (net trade, emissions), so a dispatch
        # reads the same values from this file as from the CSV results; absent entries read as 0
        for v in all_variables(model)
            val = value(v)
            if val != 0
                str = string(v)
                println(file, "$str = $val")
            end
        end
        for y ∈ axes(VarPar.ProductionByTechnology)[1], l ∈ axes(VarPar.ProductionByTechnology)[2], t ∈ axes(VarPar.ProductionByTechnology)[3], f ∈ axes(VarPar.ProductionByTechnology)[4], r ∈ axes(VarPar.ProductionByTechnology)[5]
            value = VarPar.ProductionByTechnology[y,l,t,f,r]
            if value != 0
                println(file, "ProductionByTechnology[$y,$l,$t,$f,$r] = $value")
            end
        end
        for y ∈ axes(Params.RateOfDemand)[1], l ∈ axes(Params.RateOfDemand)[2], f ∈ axes(Params.RateOfDemand)[3], r ∈ axes(Params.RateOfDemand)[4]
            value = Params.Demand[y,l,f,r] *  Params.YearSplit[l,y]
            if value != 0
                println(file, "RateOfDemand[$y,$l,$f,$r] = $value")
                println(file, "Demand[$y,$l,$f,$r] = $(Params.Demand[y,l,f,r])")
            end
        end
    end
end

function genesysmod_results_raw(model, VarPar, Params, Sets, Switch,extr_str, s_rawresults::TXTandCSV)
    genesysmod_results_raw(model, VarPar, Params, Sets, Switch,extr_str, CSVResult())
    genesysmod_results_raw(model, VarPar, Params, Sets, Switch,extr_str, TXTResult(s_rawresults.filename))
end

function genesysmod_getduals(model,Switch,extr_str)
    df=DataFrames.DataFrame(names=[],values=[])
    for (F, S) in list_of_constraint_types(model)
        for con in all_constraints(model, F, S)
            if dual(con) != 0 && name(con) != ""
                push!(df,(name(con),dual(con)))
            end
        end
    end
    fn = joinpath(Switch.resultdir[], "Duals" * "_" * Switch.model_region * "_"
             * Switch.emissionPathway * "_" * Switch.emissionScenario * "_" * extr_str * ".csv")
    CSV.write(fn, df)
end

function genesysmod_getspecifiedduals(model,Switch,extr_str, specified_constraints)
    df=DataFrames.DataFrame(names=[],values=[])
    for con in specified_constraints
        c = constraint_by_name(model,con)
        c === nothing && continue  # constraint may be absent if its `< 999999` guard skipped it
        d = dual(c)
        n = name(c)
        if d != 0 && n != ""
            push!(df,(n,d))
        end
    end
    date = Dates.now()
    formatted_date = Dates.format(date, "mmdd_HHMM")
    fn = joinpath(Switch.resultdir[], "Selected_Duals" * "_" * Switch.model_region * "_"
             * Switch.emissionPathway * "_" * Switch.emissionScenario * "_" * extr_str * ".csv")
    CSV.write(fn, df)
    Switch.switch_results_db == 1 && write_duals_db(df, "Selected", Switch, extr_str)
end

function genesysmod_getdualsbyname(model,Switch,extr_str, constr_name)
    df=DataFrames.DataFrame(names=[],values=[])
    constr_list=[]
    for (F, S) in list_of_constraint_types(model)
        for con in all_constraints(model, F, S)
            if occursin(constr_name, name(con))
                push!(constr_list,con)
            end
        end
    end
    for con in constr_list
        if dual(con) != 0
            push!(df,(name(con),dual(con)))
        end
    end
    date = Dates.now()
    formatted_date = Dates.format(date, "mmdd_HHMM")
    fn = joinpath(Switch.resultdir[], constr_name * "_" * Switch.model_region * "_"
             * Switch.emissionPathway * "_" * Switch.emissionScenario * "_" * extr_str * ".csv")
    CSV.write(fn, df)
    Switch.switch_results_db == 1 && write_duals_db(df, constr_name, Switch, extr_str)

    return df
end

"""
Annual cost of each fuel (M€/PJ) from the duals of the energy balances: the timeslice
balances (EB2) are weighted with YearSplit, the time-independent fuels use their annual
balance (EB3). The duals are discounted to the start year like the objective, so they are
undiscounted back to the model year.
"""
function undiscounted_resourcecosts_from_duals(model, Sets, Params, Settings, Switch)
    𝓡 = Sets.Region_full
    𝓕 = Sets.Fuel
    𝓨 = Sets.Year
    𝓛 = Sets.Timeslice
    resourcecosts = DenseArray(zeros(length(𝓡), length(𝓕), length(𝓨)), 𝓡, 𝓕, 𝓨)
    for y ∈ 𝓨, r ∈ 𝓡
        undiscount = (1+Settings.GeneralDiscountRate[r])^(y-Switch.StartYear+0.5)
        for f ∈ 𝓕
            c = constraint_by_name(model, "EB3_EnergyBalanceEachYear|$(y)|$(f)|$(r)")
            if c !== nothing
                resourcecosts[r,f,y] = dual(c) * undiscount
            else
                price = 0.0
                for l ∈ 𝓛
                    c = constraint_by_name(model, "EB2_EnergyBalanceEachTS|$(y)|$(l)|$(f)|$(r)")
                    c === nothing || (price += Params.YearSplit[l,y] * dual(c))
                end
                resourcecosts[r,f,y] = price * undiscount
            end
        end
    end
    return resourcecosts
end

"""
Write what the PowerSectorDispatch needs from the investment run besides the raw results:
the resource costs from the duals and the availability factors as used in the run (after
bounds and scenario data). The CSV files are written whatever `switch_raw_results` is, and
the tables also go to the database when `switch_results_db` is on.
"""
function write_dispatch_inputs(model, Sets, Params, Settings, Switch, extr_str)
    tables = Pair{String,DataFrame}[]
    if has_duals(model)
        resourcecosts = undiscounted_resourcecosts_from_duals(model, Sets, Params, Settings, Switch)
        df = DataFrame(JuMP.Containers.rowtable(identity, resourcecosts; header=[:Region, :Fuel, :Year, :Value]))
        push!(tables, "ResourceCosts" => df[df.Value .!= 0, :])
    else
        @warn "The solver returned no duals: the resource costs needed by the PowerSectorDispatch are not written."
    end
    availability = Params.AvailabilityFactor[Sets.Region_full, :, :]
    df = DataFrame(JuMP.Containers.rowtable(identity, availability; header=[:Region, :Technology, :Year, :Value]))
    push!(tables, "AvailabilityFactor" => df[df.Value .!= 0, :])

    for (table, df) in tables
        fn = joinpath(Switch.resultdir[], table * "_" * Switch.model_region * "_"
             * Switch.emissionPathway * "_" * Switch.emissionScenario * "_" * extr_str * ".csv")
        CSV.write(fn, df)
        if Switch.switch_results_db == 1
            _db_attempt(() -> _db_write_scenario!(_db_connect(_results_db_path(Switch)), table,
                _with_run_context(df, Switch, extr_str), String(extr_str)), table)
        end
    end
end

# The input-data dump moved to DuckDB: see dump_inputs_db in genesysmod_db.jl
# (writes input_* tables into genesysmod_db.duckdb with real dimension names).