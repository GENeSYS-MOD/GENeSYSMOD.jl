# Input data

A run reads two Excel workbooks from `inputdir`:

- the **parameter workbook** `<data_file>.xlsx`: the sets, the tags and one sheet per parameter;
- the **time-series workbook** `<hourly_data_file>.xlsx`: hourly profiles of one year (8760 hours).

Both are produced by the data pipeline of
[GENeSYS_MOD.data](https://github.com/GENeSYS-MOD/GENeSYS_MOD.data) from the CSV files of that
repository, for a choice of regions, technologies and storyline. The meaning and the units of the
sets and parameters are described in the
[model documentation](https://genesysmod.readthedocs.io/en/latest/mathematical_formulation/parameters.html);
this page is about the files.

## Getting the data

### A data release

Each release of GENeSYS_MOD.data comes with ready-made workbooks for its main storylines.
[`fetch_data_release`](@ref) downloads the pair of one dataset into an existing folder:

```julia
mkpath("Inputdata")
fetch_data_release(dataset_name = "Europe_EnVis_Green", dest_dir = "Inputdata")

model, data = genesysmod(; solver = HiGHS.Optimizer, DNLPsolver = Ipopt.Optimizer,
    elmod_daystep = 5, elmod_hourstep = 2,
    inputdir = "Inputdata", resultdir = "Results", model_region = "europe",
    data_file = "RegularParameters_Europe_EnVis_Green",
    hourly_data_file = "Timeseries_Europe_EnVis_Green",
    emissionPathway = "Green", historic_capacity_lock_year = 2025)
```

The datasets are listed on the
[release page](https://github.com/GENeSYS-MOD/GENeSYS_MOD.data/releases): the four Europe
storylines `Europe_EnVis_Green`, `Europe_EnVis_NECPEssentials`, `Europe_EnVis_REPowerEU++` and
`Europe_EnVis_Trinity` (European countries), and `MiddleEarth`, a small fictional system for
tests. `version_tag = "latest"` (the default) downloads the release this version of the package
was made for; each version of GENeSYSMOD.jl works with the data releases listed in its
`COMPATIBILITY.md`. A workbook made for an older version of the model may lack sheets: the run
then stops with an error naming them.

### Your own selection

[`update_and_process_data`](@ref) clones GENeSYS_MOD.data (or updates a clone), and runs its
Python pipeline to build the two workbooks for the selection made in a settings file
(`Set_filter_file.xlsx` of the data repository: regions, technologies, years, ...):

```julia
update_and_process_data(; datadir = "path/to/GENeSYS_MOD.data",
    settings_file = "path/to/Set_filter_file.xlsx",
    scenario_option = "Europe_EnVis_Green", resultdir = "Inputdata")
```

The workbooks are moved to `resultdir` with a time stamp in their names, or stay in
`Output/output_excel` of the data repository without `resultdir`. Give `datadir`: without it the
data repository is cloned inside the folder of the installed package. The pipeline runs in Python
through PythonCall; the Python packages it needs are listed in the `CondaPkg.toml` of
GENeSYSMOD.jl and installed by CondaPkg on first use. The settings and the options of the
pipeline are described in the data repository.

## The parameter workbook

### The `Sets` sheet

One column per set, with the name of the set in the first row and its elements below. The
columns are read by their **position**:

| Column | A | B | C | D | E | F | G | H | I |
|:---|:---|:---|:---|:---|:---|:---|:---|:---|:---|
| Set | `Region` | `Technology` | `Storage` | `Fuel` | `Mode_of_operation` | `Emission` | `ModalType` | `Sector` | `Year` |

The model years are the elements of `Year`, sorted. The first one must be the start year of the
run (keyword `year`).

### Parameter sheets

Each parameter has a sheet `Par_<Parameter>` in long format: one column per index of the
parameter, **in the order of its indices**, then a column named exactly **`Value`**, with the
column names in the first row. For example the first rows of `Par_CapitalCost` in the test data
of the package:

| Region | Technology | Year | Value |
|:---|:---|:---|:---|
| CH | P_PV_Rooftop_Commercial | 2018 | 870 |
| DE | P_PV_Rooftop_Commercial | 2018 | 870 |

The rules, which matter when writing or editing a workbook by hand:

- The index columns are matched by their position, not by their names; the value must be in a
  column named `Value`.
- A row with an element that is not in the sets (a misspelt region or technology, a year that is
  not a model year) is **skipped without warning**, and so is a row without a value. When a
  value seems to be ignored, check the spelling against the `Sets` sheet.
- A value that is not given takes the default of the parameter: 0 for most parameters, "no
  limit" (999999) for `TotalAnnualMaxProduction`, `MaxProductionShareOfDemand`,
  `StorageMaxDuration`, `ModelPeriodActivityMaxLimit`, `GroupTotalAnnualMaxCapacity` and
  `GroupTotalAnnualMaxNewCap`, 0.1 for `CurtailmentCostFactor` and 0.01 for
  `CapitalCostStorage`.
- Values are used as they are read: nothing is taken from another region or from `World`, and an
  explicit 0 stays 0. The data pipeline fills the regions before writing the workbook.
- Some values are overwritten by the model after reading: with `switch_ccs = 1` the availability
  of the CCS technologies, and a `TotalAnnualMaxCapacity` of 0 means "no limit" for the
  transformation, fossil, CHP, transport, import and biomass technologies. To switch such a
  technology off, set its `AnnualMaxNewCapacity` to 0 (and give it no residual capacity).
- The sheets `Par_CurtailmentCostFactor`, `Par_TotalAnnualMaxProduction`,
  `Par_TotalAnnualMinProduction`, `Par_MaxProductionShareOfDemand`, `Par_PeakingMarginAdd`,
  `Par_StorageMinDuration`, `Par_StorageMaxDuration`, `Par_TradeCapConvergenceYear` and
  `Par_CapacityLockExemption` must exist, even if empty: they hold the scenario data, and a
  workbook without them was made for an older version of the model.

The easiest way to build a workbook of your own is to start from one made by the pipeline and
change its values, which keeps every sheet and column in place.

### Tags and subsets

The `Par_Tag...` sheets assign elements to groups, with the value 1 for members. Two of them
define the named subsets that the constraints use, such as `Renewables`, `CCS`, `StorageDummies`,
`PhaseInSet` or `HeatFuels`: `Par_TagTechnologyToSubsets` and `Par_TagFuelToSubsets`, with the
technology or fuel in the first column, then the columns `Subset` and `Value`.

## The time-series workbook

One sheet `TS_<SERIES>` per hourly series, with a column `HOUR` and one column per region, 8760
rows. The series read are those of the technologies and fuels present in the data:

| Sheet | Used for |
|:---|:---|
| `TS_LOAD` | power demand profile |
| `TS_HEAT_LOW` | heat demand of buildings and district heating |
| `TS_HEAT_HIGH` | industrial heat demand |
| `TS_COOL_LOW` | cooling demand of buildings |
| `TS_MOBILITY_PSNG` | passenger and freight transport demand |
| `TS_PV_AVG`, `TS_PV_INF`, `TS_PV_OPT`, `TS_PV_TRA` | capacity factors of the utility PV technologies (average, inferior and optimal sites, tracking) |
| `TS_WIND_ONSHORE_AVG`, `TS_WIND_ONSHORE_INF`, `TS_WIND_ONSHORE_OPT` | capacity factors of onshore wind |
| `TS_WIND_OFFSHORE`, `TS_WIND_OFFSHORE_SHALLOW`, `TS_WIND_OFFSHORE_DEEP` | capacity factors of offshore wind |
| `TS_HYDRO_ROR` | capacity factor of run-of-river hydro |
| `TS_HP_AIRSOURCE`, `TS_HP_GROUNDSOURCE` | time-dependent efficiency (coefficient of performance) of the air- and ground-source heat pumps |

The peak of the demand series (`TS_LOAD`, `TS_HEAT_LOW`, `TS_HEAT_HIGH`, `TS_MOBILITY_PSNG`)
relative to their mean also sets the peak demand of the peaking constraints. The time-series reduction turns these series into values per timeslice (see
[Switches](@ref)); `write_reduced_timeserie` saves the result, and `load_reduced_timeserie` reads
it back instead of reducing again.
