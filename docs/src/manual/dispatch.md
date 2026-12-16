# Dispatch runs

An investment run (`genesysmod`) decides the capacities for all model years, but it only looks at a
reduced set of timeslices (e.g. every 122nd hour). A dispatch run takes the capacities of one model
year from an investment run as given and simulates the operation of the system **hourly** for that
year. It shows whether the system copes with the full variability of demand and renewables, how
storages and interconnectors are used, and what the hourly prices are.

All dispatch runs are started with [`genesysmod_dispatch`](@ref); the type passed as
`switch_dispatch` decides which model is built. Four types are available:

| | `OneNodeSimple` | `TwoNodes` | `OneNodeStorage` | `PowerSectorDispatch` |
|:---|:---|:---|:---|:---|
| Sectors | all | all | all | power only |
| Regions | one | one + aggregated rest | one | all |
| Neighbouring regions | none (isolated) | one "Rest" region | trade as storage | each region explicitly |
| Model | investment model, capacities fixed | investment model, capacities fixed | investment model, capacities fixed | own LP (port of `genesysmod_dispatch.gms`) |
| Size | small | small | small | medium to large (all regions × 8760 h) |
| Typical use | self-sufficiency of a region, sector coupling in detail | sector coupling with simple trade | sector coupling with trade consistent with the investment run | European power market: flows, prices, comparison with GAMS |

## Common workflow

1. Run the investment model. The dispatch reads its results from the result directory, so the
   investment run must use the same `resultdir`, `model_region`, `emissionPathway` and
   `emissionScenario`, and its `extr_str_results` must be passed to the dispatch.
   `OneNodeSimple`, `TwoNodes` and `OneNodeStorage` read the raw results
   (`switch_raw_results = CSVResult()` or `TXTResult(...)`); `PowerSectorDispatch` also reads
   them from the database (`switch_results_db = 1`).
2. Run the dispatch for one of the model years with `year = ...`.

```julia
model, data = genesysmod(; elmod_daystep = 5, elmod_hourstep = 2, solver = Gurobi.Optimizer,  # every 122nd hour
    DNLPsolver = Ipopt.Optimizer, data_file = "RegularParameters_Europe", hourly_data_file = "Timeseries_Europe",
    model_region = "europe", emissionPathway = "NECPEssentials", resultdir = "Results",
    switch_raw_results = CSVResult(), extr_str_results = "inv_run")

model, data = genesysmod_dispatch(; solver = Gurobi.Optimizer, DNLPsolver = Ipopt.Optimizer,
    data_file = "RegularParameters_Europe", hourly_data_file = "Timeseries_Europe",
    model_region = "europe", emissionPathway = "NECPEssentials", resultdir = "Results",
    extr_str_results = "inv_run", year = 2050,
    switch_dispatch = OneNodeStorage("NO"))
```

Options shared by all types:
- `year`: the model year to dispatch (must be a year of the investment run).
- `dispatch_week = n`: dispatch only week `n` (hours `168(n-1)+1` to `168n`) instead of the whole
  year, e.g. for tests or a quick look at a critical week.
- `extr_str_dispatch`: name of the dispatch run in the result files and the database.
- `switch_results_db = 1`: also write the results to `genesysmod_db.duckdb` in the dispatch result
  directory.
- The results go to a subdirectory of `resultdir` named after the dispatch type.

The full-sector types (`OneNodeSimple`, `TwoNodes`, `OneNodeStorage`) additionally use
`elmod_nthhour` (default 1, every hour) and the switches of the investment model.

## Full-sector dispatch of one region

`OneNodeSimple`, `TwoNodes` and `OneNodeStorage` build the investment model itself for one year
and one region (`considered_region`), at hourly resolution, with the capacities of all
technologies, storages and trade connections fixed to the investment results. All sectors and
fuels are kept: heat, transport, hydrogen and their storages are dispatched together with power.
The infeasibility technologies are switched on, and the emissions are limited to those of the
investment run (with a penalised slack), so that a lack of capacity shows up as infeasible
generation instead of an infeasible model.

Their strength is the detail of the sector coupling: electrolysers, heat pumps, e-boilers, heat
and hydrogen storages and electric vehicles all react to the hourly situation with the same
technology data as in the investment model. Their limitation is the geography: one region is
modelled, and the types differ in how its neighbours are represented.

### `OneNodeSimple(region)`

The region is dispatched **in isolation**: no imports or exports. This is the simplest and
fastest variant.

- Use it to test the self-sufficiency of a region, or for regions with little interconnection.
- It overstates the need for domestic flexibility and backup for regions that rely on trade, and
  can show infeasible generation where the investment run imported power.

### `TwoNodes(region)`

The region plus one **"Rest" region** aggregating all the others: capacities and demands are
summed, other parameters averaged, and demand profiles weighted by demand. The trade capacity
between the two is the sum of the region's connections.

- Use it when trade matters but a full multi-region dispatch is too heavy.
- The rest of the system is a copper plate: congestion between the other regions and the
  diversity of their profiles are lost, which tends to overstate what the rest can offer.

### `OneNodeStorage(region)`

The region alone, with the exchanges with its neighbours modelled as **one storage per tradable
fuel**: it can be charged (exports) and discharged (imports) up to the region's trade capacity,
and its annual balance is fixed to the net trade of the investment run.

- Use it to keep the annual trade of the investment run while letting its timing adapt to the
  hourly situation, e.g. to study the flexibility needs of one country in detail.
- The neighbours act as a flexible buffer: their own constraints and prices are not represented,
  so the exchanges are more flexible than in reality.

## `PowerSectorDispatch()`: power market of all regions

This type is a port of `genesysmod_dispatch.gms`. It dispatches **only the power sector**, but for
**all regions at once**, with the flows between them limited by the trade capacities of the
investment run. It does not reuse the investment model: it builds its own, much smaller LP from
the investment results and the hourly series:

- capacities of the generators and storages, trade capacities, storage energy capacities and
  levels from the investment run;
- variable costs from the fuel prices of the investment run (`ResourceCosts`, from the duals of the
  energy balances, written by every investment run) and the CO2 price (`EmissionsPenalty` of
  `data_base_region`, or `co2_price`);
- hourly demand: the exogenous power demand plus the power used by each sector in the investment
  run, spread over a load profile per sector (load, high and low temperature heat, passenger
  mobility); the variable renewables follow their hourly capacity factors.

Its strength is the European view of the power system: hourly flows between all regions,
congestion, and an hourly price per region (the duals of the energy balance, `Output_marginalcosts`).
It is also the type to use to compare with the GAMS dispatch, since the equations keep their GAMS
names (NE2a–NE5a, NR1–NR3, NF1–NF3, NEB1). Its limitation is the representation of the other
sectors: their power demand is fixed in time, so flexible consumers such as electrolysers do not
react to prices.

### Settings

The settings are fields of the type, named as in GAMS:

```julia
PowerSectorDispatch(co2_price = 80.0, hydro_energy_budget = true, storage_from_investment = true)
```

- `co2_price` (M€/Mt): overrides the `EmissionsPenalty` of `data_base_region`.
- `priceQuantityCurves`:
  - `"none"` (default);
  - `"h2"`: `priceQuantity_quantity` (GW) of extra demand in every region, without the
    Transformation sector, with the power flows fixed to those of a baseline. The baseline flows
    are read from `01_Baseline_<year>_<model_region>_<pathway>_<scenario>.csv` if
    `priceQuantity_use_base_file` is set and the file exists; otherwise a first solve computes and
    writes them;
  - `"transmission"`: `priceQuantity_region` has no demand of its own and imports
    (`priceQuantity_type = "import"`) or exports (`"export"`) `priceQuantity_quantity` GW every hour.

### Improvements over the GAMS dispatch

These options are off by default, which keeps the GAMS formulation:

- `hydro_energy_budget`: reservoir hydro (`P_Hydro_Reservoir`) produces at most its production in
  the investment run, prorated to the dispatched hours (`Add_HydroEnergyBudget`). Without it, the
  reservoirs are only limited by their capacity and can produce far more energy than their inflow
  allows, which matters for hydro-dominated regions such as Norway.
- `chp_heat_coupling`: the CHPs produce at least the power tied to their heat production in the
  investment run (the modes producing both power and heat), spread over the profile of the heat
  they supply (`Add_CHPHeatCoupling`). Without it, CHPs are dispatched as power plants only.
- `storage_from_investment`: the storages use the charge and discharge efficiencies of the
  investment model (`TechnologyToStorage`, `TechnologyFromStorage`), can use their start level in the
  first hour, and must end at least at their start level (`Add_StorageEndLevel`). Without it, the
  efficiency comes from the output ratio of the discharging technology as in GAMS (1 in the current
  data, i.e. lossless storage) and the storages can be emptied by the end of the period for free.
- `transmission_costs_and_losses`: power trade has the costs (`TradeCostFactor` × `TradeRoute`, paid
  by the importer) and losses (paid by the exporter) of the investment model. Without it, flows are
  free and lossless, so many flow patterns are equally good.

Differences to GAMS that are always applied:
- the storage power and energy capacities and the start level come from the investment run (GAMS:
  power × fixed hours × 8760, start level divided by 10);
- the CO2 costs are converted to €/MWh like the fuel costs (GAMS adds them in M€/PJ, 3.6 times too
  low);
- the resource costs are the duals of the energy balances of the investment run, i.e. marginal
  rather than average costs.

### Outputs

In `<resultdir>/PowerSectorDispatch/`, per run (`<year>_<model_region>_<pathway>_<scenario>_<extr_str_dispatch>`,
plus the price/quantity setting when `priceQuantity_quantity` is not 0):
- `Output_dispatch_*.csv`: hourly production per technology, demand, curtailment, infeasible
  generation and net imports per region (GWh);
- `Output_stor_oper_*.csv`: hourly charging, discharging, level and net output of the storages;
- `Output_marginalcosts_*.csv`: hourly power price per region (€/MWh).

With `switch_results_db = 1` the same tables are written to the database as
`output_power_dispatch`, `output_power_stor_oper` and `output_power_marginalcosts`.
