"""
Power sector dispatch (`PowerSectorDispatch`), a port of `genesysmod_dispatch.gms`: an hourly
dispatch of the power sector for all regions with the capacities of an investment run.

Unlike the other dispatch types it does not reuse the investment model; it builds its own small
LP from the investment results (capacities, trade capacities, storage levels, power use by
sector, resource costs) and the hourly time series.
"""

# Technologies, time series and technical parameters as in genesysmod_dispatch.gms.
const PSD_DISPATCHABLE_GENERATORS = ["P_Biomass", "P_Biomass_CCS", "P_Coal_Hardcoal",
    "P_Coal_Lignite", "P_Gas_CCGT", "P_Gas_Engines", "P_Gas_OCGT", "P_H2_OCGT", "P_Nuclear",
    "P_Oil", "CHP_Biomass_Solid", "CHP_Biomass_Solid_CCS", "CHP_Coal_Hardcoal",
    "CHP_Coal_Hardcoal_CCS", "CHP_Coal_Lignite", "CHP_Coal_Lignite_CCS", "CHP_Gas_CCGT_Biogas",
    "CHP_Gas_CCGT_Biogas_CCS", "CHP_Gas_CCGT_Natural", "CHP_Gas_CCGT_Natural_CCS",
    "CHP_Gas_CCGT_SynGas", "CHP_Hydrogen_FuelCell", "CHP_Oil", "P_Hydro_Reservoir",
    "P_Geothermal", "P_Ocean"]

# variable generator => hourly series (sheet TS_<series> of the hourly data) of its capacity factor
const PSD_VARIABLE_GENERATORS = [
    "P_Hydro_RoR" => "HYDRO_ROR",
    "P_PV_Rooftop_Commercial" => "PV_AVG",
    "P_PV_Rooftop_Residential" => "PV_AVG",
    "P_PV_Utility_Avg" => "PV_AVG",
    "P_PV_Utility_Inf" => "PV_INF",
    "P_PV_Utility_Opt" => "PV_OPT",
    "P_PV_Utility_Tracking" => "PV_TRA",
    "P_Wind_Offshore_Deep" => "WIND_OFFSHORE_DEEP",
    "P_Wind_Offshore_Shallow" => "WIND_OFFSHORE_SHALLOW",
    "P_Wind_Offshore_Transitional" => "WIND_OFFSHORE",
    "P_Wind_Onshore_Avg" => "WIND_ONSHORE_AVG",
    "P_Wind_Onshore_Inf" => "WIND_ONSHORE_INF",
    "P_Wind_Onshore_Opt" => "WIND_ONSHORE_OPT"]

# sector => hourly series used as the load profile of its power demand
const PSD_SECTOR_LOAD_SERIES = [
    "Power" => "LOAD",
    "Transformation" => "LOAD",
    "Industry" => "HEAT_HIGH",
    "Buildings" => "HEAT_LOW",
    "Transportation" => "MOBILITY_PSNG"]

# fuel whose resource cost gives the variable cost of the generator
const PSD_GENERATOR_FUEL = Dict(
    "P_Biomass" => "Biomass", "P_Biomass_CCS" => "Biomass", "P_Coal_Hardcoal" => "Hardcoal",
    "P_Coal_Lignite" => "Lignite", "P_Gas_CCGT" => "Gas_Natural", "P_Gas_Engines" => "Gas_Natural",
    "P_Gas_OCGT" => "Gas_Natural", "P_H2_OCGT" => "H2", "P_Nuclear" => "Nuclear", "P_Oil" => "Oil",
    "CHP_Biomass_Solid" => "Biomass", "CHP_Biomass_Solid_CCS" => "Biomass",
    "CHP_Coal_Hardcoal" => "Hardcoal", "CHP_Coal_Hardcoal_CCS" => "Hardcoal",
    "CHP_Coal_Lignite" => "Lignite", "CHP_Coal_Lignite_CCS" => "Lignite",
    "CHP_Gas_CCGT_Biogas" => "Gas_Bio", "CHP_Gas_CCGT_Biogas_CCS" => "Gas_Bio",
    "CHP_Gas_CCGT_Natural" => "Gas_Natural", "CHP_Gas_CCGT_Natural_CCS" => "Gas_Natural",
    "CHP_Gas_CCGT_SynGas" => "Gas_Synth", "CHP_Hydrogen_FuelCell" => "H2", "CHP_Oil" => "Oil")

# generators paying for CO2 (the CO2 costs of the others are 0 in GAMS)
const PSD_CO2_GENERATORS = ["P_Coal_Hardcoal", "P_Coal_Lignite", "P_Gas_CCGT", "P_Gas_Engines",
    "P_Gas_OCGT", "P_Oil", "CHP_Coal_Hardcoal", "CHP_Coal_Hardcoal_CCS", "CHP_Coal_Lignite",
    "CHP_Coal_Lignite_CCS", "CHP_Gas_CCGT_Natural", "CHP_Gas_CCGT_Natural_CCS", "CHP_Oil"]

# maximum change of the output between two hours, as share of the capacity
const PSD_RAMPING_FACTOR = Dict(
    "P_Biomass" => 0.04, "P_Biomass_CCS" => 0.04, "P_Coal_Hardcoal" => 0.04,
    "P_Coal_Lignite" => 0.03, "P_Gas_CCGT" => 0.06, "P_Gas_Engines" => 0.06, "P_Gas_OCGT" => 0.2,
    "P_H2_OCGT" => 0.2, "P_Nuclear" => 0.01, "P_Oil" => 0.2, "CHP_Biomass_Solid" => 0.04,
    "CHP_Biomass_Solid_CCS" => 0.04, "CHP_Coal_Hardcoal" => 0.04, "CHP_Coal_Hardcoal_CCS" => 0.04,
    "CHP_Coal_Lignite" => 0.03, "CHP_Coal_Lignite_CCS" => 0.03, "CHP_Gas_CCGT_Biogas" => 0.06,
    "CHP_Gas_CCGT_Biogas_CCS" => 0.06, "CHP_Gas_CCGT_Natural" => 0.06,
    "CHP_Gas_CCGT_Natural_CCS" => 0.06, "CHP_Gas_CCGT_SynGas" => 0.06,
    "CHP_Hydrogen_FuelCell" => 0.5, "CHP_Oil" => 0.2, "P_Hydro_Reservoir" => 0.25)

# minimum output, as share of the available capacity
const PSD_MIN_ACTIVITY = Dict("P_Hydro_Reservoir" => 0.15)

# storage => technology giving its power capacity and efficiency, energy-to-power ratio
# (applied as in GAMS: energy = power * hours * 8760) and losses per hour
const PSD_STORAGES = [
    "S_PHS" => (technology="D_PHS", hours=8, losses=0.0),
    "S_Battery_Li-Ion" => (technology="D_Battery_Li-Ion", hours=1, losses=0.00417),
    "S_Battery_Redox" => (technology="D_Battery_Redox", hours=4, losses=0.0),
    "S_CAES" => (technology="D_CAES", hours=10, losses=0.0)]

const PSD_INFEASIBILITY_PENALTY = 9999

"""
Read a result of the investment run as a DataFrame (index columns, then the value). It is
taken from whichever export the investment run made: the raw CSV results, the DuckDB database
(table `db_table`) or the TXT raw results.
"""
function read_investment_result(run, name; db_table="raw_" * name, txt=true)
    fn = joinpath(run.resultdir[], name * "_" * run.model_region * "_" * run.emissionPathway *
        "_" * run.emissionScenario * "_" * run.extr_str_results * ".csv")
    isfile(fn) && return CSV.read(fn, DataFrame)

    df = _read_investment_result_db(run, db_table)
    df === nothing || return df

    if txt
        df = _read_investment_result_txt(run, name)
        df === nothing || return df
    end

    error("Result '$(name)' of the investment run '$(run.extr_str_results)' not found in " *
        "$(run.resultdir[]): run the investment model with raw CSV or TXT results, or with " *
        "switch_results_db = 1.")
end

function _read_investment_result_db(run, table)
    for fn ∈ (DB_FILENAME, LEGACY_RESULTS_DB_FILENAME)
        path = joinpath(run.resultdir[], fn)
        (isfile(path) || haskey(_DB_HANDLES, abspath(path))) || continue
        con = _db_connect(path)
        _table_exists(con, table) || continue
        # the zero rows are not stored, so an empty selection is a valid result
        # as long as the run itself is in the database
        _table_exists(con, "raw_TotalCapacityAnnual") || continue
        keys = [run.extr_str_results, run.model_region, "$(run.emissionPathway)_$(run.emissionScenario)"]
        where_run = "WHERE Scenario = ? AND ModelRegion = ? AND PathwayScenario = ?"
        isempty(DataFrame(DBInterface.execute(con,
            "SELECT 1 FROM raw_TotalCapacityAnnual $where_run LIMIT 1", keys))) && continue
        return DataFrame(DBInterface.execute(con,
            "SELECT * EXCLUDE (Scenario, ModelRegion, Pathway, PathwayScenario) FROM $(_quote_ident(table)) $where_run", keys))
    end
    return nothing
end

function _read_investment_result_txt(run, name)
    # TXT results are written to <filename>_<extr_str>.txt; the filename is taken from the
    # switch if given, otherwise any such file in the result directory is used
    suffix = "_" * run.extr_str_results * ".txt"
    rr = run.switch_raw_results
    files = rr isa TXTResult || rr isa TXTandCSV ? [rr.filename * suffix] :
        filter(f -> endswith(f, suffix), readdir(run.resultdir[]))
    for f ∈ files
        path = joinpath(run.resultdir[], f)
        isfile(path) || continue
        rows = []
        for line ∈ eachline(path)
            startswith(line, name * "[") || continue
            idx, val = split(line, "] = ")
            keys = [something(tryparse(Int, k), String(k)) for k ∈ split(idx[length(name)+2:end], ",")]
            push!(rows, (keys..., parse(Float64, val)))
        end
        isempty(rows) && continue
        return DataFrame([[row[i] for row ∈ rows] for i ∈ eachindex(rows[1])], :auto)
    end
    return nothing
end

"""
Build the power sector dispatch model. A previous investment run is necessary to read in the
investment decisions and the resource costs.
"""
function genesysmod_build_model_power_dispatch(s_dispatch::PowerSectorDispatch; year,
        model_region, data_base_region, data_file, hourly_data_file, emissionPathway,
        emissionScenario, inputdir, resultdir, switch_raw_results, extr_str_results,
        dispatch_week=nothing)

    run = (resultdir=Ref(resultdir), model_region=model_region, emissionPathway=emissionPathway,
        emissionScenario=emissionScenario, extr_str_results=extr_str_results,
        switch_raw_results=switch_raw_results)
    dbr = data_base_region
    y = year

    #
    # ####### Sets #############
    #

    in_data = XLSX.readxlsx(joinpath(inputdir, data_file * ".xlsx"))
    Sets = read_sets(in_data, (elmod_starthour=1, elmod_nthhour=1), NoInfeasibilityTechs(), s_dispatch)
    𝓡_full = Sets.Region_full
    𝓡 = setdiff(𝓡_full, ["World"])
    𝓕 = Sets.Fuel
    𝓜 = Sets.Mode_of_operation
    𝓔 = Sets.Emission
    𝓢𝓮 = Sets.Sector
    𝓓 = intersect(PSD_DISPATCHABLE_GENERATORS, Sets.Technology)
    𝓥 = [v for (v, _) ∈ PSD_VARIABLE_GENERATORS if v ∈ Sets.Technology]
    𝓢 = [s for (s, p) ∈ PSD_STORAGES if p.technology ∈ Sets.Technology]
    storage = Dict(PSD_STORAGES)
    𝓣 = vcat(𝓓, 𝓥, [storage[s].technology for s ∈ 𝓢])

    #
    # ####### Input data and investment results #############
    #

    InputActivityRatio = create_daa(in_data, "Par_InputActivityRatio", 𝓡_full, 𝓣, 𝓕, 𝓜, [y]; inherit_base_world=true, base_region=dbr)
    OutputActivityRatio = create_daa(in_data, "Par_OutputActivityRatio", 𝓡_full, 𝓣, 𝓕, 𝓜, [y]; inherit_base_world=true, base_region=dbr)
    EmissionActivityRatio = create_daa(in_data, "Par_EmissionActivityRatio", 𝓡_full, 𝓣, 𝓜, 𝓔, [y]; inherit_base_world=true, base_region=dbr)
    EmissionContentPerFuel = create_daa(in_data, "Par_EmissionContentPerFuel", 𝓕, 𝓔)
    TagTechnologyToSector = create_daa(in_data, "Par_TagTechnologyToSector", Sets.Technology, 𝓢𝓮)
    co2_price = something(s_dispatch.co2_price,
        create_daa(in_data, "Par_EmissionsPenalty", 𝓡_full, 𝓔, [y]; inherit_base_world=true, base_region=dbr)[dbr, "CO2", y])

    AvailabilityFactor = create_daa(read_investment_result(run, "AvailabilityFactor";
        db_table="AvailabilityFactor", txt=false), "", 𝓡, 𝓣, [y])
    ResourceCosts = create_daa(read_investment_result(run, "ResourceCosts";
        db_table="ResourceCosts", txt=false), "", 𝓡, 𝓕, [y])
    TotalCapacityAnnual = create_daa(read_investment_result(run, "TotalCapacityAnnual"), "", [y], 𝓣, 𝓡)
    TotalTradeCapacity = create_daa(read_investment_result(run, "TotalTradeCapacity"), "", [y], ["Power"], 𝓡, 𝓡)
    StorageLevelYearStart = create_daa(read_investment_result(run, "StorageLevelYearStart"), "", 𝓢, [y], 𝓡)
    UseByTechnologyAnnual = create_daa(read_investment_result(run, "UseByTechnologyAnnual"), "", [y], Sets.Technology, ["Power"], 𝓡)
    # exogenous power demand (PJ) as used in the investment run
    power_demand = Dict(r => 0.0 for r ∈ 𝓡)
    for row ∈ eachrow(read_investment_result(run, "Demand"))
        if row[1] == y && row[3] == "Power" && haskey(power_demand, row[4])
            power_demand[row[4]] += row[end]
        end
    end

    hourly_data = XLSX.readxlsx(joinpath(inputdir, hourly_data_file * ".xlsx"))
    CountryData = Dict{String,DataFrame}()
    for series ∈ unique(vcat(last.(PSD_VARIABLE_GENERATORS), last.(PSD_SECTOR_LOAD_SERIES)))
        if "TS_" * series ∈ XLSX.sheetnames(hourly_data)
            CountryData[series] = select!(DataFrame(XLSX.gettable(hourly_data["TS_" * series])), Not(:HOUR))
        else
            @warn "Hourly series TS_$(series) not found in $(hourly_data_file); it is taken as 0."
        end
    end
    hour_series(series, r) = haskey(CountryData, series) && r ∈ names(CountryData[series]) ?
        Float64.(CountryData[series][!, r]) : zeros(8760)
    𝓗_year = 1:8760
    𝓗 = isnothing(dispatch_week) ? 𝓗_year : ((dispatch_week-1)*168+1):(dispatch_week*168)

    #
    # ####### Dispatch parameters #############
    #

    has_fuel(d) = haskey(PSD_GENERATOR_FUEL, d) && PSD_GENERATOR_FUEL[d] ∈ 𝓕
    # costs in €/MWh (= k€/GWh), from the resource costs in M€/PJ
    variable_costs = Dict((r,d) => (has_fuel(d) ?
        ResourceCosts[r, PSD_GENERATOR_FUEL[d], y] * InputActivityRatio[r, d, PSD_GENERATOR_FUEL[d], 1, y] * 3.6 : 0.0)
        for r ∈ 𝓡, d ∈ 𝓓)
    # NOTE: as in GAMS, the CO2 costs (Mt/PJ * €/t) are not converted to €/MWh like the
    # variable costs
    co2_activity_ratio = Dict(d => (d ∈ PSD_CO2_GENERATORS && has_fuel(d) ?
        EmissionContentPerFuel[PSD_GENERATOR_FUEL[d], "CO2"] * InputActivityRatio[dbr, d, PSD_GENERATOR_FUEL[d], 1, y] *
        EmissionActivityRatio[dbr, d, 1, "CO2", y] : 0.0) for d ∈ 𝓓)

    # available dispatchable capacity, generation of the variable generators (GW)
    dispatchable = [(r,d) for r ∈ 𝓡 for d ∈ 𝓓 if TotalCapacityAnnual[y,d,r] * AvailabilityFactor[r,d,y] != 0]
    available_capacity = Dict((r,d) => TotalCapacityAnnual[y,d,r] * AvailabilityFactor[r,d,y] for (r,d) ∈ dispatchable)
    variable_generation = Dict((r,v) => TotalCapacityAnnual[y,v,r] * AvailabilityFactor[r,v,y] .* hour_series(series, r)
        for r ∈ 𝓡 for (v, series) ∈ PSD_VARIABLE_GENERATORS if v ∈ 𝓥)
    variable_generation_total = Dict(r => sum(variable_generation[r,v] for v ∈ 𝓥; init=zeros(length(𝓗_year))) for r ∈ 𝓡)

    # transmission: a flow variable per pair of regions, limited by the smaller of the two
    # trade capacities (in GAMS PowerFlow(r,rr) = -PowerFlow(rr,r) with both NTC limits)
    transmission_capacity(r, rr) = max(TotalTradeCapacity[y,"Power",r,rr], 0.0)
    lines = [(r,rr) for (i,r) ∈ enumerate(𝓡) for rr ∈ 𝓡[i+1:end]
        if transmission_capacity(r,rr) != 0 && transmission_capacity(rr,r) != 0]
    line_capacity = Dict((r,rr) => min(transmission_capacity(r,rr), transmission_capacity(rr,r)) for (r,rr) ∈ lines)
    lines_to = Dict(r => [(a,b) for (a,b) ∈ lines if b == r] for r ∈ 𝓡)
    lines_from = Dict(r => [(a,b) for (a,b) ∈ lines if a == r] for r ∈ 𝓡)

    # storages (GW, GWh); the start level is converted from PJ as in GAMS (/3.6*1000/10)
    storage_efficiency = Dict(s => OutputActivityRatio[dbr, storage[s].technology, "Power", 2, y] for s ∈ 𝓢)
    storages = [(r,s) for r ∈ 𝓡 for s ∈ 𝓢 if TotalCapacityAnnual[y,storage[s].technology,r] != 0]
    storage_capacity_p = Dict((r,s) => TotalCapacityAnnual[y,storage[s].technology,r] for (r,s) ∈ storages)
    storage_startlevel = Dict((r,s) => StorageLevelYearStart[s,y,r]/3.6*1000/10 for (r,s) ∈ storages)
    storage_capacity_e = Dict((r,s) => max(storage_capacity_p[r,s]*storage[s].hours*8760, storage_startlevel[r,s])
        for (r,s) ∈ storages)

    # hourly demand (GWh): power use of each sector in the investment run spread over its load profile
    demand = Dict{Tuple{String,Int},Float64}()
    for r ∈ 𝓡
        load = zeros(length(𝓗_year))
        for (se, series) ∈ PSD_SECTOR_LOAD_SERIES
            se ∈ 𝓢𝓮 || continue
            sector_demand = se == "Power" ? power_demand[r] :
                sum(UseByTechnologyAnnual[y,t,"Power",r] for t ∈ Sets.Technology if TagTechnologyToSector[t,se] != 0; init=0.0)
            profile = hour_series(series, r)
            sum(profile) != 0 && (load .+= sector_demand/3.6*1000 .* profile ./ sum(profile))
        end
        for h ∈ 𝓗
            demand[(r,h)] = load[h]
        end
    end

    #
    # ####### Model #############
    #

    model = JuMP.Model()

    @variable(model, DispatchableGeneration[dispatchable, 𝓗] >= 0)
    @variable(model, 0 <= Storage_In[(r,s) ∈ storages, 𝓗] <= storage_capacity_p[r,s])
    @variable(model, 0 <= Storage_Out[(r,s) ∈ storages, 𝓗] <= storage_capacity_p[r,s])
    @variable(model, Storage_SOC[storages, 𝓗] >= 0)
    @variable(model, -line_capacity[r,rr] <= PowerFlow[(r,rr) ∈ lines, 𝓗] <= line_capacity[r,rr])
    @variable(model, Curtailment[𝓡, 𝓗] >= 0)
    @variable(model, InfeasibleGeneration[𝓡, 𝓗] >= 0)

    # the eps-weighted terms of the GAMS objective (storage output, curtailment, absolute
    # flows) have no cost and are left out
    @objective(model, MOI.MIN_SENSE,
        sum(DispatchableGeneration[(r,d),h] * (variable_costs[r,d] + co2_activity_ratio[d]*co2_price)
            for (r,d) ∈ dispatchable for h ∈ 𝓗; init=0.0)
        + PSD_INFEASIBILITY_PENALTY * sum(InfeasibleGeneration[r,h] for r ∈ 𝓡 for h ∈ 𝓗))

    for (r,d) ∈ dispatchable, h ∈ 𝓗
        set_upper_bound(DispatchableGeneration[(r,d),h], available_capacity[r,d])
        if haskey(PSD_MIN_ACTIVITY, d)
            set_lower_bound(DispatchableGeneration[(r,d),h], PSD_MIN_ACTIVITY[d] * available_capacity[r,d])
        end
        # ramping is limited relative to the installed (not the available) capacity
        if haskey(PSD_RAMPING_FACTOR, d) && h != first(𝓗)
            ramp = TotalCapacityAnnual[y,d,r] * PSD_RAMPING_FACTOR[d]
            @constraint(model, -ramp <= DispatchableGeneration[(r,d),h] - DispatchableGeneration[(r,d),h-1] <= ramp,
                base_name="NR1_ProductionChange|$(r)|$(d)|$(h)")
        end
    end

    for (r,s) ∈ storages, h ∈ 𝓗
        eff = storage_efficiency[s]
        previous = h == first(𝓗) ? nothing : Storage_SOC[(r,s),h-1]
        @constraint(model, Storage_SOC[(r,s),h] ==
            (isnothing(previous) ? storage_startlevel[r,s] : previous*(1-storage[s].losses))
            + Storage_In[(r,s),h]*(1+eff)/2 - Storage_Out[(r,s),h]/(1+eff)*2,
            base_name="NE3_StorageSOC|$(r)|$(s)|$(h)")
        # as in GAMS, the level before the first hour counts as empty here
        @constraint(model, Storage_Out[(r,s),h] <= (isnothing(previous) ? 0 : previous),
            base_name="NE5a_StorageST_OUT_soc|$(r)|$(s)|$(h)")
        @constraint(model, Storage_In[(r,s),h] <= storage_capacity_e[r,s] - (isnothing(previous) ? 0 : previous),
            base_name="NE5a_StorageST_IN_soc|$(r)|$(s)|$(h)")
    end

    for r ∈ 𝓡
        generators = [g for g ∈ dispatchable if g[1] == r]
        units = [u for u ∈ storages if u[1] == r]
        for h ∈ 𝓗
            demand[(r,h)] == 0 && continue
            @constraint(model,
                sum(DispatchableGeneration[g,h] for g ∈ generators; init=0)
                + variable_generation_total[r][h]
                + InfeasibleGeneration[r,h]
                + sum(Storage_Out[u,h] - Storage_In[u,h] for u ∈ units; init=0)
                + sum(PowerFlow[l,h] for l ∈ lines_to[r]; init=0)
                - sum(PowerFlow[l,h] for l ∈ lines_from[r]; init=0)
                == demand[(r,h)] + Curtailment[r,h],
                base_name="NEB1_EnergyBalance|$(r)|$(h)")
        end
    end

    data = Dict("Regions" => 𝓡, "Hours" => 𝓗, "Year" => y, "DispatchableGenerators" => 𝓓,
        "VariableGenerators" => 𝓥, "Storages" => 𝓢, "Dispatchable" => dispatchable,
        "VariableGeneration" => variable_generation, "StorageUnits" => storages, "Lines" => lines,
        "LinesTo" => lines_to, "LinesFrom" => lines_from,
        "Demand" => demand, "VariableCosts" => variable_costs, "CO2Price" => co2_price,
        "ResourceCosts" => ResourceCosts)
    return model, data
end

"""
Run the power sector dispatch (`PowerSectorDispatch`): an hourly dispatch of the power sector
for all regions, with the capacities of a previous investment run. Called by
`genesysmod_dispatch` when `switch_dispatch` is a `PowerSectorDispatch`.
"""
function genesysmod_power_dispatch(s_dispatch::PowerSectorDispatch; solver, year, model_region,
        data_base_region, data_file, hourly_data_file, threads, emissionPathway, emissionScenario,
        inputdir, resultdir, switch_raw_results, extr_str_results, extr_str_dispatch,
        dispatch_week=nothing, solver_log=true, solver_attr=Dict())

    model, data = genesysmod_build_model_power_dispatch(s_dispatch; year=year,
        model_region=model_region, data_base_region=data_base_region, data_file=data_file,
        hourly_data_file=hourly_data_file, emissionPathway=emissionPathway,
        emissionScenario=emissionScenario, inputdir=inputdir, resultdir=resultdir,
        switch_raw_results=switch_raw_results, extr_str_results=extr_str_results,
        dispatch_week=dispatch_week)

    dispatch_resdir = joinpath(resultdir, "PowerSectorDispatch")
    isdir(dispatch_resdir) || mkdir(dispatch_resdir)

    # solver options as in the gurobi.opt / cplex.opt of genesysmod_dispatch.gms
    set_optimizer(model, solver)
    if solver_name(model) == "Gurobi"
        set_optimizer_attribute(model, "Threads", threads)
        set_optimizer_attribute(model, "Method", 2)
        set_optimizer_attribute(model, "BarHomogeneous", 1)
        set_optimizer_attribute(model, "Crossover", 0)
        if solver_log
            set_optimizer_attribute(model, "LogFile", joinpath(dispatch_resdir, "Run_dispatch_$(year)_$(today()).log"))
        end
    elseif solver_name(model) == "CPLEX"
        set_optimizer_attribute(model, "CPX_PARAM_THREADS", threads)
        set_optimizer_attribute(model, "CPX_PARAM_PARALLELMODE", -1)
        set_optimizer_attribute(model, "CPX_PARAM_LPMETHOD", 4)
        set_optimizer_attribute(model, "CPX_PARAM_SOLUTIONTYPE", 2)
    elseif solver_name(model) == "HiGHS"
        set_optimizer_attribute(model, "solver", "ipm")
        set_optimizer_attribute(model, "run_crossover", "off")
        if solver_log
            set_optimizer_attribute(model, "log_file", joinpath(dispatch_resdir, "Run_dispatch_$(year)_$(today()).log"))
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
    println("data_file = $data_file")
    println("solver = $solver")
    optimize!(model)

    if primal_status(model) == MOI.FEASIBLE_POINT
        termination_status(model) == MOI.OPTIMAL ||
            @warn "Solver did not certify optimality ($(termination_status(model))); writing dispatch results from the feasible solution."
        genesysmod_power_dispatch_results(model, data, dispatch_resdir,
            "$(year)_$(model_region)_$(emissionPathway)_$(emissionScenario)_$(extr_str_dispatch)")
    else
        println("Termination status:", termination_status(model), ".")
    end

    release_dbs()
    return model, data
end

"""
Write the results of the power sector dispatch, in the layout of the GAMS outputs: hourly
production, demand, curtailment, infeasible generation and net imports per region
(`Output_dispatch`), storage operation (`Output_stor_oper`) and power prices from the duals of
the energy balance in €/MWh (`Output_marginalcosts`).
"""
function genesysmod_power_dispatch_results(model, data, dispatch_resdir, suffix)
    𝓗 = data["Hours"]
    output = DataFrame(Type=String[], Region=String[], Technology=String[], Hour=Int[], Value=Float64[])
    for ((r,v), generation) ∈ data["VariableGeneration"], h ∈ 𝓗
        push!(output, ("prod", r, v, h, generation[h]))
    end
    for (r,d) ∈ data["Dispatchable"], h ∈ 𝓗
        push!(output, ("prod", r, d, h, value(model[:DispatchableGeneration][(r,d),h])))
    end
    for r ∈ data["Regions"], h ∈ 𝓗
        push!(output, ("dem", r, "dem", h, data["Demand"][(r,h)]))
        push!(output, ("cur", r, "cur", h, -value(model[:Curtailment][r,h])))
        push!(output, ("inf", r, "inf", h, value(model[:InfeasibleGeneration][r,h])))
        push!(output, ("flow", r, "flow", h,
            sum(value(model[:PowerFlow][l,h]) for l ∈ data["LinesTo"][r]; init=0.0)
            - sum(value(model[:PowerFlow][l,h]) for l ∈ data["LinesFrom"][r]; init=0.0)))
    end
    CSV.write(joinpath(dispatch_resdir, "Output_dispatch_$(suffix).csv"), output[output.Value .!= 0, :])

    stor_oper = DataFrame(Region=String[], Storage=String[], Hour=Int[], Type=String[], Value=Float64[])
    for (r,s) ∈ data["StorageUnits"], h ∈ 𝓗
        s_in = value(model[:Storage_In][(r,s),h])
        s_out = value(model[:Storage_Out][(r,s),h])
        push!(stor_oper, (r, s, h, "s_in", -s_in))
        push!(stor_oper, (r, s, h, "s_out", s_out))
        push!(stor_oper, (r, s, h, "s_soc", value(model[:Storage_SOC][(r,s),h])))
        push!(stor_oper, (r, s, h, "s_net_out", s_out - s_in))
    end
    CSV.write(joinpath(dispatch_resdir, "Output_stor_oper_$(suffix).csv"), stor_oper[stor_oper.Value .!= 0, :])

    marginalcosts = DataFrame(Region=String[], Hour=Int[], Value=Float64[])
    if has_duals(model)
        for r ∈ data["Regions"], h ∈ 𝓗
            c = constraint_by_name(model, "NEB1_EnergyBalance|$(r)|$(h)")
            c === nothing || push!(marginalcosts, (r, h, dual(c)))
        end
    end
    CSV.write(joinpath(dispatch_resdir, "Output_marginalcosts_$(suffix).csv"), marginalcosts)
end
