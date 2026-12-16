# GENeSYSMOD.jl

GENeSYSMOD.jl is the Julia implementation of GENeSYS-MOD, the Global Energy System Model: an
open-source linear program that minimises the total cost of an energy system (electricity,
buildings, industry and transport, with the links between them, storage and trade between
regions) over several decades. The original implementation is in GAMS
([GENeSYS_MOD.gms](https://github.com/GENeSYS-MOD/GENeSYS_MOD.gms)); both read the same input data
([GENeSYS_MOD.data](https://github.com/GENeSYS-MOD/GENeSYS_MOD.data)) and are kept equivalent.

## Where to find what

| To learn about | Look in |
|:---|:---|
| The model itself: what it represents, its sets, parameters, variables and units, the technologies and fuels of the data | the [GENeSYS-MOD documentation](https://genesysmod.readthedocs.io/en/latest/), common to the GAMS and Julia versions |
| Installing and running GENeSYSMOD.jl, its switches, input files and results, dispatch runs, its functions, working on its code | this site |
| The data and how they are processed | the [GENeSYS_MOD.data](https://github.com/GENeSYS-MOD/GENeSYS_MOD.data) repository and the GENeSYS-MOD documentation |
| Which data and GAMS versions go with a version of GENeSYSMOD.jl | `COMPATIBILITY.md` and the README of the [repository](https://github.com/GENeSYS-MOD/GENeSYSMOD.jl) |

## Manual

```@contents
Pages = [
    "manual/quick-start.md",
    "manual/simple-example.md",
    "manual/switches.md",
    "manual/input-data.md",
    "manual/outputs.md",
    "manual/dispatch.md",
    "manual/development.md",
    "manual/NEWS.md",
]
Depth = 1
```

## Library

```@contents
Pages = [
    "library/public.md",
    "library/internals.md",
]
Depth = 1
```
