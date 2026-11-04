"""
Power sector dispatch (`PowerSectorDispatch`), a port of `genesysmod_dispatch.gms`: an hourly
dispatch of the power sector for all regions with the capacities of an investment run.

Unlike the other dispatch types it does not reuse the investment model; it builds its own small
LP from the investment results (capacities, trade capacities, storage capacities and levels,
power use by sector, resource costs) and the hourly time series. The equation names are those
of the GAMS model.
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

# storage => technology giving its efficiency (output ratio of mode 2, as in GAMS) and losses per
# hour; the power and energy capacities are taken from the investment run
const PSD_STORAGES = [
    "S_PHS" => (technology="D_PHS", losses=0.0),
    "S_Battery_Li-Ion" => (technology="D_Battery_Li-Ion", losses=0.00417),
    "S_Battery_Redox" => (technology="D_Battery_Redox", losses=0.0),
    "S_CAES" => (technology="D_CAES", losses=0.0)]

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
Collect the data of the power sector dispatch: sets, input parameters, investment results and
hourly series, turned into the parameters of genesysmod_dispatch.gms.
"""
function power_dispatch_parameters(s_dispatch::PowerSectorDispatch; year, model_region,
        data_base_region, data_file, hourly_data_file, emissionPathway, emissionScenario,
        inputdir, resultdir, switch_raw_results, extr_str_results, dispatch_week=nothing)

    s_dispatch.priceQuantityCurves ∈ ("none", "h2", "transmission") ||
        error("priceQuantityCurves must be \"none\", \"h2\" or \"transmission\", not \"$(s_dispatch.priceQuantityCurves)\".")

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
    𝓢 = [s for (s, _) ∈ PSD_STORAGES if s ∈ Sets.Storage]
    storage = Dict(PSD_STORAGES)
    if s_dispatch.priceQuantityCurves == "transmission" && s_dispatch.priceQuantity_region ∉ 𝓡
        error("priceQuantity_region $(s_dispatch.priceQuantity_region) is not a region of the model.")
    end

    # technologies discharging the storages: their capacity is the power capacity of the storage
    TechnologyFromStorage = create_daa(in_data, "Par_TechnologyFromStorage", Sets.Technology, 𝓢, 𝓜, [y])
    TechnologyToStorage = create_daa(in_data, "Par_TechnologyToStorage", Sets.Technology, 𝓢, 𝓜, [y])
    discharging = Dict(s => [t for t ∈ Sets.Technology if any(TechnologyFromStorage[t,s,m,y] > 0 for m ∈ 𝓜)] for s ∈ 𝓢)
    𝓣 = unique(vcat(𝓓, 𝓥, [storage[s].technology for s ∈ 𝓢 if storage[s].technology ∈ Sets.Technology],
        [t for s ∈ 𝓢 for t ∈ discharging[s]]))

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
    TotalStorageCapacityAnnual = create_daa(read_investment_result(run, "TotalStorageCapacityAnnual"), "", 𝓢, [y], 𝓡)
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
    𝓗 = isnothing(dispatch_week) ? (1:8760) : ((dispatch_week-1)*168+1):(dispatch_week*168)

    #
    # ####### Generators #############
    #

    has_fuel(d) = haskey(PSD_GENERATOR_FUEL, d) && PSD_GENERATOR_FUEL[d] ∈ 𝓕
    # costs in €/MWh (= k€/GWh), from the resource costs in M€/PJ
    variable_costs = Dict((r,d) => (has_fuel(d) ?
        ResourceCosts[r, PSD_GENERATOR_FUEL[d], y] * InputActivityRatio[r, d, PSD_GENERATOR_FUEL[d], 1, y] * 3.6 : 0.0)
        for r ∈ 𝓡, d ∈ 𝓓)
    # CO2 in Mt/PJ; times the CO2 price in M€/Mt it gives M€/PJ, converted to €/MWh with 3.6 like
    # the variable costs (GAMS leaves out this conversion, so its CO2 costs are 3.6 times too low)
    co2_activity_ratio = Dict(d => (d ∈ PSD_CO2_GENERATORS && has_fuel(d) ?
        EmissionContentPerFuel[PSD_GENERATOR_FUEL[d], "CO2"] * InputActivityRatio[dbr, d, PSD_GENERATOR_FUEL[d], 1, y] *
        EmissionActivityRatio[dbr, d, 1, "CO2", y] : 0.0) for d ∈ 𝓓)
    generation_costs = Dict((r,d) => variable_costs[r,d] + co2_activity_ratio[d] * co2_price * 3.6 for r ∈ 𝓡, d ∈ 𝓓)

    # dispatchable generators with an available capacity (the others are fixed to 0 in GAMS)
    dispatchable = [(r,d) for r ∈ 𝓡 for d ∈ 𝓓 if TotalCapacityAnnual[y,d,r] * AvailabilityFactor[r,d,y] != 0]
    dispatchable_capacity = Dict(g => TotalCapacityAnnual[y,g[2],g[1]] for g ∈ dispatchable)
    availability_factor = Dict(g => AvailabilityFactor[g[1],g[2],y] for g ∈ dispatchable)
    ramping = [g for g ∈ dispatchable if haskey(PSD_RAMPING_FACTOR, g[2])]
    # minimum hourly output (NE2b)
    min_activity = Dict(g => PSD_MIN_ACTIVITY[g[2]] * dispatchable_capacity[g] * availability_factor[g]
        for g ∈ dispatchable if haskey(PSD_MIN_ACTIVITY, g[2]))

    # hydro_energy_budget: energy of the reservoirs (GWh) over the dispatched hours, from their
    # production in the investment run; the minimum output is lowered if it would exceed it
    energy_budget = Dict{Tuple{String,String},Float64}()
    if s_dispatch.hydro_energy_budget
        production = create_daa(read_investment_result(run, "ProductionByTechnologyAnnual"), "", [y], 𝓓, ["Power"], 𝓡)
        for g ∈ dispatchable
            g[2] == "P_Hydro_Reservoir" || continue
            energy_budget[g] = production[y,g[2],"Power",g[1]]*1000/3.6 * length(𝓗)/8760
            if haskey(min_activity, g) && min_activity[g]*length(𝓗) > energy_budget[g]
                @warn "Minimum output of $(g[2]) in $(g[1]) lowered to its energy budget."
                min_activity[g] = energy_budget[g]/length(𝓗)
            end
        end
    end

    # chp_heat_coupling: minimum hourly output (GW) of the CHPs = power produced in the investment
    # run in the modes that also produce heat, spread over the profile of that heat
    chp_minimum = Dict{Tuple{String,String},Vector{Float64}}()
    if s_dispatch.chp_heat_coupling
        activity = create_daa(read_investment_result(run, "TotalAnnualTechnologyActivityByMode"), "", [y], 𝓓, 𝓜, 𝓡)
        heat_series(f) = f ∈ ("Heat_District", "Heat_Buildings") ? "HEAT_LOW" : "HEAT_HIGH"
        for g ∈ dispatchable
            (r,d) = g
            startswith(d, "CHP_") || continue
            coupled = 0.0
            series = nothing
            for m ∈ 𝓜
                heat = [f for f ∈ 𝓕 if startswith(f, "Heat_") && OutputActivityRatio[r,d,f,m,y] > 0]
                (isempty(heat) || OutputActivityRatio[r,d,"Power",m,y] == 0) && continue
                coupled += activity[y,d,m,r] * OutputActivityRatio[r,d,"Power",m,y]
                series = heat_series(first(heat))
            end
            (coupled == 0 || isnothing(series)) && continue
            profile = hour_series(series, r)
            sum(profile) == 0 && continue
            chp_minimum[g] = min.(coupled*1000/3.6 .* profile ./ sum(profile),
                dispatchable_capacity[g]*availability_factor[g])
        end
    end

    # variable generators with a capacity; capacity factor = hourly series * availability factor
    variable = [(r,v) for r ∈ 𝓡 for v ∈ 𝓥 if TotalCapacityAnnual[y,v,r] != 0]
    variable_capacity = Dict(g => TotalCapacityAnnual[y,g[2],g[1]] for g ∈ variable)
    series_of = Dict(PSD_VARIABLE_GENERATORS)
    capacity_factor = Dict(g => hour_series(series_of[g[2]], g[1]) .* AvailabilityFactor[g[1],g[2],y] for g ∈ variable)

    #
    # ####### Transmission #############
    #

    transmission_capacity = Dict((r,rr) => TotalTradeCapacity[y,"Power",r,rr]
        for r ∈ 𝓡 for rr ∈ 𝓡 if r != rr && TotalTradeCapacity[y,"Power",r,rr] != 0)
    arcs = collect(keys(transmission_capacity))
    sort!(arcs)

    # transmission_costs_and_losses: as in the investment model, the importer pays
    # TradeCostFactor*TradeRoute (here in €/MWh) and the exporter the losses
    transmission_costs = Dict(a => 0.0 for a ∈ arcs)
    transmission_losses = Dict(a => 0.0 for a ∈ arcs)
    if s_dispatch.transmission_costs_and_losses
        TradeRoute = create_daa(in_data, "Par_TradeRoute", 𝓡, 𝓡, ["Power"])
        TradeCostFactor = create_daa(in_data, "Par_TradeCostFactor", ["Power"], [y])
        for (r,rr) ∈ arcs
            # arc (r,rr) seen from rr: positive flows are imports of rr from r
            transmission_costs[(r,rr)] = TradeCostFactor["Power",y]*TradeRoute[rr,r,"Power"]*3.6
            transmission_losses[(r,rr)] = POWER_TRADE_LOSS_FACTOR*TradeRoute[rr,r,"Power"]
        end
    end

    #
    # ####### Storages #############
    #

    # power (GW) from the discharging technologies, energy (GWh) from the storage capacity
    storage_capacity_p = Dict((r,s) => sum(TotalCapacityAnnual[y,t,r] for t ∈ discharging[s]; init=0.0) for r ∈ 𝓡, s ∈ 𝓢)
    storage_capacity_e = Dict((r,s) => TotalStorageCapacityAnnual[s,y,r]*1000/3.6 for r ∈ 𝓡, s ∈ 𝓢)
    storages = [(r,s) for r ∈ 𝓡 for s ∈ 𝓢 if storage_capacity_p[r,s] != 0 && storage_capacity_e[r,s] != 0]
    storage_efficiency = Dict(s => (storage[s].technology ∈ 𝓣 ?
        OutputActivityRatio[dbr, storage[s].technology, "Power", 2, y] : 0.0) for s ∈ 𝓢)
    # storage_from_investment: charge and discharge efficiencies of the investment model
    storage_efficiency_in = Dict(s => maximum(TechnologyToStorage[t,s,m,y] for t ∈ Sets.Technology for m ∈ 𝓜) for s ∈ 𝓢)
    storage_efficiency_out = Dict(s => maximum(TechnologyFromStorage[t,s,m,y] for t ∈ Sets.Technology for m ∈ 𝓜) for s ∈ 𝓢)
    if s_dispatch.storage_from_investment
        for s ∈ 𝓢
            (storage_efficiency_in[s] > 0 && storage_efficiency_out[s] > 0) ||
                error("No TechnologyToStorage/TechnologyFromStorage efficiency for $(s) in $(y).")
        end
    end

    # start level (GWh): level of the investment run at the start of the dispatched period, i.e.
    # at its last timeslice before the first hour, or at the start of the year
    level = create_daa(read_investment_result(run, "StorageLevelYearStart"), "", 𝓢, [y], 𝓡)[:, y, :]
    if first(𝓗) > 1
        ts = read_investment_result(run, "StorageLevelTSStart")
        ts = ts[ts[!,2] .== y, :]
        before = filter(<=(first(𝓗)), unique(ts[!,3]))
        if !isempty(before)
            level = create_daa(ts[ts[!,3] .== maximum(before), [1, 4, ncol(ts)]], "", 𝓢, 𝓡)
        end
    end
    storage_startlevel = Dict((r,s) => min(level[s,r]*1000/3.6, storage_capacity_e[r,s]) for (r,s) ∈ storages)

    #
    # ####### Demand #############
    #

    # power use of each sector (GWh) spread over its load profile
    sector_load_curve = Dict{Tuple{String,String},Vector{Float64}}()
    for r ∈ 𝓡, (se, series) ∈ PSD_SECTOR_LOAD_SERIES
        se ∈ 𝓢𝓮 || continue
        sector_demand = se == "Power" ? power_demand[r] :
            sum(UseByTechnologyAnnual[y,t,"Power",r] for t ∈ Sets.Technology if TagTechnologyToSector[t,se] != 0; init=0.0)
        profile = hour_series(series, r)
        sector_load_curve[(r,se)] = sum(profile) != 0 ?
            sector_demand/3.6*1000 .* profile ./ sum(profile) : zeros(length(profile))
    end

    return (year=y, model_region=model_region, emissionPathway=emissionPathway,
        emissionScenario=emissionScenario, regions=𝓡, hours=𝓗, sectors=[se for (se, _) ∈ PSD_SECTOR_LOAD_SERIES if se ∈ 𝓢𝓮],
        dispatchable=dispatchable, dispatchable_capacity=dispatchable_capacity,
        availability_factor=availability_factor, ramping=ramping, min_activity=min_activity,
        energy_budget=energy_budget, chp_minimum=chp_minimum, variable=variable,
        variable_capacity=variable_capacity, capacity_factor=capacity_factor,
        generation_costs=generation_costs, variable_costs=variable_costs, co2_price=co2_price,
        arcs=arcs, transmission_capacity=transmission_capacity,
        transmission_costs=transmission_costs, transmission_losses=transmission_losses, storages=storages,
        storage_capacity_p=storage_capacity_p, storage_capacity_e=storage_capacity_e,
        storage_efficiency=storage_efficiency, storage_efficiency_in=storage_efficiency_in,
        storage_efficiency_out=storage_efficiency_out, storage_losses=Dict(s => storage[s].losses for s ∈ 𝓢),
        storage_startlevel=storage_startlevel, sector_load_curve=sector_load_curve,
        resourcecosts=ResourceCosts)
end

"""
Hourly power demand (GWh) of each region. As in GAMS, the h2 price/quantity curves leave out the
Transformation sector and add `priceQuantity_quantity` to every region (except for the run
computing the baseline flows), and the transmission curves set the demand of
`priceQuantity_region` to 0.
"""
function power_dispatch_demand(p, s_dispatch::PowerSectorDispatch; baseline=false)
    h2 = s_dispatch.priceQuantityCurves == "h2" && !baseline
    demand = Dict(r => sum(p.sector_load_curve[(r,se)] for se ∈ p.sectors if !(h2 && se == "Transformation");
        init=zeros(8760)) .+ (h2 ? s_dispatch.priceQuantity_quantity : 0.0) for r ∈ p.regions)
    if s_dispatch.priceQuantityCurves == "transmission"
        demand[s_dispatch.priceQuantity_region] .= 0
    end
    return demand
end

"""
Build the LP of genesysmod_dispatch.gms for the given hourly demand. `fixed_flows` fixes the
power flows (Dict (r,rr,h) => value) for the second stage of the h2 price/quantity curves;
`capacity_margin` is added to the transmission capacities, as GAMS does (0.001) when the fixed
flows come from a baseline file.
"""
function power_dispatch_model(p, demand, s_dispatch::PowerSectorDispatch; fixed_flows=nothing, capacity_margin=0.0)
    𝓡 = p.regions
    𝓗 = p.hours
    arcs = p.arcs
    arc_set = Set(arcs)
    transmission_capacity = Dict(a => p.transmission_capacity[a] + capacity_margin for a ∈ arcs)

    model = JuMP.Model()

    @variable(model, DispatchableGeneration[p.dispatchable, 𝓗] >= 0)
    @variable(model, DispatchableGeneration_up[p.ramping, 𝓗] >= 0)
    @variable(model, DispatchableGeneration_down[p.ramping, 𝓗] >= 0)
    @variable(model, VariableGeneration[p.variable, 𝓗] >= 0)
    @variable(model, Storage_In[p.storages, 𝓗] >= 0)
    @variable(model, Storage_Out[p.storages, 𝓗] >= 0)
    @variable(model, Storage_SOC[p.storages, 𝓗] >= 0)
    @variable(model, Curtailment[𝓡, 𝓗] >= 0)
    @variable(model, PowerFlow[arcs, 𝓗])
    @variable(model, PowerFlow_positive[arcs, 𝓗] >= 0)
    @variable(model, PowerFlow_negative[arcs, 𝓗] >= 0)
    @variable(model, InfeasibleGeneration[𝓡, 𝓗] >= 0)
    @variable(model, InfeasibleGeneration_neg[𝓡, 𝓗] >= 0)

    # NE0_Obj; the eps-weighted terms (storage output, curtailment, absolute flows) cost nothing,
    # the import costs are 0 unless transmission_costs_and_losses is set
    @objective(model, MOI.MIN_SENSE,
        sum(DispatchableGeneration[g,h] * p.generation_costs[g] for g ∈ p.dispatchable for h ∈ 𝓗; init=0.0)
        + sum(PowerFlow_positive[a,h] * p.transmission_costs[a] for a ∈ arcs for h ∈ 𝓗 if p.transmission_costs[a] != 0; init=0.0)
        + PSD_INFEASIBILITY_PENALTY * sum(InfeasibleGeneration[r,h] + InfeasibleGeneration_neg[r,h] for r ∈ 𝓡 for h ∈ 𝓗))

    for g ∈ p.dispatchable, h ∈ 𝓗
        (r,d) = g
        @constraint(model, DispatchableGeneration[g,h] <= p.dispatchable_capacity[g]*p.availability_factor[g],
            base_name="NE2a_DispGeneration1|$(r)|$(d)|$(h)")
        if haskey(p.min_activity, g)
            @constraint(model, DispatchableGeneration[g,h] >= p.min_activity[g],
                base_name="NE2b_DispGenerationMinActivity|$(r)|$(d)|$(h)")
        end
        if haskey(p.chp_minimum, g)
            @constraint(model, DispatchableGeneration[g,h] >= p.chp_minimum[g][h],
                base_name="Add_CHPHeatCoupling|$(r)|$(d)|$(h)")
        end
    end

    for (g, budget) ∈ p.energy_budget
        @constraint(model, sum(DispatchableGeneration[g,h] for h ∈ 𝓗) <= budget,
            base_name="Add_HydroEnergyBudget|$(g[1])|$(g[2])")
    end

    for g ∈ p.variable, h ∈ 𝓗
        (r,v) = g
        if p.capacity_factor[g][h] != 0
            @constraint(model, VariableGeneration[g,h] == p.variable_capacity[g]*p.capacity_factor[g][h],
                base_name="NE2c_VarGeneration|$(r)|$(v)|$(h)")
        else
            fix(VariableGeneration[g,h], 0; force=true)
        end
    end

    investment_storage = s_dispatch.storage_from_investment
    for u ∈ p.storages, h ∈ 𝓗
        (r,s) = u
        # GAMS splits the round-trip efficiency in two; storage_from_investment uses the charge
        # and discharge efficiencies of the investment model
        eff_in = investment_storage ? p.storage_efficiency_in[s] : (1+p.storage_efficiency[s])/2
        eff_out = investment_storage ? p.storage_efficiency_out[s] : (1+p.storage_efficiency[s])/2
        # the level before the first hour is the start level in NE3 but 0 in NE5a in GAMS;
        # storage_from_investment uses the start level in both
        previous = h == first(𝓗) ? nothing : Storage_SOC[u,h-1]
        previous_soc = isnothing(previous) ? (investment_storage ? p.storage_startlevel[u] : 0.0) : previous
        @constraint(model, (isnothing(previous) ? p.storage_startlevel[u] : previous*(1-p.storage_losses[s]))
            + Storage_In[u,h]*eff_in - Storage_Out[u,h]/eff_out == Storage_SOC[u,h],
            base_name="NE3_StorageSOC|$(r)|$(s)|$(h)")
        @constraint(model, Storage_In[u,h] <= p.storage_capacity_p[u],
            base_name="NE4a_StorageST_IN_p|$(r)|$(s)|$(h)")
        @constraint(model, Storage_Out[u,h] <= p.storage_capacity_p[u],
            base_name="NE4b_StorageST_OUT_p|$(r)|$(s)|$(h)")
        @constraint(model, Storage_Out[u,h] <= previous_soc,
            base_name="NE5a_StorageST_OUT_soc|$(r)|$(s)|$(h)")
        @constraint(model, Storage_In[u,h] <= p.storage_capacity_e[u] - previous_soc,
            base_name="NE5a_StorageST_IN_soc|$(r)|$(s)|$(h)")
    end
    if investment_storage
        for u ∈ p.storages
            @constraint(model, Storage_SOC[u,last(𝓗)] >= p.storage_startlevel[u],
                base_name="Add_StorageEndLevel|$(u[1])|$(u[2])")
        end
    end

    for g ∈ p.ramping, h ∈ 𝓗
        (r,d) = g
        if h == first(𝓗)
            fix(DispatchableGeneration_up[g,h], 0; force=true)
            fix(DispatchableGeneration_down[g,h], 0; force=true)
            continue
        end
        @constraint(model, DispatchableGeneration[g,h] - DispatchableGeneration[g,h-1]
            == DispatchableGeneration_up[g,h] - DispatchableGeneration_down[g,h],
            base_name="NR1_ProductionChange|$(r)|$(d)|$(h)")
        @constraint(model, DispatchableGeneration_up[g,h] <= p.dispatchable_capacity[g]*PSD_RAMPING_FACTOR[d],
            base_name="NR2_RampingUpLimit|$(r)|$(d)|$(h)")
        @constraint(model, DispatchableGeneration_down[g,h] <= p.dispatchable_capacity[g]*PSD_RAMPING_FACTOR[d],
            base_name="NR3_RampingDownLimit|$(r)|$(d)|$(h)")
    end

    for a ∈ arcs, h ∈ 𝓗
        (r,rr) = a
        # PowerFlow(rr,r) is fixed to 0 in GAMS when there is no capacity from rr to r
        @constraint(model, PowerFlow[a,h] == ((rr,r) ∈ arc_set ? -PowerFlow[(rr,r),h] : 0),
            base_name="NF1_ReverseFlow|$(r)|$(rr)|$(h)")
        @constraint(model, PowerFlow[a,h] <= transmission_capacity[a],
            base_name="NF2a_NtcPos|$(r)|$(rr)|$(h)")
        @constraint(model, PowerFlow[a,h] >= -transmission_capacity[a],
            base_name="NF2b_NtcNeg|$(r)|$(rr)|$(h)")
        @constraint(model, PowerFlow[a,h] == PowerFlow_positive[a,h] - PowerFlow_negative[a,h],
            base_name="NF3_AbsoluteFlowHelper|$(r)|$(rr)|$(h)")
        if !isnothing(fixed_flows)
            fix(PowerFlow[a,h], get(fixed_flows, (r,rr,h), 0.0); force=true)
        end
    end

    inflows = Dict(r => [a for a ∈ arcs if a[2] == r] for r ∈ 𝓡)

    if s_dispatch.priceQuantityCurves == "transmission"
        tag_import = s_dispatch.priceQuantity_type == "import" ? 1 : s_dispatch.priceQuantity_type == "export" ? -1 : 0
        reg = s_dispatch.priceQuantity_region
        for h ∈ 𝓗
            @constraint(model, sum(PowerFlow[a,h] for a ∈ inflows[reg]; init=0)
                + InfeasibleGeneration[reg,h] - InfeasibleGeneration_neg[reg,h]
                == s_dispatch.priceQuantity_quantity * tag_import,
                base_name="Add_PriceQuantityConstraint|$(h)")
        end
    end

    for r ∈ 𝓡
        generators = [g for g ∈ p.dispatchable if g[1] == r]
        variable_generators = [g for g ∈ p.variable if g[1] == r]
        units = [u for u ∈ p.storages if u[1] == r]
        for h ∈ 𝓗
            demand[r][h] == 0 && continue
            @constraint(model,
                sum(DispatchableGeneration[g,h] for g ∈ generators; init=0)
                + sum(VariableGeneration[g,h] for g ∈ variable_generators; init=0)
                + InfeasibleGeneration[r,h]
                + sum(Storage_Out[u,h] for u ∈ units; init=0)
                - sum(Storage_In[u,h] for u ∈ units; init=0)
                + sum(_power_dispatch_net_import(model, p, a, h) for a ∈ inflows[r]; init=0)
                == demand[r][h] + Curtailment[r,h],
                base_name="NEB1_EnergyBalance|$(r)|$(h)")
        end
    end

    return model
end

"""
Net import over arc `a` = (rr,r) into r: PowerFlow as in GAMS, or with losses the imports minus
the exports increased by the losses, which the exporting region pays as in the investment model.
"""
function _power_dispatch_net_import(model, p, a, h)
    p.transmission_losses[a] == 0 && return model[:PowerFlow][a,h]
    return model[:PowerFlow_positive][a,h] - model[:PowerFlow_negative][a,h]*(1+p.transmission_losses[a])
end

function _power_dispatch_baseline_file(p, dispatch_resdir)
    joinpath(dispatch_resdir, "01_Baseline_$(p.year)_$(p.model_region)_$(p.emissionPathway)_$(p.emissionScenario).csv")
end

"Power flows of the baseline (Dict (r,rr,h) => value, rounded to 5 digits as in GAMS), or nothing."
function _read_power_dispatch_baseline(p, dispatch_resdir)
    fn = _power_dispatch_baseline_file(p, dispatch_resdir)
    isfile(fn) || return nothing
    return Dict((String(row.Region), String(row.Region2), row.Hour) => round(row.Value; digits=5)
        for row ∈ eachrow(CSV.read(fn, DataFrame)))
end

"""
Build the power sector dispatch model, for the first solve of the run. A previous investment
run is necessary to read in the investment decisions and the resource costs.
"""
function genesysmod_build_model_power_dispatch(s_dispatch::PowerSectorDispatch; resultdir, kwargs...)
    p = power_dispatch_parameters(s_dispatch; resultdir=resultdir, kwargs...)
    if s_dispatch.priceQuantityCurves == "h2"
        baseline = s_dispatch.priceQuantity_use_base_file ?
            _read_power_dispatch_baseline(p, joinpath(resultdir, "PowerSectorDispatch")) : nothing
        if isnothing(baseline)
            return power_dispatch_model(p, power_dispatch_demand(p, s_dispatch; baseline=true), s_dispatch), p
        end
        return power_dispatch_model(p, power_dispatch_demand(p, s_dispatch), s_dispatch;
            fixed_flows=baseline, capacity_margin=0.001), p
    end
    return power_dispatch_model(p, power_dispatch_demand(p, s_dispatch), s_dispatch), p
end

"""
Run the power sector dispatch (`PowerSectorDispatch`): an hourly dispatch of the power sector
for all regions, with the capacities of a previous investment run. Called by
`genesysmod_dispatch` when `switch_dispatch` is a `PowerSectorDispatch`.

With `priceQuantityCurves = "h2"` the power flows are fixed to those of a baseline: read from
`01_Baseline_*.csv` if it exists and `priceQuantity_use_base_file` is set, otherwise computed by
a first solve without the extra demand and written to that file.
"""
function genesysmod_power_dispatch(s_dispatch::PowerSectorDispatch; solver, year, model_region,
        data_base_region, data_file, hourly_data_file, threads, emissionPathway, emissionScenario,
        inputdir, resultdir, switch_raw_results, extr_str_results, extr_str_dispatch,
        dispatch_week=nothing, solver_log=true, solver_attr=Dict(), switch_results_db=0)

    dispatch_resdir = joinpath(resultdir, "PowerSectorDispatch")
    isdir(dispatch_resdir) || mkdir(dispatch_resdir)

    model, p = genesysmod_build_model_power_dispatch(s_dispatch; year=year,
        model_region=model_region, data_base_region=data_base_region, data_file=data_file,
        hourly_data_file=hourly_data_file, emissionPathway=emissionPathway,
        emissionScenario=emissionScenario, inputdir=inputdir, resultdir=resultdir,
        switch_raw_results=switch_raw_results, extr_str_results=extr_str_results,
        dispatch_week=dispatch_week)

    # solver options as in the gurobi.opt / cplex.opt of genesysmod_dispatch.gms
    function solve!(model)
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
        optimize!(model)
        feasible = primal_status(model) == MOI.FEASIBLE_POINT
        feasible || println("Termination status:", termination_status(model), ".")
        feasible && termination_status(model) != MOI.OPTIMAL &&
            @warn "Solver did not certify optimality ($(termination_status(model))); using the feasible solution."
        return feasible
    end

    println("model_region = $model_region")
    println("data_file = $data_file")
    println("solver = $solver")

    baseline_run = s_dispatch.priceQuantityCurves == "h2" &&
        (!s_dispatch.priceQuantity_use_base_file || isnothing(_read_power_dispatch_baseline(p, dispatch_resdir)))
    baseline_run && println("No base file used: computing the power flows of the baseline first.")
    feasible = solve!(model)

    if feasible && baseline_run
        flows = Dict((a[1], a[2], h) => value(model[:PowerFlow][a,h]) for a ∈ p.arcs for h ∈ p.hours)
        println("Writing the base file for the next runs.")
        CSV.write(_power_dispatch_baseline_file(p, dispatch_resdir),
            DataFrame([(Region=k[1], Region2=k[2], Hour=k[3], Value=v) for (k,v) ∈ flows if v != 0]))
        println("Computing the second stage with fixed power flows.")
        model = power_dispatch_model(p, power_dispatch_demand(p, s_dispatch), s_dispatch; fixed_flows=flows)
        feasible = solve!(model)
    end

    if feasible
        suffix = "$(year)_$(model_region)_$(emissionPathway)_$(emissionScenario)_$(extr_str_dispatch)"
        if s_dispatch.priceQuantityCurves == "h2" && s_dispatch.priceQuantity_quantity != 0
            suffix *= "_h2_$(s_dispatch.priceQuantity_quantity)"
        elseif s_dispatch.priceQuantityCurves == "transmission" && s_dispatch.priceQuantity_quantity != 0
            suffix *= "_$(s_dispatch.priceQuantity_region)_$(s_dispatch.priceQuantity_type)$(s_dispatch.priceQuantity_quantity)"
        end
        genesysmod_power_dispatch_results(model, p, power_dispatch_demand(p, s_dispatch), s_dispatch,
            dispatch_resdir, suffix, switch_results_db)
    end

    release_dbs()
    return model, Dict("Parameters" => p, "ResourceCosts" => p.resourcecosts)
end

"""
Write the results of the power sector dispatch, in the layout of the GAMS outputs: hourly
production, demand, curtailment, infeasible generation and net imports per region
(`Output_dispatch`), storage operation (`Output_stor_oper`, not for price/quantity runs) and the
duals of the energy balance in €/MWh (`Output_marginalcosts`). With `switch_results_db = 1`
the same tables go to the database of the dispatch result directory.
"""
function genesysmod_power_dispatch_results(model, p, demand, s_dispatch, dispatch_resdir, suffix, switch_results_db)
    𝓗 = p.hours
    tables = Pair{String,DataFrame}[]

    output = DataFrame(Type=String[], Region=String[], Technology=String[], Hour=Int[], Value=Float64[])
    for g ∈ p.variable, h ∈ 𝓗
        push!(output, ("prod", g[1], g[2], h, value(model[:VariableGeneration][g,h])))
    end
    for g ∈ p.dispatchable, h ∈ 𝓗
        push!(output, ("prod", g[1], g[2], h, value(model[:DispatchableGeneration][g,h])))
    end
    for r ∈ p.regions, h ∈ 𝓗
        push!(output, ("dem", r, "dem", h, demand[r][h]))
        push!(output, ("cur", r, "cur", h, -value(model[:Curtailment][r,h])))
        push!(output, ("inf", r, "inf", h, value(model[:InfeasibleGeneration][r,h])))
        push!(output, ("flow", r, "flow", h,
            sum(value(_power_dispatch_net_import(model, p, a, h)) for a ∈ p.arcs if a[2] == r; init=0.0)))
    end
    push!(tables, "dispatch" => output[output.Value .!= 0, :])

    if s_dispatch.priceQuantity_quantity == 0
        stor_oper = DataFrame(Region=String[], Storage=String[], Hour=Int[], Type=String[], Value=Float64[])
        for u ∈ p.storages, h ∈ 𝓗
            s_in = value(model[:Storage_In][u,h])
            s_out = value(model[:Storage_Out][u,h])
            push!(stor_oper, (u[1], u[2], h, "s_in", -s_in))
            push!(stor_oper, (u[1], u[2], h, "s_out", s_out))
            push!(stor_oper, (u[1], u[2], h, "s_soc", value(model[:Storage_SOC][u,h])))
            push!(stor_oper, (u[1], u[2], h, "s_net_out", s_out - s_in))
        end
        push!(tables, "stor_oper" => stor_oper[stor_oper.Value .!= 0, :])
    end

    marginalcosts = DataFrame(Region=String[], Hour=Int[], Value=Float64[])
    if has_duals(model)
        for r ∈ p.regions, h ∈ 𝓗
            c = constraint_by_name(model, "NEB1_EnergyBalance|$(r)|$(h)")
            c === nothing || push!(marginalcosts, (r, h, dual(c)))
        end
    end
    push!(tables, "marginalcosts" => marginalcosts)

    for (name, df) ∈ tables
        CSV.write(joinpath(dispatch_resdir, "Output_$(name)_$(suffix).csv"), df)
    end
    if switch_results_db == 1
        run = (model_region=p.model_region, emissionPathway=p.emissionPathway, emissionScenario=p.emissionScenario)
        con = _db_connect(joinpath(dispatch_resdir, DB_FILENAME))
        for (name, df) ∈ tables
            table = "output_power_" * name
            _db_attempt(() -> _db_write_scenario!(con, table, _with_run_context(df, run, suffix), suffix), table)
        end
    end
end
