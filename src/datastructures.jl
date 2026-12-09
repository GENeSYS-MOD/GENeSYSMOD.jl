"""
InputClass - Abstract type for the inputs
"""
abstract type InputClass end

"""
Tags - The different tags used in the model to map across sets and subsets
"""
struct Tags <: InputClass
    TagTechnologyToSubsets::Dict{String,Array{String}}
    TagFuelToSubsets::Dict{String,Array{String}}
    TagRegionToSubsets::Dict{String,Array{String}}
    TagDemandFuelToSector::JuMP.Containers.DenseAxisArray
    TagElectricTechnology::JuMP.Containers.DenseAxisArray
    TagTechnologyToModalType::JuMP.Containers.DenseAxisArray
    TagTechnologyToSector::JuMP.Containers.DenseAxisArray
    RETagTechnology::JuMP.Containers.DenseAxisArray
    RETagFuel::JuMP.Containers.DenseAxisArray
    TagDispatchableTechnology::JuMP.Containers.DenseAxisArray
    TagModalTypeToModalGroups::JuMP.Containers.DenseAxisArray
    TagCanFuelBeTraded::JuMP.Containers.DenseAxisArray
end

"""
AbstractDispatchType - Type of dispatch to be used in the dispatch run.
"""
abstract type AbstractDispatchType end
"""
NoDispatch - No dispatch to be run. The type is used for investment runs.
"""
struct NoDispatch <: AbstractDispatchType end
"""
OneNodeSimple - The dispatch is conducted for the `considered_region` in isolation from bordering
regions, with all sectors and the capacities of the investment run. Simplest and fastest; suited
to study the self-sufficiency of a region, but overstates its flexibility needs if it relies on
trade. See the manual page on dispatch runs.
"""
struct OneNodeSimple <: AbstractDispatchType
    considered_region::String
end
"""
TwoNodes - The dispatch is conducted for the `considered_region` and another dummy region "Rest"
consisting of an aggregation of the other regions, with all sectors and the capacities of the
investment run. Captures trade simply; the rest of the system acts as a copper plate.
"""
struct TwoNodes <: AbstractDispatchType
    considered_region::String
end
"""
OneNodeStorage - The dispatch is conducted for the `considered_region` while the interaction with
the rest of the system is modeled as storages (one per tradable fuel, limited by the trade
capacity, with the annual net trade of the investment run). Keeps the annual trade of the
investment run while its timing adapts; the neighbours are a flexible buffer.
"""
struct OneNodeStorage <: AbstractDispatchType
    considered_region::String
end
"""
PowerSectorDispatch - The dispatch covers only the power sector, for all regions and every hour
of the year (port of `genesysmod_dispatch.gms`). The demand of the other sectors for power is
taken from the investment run. Settings, named as in GAMS:
- `co2_price` (M€/Mt) overrides the `EmissionsPenalty` of the `data_base_region`.
- `priceQuantityCurves`: `"none"`, `"h2"` (extra demand of `priceQuantity_quantity` GW in every
  region without the Transformation sector, with the power flows fixed to a baseline) or
  `"transmission"` (`priceQuantity_quantity` GW imported to or exported from
  `priceQuantity_region` every hour, per `priceQuantity_type` `"import"`/`"export"`).
- `priceQuantity_use_base_file`: for `"h2"`, read the baseline flows from the base file of a
  previous run if it exists.
Improvements over the GAMS dispatch, off by default so that the GAMS formulation is kept:
- `hydro_energy_budget`: reservoir hydro produces at most its production in the investment run
  (prorated to the dispatched hours) instead of being limited by its capacity only.
- `chp_heat_coupling`: CHPs produce at least the power tied to their heat production in the
  investment run (modes producing both), spread over the heat profile.
- `storage_from_investment`: charge/discharge efficiencies from `TechnologyToStorage` /
  `TechnologyFromStorage` (GAMS uses the output ratio of the discharging technology, 1 in the
  current data), the start level available in the first hour, and the storages ending at least
  at their start level.
- `transmission_costs_and_losses`: power trade costs and losses as in the investment model
  (`TradeCostFactor` and the loss factor times `TradeRoute`).
"""
Base.@kwdef struct PowerSectorDispatch <: AbstractDispatchType
    co2_price::Union{Nothing,Float64} = nothing
    priceQuantityCurves::String = "none"
    priceQuantity_region::String = "AT"
    priceQuantity_quantity::Float64 = 0.0
    priceQuantity_type::String = "export"
    priceQuantity_use_base_file::Bool = true
    hydro_energy_budget::Bool = false
    chp_heat_coupling::Bool = false
    storage_from_investment::Bool = false
    transmission_costs_and_losses::Bool = false
end

"""
AbstractInfeasibilityTechs - abstract type for switch_infeasibility_tech.
"""
abstract type AbstractInfeasibilityTechs end
"""
WithInfeasibilityTechs - type to use when infeasibility techs are desired in the model.
Typically they are used to help troubleshoot infeasibility as they provide a relaxation that
allow the model to solve and to find the origin of theinfeasibility in the results.
"""
struct WithInfeasibilityTechs <: AbstractInfeasibilityTechs end
"""
NoInfeasibilityTechs - type to use when the infeasibility techs are not needed.
"""
struct NoInfeasibilityTechs <: AbstractInfeasibilityTechs end

"""
AbstractAggregationMode - Abstract type for the methode of aggregation used in the dispatch.
"""
abstract type AbstractAggregationMode end
"""
Sum - aggregation method summing all values
"""
struct Sum <: AbstractAggregationMode end
"""
Mean - aggregation method taking the mean of the values.
"""
struct Mean <: AbstractAggregationMode end

"""
RawResultType - abstract type for the format of raw results desired.
"""
abstract type RawResultType end
"""
CSVResult - Raw results will be printed in CSV format. Each variable will have its CSV file named after the variable.
"""
struct CSVResult <: RawResultType end
"""
TXTResult - Raw results will be printed in TXT format. A single txt file containing all
values will be printed. This type as an argument `filename` used to define the name to
use for the txt file. By default the argument takes the value "results".
"""
struct TXTResult <: RawResultType
    filename::String
end
function TXTResult()
    return TXTResult("results")
end
"""
TXTandCSV - Raw results will be printed in both TXT and CSV formats.
"""
struct TXTandCSV <: RawResultType
    filename::String
end
function TXTandCSV()
    return TXTandCSV("results")
end
"""
NoRawResult - The raw results will not be printed.
"""
struct NoRawResult <: RawResultType end

"""
All the parameters read for a model run

# Extended
# Fields
- **`StartYear ::Int`** First year of the study horizon.\n
- **`YearSplit ::JuMP.Containers.DenseAxisArray`** Weighting factors of the each timeslice,
     i.e. how much of the whole year is represented by a given tiomeslice. \n
- **`SpecifiedAnnualDemand ::JuMP.Containers.DenseAxisArray`** Total specified demand for a year.\n
- **`SpecifiedDemandProfile ::JuMP.Containers.DenseAxisArray`** Annual fraction of
    energy-service or commodity demand that is required in each time slice. For each
    year, all the defined SpecifiedDemandProfile input values should sum up to 1.\n
- **`RateOfDemand ::JuMP.Containers.DenseAxisArray`** Rate of Demand in each timeslice.\n
- **`Demand ::JuMP.Containers.DenseAxisArray`** Amount of demand in each timeslice.\n
- **`CapacityToActivityUnit ::JuMP.Containers.DenseAxisArray`** Conversion factor relating
    the energy that would be produced when one unit of capacity is fully used in one year.\n
- **`CapacityFactor ::JuMP.Containers.DenseAxisArray`** Capacity available per each
    TimeSlice expressed as a fraction of the total installed capacity, with values ranging
    from 0 to 1. It gives the possibility to account for forced outages or variable renewable generation. \n
- **`AvailabilityFactor ::JuMP.Containers.DenseAxisArray`** Maximum time a technology can
    run in the whole year, as a fraction of the year ranging from 0 to 1. It gives the
    possibility to account for planned outages.\n
- **`OperationalLife ::JuMP.Containers.DenseAxisArray`** Useful lifetime of a technology,
    expressed in years.\n
- **`ResidualCapacity ::JuMP.Containers.DenseAxisArray`** Amount of capacity from the capacity
existing in the system in the start year to remain in the given year.\n
- **`InputActivityRatio ::JuMP.Containers.DenseAxisArray`** Rate of use of a fuel by a
    technology, as a ratio of the rate of activity. Used to express technology efficiencies.\n
- **`OutputActivityRatio ::JuMP.Containers.DenseAxisArray`** Rate of fuel output from a
    technology, as a ratio of the rate of activity.\n
- **`TagDispatchableTechnology ::JuMP.Containers.DenseAxisArray`** Tag defining if a technology
can be dispatched.\n
- **`RegionalBaseYearProduction ::JuMP.Containers.DenseAxisArray`** Amount of energy produced by
technologies in the start year. Used if switch_base_year_bounds is set to 1.\n
- **`RegionalCCSLimit ::JuMP.Containers.DenseAxisArray`** Total amount of storeable emissions
    in a certain region over the entire modelled period.\n
- **`CapitalCost ::JuMP.Containers.DenseAxisArray`** Capital investment cost of a technology,
    per unit of capacity.\n
- **`VariableCost ::JuMP.Containers.DenseAxisArray`** Cost of a technology for a given mode
    of operation (e.g., Variable O&M cost, fuel costs, etc.), per unit of activity.\n
- **`FixedCost ::JuMP.Containers.DenseAxisArray`** Fixed O&M cost of a technology, per unit
    of capacity.\n
- **`StorageLevelStart ::JuMP.Containers.DenseAxisArray`** Level of storage at the beginning
    of first modelled year, in units of activity.\n
- **`MinStorageCharge ::JuMP.Containers.DenseAxisArray`** Sets a lower bound to the amount
    of energy stored, as a fraction of the maximum, with a number ranging between 0 and 1.
    The storage facility cannot be emptied below this level.\n
- **`OperationalLifeStorage ::JuMP.Containers.DenseAxisArray`** Useful lifetime of the
    storage facility.\n
- **`CapitalCostStorage ::JuMP.Containers.DenseAxisArray`** Binary parameter linking a
    technology to the storage facility it charges. It has value 0 if the technology and the
    storage facility are not linked, 1 if they are.\n
- **`ResidualStorageCapacity ::JuMP.Containers.DenseAxisArray`** Binary parameter linking a
    storage facility to the technology it feeds. It has value 0 if the technology and the
    storage facility are not linked, 1 if they are.\n
- **`TechnologyToStorage ::JuMP.Containers.DenseAxisArray`** Binary parameter linking a
    technology to the storage facility it charges. It has value 1 if the technology and the
    storage facility are linked, 0 otherwise.\n
- **`TechnologyFromStorage ::JuMP.Containers.DenseAxisArray`** Binary parameter linking a
    storage facility to the technology it feeds. It has value 1 if the technology and the
    storage facility are linked, 0 otherwise.\n
- **`StorageMaxCapacity ::JuMP.Containers.DenseAxisArray`** Maximum storage capacity.\n
- **`TotalAnnualMaxCapacity ::JuMP.Containers.DenseAxisArray`** Total maximum existing
    (residual plus cumulatively installed) capacity allowed for a technology in a specified
    year.\n
- **`TotalAnnualMinCapacity ::JuMP.Containers.DenseAxisArray`** Total minimum existing
    (residual plus cumulatively installed) capacity allowed for a technology in a specified
    year.\n
- **`TagTechnologyToSector ::JuMP.Containers.DenseAxisArray`** Links technologies to sectors. \n
- **`AnnualSectoralEmissionLimit ::JuMP.Containers.DenseAxisArray`** Annual upper limit for
    a specific emission generated in a certain sector for the whole modelled region.\n
- **`TotalAnnualMaxCapacityInvestment ::JuMP.Containers.DenseAxisArray`** Maximum capacity of
    a technology, expressed in power units.\n
- **`TotalAnnualMinCapacityInvestment ::JuMP.Containers.DenseAxisArray`** Minimum capacity of
    a technology, expressed in power units.\n
- **`TotalTechnologyAnnualActivityUpperLimit ::JuMP.Containers.DenseAxisArray`** Total maximum
    level of activity allowed for a technology in one year.\n
- **`TotalTechnologyAnnualActivityLowerLimit ::JuMP.Containers.DenseAxisArray`** Total minimum
    level of activity allowed for a technology in one year.\n
- **`TotalTechnologyModelPeriodActivityUpperLimit ::JuMP.Containers.DenseAxisArray`** Total
    maximum level of activity allowed for a technology in the entire modelled period.\n
- **`TotalTechnologyModelPeriodActivityLowerLimit ::JuMP.Containers.DenseAxisArray`** Total
    minimum level of activity allowed for a technology in the entire modelled period.\n
- **`ReserveMarginTagTechnology ::JuMP.Containers.DenseAxisArray`** Binary parameter tagging
    the technologies that are allowed to contribute to the reserve margin. It has value 1
    for the technologies allowed, 0 otherwise.\n
- **`ReserveMarginTagFuel ::JuMP.Containers.DenseAxisArray`** Binary parameter tagging the
    fuels to which the reserve margin applies. It has value 1 if the reserve margin applies
    to the fuel, 0 otherwise.\n
- **`ReserveMargin ::JuMP.Containers.DenseAxisArray`** Minimum level of the reserve margin
    required to be provided for all the tagged commodities, by the tagged technologies.
    If no reserve margin is required, the parameter will have value 1; if, for instance, 20%
    reserve margin is required, the parameter will have value 1.2.\n
- **`RETagTechnology ::JuMP.Containers.DenseAxisArray`** Tag to identify renewable technologies.\n
- **`RETagFuel ::JuMP.Containers.DenseAxisArray`** Tag to identify renewable fuels.\n
- **`REMinProductionTarget ::JuMP.Containers.DenseAxisArray`** Minimum production from renewable
    technologies.\n
- **`EmissionActivityRatio ::JuMP.Containers.DenseAxisArray`** Emission factor of a
    technology per unit of activity, per mode of operation.\n
- **`EmissionContentPerFuel ::JuMP.Containers.DenseAxisArray`** Defines the emission contents
    per fuel.\n
- **`EmissionsPenalty ::JuMP.Containers.DenseAxisArray`** Monetary penalty per unit of emission.\n
- **`EmissionsPenaltyTagTechnology ::JuMP.Containers.DenseAxisArray`** Activates or deactivates
    emission penalties for specific technologies.\n
- **`AnnualExogenousEmission ::JuMP.Containers.DenseAxisArray`** Additional annual emissions,
    on top of those computed endogenously by the model.\n
- **`AnnualEmissionLimit ::JuMP.Containers.DenseAxisArray`** Annual upper limit for a specific
    emission generated in the whole modelled region.\n
- **`RegionalAnnualEmissionLimit ::JuMP.Containers.DenseAxisArray`** Annual upper limit for
    a specific emission generated in a certain modelled region.\n
- **`ModelPeriodExogenousEmission ::JuMP.Containers.DenseAxisArray`** Additional emissions
    over the entire modelled period, on top of those computed endogenously by the model.\n
- **`AnnualMinNewCapacity ::JuMP.Containers.DenseAxisArray`** Minimum new capacity added annually.\n
- **`AnnualMaxNewCapacity ::JuMP.Containers.DenseAxisArray`** Maximum new capacity added annually.\n
- **`DistrictHeatDemand ::JuMP.Containers.DenseAxisArray`** Defines the total demand for district heat across the year. Unit: PJ\n
- **`DistrictHeatSplit ::JuMP.Containers.DenseAxisArray`** Defines the share of district heat
for the Buildings and Industry sector across the year. This is a lower bound. Unit: Factor\n
- **`ModelPeriodEmissionLimit ::JuMP.Containers.DenseAxisArray`** Total model period upper
    limit for a specific emission generated in the whole modelled region.\n
- **`RegionalModelPeriodEmissionLimit ::JuMP.Containers.DenseAxisArray`** Total model period
    upper limit for a specific emission generated in a certain modelled region.\n
- **`CurtailmentCostFactor ::JuMP.Containers.DenseAxisArray`** Costs per curtailed unit of
    activity for certain fuels and years (`Par_CurtailmentCostFactor`; 0.1 where the data
    gives no value).\n
- **`TradeRoute ::JuMP.Containers.DenseAxisArray`** Sets the distance in km from one region
    to another. Also controls the ability to trade on fuel from a region to another.\n
- **`TradeCosts ::JuMP.Containers.DenseAxisArray`** Costs for trading one unit of energy from
    one region to another.\n
- **`TradeLossFactor ::JuMP.Containers.DenseAxisArray`** Factor for the amount of losses per
    kilometer of a given fuel\n
- **`TradeRouteInstalledCapacity ::JuMP.Containers.DenseAxisArray`** Installed transmission
    capacity between nodes.\n
- **`TradeLossBetweenRegions ::JuMP.Containers.DenseAxisArray`** Percentage loss of traded
    fuel from one region to another. Used to model losses in power transmission networks.\n
- **`CommissionedTradeCapacity ::JuMP.Containers.DenseAxisArray`** Transmission line already
    commissioned.\n
- **`TradeCapacity ::JuMP.Containers.DenseAxisArray`** Initial capacity for trading fuels
    from one region to another.\n
- **`TradeCapacityGrowthCosts ::JuMP.Containers.DenseAxisArray`** Costs for adding one unit
    of additional trade capacity per km from one region to another.\n
- **`GrowthRateTradeCapacity ::JuMP.Containers.DenseAxisArray`** Upper limit for adding
    additional trade capacities. Given as maximal percentage increase of installed capacity.\n
- **`SelfSufficiency ::JuMP.Containers.DenseAxisArray`** Lower bound that limits the imports
    of fuels in as specific year and region.\n
- **`RampingUpFactor ::Union{Nothing,JuMP.Containers.DenseAxisArray}`** Defines how much of
    the built capacity can be activated each timeslice.\n
- **`RampingDownFactor ::Union{Nothing,JuMP.Containers.DenseAxisArray}`** Defines how much
    of the built capacity can be deactivated each timeslice.\n
- **`ProductionChangeCost ::Union{Nothing,JuMP.Containers.DenseAxisArray}`** Cost per unit
    of activated or deactivated capacity per timeslice.\n
- **`MinActiveProductionPerTimeslice ::Union{Nothing,JuMP.Containers.DenseAxisArray}`**
    Minimum fuel production from specific technologies in a certain timeslice. Represents
    minimum active capacity requirements.\n
- **`ModalSplitByFuelAndModalType ::JuMP.Containers.DenseAxisArray`** Lower bound of
    production of certain fuels by specific modal types.\n
- **`TagTechnologyToModalType ::JuMP.Containers.DenseAxisArray`** Links technology production
    by mode of operation to modal stype.\n
- **`EFactorConstruction ::Union{Nothing,JuMP.Containers.DenseAxisArray}`** \n TODO
- **`EFactorOM ::Union{Nothing,JuMP.Containers.DenseAxisArray}`** \n TODO
- **`EFactorManufacturing ::Union{Nothing,JuMP.Containers.DenseAxisArray}`** \n TODO
- **`EFactorFuelSupply ::Union{Nothing,JuMP.Containers.DenseAxisArray}`** \n TODO
- **`EFactorCoalJobs ::Union{Nothing,JuMP.Containers.DenseAxisArray}`** \n TODO
- **`CoalSupply ::Union{Nothing,JuMP.Containers.DenseAxisArray}`** \n TODO
- **`CoalDigging ::Union{Nothing,JuMP.Containers.DenseAxisArray}`** \n TODO
- **`RegionalAdjustmentFactor ::Union{Nothing,JuMP.Containers.DenseAxisArray}`** \n TODO
- **`LocalManufacturingFactor ::Union{Nothing,JuMP.Containers.DenseAxisArray}`** \n TODO
- **`DeclineRate ::Union{Nothing,JuMP.Containers.DenseAxisArray}`** \n TODO
- **`x_peakingDemand ::Union{Nothing,JuMP.Containers.DenseAxisArray}`** Peak demand in the
    original timeseries. Used for the peaking constraints.\n
- **`PeakingSlack ::JuMP.Containers.DenseAxisArray`** Capacity margin required on top of
    peak demand, per region and year. Initialised from `set_peaking_slack`. Unit: Factor.\n
- **`PeakingSlackAdd ::JuMP.Containers.DenseAxisArray`** Region-specific addition to
    `PeakingSlack`, read from `Par_PeakingMarginAdd` and applied from `set_peaking_startyear`
    on. Defaults to 0. Unit: Factor.\n
- **`TotalAnnualMaxProduction ::JuMP.Containers.DenseAxisArray`** Upper limit on the annual
    production of a fuel by a technology, per region and year (`Par_TotalAnnualMaxProduction`).
    999999 (no value in the data) means no limit. Unit: PJ.\n
- **`TotalAnnualMinProduction ::JuMP.Containers.DenseAxisArray`** Lower limit on the annual
    production of a fuel by a technology, per region and year (`Par_TotalAnnualMinProduction`).
    0 means no limit. Unit: PJ.\n
- **`MaxProductionShareOfDemand ::JuMP.Containers.DenseAxisArray`** Upper limit on the annual
    production of a fuel by a technology, as a share of the region's `SpecifiedAnnualDemand`
    of that fuel (`Par_MaxProductionShareOfDemand`). 999999 means no limit. Unit: Factor.\n
- **`StorageMinDuration ::JuMP.Containers.DenseAxisArray`** Minimum storage duration per region:
    the energy capacity must hold at least this many hours of the charging capacity
    (`Par_StorageMinDuration`). 0 means no limit. Unit: h.\n
- **`StorageMaxDuration ::JuMP.Containers.DenseAxisArray`** Maximum storage duration per region
    (`Par_StorageMaxDuration`). 999999 means no limit. Unit: h.\n
- **`TradeCapConvergenceYear ::JuMP.Containers.DenseAxisArray`** Year from which the trade
    capacity from one region to another must equal the capacity in the opposite direction
    (`Par_TradeCapConvergenceYear`). 0 means never.\n
- **`CapacityLockExemption ::JuMP.Containers.DenseAxisArray`** 1 exempts a technology in a
    region from the historic capacity lock (`historic_capacity_lock_year`)
    (`Par_CapacityLockExemption`).\n
- **`TagDemandFuelToSector ::JuMP.Containers.DenseAxisArray`** Tag to link fuels to sectors.\n
- **`TagElectricTechnology ::JuMP.Containers.DenseAxisArray`** Indicate if a technology is
    considered to be "direct electrification".\n
"""
struct Parameters <: InputClass
    YearSplit ::JuMP.Containers.DenseAxisArray

    Tags ::Tags

    SpecifiedAnnualDemand ::JuMP.Containers.DenseAxisArray
    SpecifiedDemandDevelopment ::JuMP.Containers.DenseAxisArray
    SpecifiedDemandProfile ::JuMP.Containers.DenseAxisArray
    RateOfDemand ::JuMP.Containers.DenseAxisArray
    Demand ::JuMP.Containers.DenseAxisArray

    CapacityToActivityUnit ::JuMP.Containers.DenseAxisArray
    CapacityFactor ::JuMP.Containers.DenseAxisArray
    AvailabilityFactor ::JuMP.Containers.DenseAxisArray
    OperationalLife ::JuMP.Containers.DenseAxisArray
    ResidualCapacity ::JuMP.Containers.DenseAxisArray
    InputActivityRatio ::JuMP.Containers.DenseAxisArray
    OutputActivityRatio ::JuMP.Containers.DenseAxisArray
    RegionalBaseYearProduction ::JuMP.Containers.DenseAxisArray
    TimeDepEfficiency ::JuMP.Containers.DenseAxisArray

    RegionalCCSLimit ::JuMP.Containers.DenseAxisArray

    CapitalCost ::JuMP.Containers.DenseAxisArray
    VariableCost ::JuMP.Containers.DenseAxisArray
    FixedCost ::JuMP.Containers.DenseAxisArray

    StorageLevelStart ::JuMP.Containers.DenseAxisArray
    MinStorageCharge ::JuMP.Containers.DenseAxisArray
    OperationalLifeStorage ::JuMP.Containers.DenseAxisArray
    CapitalCostStorage ::JuMP.Containers.DenseAxisArray
    ResidualStorageCapacity ::JuMP.Containers.DenseAxisArray
    TechnologyToStorage ::JuMP.Containers.DenseAxisArray
    TechnologyFromStorage ::JuMP.Containers.DenseAxisArray

    StorageMaxCapacity ::JuMP.Containers.DenseAxisArray

    TotalAnnualMaxCapacity ::JuMP.Containers.DenseAxisArray
    NewCapacityExpansionStop ::JuMP.Containers.DenseAxisArray
    TotalAnnualMinCapacity ::JuMP.Containers.DenseAxisArray

    # Aggregated upper / lower limit on TotalCapacityAnnual summed over a
    # technology subset × region subset (e.g. all solar in USA). Indexed by
    # (TechSubset, RegionSubset, Year). Max defaults to 999999 (=no limit).
    GroupTotalAnnualMaxCapacity ::JuMP.Containers.DenseAxisArray
    GroupTotalAnnualMinCapacity ::JuMP.Containers.DenseAxisArray
    # Aggregated upper limit on NewCapacity (annual capacity *additions*) summed
    # over a technology subset x region subset, per year. 999999 = no limit.
    # Smooths the build path of a tech group via data, no per-tech/region hardcode.
    GroupTotalAnnualMaxNewCapacity ::JuMP.Containers.DenseAxisArray

    # Per-fuel time-independence tag read from Par_TagTimeIndependentFuel (Fuel, Value);
    # 1 = the fuel balance is enforced annually rather than per timeslice. Fuels not
    # listed default to 0 (the derived base in genesysmod_equ still applies on top).
    TagTimeIndependentFuel ::JuMP.Containers.DenseAxisArray

    AnnualSectoralEmissionLimit ::JuMP.Containers.DenseAxisArray

    TotalAnnualMaxCapacityInvestment ::JuMP.Containers.DenseAxisArray
    TotalAnnualMinCapacityInvestment ::JuMP.Containers.DenseAxisArray

    TotalTechnologyAnnualActivityUpperLimit ::JuMP.Containers.DenseAxisArray
    TotalTechnologyAnnualActivityLowerLimit ::JuMP.Containers.DenseAxisArray
    TotalTechnologyModelPeriodActivityUpperLimit ::JuMP.Containers.DenseAxisArray
    TotalTechnologyModelPeriodActivityLowerLimit ::JuMP.Containers.DenseAxisArray

    ReserveMarginTagTechnology ::JuMP.Containers.DenseAxisArray
    ReserveMarginTagFuel ::JuMP.Containers.DenseAxisArray
    ReserveMargin ::JuMP.Containers.DenseAxisArray

    EmissionActivityRatio ::JuMP.Containers.DenseAxisArray
    EmissionContentPerFuel ::JuMP.Containers.DenseAxisArray
    EmissionsPenalty ::JuMP.Containers.DenseAxisArray
    EmissionsPenaltyTagTechnology ::JuMP.Containers.DenseAxisArray
    AnnualExogenousEmission ::JuMP.Containers.DenseAxisArray
    AnnualEmissionLimit ::JuMP.Containers.DenseAxisArray
    RegionalAnnualEmissionLimit ::JuMP.Containers.DenseAxisArray
    ModelPeriodExogenousEmission ::JuMP.Containers.DenseAxisArray
    AnnualMinNewCapacity ::JuMP.Containers.DenseAxisArray
    AnnualMaxNewCapacity ::JuMP.Containers.DenseAxisArray
    DistrictHeatDemand ::JuMP.Containers.DenseAxisArray
    DistrictHeatSplit ::JuMP.Containers.DenseAxisArray
    ModelPeriodEmissionLimit ::JuMP.Containers.DenseAxisArray
    RegionalModelPeriodEmissionLimit ::JuMP.Containers.DenseAxisArray
    CurtailmentCostFactor ::JuMP.Containers.DenseAxisArray

    TradeRoute ::JuMP.Containers.DenseAxisArray
    TradeCosts ::JuMP.Containers.DenseAxisArray
    TradeLossFactor ::JuMP.Containers.DenseAxisArray
    TradeRouteInstalledCapacity ::JuMP.Containers.DenseAxisArray
    TradeLossBetweenRegions ::JuMP.Containers.DenseAxisArray

    TradeCapacity ::JuMP.Containers.DenseAxisArray
    CommissionedTradeCapacity ::JuMP.Containers.DenseAxisArray
    REMinProductionTarget ::JuMP.Containers.DenseAxisArray
    TradeCapacityGrowthCosts ::JuMP.Containers.DenseAxisArray
    GrowthRateTradeCapacity ::JuMP.Containers.DenseAxisArray

    SelfSufficiency ::JuMP.Containers.DenseAxisArray
    ProductionGrowthLimit ::JuMP.Containers.DenseAxisArray

    RampingUpFactor ::Union{Nothing,JuMP.Containers.DenseAxisArray}
    RampingDownFactor ::Union{Nothing,JuMP.Containers.DenseAxisArray}
    ProductionChangeCost ::Union{Nothing,JuMP.Containers.DenseAxisArray}
    MinActiveProductionPerTimeslice ::Union{Nothing,JuMP.Containers.DenseAxisArray}

    ModalSplitByFuelAndModalType ::JuMP.Containers.DenseAxisArray

    EFactorConstruction ::Union{Nothing,JuMP.Containers.DenseAxisArray}
    EFactorOM ::Union{Nothing,JuMP.Containers.DenseAxisArray}
    EFactorManufacturing ::Union{Nothing,JuMP.Containers.DenseAxisArray}
    EFactorFuelSupply ::Union{Nothing,JuMP.Containers.DenseAxisArray}
    EFactorCoalJobs ::Union{Nothing,JuMP.Containers.DenseAxisArray}
    CoalSupply ::Union{Nothing,JuMP.Containers.DenseAxisArray}
    CoalDigging ::Union{Nothing,JuMP.Containers.DenseAxisArray}
    RegionalAdjustmentFactor ::Union{Nothing,JuMP.Containers.DenseAxisArray}
    LocalManufacturingFactor ::Union{Nothing,JuMP.Containers.DenseAxisArray}
    DeclineRate ::Union{Nothing,JuMP.Containers.DenseAxisArray}
    x_peakingDemand ::Union{Nothing,JuMP.Containers.DenseAxisArray}

    StorageE2PRatio ::Union{Nothing,JuMP.Containers.DenseAxisArray}

    PeakingSlack ::JuMP.Containers.DenseAxisArray
    PeakingSlackAdd ::JuMP.Containers.DenseAxisArray

    TotalAnnualMaxProduction ::JuMP.Containers.DenseAxisArray
    TotalAnnualMinProduction ::JuMP.Containers.DenseAxisArray
    MaxProductionShareOfDemand ::JuMP.Containers.DenseAxisArray
    StorageMinDuration ::JuMP.Containers.DenseAxisArray
    StorageMaxDuration ::JuMP.Containers.DenseAxisArray
    TradeCapConvergenceYear ::JuMP.Containers.DenseAxisArray
    CapacityLockExemption ::JuMP.Containers.DenseAxisArray
end

const VarDenseIS = JuMP.Containers.DenseAxisArray{VariableRef, 2, Tuple{Vector{Int}, Vector{String}}, Tuple{JuMP.Containers._AxisLookup{Dict{Int, Int}}, JuMP.Containers._AxisLookup{Dict{String, Int}}}}
const VarDenseISS = JuMP.Containers.DenseAxisArray{VariableRef, 3, Tuple{Vector{Int}, Vector{String}, Vector{String}}, Tuple{JuMP.Containers._AxisLookup{Dict{Int, Int}}, JuMP.Containers._AxisLookup{Dict{String, Int}}, JuMP.Containers._AxisLookup{Dict{String, Int}}}}
const VarDenseSISI = JuMP.Containers.DenseAxisArray{VariableRef, 4, Tuple{Vector{String}, Vector{Int}, Vector{String}, Vector{Int}}, Tuple{JuMP.Containers._AxisLookup{Dict{String, Int}}, JuMP.Containers._AxisLookup{Dict{Int, Int}}, JuMP.Containers._AxisLookup{Dict{String, Int}}, JuMP.Containers._AxisLookup{Dict{Int, Int}}}}
const VarDenseIISS = JuMP.Containers.DenseAxisArray{VariableRef, 4, Tuple{Vector{Int}, Vector{Int}, Vector{String}, Vector{String}}, Tuple{JuMP.Containers._AxisLookup{Dict{Int, Int}}, JuMP.Containers._AxisLookup{Dict{Int, Int}}, JuMP.Containers._AxisLookup{Dict{String, Int}}, JuMP.Containers._AxisLookup{Dict{String, Int}}}}
const VarDenseSIS = JuMP.Containers.DenseAxisArray{VariableRef, 3, Tuple{Vector{String}, Vector{Int}, Vector{String}}, Tuple{JuMP.Containers._AxisLookup{Dict{String, Int}}, JuMP.Containers._AxisLookup{Dict{Int, Int}}, JuMP.Containers._AxisLookup{Dict{String, Int}}}}
const VarDenseSIIS = JuMP.Containers.DenseAxisArray{VariableRef, 4, Tuple{Vector{String}, Vector{Int}, Vector{Int}, Vector{String}}, Tuple{JuMP.Containers._AxisLookup{Dict{String, Int}}, JuMP.Containers._AxisLookup{Dict{Int, Int}}, JuMP.Containers._AxisLookup{Dict{Int, Int}}, JuMP.Containers._AxisLookup{Dict{String, Int}}}}
const VarDenseSII = JuMP.Containers.DenseAxisArray{VariableRef, 3, Tuple{Vector{String}, Vector{Int}, Vector{Int}}, Tuple{JuMP.Containers._AxisLookup{Dict{String, Int}}, JuMP.Containers._AxisLookup{Dict{Int, Int}}, JuMP.Containers._AxisLookup{Dict{Int, Int}}}}
const VarDenseIIS = JuMP.Containers.DenseAxisArray{VariableRef, 3, Tuple{Vector{Int}, Vector{Int}, Vector{String}}, Tuple{JuMP.Containers._AxisLookup{Dict{Int, Int}}, JuMP.Containers._AxisLookup{Dict{Int, Int}}, JuMP.Containers._AxisLookup{Dict{String, Int}}}}
const VarDenseSS = JuMP.Containers.DenseAxisArray{VariableRef, 2, Tuple{Vector{String}, Vector{String}}, Tuple{JuMP.Containers._AxisLookup{Dict{String, Int}}, JuMP.Containers._AxisLookup{Dict{String, Int}}}}
const VarDenseISSS = JuMP.Containers.DenseAxisArray{VariableRef, 4, Tuple{Vector{Int}, Vector{String}, Vector{String}, Vector{String}}, Tuple{JuMP.Containers._AxisLookup{Dict{Int, Int}}, JuMP.Containers._AxisLookup{Dict{String, Int}}, JuMP.Containers._AxisLookup{Dict{String, Int}}, JuMP.Containers._AxisLookup{Dict{String, Int}}}}
const VarDenseSI = JuMP.Containers.DenseAxisArray{VariableRef, 2, Tuple{Vector{String}, Vector{Int}}, Tuple{JuMP.Containers._AxisLookup{Dict{String, Int}}, JuMP.Containers._AxisLookup{Dict{Int, Int}}}}
const VarDenseSISSI = JuMP.Containers.DenseAxisArray{VariableRef, 5, Tuple{Vector{String}, Vector{Int}, Vector{String}, Vector{String}, Vector{Int}}, Tuple{JuMP.Containers._AxisLookup{Dict{String, Int}}, JuMP.Containers._AxisLookup{Dict{Int, Int}}, JuMP.Containers._AxisLookup{Dict{String, Int}}, JuMP.Containers._AxisLookup{Dict{String, Int}}, JuMP.Containers._AxisLookup{Dict{Int, Int}}}}

struct Variables
    NewCapacity ::VarDenseISS
    AccumulatedNewCapacity ::VarDenseISS
    TotalCapacityAnnual ::VarDenseISS

    RateOfActivity ::JuMP.Containers.SparseAxisArray{VariableRef, 5, Tuple{Int, Int, String, Int, String}}
    TotalAnnualTechnologyActivityByMode ::JuMP.Containers.SparseAxisArray{VariableRef, 4, Tuple{Int, String, Int, String}}
    ProductionByTechnologyAnnual ::JuMP.Containers.SparseAxisArray{VariableRef, 4, Tuple{Int, String, String, String}}
    UseByTechnologyAnnual ::JuMP.Containers.SparseAxisArray{VariableRef, 4, Tuple{Int, String, String, String}}
    TotalTechnologyAnnualActivity ::VarDenseISS
    TotalActivityPerYear ::VarDenseSISI
    CurtailedEnergyAnnual ::VarDenseISS
    CurtailedCapacity ::VarDenseSISI
    CurtailedEnergy ::VarDenseIISS
    DispatchDummy ::VarDenseSISI

    CapitalInvestment ::VarDenseISS
    DiscountedCapitalInvestment ::VarDenseISS
    SalvageValue ::VarDenseISS
    DiscountedSalvageValue ::VarDenseISS
    OperatingCost ::VarDenseISS
    DiscountedOperatingCost ::VarDenseISS
    AnnualVariableOperatingCost ::VarDenseISS
    AnnualFixedOperatingCost ::VarDenseISS
    VariableOperatingCost ::VarDenseIISS
    TotalDiscountedCost ::VarDenseIS
    TotalDiscountedCostByTechnology ::VarDenseISS
    AnnualCurtailmentCost ::VarDenseISS
    DiscountedAnnualCurtailmentCost ::VarDenseISS

    StorageLevelYearStart ::VarDenseSIS
    StorageLevelYearFinish ::VarDenseSIS
    StorageLevelTSStart ::VarDenseSIIS
    AccumulatedNewStorageCapacity ::VarDenseSIS
    NewStorageCapacity ::VarDenseSIS
    TotalStorageCapacityAnnual ::VarDenseSIS
    CapitalInvestmentStorage ::VarDenseSIS
    DiscountedCapitalInvestmentStorage ::VarDenseSIS
    SalvageValueStorage ::VarDenseSIS
    DiscountedSalvageValueStorage ::VarDenseSIS
    TotalDiscountedStorageCost ::VarDenseSIS

    TotalActivityInReserveMargin ::Union{Nothing,VarDenseSII}
    DemandNeedingReserveMargin ::Union{Nothing,VarDenseIIS}

    TotalREProductionAnnual ::VarDenseISS
    TotalTechnologyModelPeriodActivity ::VarDenseSS
    RETargetMin ::VarDenseIS

    AnnualTechnologyEmissionByMode ::JuMP.Containers.SparseAxisArray{VariableRef, 5, Tuple{Int, String, String, Int, String}}
    AnnualTechnologyEmission ::VarDenseISSS
    AnnualTechnologyEmissionPenaltyByEmission ::VarDenseISSS
    AnnualTechnologyEmissionsPenalty ::VarDenseISS
    DiscountedTechnologyEmissionsPenalty ::VarDenseISS
    AnnualEmissions ::VarDenseISS
    ModelPeriodEmissions ::VarDenseSS
    WeightedAnnualEmissions ::VarDenseISS

    AnnualSectoralEmissions ::VarDenseISSS

    Import ::JuMP.Containers.SparseAxisArray{VariableRef, 5, Tuple{Int, Int, String, String, String}}
    Export ::JuMP.Containers.SparseAxisArray{VariableRef, 5, Tuple{Int, Int, String, String, String}}
    NewTradeCapacity ::JuMP.Containers.SparseAxisArray{VariableRef, 4, Tuple{Int, String, String, String}}
    TotalTradeCapacity ::JuMP.Containers.SparseAxisArray{VariableRef, 4, Tuple{Int, String, String, String}}
    NewTradeCapacityCosts ::JuMP.Containers.SparseAxisArray{VariableRef, 4, Tuple{Int, String, String, String}}
    DiscountedNewTradeCapacityCosts ::JuMP.Containers.SparseAxisArray{VariableRef, 4, Tuple{Int, String, String, String}}
    NetTrade ::VarDenseIISS
    NetTradeAnnual ::VarDenseISS
    AnnualTotalTradeCosts ::VarDenseIS
    DiscountedAnnualTotalTradeCosts ::VarDenseIS

    DemandSplitByModalType ::VarDenseSISSI
    ProductionSplitByModalType ::VarDenseSISSI
    ProductionUpChangeInTimeslice ::Union{Nothing,JuMP.Containers.SparseAxisArray{VariableRef, 5, Tuple{Int, Int, String, String, String}}}
    ProductionDownChangeInTimeslice ::Union{Nothing,JuMP.Containers.SparseAxisArray{VariableRef, 5, Tuple{Int, Int, String, String, String}}}

    RateOfTotalActivity ::Union{Nothing,VarDenseIISS}

    BaseYearBounds_TooLow ::Union{Nothing, JuMP.Containers.SparseAxisArray{VariableRef, 4, Tuple{String, String, String, Int}}}
    BaseYearBounds_TooHigh ::Union{Nothing, JuMP.Containers.SparseAxisArray{VariableRef, 4, Tuple{String, String, String, Int}}}
    HeatingSlack ::Union{Nothing, VarDenseSI}

    DiscountedSalvageValueTransmission ::VarDenseIS

    PeakingDemand ::Union{Nothing,VarDenseIS}
    PeakingCapacity ::Union{Nothing,VarDenseIS}

    AnnualProductionChangeCost ::Union{Nothing,VarDenseISS}
    DiscountedAnnualProductionChangeCost ::Union{Nothing,VarDenseISS}
end

"""
Model settings necessary for running the model

# Fields
- **`DepreciationMethod ::JuMP.Containers.DenseAxisArray`** Parameter defining the type of
    depreciation to be applied in each region. It has value 1 for sinking fund depreciation,
    value 2 for straight-line depreciation.\n
- **`GeneralDiscountRate ::JuMP.Containers.DenseAxisArray`** TODO.\n
- **`TechnologyDiscountRate ::JuMP.Containers.DenseAxisArray`** TODO.\n
- **`SocialDiscountRate ::JuMP.Containers.DenseAxisArray`** TODO.\n
- **`InvestmentLimit`** TODO.\n
- **`NewRESCapacity ::Float64`** TODO.\n
- **`ProductionGrowthLimit ::JuMP.Containers.DenseAxisArray`** This parameter controls the
    maximal increase between two years of a specific fuel production from renewable energy
    sources.\n
- **`StorageLimitOffset  ::Float64`** TODO.\n
- **`Trajectory2020UpperLimit ::Float64`** TODO.\n
- **`Trajectory2020LowerLimit ::Float64`** TODO.\n
- **`BaseYearSlack`** The allowed slack from the defined RegionalBaseYearProduction.
    Value between 0 and 1. Used only if switch_base_year_bounds is set to 1.\n
- **`PhaseIn ::Dict`** TODO.\n
- **`PhaseOut ::Dict`** TODO.\n
"""
struct Settings <: InputClass
    DepreciationMethod ::JuMP.Containers.DenseAxisArray
    GeneralDiscountRate ::JuMP.Containers.DenseAxisArray
    TechnologyDiscountRate ::JuMP.Containers.DenseAxisArray
    SocialDiscountRate ::JuMP.Containers.DenseAxisArray
    InvestmentLimit ::Float64
    NewRESCapacity ::Float64
    StorageLimitOffset ::Float64
    Trajectory2020UpperLimit ::Float64
    Trajectory2020LowerLimit ::Float64
    BaseYearSlack ::JuMP.Containers.DenseAxisArray
    PhaseIn ::Dict
    PhaseOut ::Dict
end

"""
Sets used for the model run

# Fields

- **`Timeslice_full ::Array`** Represents all timeslices within a Year. This usally means
    8760 elements.\n
- **`Emission ::Array`** Represents potential emissions that can be derived by the operation
    of certain Technologies. Typically this includes atmospheric emissions, such as CO2.\n
- **`Technology ::Array`** Represents the main elements of the energy system that produce,
    convert, or transform energy (carriers) and their proxies. Technologies can represent
    specific individual technology options, such as a "Natural Gas CCGT". They can also
    represent abstracted or aggregated collection of technologies used for accounting purposes
    (e.g., stock of cars).\n
- **`Fuel ::Array`** Represents energy carriers, energy services, or proxies that are
    consumed, produced, or transformed by Technologies. These can represent individual energy
    carriers, aggregated groups, or artificial commodities, required by the analysis to be
    carried out.\n
- **`Year ::Array`** Represents the time-frame of the model. This set contains all years
    to be considered in the corresponding analysis.\n
- **`Timeslice ::Array`** Represents the temporal resolution within a Year of the
    analysis. This set contains (reduced) consecutive hourly time-series. Each Year has the
    same amount of timeslices assigned.\n
- **`Mode_of_operation ::Array`** Represents the different modes in which a technologies can be
    operated by. A technology can have different inputs and/or outputs for each mode of
    operation to represent fuel-switching. E.g., a CHP can produce electricity in one mode
    and heat in another one.\n
- **`Region_full ::Array`** Represents the regional scope of the model. This set can usually
    contains aggregated global regions, individual countries, or subcountry regions and states.\n
- **`Storage ::Array`** Represents storage facilities in the model. Storages can store
    FUELS and are linked to specific TECHNOLOGIES.\n
- **`ModalType ::Array`** Represents a modal type (e.g., rail-transportation) used in the
    transportation sector of the model. These are used to control modal shifting to a
    certain degree.\n
- **`Sector ::Array`** Represents different sectors in the energy system. Used for
    aggregation and accounting purposes.\n
"""
struct Sets <: InputClass
    Timeslice_full ::Vector{Int}
    Emission ::Vector{String}
    Technology ::Vector{String}
    Fuel ::Vector{String}
    Year ::Vector{Int}
    Timeslice ::Vector{Int}
    Mode_of_operation ::Vector{Int}
    Region_full ::Vector{String}
    Storage ::Vector{String}
    ModalType ::Vector{String}
    Sector ::Vector{String}
end

#= Base.copy(s::Sets) = Sets(deepcopy(s.Timeslice_full), deepcopy(s.Emission), deepcopy(s.Technology),
deepcopy(s.Fuel), deepcopy(s.Year), deepcopy(s.Timeslice), deepcopy(s.Mode_of_operation),
deepcopy(s.Region_full), deepcopy(s.Storage), deepcopy(s.ModalType), deepcopy(s.Sector))
 =#
Base.copy(s::Sets) = Sets(map(field -> deepcopy(getfield(s, field)), fieldnames(Sets))...)
"""
Sets necessary for the employment calculations. The set elements may be different from
the sets in the model.
"""
struct Emp_Sets <: InputClass
    Technology ::Union{Nothing,Array}
    Year ::Union{Nothing,Array}
    Region ::Union{Nothing,Array}
end

"""
Subsets of the Sets used to define in more detail the characteristics of some members the sets.

# Fields

- **`Solar`** Solar technologies.\n
- **`Wind`** Wind technologies.\n
- **`Renewables`** Non-fossil technologies\n
- **`CCS`** Technologies linked to varbon capture and storage (CCS).\n
- **`Transformation`** TODO.\n
- **`RenewableTransformation`** TODO.\n
- **`FossilFuelGeneration`** Sources of fossil fuel.\n
- **`FossilFuels`** \n
- **`FossilPower`** Technology using fossil fuels to produce power.\n
- **`CHPs`** Combined heat and power technologies.\n
- **`RenewableTransport`** Non-fossil transportation technologies.\n
- **`Transport`** Transportation technologies.\n
- **`Passenger`** Transportation technologies for passengers.\n
- **`Freight`** Transportation technologies for freight.\n
- **`TransportFuels`** Elements of the Fuel set corresponding to transport demand.\n
- **`ImportTechnology`** Technologies corresponding to the import of resources.\n
- **`Heat`** Technologies producing heat.\n
- **`PowerSupply`** Technologies producing power.\n
- **`PowerBiomass`** Technologies producing powerfrom biomass.\n
- **`Coal`** Technologies consuming coal.\n
- **`Lignite`** Technologies consuming lignite.\n
- **`Gas`** Technologies consuming gas.\n
- **`StorageDummies`** Technologies corresponding to the defined storages.\n
- **`SectorCoupling`** TODO.\n
- **`HeatFuels`** Elements of the Fuel set corresponding to heat demand.\n
- **`ModalGroups`** Overarching groups of modal types.\n
- **`PhaseInSet`** Technologies that can be subject to a phase in constraint, i.e. for which
    the production in a given year must be at least as much as the production from the
    previous year times a factor combining the evolution of demand and user input (<1).\n
- **`PhaseOutSet`** Technologies that can be subject to a phase out constraint, i.e. for which
    the production in a given year must be at most equal to the production from the
    previous year times a factor combining the evolution of demand and user factor (>1).\n
- **`HeatSlowRamper`** Heating technologies with long ramp up time.\n
- **`HeatQuickRamper`** Heating technologies with short ramp up time.\n
- **`Hydro`** Hydropower technologies.\n
- **`Geothermal`** Geothermal technologies.\n
- **`Onshore`** Onshore wind technologies.\n
- **`Offshore`** Offshore wind technologies.\n
- **`SolarUtility`** Utility scale solar technologies.\n
- **`Oil`** Technologies consuming oil.\n
- **`HeatLowRes`** Technologies that can produce the fuel Heat Low Residential.\n
- **`HeatLowInd`** Technologies that can produce the fuel Heat Low Industrial.\n
- **`HeatMedInd`** Technologies that can produce the fuel Heat Medium Industrial.\n
- **`HeatHighInd`** Technologies that can produce the fuel Heat High Industrial.\n
- **`Biomass`** Technologies producing the fuel biomass.\n
- **`Households`** Technologies at the residential scale.\n
- **`Companies`** Technoologies not at the residential scale.\n
- **`HydrogenTechnologies`** Hydrogen technologies.\n
- **`DummyTechnology`** Dummy technoliges used to debug when getting infeasible model.\n
"""
struct SubsetsIni <: InputClass
    Solar ::Array
    Wind ::Array
    Renewables ::Array
    CCS ::Array
    Transformation ::Array
    RenewableTransformation ::Array
    FossilFuelGeneration ::Array
    FossilFuels ::Array
    FossilPower ::Array
    CHPs ::Array
    RenewableTransport ::Array
    Transport ::Array
    Passenger ::Array
    Freight ::Array
    TransportFuels ::Array
    ImportTechnology ::Array
    Heat ::Array
    PowerSupply ::Array
    PowerBiomass ::Array
    Coal ::Array
    Lignite ::Array
    Gas ::Array
    StorageDummies ::Array
    SectorCoupling ::Array
    HeatFuels ::Array
    ModalGroups ::Array
    PhaseInSet ::Array
    PhaseOutSet ::Array
    HeatSlowRamper ::Array
    HeatQuickRamper ::Array
    Hydro ::Array
    Geothermal ::Array
    Onshore ::Array
    Offshore ::Array
    SolarUtility ::Array
    Oil ::Array
    HeatLowRes ::Array
    HeatLowInd ::Array
    HeatMedInd ::Array
    HeatHighInd ::Array
    Biomass ::Array
    Households ::Array
    Companies ::Array
    HydrogenTechnologies ::Array
    DummyTechnology ::Array
end

"""
Switches used to define a model run.

The switches corresponds to various elements and define for instance the input files and
folders, as well as the inclusion or not of various features.

# Fields

- **`StartYear :: Int16`** First year of the study horizon.\n
- **`DNLPsolver`** Solver used for the time reduction algorithm. The recommended solver
is Ipopt as it is open but other commercial solvers with a julia integration can be used.\n
- **`model_region ::String`** Name of the modelled region. It will be used in naming files.\n
- **`data_base_region ::String`** Reference region. Input data are used as they are read
(regions are filled by the data pipeline); only the power sector dispatch takes the emission
factors, storage efficiencies and CO2 price of this region for every region.\n
- **`data_file ::String`** Name of the main input data in `inputdir`, without extension: the
workbook `<data_file>.xlsx`, or else the CSV output of the data pipeline, one file
`<sheet>_<scenario>.csv` per sheet, with `data_file = "RegularParameters_<scenario>"`.\n
- **`hourly_data_file ::String`** Name of the time series in `inputdir`, the same way: the
workbook `<hourly_data_file>.xlsx`, or the CSV files `TS_<series>_<scenario>.csv`, with
`hourly_data_file = "Timeseries_<scenario>"`.\n
- **`threads ::Int16`** Number of threads to use for solving the model. Default is 4. To
automatically use th emaximum available number of threads, use the value 0.\n
- **`emissionPathway ::String`** Name of the emission pathway. Used in naming files.\n
- **`emissionScenario ::String`** Name of the emission scenario. Used in naming files.\n
- **`socialdiscountrate ::Float64`** Sets the value of the setting social discount rate.\n
- **`inputdir ::String`** Directory containing the input files.\n
- **`resultdir ::String`** Directory where the results files will be written.\n
- **`switch_infeasibility_tech :: Int8`** Switch used to include the infeasibility
technologies in the model. These technologies are used to debug an infeasible model and
allow the model to run feasible by relaxing the problem with slack production technologies.\n
- **`switch_investLimit ::Int16`** Used to enable Investment limits. This activates phase in
constraints for renewable technologies, phase out constraints for fossil technologies.
It also activates a constraint smoothing the investment and to prevent large investment in
a single period. It also activates a constraint limiting the investment in renewable each year to
a percentage of the total technical potential.\n
- **`switch_ccs ::Int16`** Used to enable CCS technologies.\n
- **`switch_ramping ::Int16`** Used to enable ramping constraints.\n
- **`switch_weighted_emissions ::Int16`** TODO.\n
- **`switch_intertemporal ::Int16`** TODO.\n
- **`switch_base_year_bounds ::Int16`** Used to enable base year bounds. This enforces the
annual production of the different technologies in the start year.\n
- **`switch_peaking_capacity ::Int16`** TODO.\n
- **`set_peaking_slack ::Float16`** TODO.\n
- **`set_peaking_minrun_share ::Float16`** TODO.\n
- **`set_peaking_res_cf ::Float16`** TODO.\n
- **`set_peaking_startyear ::Int16`** Year in which the peaking constraint becomes active.\n
- **`switch_peaking_with_storages ::Int16`** Enables to fulfill the peaking constraint with storages.\n
- **`switch_peaking_with_trade ::Int16`** Enables to fulfill the peaking constraint with trade.\n
- **`switch_peaking_minrun ::Int16`** TODO.\n
- **`switch_employment_calculation ::Int16`** TODO.\n
- **`switch_endogenous_employment ::Int16`** TODO.\n
- **`employment_data_file ::String`** TODO.\n
- **`switch_dispatch ::Int8`** Used to enable the dispatch run.\n
- **`elmod_nthhour ::Int16`** Step size in hour for the sampling in the time reduction algorithm.
The default is 0 since the preferred method is to define daystep and hourstep instead.
It corresponds to 24*daystep + hourstep.\n
- **`elmod_starthour ::Int16`** Starting hour for the sampling in the time reduction algorithm.\n
- **`elmod_dunkelflaute ::Int16`** Enables the addition of a period with very low wind and
sun in the winter during the time reduction algorithm.\n
- **`elmod_daystep ::Int16`** Number of days between each sample during the time reduction algorithm.\n
- **`elmod_hourstep ::Int16`** Number of hours in addition tothe day step between each sample.\n
- **`switch_raw_results ::Int8`** Used to enable the writing of raw results after a model run.
The raw results dumps the content of all variables into CSVs.\n
- **`switch_processed_results ::Int8`** Used to produce processed result files containing
additional metrics not part of the raw results.\n
- **`write_reduced_timeserie ::Int8`** Used to enable the writing of a file containing the
 results of the time reduction algorithm.\n
- **`load_reduced_timeserie ::Int8`** If 1, skip the scaling NLP and load the reduced
 timeseries (CapacityFactor / SpecifiedDemandProfile / YearSplit / x_peakingDemand /
 optionally TimeDepEfficiency) from an Excel in `inputdir`, so two model versions can be
 driven from one identical reduced timeseries.\n
- **`extr_str_results ::String`** Final name of the result files written by the model.\n
- **`extr_str_dispatch ::String`**  If switch_dispatch = 1, final name of the result file form the investment
run that will be read to fix some decision variables.\n
 - **`switch_reserve ::Int16`** Used to enable reserve margin constraints\n
- **`switch_errorcheck ::Int8`** Input-data error checks (port of
  genesysmod_errorcheck.gms), run after bounds/scenariodata like the GAMS include
  order. Hard checks (missing sector tags, OperationalLife, CapacityToActivityUnit,
  CapacityFactor, trade inconsistencies, ModalSplit sums > 1, demand without
  producer, min > max bounds, base-year group-capacity cone, ...) abort the run;
  soft checks (missing AvailabilityFactor, efficiency > 1) only warn — same split
  as in GAMS. All findings (full offender lists) are written to
  `Errorcheck_<nthhour>_<date>.txt` in the result directory.
  0 = skip; 1 = downgrade hard errors to reports and continue;
  2 (default) = GAMS behaviour, abort on hard errors.\n
- **`switch_results_db ::Int8`** If 1 (default 0), all outputs (processed result tables,
  raw variables, VarPar intermediates) are written to a single DuckDB file
  `genesysmod_db.duckdb` in the result directory — independent of the CSV
  switches (`switch_processed_results` gates only the CSV files). Tables are keyed by
  a `Scenario` column = `extr_str_results`: re-running a scenario first purges its rows
  from every table (so runs writing fewer tables leave no stale rows), a new scenario
  name appends. Handles are released at the end of the run (`release_dbs`); writes
  blocked by an external reader (Tableau, DBeaver) are queued for `retry_db_writes()`.\n
- **`switch_endogenous_specifieddemandforecasting ::Int8`** If 1 (default),
  SpecifiedAnnualDemand for years after the start year is overwritten using the base
  year value compounded by SpecifiedDemandDevelopment (legacy behaviour, unchanged).
  If 0, the per-year values read from `Par_SpecifiedAnnualDemand` are used directly,
  so each year reflects the input data instead of being derived from year 1 — note
  that datasets without per-year rows would then see zero demand in later years.\n
- **`project_scenario ::String`** Optional project-specific scenario overlay, loaded after
  the region scenario data from `src/projects/genesysmod_scenariodata_<project_scenario>.jl`.
  Default `"none"` (no overlay). Requesting an overlay that does not exist aborts the run.\n
- **`historic_capacity_lock_year ::Int16`** Year in which new PowerSupply capacity is limited to
  what the data asks for (historically installed capacity). In that year a PowerSupply
  technology gets no new capacity in a region unless the data sets a minimum for it there
  (`AnnualMinNewCapacity`, `TotalAnnualMinCapacity`, or a `GroupTotalAnnualMinCapacity` of a
  subset holding it) or exempts it (`CapacityLockExemption`). Set as an upper bound on
  `NewCapacity`. Default 0 = off; the Europe runs use 2025.\n
"""
struct Switch <: InputClass
    StartYear :: Int16
    DNLPsolver
    model_region ::String
    data_base_region ::String
    data_file ::String
    hourly_data_file ::String
    threads ::Int16
    emissionPathway ::String
    emissionScenario ::String
    socialdiscountrate ::Float64
    inputdir ::String
    resultdir ::Ref{String}
    switch_infeasibility_tech ::AbstractInfeasibilityTechs
    switch_investLimit ::Int16
    switch_ccs ::Int16
    switch_ramping ::Int16
    switch_weighted_emissions ::Int16
    set_symmetric_transmission ::Float16
    switch_hydrogen_blending_share ::Float16
    set_storagelevelstart_up ::Float16
    set_storagelevelstart_down ::Float16
    E2P_ratio_deviation_factor ::Float16
    switch_intertemporal ::Int16
    switch_base_year_bounds ::Int16
    switch_base_year_bounds_debugging ::Int8
    switch_peaking_capacity ::Int16
    set_peaking_slack ::Float16
    set_peaking_minrun_share ::Float16
    set_peaking_res_cf ::Float16
    set_peaking_min_thermal ::Float16
    set_peaking_startyear ::Int16
    switch_peaking_with_storages ::Int16
    switch_peaking_with_trade ::Int16
    switch_peaking_minrun ::Int16
    switch_employment_calculation ::Int16
    switch_endogenous_employment ::Int16
    employment_data_file ::String
    switch_dispatch ::AbstractDispatchType
    elmod_nthhour ::Int16
    elmod_starthour ::Int16
    elmod_dunkelflaute ::Int16
    elmod_daystep ::Int16
    elmod_hourstep ::Int16
    switch_raw_results ::RawResultType
    switch_processed_results ::Int8
    write_reduced_timeserie ::Int8
    load_reduced_timeserie ::Int8
    switch_LCOE_calc ::Int8
    extr_str_results ::String
    extr_str_dispatch ::String
    switch_reserve ::Int16
    switch_errorcheck ::Int8
    switch_results_db ::Int8
    switch_endogenous_specifieddemandforecasting ::Int8
    project_scenario ::String
    historic_capacity_lock_year ::Int16
end

"""
Intermediary variables calculated after the model run

The intermediary variables are used to ex-post aggregate the activity, demand and use by time,
technology, mod of operation and/or region.
"""
struct Variable_Parameters <: InputClass
    RateOfTotalActivity ::JuMP.Containers.DenseAxisArray
    RateOfProductionByTechnologyByMode ::Dict{Tuple,Float64}
    RateOfUseByTechnologyByMode ::Dict{Tuple,Float64}
    RateOfProductionByTechnology ::JuMP.Containers.DenseAxisArray
    RateOfUseByTechnology ::JuMP.Containers.DenseAxisArray
    ProductionByTechnology ::JuMP.Containers.DenseAxisArray
    UseByTechnology ::JuMP.Containers.DenseAxisArray
    RateOfProduction ::JuMP.Containers.DenseAxisArray
    RateOfUse ::JuMP.Containers.DenseAxisArray
    Production ::JuMP.Containers.DenseAxisArray
    Use ::JuMP.Containers.DenseAxisArray
    ProductionAnnual ::JuMP.Containers.DenseAxisArray
    UseAnnual ::JuMP.Containers.DenseAxisArray
    CurtailedEnergy ::JuMP.Containers.DenseAxisArray
    ModelPeriodCostByRegion ::JuMP.Containers.DenseAxisArray
end

"""
Structure containing the mappings of sets combinations as Dicts and Sets
"""
struct Maps <: InputClass
    Tech_Fuel ::Dict
    Tech_MO ::Dict
    Fuel_Tech ::Dict
    Set_Tech_MO ::Set{Tuple{String, Int8}}
    Set_Tech_FuelIn ::Set{Tuple{String, String}}
    Set_Tech_FuelOut ::Set{Tuple{String, String}}
    Set_Tech_Fuel ::Set{Tuple{String, String}}
    Set_Fuel_Regions ::Set{Tuple{String, String, String}}
end
