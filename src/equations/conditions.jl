# Subsets of technologies and fuels that the constraint loops filter again and again, computed
# once per build. Each accessor replaces an expression that used to be written out where it is
# used (quoted in its docstring); test/test_conditions.jl compares every one with that expression
# for every index of the test data.
#
# Lists keep the order of the expression they replace: the same collection iterated the same way.
# What depends on a tag of the data is computed on first use and then kept, so that data without
# that tag fails with the same KeyError, in the same block, as before.

"""
Technology and fuel subsets of one build (see the accessors below). Made by `compute_derived`.
"""
struct SubsetCache{P}
  Params::P
  techs::Vector{String}                                   # Sets.Technology
  fuels::Vector{String}                                   # Sets.Fuel
  techs_producing::Dict{String,Vector{String}}            # fuel => techs with (t, fuel) ∈ Set_Tech_FuelOut
  techs_using::Dict{String,Vector{String}}                # fuel => techs with (t, fuel) ∈ Set_Tech_FuelIn
  fuels_produced_by::Dict{String,Vector{String}}          # tech => fuels with (tech, f) ∈ Set_Tech_FuelOut
  produced_fuels::Vector{String}                          # unique fuels of Set_Tech_FuelOut
  tradable_fuels::Vector{String}                          # fuels with TagCanFuelBeTraded != 0
  trade_partners::Dict{Tuple{String,String},Vector{String}}   # (fuel, r) => rr with (fuel, r, rr) ∈ Set_Fuel_Regions
  # on first use:
  techs_tagged::Dict{String,Vector{String}}
  techs_untagged::Dict{String,Vector{String}}
  fuels_tagged::Dict{String,Vector{String}}
  tech_tag_sets::Dict{String,Set{String}}
  fuel_tag_sets::Dict{String,Set{String}}
  producing_tagged::Dict{Tuple{String,String},Vector{String}}
  using_untagged::Dict{Tuple{String,String},Vector{String}}
  modal_type_used::Dict{String,Bool}
  fuel_output_nonzero::Dict{Tuple{String,String,Int},Bool}
end

function SubsetCache(Params, Sets, Maps)
  techs_producing = Dict{String,Vector{String}}()
  fuels_produced_by = Dict{String,Vector{String}}()
  for (t,f) ∈ Maps.Set_Tech_FuelOut
    push!(get!(techs_producing, f, String[]), t)
    push!(get!(fuels_produced_by, t, String[]), f)
  end
  techs_using = Dict{String,Vector{String}}()
  for (t,f) ∈ Maps.Set_Tech_FuelIn
    push!(get!(techs_using, f, String[]), t)
  end
  trade_partners = Dict{Tuple{String,String},Vector{String}}()
  for (f,r,rr) ∈ Maps.Set_Fuel_Regions
    push!(get!(trade_partners, (f,r), String[]), rr)
  end
  return SubsetCache(Params, Sets.Technology, Sets.Fuel, techs_producing, techs_using, fuels_produced_by,
    unique([y for (x,y) ∈ Maps.Set_Tech_FuelOut]),
    [f for f ∈ Sets.Fuel if Params.Tags.TagCanFuelBeTraded[f] != 0],
    trade_partners,
    Dict{String,Vector{String}}(), Dict{String,Vector{String}}(), Dict{String,Vector{String}}(),
    Dict{String,Set{String}}(), Dict{String,Set{String}}(),
    Dict{Tuple{String,String},Vector{String}}(), Dict{Tuple{String,String},Vector{String}}(),
    Dict{String,Bool}(), Dict{Tuple{String,String,Int},Bool}())
end

"""`[t for (t,ff) ∈ Maps.Set_Tech_FuelOut if ff == f]`: the technologies producing fuel `f`."""
techs_producing(c::SubsetCache, f) = get(c.techs_producing, f, String[])

"""`[t for (t,ff) ∈ Maps.Set_Tech_FuelIn if ff == f]`: the technologies using fuel `f`."""
techs_using(c::SubsetCache, f) = get(c.techs_using, f, String[])

"""`[f for (tt,f) ∈ Maps.Set_Tech_FuelOut if tt == t]`: the fuels technology `t` produces."""
fuels_produced_by(c::SubsetCache, t) = get(c.fuels_produced_by, t, String[])

"""`unique([f for (t,f) ∈ Maps.Set_Tech_FuelOut])`: every fuel some technology produces."""
produced_fuels(c::SubsetCache) = c.produced_fuels

"""`[f for f ∈ 𝓕 if Params.Tags.TagCanFuelBeTraded[f] != 0]`: the fuels that can be traded."""
tradable_fuels(c::SubsetCache) = c.tradable_fuels

"""`[rr for (ff,x,rr) ∈ Maps.Set_Fuel_Regions if ff == f && x == r]`: the trade partners of region `r` for fuel `f`."""
trade_partners(c::SubsetCache, f, r) = get(c.trade_partners, (f,r), String[])

"""`intersect(𝓣, Params.Tags.TagTechnologyToSubsets[tag])`."""
techs_tagged(c::SubsetCache, tag) =
  get!(() -> intersect(c.techs, c.Params.Tags.TagTechnologyToSubsets[tag]), c.techs_tagged, tag)

"""`setdiff(𝓣, Params.Tags.TagTechnologyToSubsets[tag])`."""
techs_untagged(c::SubsetCache, tag) =
  get!(() -> setdiff(c.techs, c.Params.Tags.TagTechnologyToSubsets[tag]), c.techs_untagged, tag)

"""`intersect(𝓕, Params.Tags.TagFuelToSubsets[tag])`."""
fuels_tagged(c::SubsetCache, tag) =
  get!(() -> intersect(c.fuels, c.Params.Tags.TagFuelToSubsets[tag]), c.fuels_tagged, tag)

"""`t ∈ Params.Tags.TagTechnologyToSubsets[tag]`, through a Set."""
tech_has_tag(c::SubsetCache, t, tag) =
  t ∈ get!(() -> Set{String}(c.Params.Tags.TagTechnologyToSubsets[tag]), c.tech_tag_sets, tag)

"""`f ∈ Params.Tags.TagFuelToSubsets[tag]`, through a Set."""
fuel_has_tag(c::SubsetCache, f, tag) =
  f ∈ get!(() -> Set{String}(c.Params.Tags.TagFuelToSubsets[tag]), c.fuel_tag_sets, tag)

"""`intersect(techs_producing(f), Params.Tags.TagTechnologyToSubsets[tag])`."""
producing_tagged(c::SubsetCache, f, tag) =
  get!(() -> intersect(techs_producing(c, f), c.Params.Tags.TagTechnologyToSubsets[tag]), c.producing_tagged, (f,tag))

"""`setdiff(techs_using(f), Params.Tags.TagTechnologyToSubsets[tag])`."""
using_untagged(c::SubsetCache, f, tag) =
  get!(() -> setdiff(techs_using(c, f), c.Params.Tags.TagTechnologyToSubsets[tag]), c.using_untagged, (f,tag))

"""`sum(Params.Tags.TagTechnologyToModalType[:,:,mt]) != 0`: some technology serves modal type `mt`."""
modal_type_used(c::SubsetCache, mt) =
  get!(() -> sum(c.Params.Tags.TagTechnologyToModalType[:,:,mt]) != 0, c.modal_type_used, mt)

"""`sum(Params.OutputActivityRatio[r,:,f,:,y]) != 0`: something produces fuel `f` in region `r` and year `y`."""
fuel_output_nonzero(c::SubsetCache, r, f, y) =
  get!(() -> sum(c.Params.OutputActivityRatio[r,:,f,:,y]) != 0, c.fuel_output_nonzero, (r,f,y))
