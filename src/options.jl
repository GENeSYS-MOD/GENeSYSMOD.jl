# Model options as types. Each option of the model formulation is an abstract type with one
# concrete type per mode, so that constraint blocks are selected by multiple dispatch instead of
# `if Switch.switch_xxx == 1` checks.
#
# The Switch stores the legacy integer switches; `model_options` derives the options from them with
# the legacy semantics exactly (every legacy check of the form `== 1` maps to the "on" type and any
# other value to the "off" type), and `Switch(; option=...)` sets them from options
# (`legacy_switches`, in switch.jl).

"""AbstractRamping - ramping constraints R1-R3, MRC1, RC1-RC2 (legacy `switch_ramping`)."""
abstract type AbstractRamping end
"""NoRamping - no ramping constraints."""
struct NoRamping <: AbstractRamping end
"""Ramping - ramping limits, min-run and ramping costs."""
struct Ramping <: AbstractRamping end

"""AbstractInvestLimit - investment smoothing SC1-SC5 (legacy `switch_investLimit`)."""
abstract type AbstractInvestLimit end
"""NoInvestLimit - no investment smoothing."""
struct NoInvestLimit <: AbstractInvestLimit end
"""InvestLimit - investment smoothing and phase-in/phase-out limits (investment runs only)."""
struct InvestLimit <: AbstractInvestLimit end

"""AbstractCCSOption - availability of CCS and its limits CCS1-CCS2 (legacy `switch_ccs`)."""
abstract type AbstractCCSOption end
"""NoCCS - CCS technologies unavailable."""
struct NoCCS <: AbstractCCSOption end
"""WithCCS - CCS available, its growth limited by CCS1 and its storage by CCS2."""
struct WithCCS <: AbstractCCSOption end

"""AbstractEmissionAccounting - model-period emissions E7 (legacy `switch_weighted_emissions`)."""
abstract type AbstractEmissionAccounting end
"""UnweightedEmissions - E7 sums the annual emissions times the year gaps."""
struct UnweightedEmissions <: AbstractEmissionAccounting end
"""WeightedEmissions - E7 with E7a/E7b: emissions averaged over consecutive model years."""
struct WeightedEmissions <: AbstractEmissionAccounting end

"""AbstractActivityFormulation - link of activity and capacity (legacy `switch_intertemporal`)."""
abstract type AbstractActivityFormulation end
"""PerTimesliceActivity - CA3b: activity limited by this year's capacity and capacity factor."""
struct PerTimesliceActivity <: AbstractActivityFormulation end
"""IntertemporalActivity - CA3a + CA4: capacity factors of the vintage years."""
struct IntertemporalActivity <: AbstractActivityFormulation end

"""AbstractH2Blending - pipeline accounting TrPA1 (legacy `switch_hydrogen_blending_share`)."""
abstract type AbstractH2Blending end
"""NoBlending - (share 0) TrPA1a: gas pipelines carry no H2 blend."""
struct NoBlending <: AbstractH2Blending end
"""PartialBlending - (0 < share < 1) TrPA1b + TrPA1c: blend limited to `share`. The share keeps the
type of the legacy switch (Float16), since TrPA1c computes `1 - share` in that type."""
struct PartialBlending{T<:Real} <: AbstractH2Blending
    share::T
end
"""FullBlending - (share 1) TrPA1d: combined pipeline accounting."""
struct FullBlending <: AbstractH2Blending end
"""NoPipelineAccounting - (any other legacy value) no TrPA1 constraint at all."""
struct NoPipelineAccounting <: AbstractH2Blending end

"""AbstractBaseYearBounds - BYB1/BYB2 (legacy `switch_base_year_bounds` and `_debugging`)."""
abstract type AbstractBaseYearBounds end
"""NoBaseYearBounds - no base-year bounds."""
struct NoBaseYearBounds <: AbstractBaseYearBounds end
"""BaseYearBounds - strict base-year bounds."""
struct BaseYearBounds <: AbstractBaseYearBounds end
"""SoftBaseYearBounds - base-year bounds with slack variables penalised by `bigM` in the objective."""
struct SoftBaseYearBounds <: AbstractBaseYearBounds
    bigM::Float64
end
"""DebugSlackOnly - legacy bounds 0 with debugging 1: slack variables and their objective terms,
but no bounds. Reproduced as is; removed in a bug-fix PR."""
struct DebugSlackOnly <: AbstractBaseYearBounds
    bigM::Float64
end

"""
    SoftBaseYearBounds()

Soft base-year bounds with the penalty of the legacy switches (bigM = 1000).
"""
SoftBaseYearBounds() = SoftBaseYearBounds(1000.0)

"""AbstractPeaking - peaking capacity PC1-PC4 (legacy `switch_peaking_*` and `set_peaking_*`)."""
abstract type AbstractPeaking end
"""NoPeaking - no peaking constraints."""
struct NoPeaking <: AbstractPeaking end
"""Peaking - peaking demand and capacity; PC3 from `startyear` with optional trade and storage
terms, PC3b with storages, PC4 with `minrun`. Values keep the types of the legacy fields."""
struct Peaking <: AbstractPeaking
    slack::Real
    minrun_share::Real
    res_cf::Real
    min_thermal::Real
    startyear::Int
    with_storages::Bool
    with_trade::Bool
    minrun::Bool
end

"""
    Peaking(; slack=1.0, minrun_share=0.15, res_cf=0.5, min_thermal=0.25, startyear=2030,
        with_storages=true, with_trade=true, minrun=false)

Peaking constraints with the given settings (defaults: those of `genesysmod`).
"""
Peaking(; slack=1.0, minrun_share=0.15, res_cf=0.5, min_thermal=0.25, startyear=2030, with_storages=true,
    with_trade=true, minrun=false) =
    Peaking(slack, minrun_share, res_cf, min_thermal, startyear, with_storages, with_trade, minrun)

"""AbstractReserve - reserve margin RM1-RM3 (legacy `switch_reserve`)."""
abstract type AbstractReserve end
"""NoReserve - no reserve margin."""
struct NoReserve <: AbstractReserve end
"""ReserveMargin - reserve margin constraints (investment runs only)."""
struct ReserveMargin <: AbstractReserve end

"""AbstractEmployment - employment calculation (legacy `switch_employment_calculation`, `_endogenous_employment`)."""
abstract type AbstractEmployment end
"""NoEmployment - no employment calculation."""
struct NoEmployment <: AbstractEmployment end
"""Employment - employment data from `file`; Jobs1 in the model if `endogenous`."""
struct Employment <: AbstractEmployment
    file::String
    calculation::Bool
    endogenous::Bool
end

"""
    Employment(file; calculation=true, endogenous=false)

Employment calculation with the employment data in `file`.
"""
Employment(file::AbstractString; calculation::Bool=true, endogenous::Bool=false) =
    Employment(String(file), calculation, endogenous)

"""
All model options of one run, as types. Made from a Switch by `model_options`.
"""
struct ModelOptions{R,IL,C,EA,AF,H,BY,PK,RS,EM}
    ramping::R
    invest_limit::IL
    ccs::C
    emissions::EA
    activity::AF
    h2_blending::H
    base_year_bounds::BY
    peaking::PK
    reserve::RS
    employment::EM
end

"""
    model_options(switch) -> ModelOptions

Translate the legacy integer switches into option types, with the legacy semantics (`== 1` on,
anything else off; the H2 blending share's three modes plus "no accounting" for other values).
"""
function model_options(s)
    h2 = s.switch_hydrogen_blending_share
    h2opt = h2 == 0 ? NoBlending() :
            (h2 < 1 && h2 > 0) ? PartialBlending(h2) :
            h2 == 1 ? FullBlending() : NoPipelineAccounting()
    byb = s.switch_base_year_bounds == 1
    dbg = s.switch_base_year_bounds_debugging == 1
    byopt = byb && dbg ? SoftBaseYearBounds(1000.0) :
            byb ? BaseYearBounds() :
            dbg ? DebugSlackOnly(1000.0) : NoBaseYearBounds()
    pk = s.switch_peaking_capacity == 1 ?
        Peaking(s.set_peaking_slack, s.set_peaking_minrun_share, s.set_peaking_res_cf,
            s.set_peaking_min_thermal, Int(s.set_peaking_startyear), s.switch_peaking_with_storages == 1,
            s.switch_peaking_with_trade == 1, s.switch_peaking_minrun == 1) : NoPeaking()
    em = (s.switch_employment_calculation == 1 || s.switch_endogenous_employment == 1) ?
        Employment(String(s.employment_data_file), s.switch_employment_calculation == 1, s.switch_endogenous_employment == 1) :
        NoEmployment()
    return ModelOptions(
        s.switch_ramping == 1 ? Ramping() : NoRamping(),
        s.switch_investLimit == 1 ? InvestLimit() : NoInvestLimit(),
        s.switch_ccs == 1 ? WithCCS() : NoCCS(),
        s.switch_weighted_emissions == 1 ? WeightedEmissions() : UnweightedEmissions(),
        s.switch_intertemporal == 1 ? IntertemporalActivity() : PerTimesliceActivity(),
        h2opt, byopt, pk,
        s.switch_reserve == 1 ? ReserveMargin() : NoReserve(),
        em)
end
