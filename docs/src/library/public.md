# [Public interface](@id sec_lib_public)

The functions and types exported by GENeSYSMOD.jl. The keywords of the run functions are
described on the [Switches](@ref) page.

```@docs
GENeSYSMOD
```

## Running the model

```@docs
genesysmod
genesysmod_build_model
genesysmod_dispatch
genesysmod_build_model_dispatch
```

## Values of the switches

### Infeasibility technologies (`switch_infeasibility_tech`)

```@docs
NoInfeasibilityTechs
WithInfeasibilityTechs
```

### Dispatch types (`switch_dispatch`)

```@docs
OneNodeSimple
TwoNodes
OneNodeStorage
PowerSectorDispatch
```

### Raw results (`switch_raw_results`)

```@docs
NoRawResult
CSVResult
TXTResult
TXTandCSV
```

## Data

```@docs
fetch_data_release
update_and_process_data
```

## Database

```@docs
release_dbs
retry_db_writes
```
