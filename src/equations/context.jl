"""
Everything a block of constraints needs to build its part of the model: the JuMP model, the
sets, parameters, variables, mappings, settings and switches, plus the extra inputs of the
dispatch runs. One `ModelContext` is made per call of `genesysmod_equ` and passed to every
block function (`add_*!`), in place of the eight positional arguments each block used to need.

The type is fully parametric so that block functions specialise on the concrete types of its
fields (no dynamic dispatch inside the loops that build constraints).
"""
struct ModelContext{SE,P,V,ES,ST,SW,MA,SR,PF,RF,O}
    model::JuMP.Model
    Sets::SE
    Params::P
    Vars::V
    Emp_Sets::ES
    Settings::ST
    Switch::SW
    Maps::MA
    storage_ratio::SR          # OneNodeStorage dispatch: trade storage ratio (0 otherwise)
    Params_full::PF            # TwoNodes dispatch: parameters of all regions (nothing otherwise)
    Region_Full::RF            # TwoNodes dispatch: all regions (nothing otherwise)
    opts::O                    # the model options as types (model_options(Switch))
    considered_duals::Vector{String}   # names of the rows whose duals are kept (EB2)
end

"""
    @unpack_model ctx

Bind, in the calling block, the local names that the constraint code uses: `model`, `Sets`,
`Params`, `Vars`, `Emp_Sets`, `Settings`, `Switch`, `Maps`, `storage_ratio`, `Params_full`,
`Region_Full`, `considered_duals`, `DummyEmissionInfeasibility` (dispatch runs only, else
`nothing`) and the set aliases `𝓡 𝓕 𝓨 𝓣 𝓔 𝓜 𝓛 𝓢 𝓜𝓽 𝓢𝓮`.
"""
macro unpack_model(ctx)
    esc(quote
        model = $ctx.model
        Sets = $ctx.Sets
        Params = $ctx.Params
        Vars = $ctx.Vars
        Emp_Sets = $ctx.Emp_Sets
        Settings = $ctx.Settings
        Switch = $ctx.Switch
        Maps = $ctx.Maps
        storage_ratio = $ctx.storage_ratio
        Params_full = $ctx.Params_full
        Region_Full = $ctx.Region_Full
        considered_duals = $ctx.considered_duals
        DummyEmissionInfeasibility = haskey(JuMP.object_dictionary(model), :DummyEmissionInfeasibility) ?
            model[:DummyEmissionInfeasibility] : nothing
        𝓡 = Sets.Region_full
        𝓕 = Sets.Fuel
        𝓨 = Sets.Year
        𝓣 = Sets.Technology
        𝓔 = Sets.Emission
        𝓜 = Sets.Mode_of_operation
        𝓛 = Sets.Timeslice
        𝓢 = Sets.Storage
        𝓜𝓽 = Sets.ModalType
        𝓢𝓮 = Sets.Sector
    end)
end
