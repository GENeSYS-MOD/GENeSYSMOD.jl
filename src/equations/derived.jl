# Constraint blocks moved verbatim from genesysmod_equ.jl (see genesysmod_equ for the order).

"""
Stage 1 of the derived quantities: loop sets, summed capacity factors and filtered subsets reused by many blocks.
"""
function compute_derived(ctx::ModelContext)
  @unpack_model ctx
  #########################
  # Parameter assignments #
  #########################

  start=Dates.now()

  LoopSetOutput = Dict()
  LoopSetInput = Dict()
  for y ∈ 𝓨, f ∈ 𝓕, r ∈ 𝓡
      slice_out = Params.OutputActivityRatio[r,:,f,:,y]
      slice_in  = Params.InputActivityRatio[r,:,f,:,y]

      # Get the original labels from the axes
      out_i_labels = axes(slice_out, 1)
      out_j_labels = axes(slice_out, 2)

      in_i_labels = axes(slice_in, 1)
      in_j_labels = axes(slice_in, 2)

      # Find positions where value > 0
      LoopSetOutput[(r,f,y)] = [(out_i_labels[i[1]], out_j_labels[i[2]]) for i in findall(>(0), slice_out.data)]
      LoopSetInput[(r,f,y)]  = [(in_i_labels[i[1]],  in_j_labels[i[2]])  for i in findall(>(0), slice_in.data)]
  end

  print("LoopSets : ",Dates.now()-start,"\n")
  start=Dates.now()

  # Sum CapacityFactor over 𝓛 on .data with axis positions resolved once
  # (was one 4-key axis-hash per element). Plain sequential accumulation in 𝓛
  # order keeps the floats bit-identical to the original generator sum —
  # SumCapacityFactor feeds >0 / <length(𝓛) threshold checks downstream.
  SumCapacityFactor = let pos = ax -> Dict(v => i for (i, v) ∈ enumerate(ax)),
      cfd = Params.CapacityFactor.data, cfax = map(pos, axes(Params.CapacityFactor))
      l_cf = [cfax[3][l] for l ∈ 𝓛]
      scf = Array{Float64}(undef, length(𝓡), length(𝓣), length(𝓨))
      for (yi, y) ∈ enumerate(𝓨), (ti, t) ∈ enumerate(𝓣), (ri, r) ∈ enumerate(𝓡)
          r_cf = cfax[1][r]; t_cf = cfax[2][t]; y_cf = cfax[4][y]
          s = cfd[r_cf, t_cf, l_cf[1], y_cf]
          @inbounds for li ∈ 2:length(l_cf)
              s += cfd[r_cf, t_cf, l_cf[li], y_cf]
          end
          scf[ri, ti, yi] = s
      end
      JuMP.Containers.DenseAxisArray(scf, 𝓡, 𝓣, 𝓨)
  end

  # Precomputed filtered subsets reused across many constraint sections
  StorageDummies_techs = intersect(𝓣, Params.Tags.TagTechnologyToSubsets["StorageDummies"])
  techs_by_sector = Dict(se => [t for t ∈ 𝓣 if Params.Tags.TagTechnologyToSector[t,se] != 0] for se ∈ 𝓢𝓮)
  pairs_by_fuel = Dict{String, Vector{Tuple{String,String}}}()
  fuel_rr_by_r1 = Dict{String, Vector{Tuple{String,String}}}()
  for (f_r,r1,r2) ∈ Maps.Set_Fuel_Regions
      push!(get!(pairs_by_fuel, f_r, Tuple{String,String}[]), (r1,r2))
      push!(get!(fuel_rr_by_r1, r1, Tuple{String,String}[]), (f_r,r2))
  end
  # (tech,mode) pairs that can charge / discharge each storage (region-free, nonzero in some year)
  charge_tm    = Dict(s => [(t,m) for t ∈ StorageDummies_techs for m ∈ Maps.Tech_MO[t]
                            if any(Params.TechnologyToStorage[t,s,m,y]   != 0 for y ∈ 𝓨)] for s ∈ 𝓢)
  discharge_tm = Dict(s => [(t,m) for t ∈ StorageDummies_techs for m ∈ Maps.Tech_MO[t]
                            if any(Params.TechnologyFromStorage[t,s,m,y] != 0 for y ∈ 𝓨)] for s ∈ 𝓢)

  function CanFuelBeUsedByModeByTech(y, f, r,t,m)
    temp = Params.InputActivityRatio[r,t,f,m,y]*
    Params.TotalAnnualMaxCapacity[r,t,y] *
    SumCapacityFactor[r,t,y] *
    Params.AvailabilityFactor[r,t,y] *
    Params.TotalTechnologyModelPeriodActivityUpperLimit[r,t] *
    Params.TotalTechnologyAnnualActivityUpperLimit[r,t,y]
    if (!ismissing(temp)) && (temp > 0)
      return 1
    else
      return 0
    end
  end

  function CanFuelBeUsedByTech(y, f, r,t)
    temp = sum(Params.InputActivityRatio[r,t,f,m,y]*
    Params.TotalAnnualMaxCapacity[r,t,y] *
    SumCapacityFactor[r,t,y] *
    Params.AvailabilityFactor[r,t,y] *
    Params.TotalTechnologyModelPeriodActivityUpperLimit[r,t] *
    Params.TotalTechnologyAnnualActivityUpperLimit[r,t,y] for m ∈ 𝓜 )
    if (!ismissing(temp)) && (temp > 0)
      return 1
    else
      return 0
    end
  end

  function CanFuelBeUsed(y, f, r)
    temp = sum(Params.InputActivityRatio[r,t,f,m,y]*
    Params.TotalAnnualMaxCapacity[r,t,y] *
    SumCapacityFactor[r,t,y] *
    Params.AvailabilityFactor[r,t,y] *
    Params.TotalTechnologyModelPeriodActivityUpperLimit[r,t] *
    Params.TotalTechnologyAnnualActivityUpperLimit[r,t,y] for m ∈ 𝓜 for t ∈ 𝓣)
    if (!ismissing(temp)) && (temp > 0)
      return 1
    else
      return 0
    end
  end

  function CanFuelBeUsedInTimeslice(y, l, f, r)
    temp = sum(Params.InputActivityRatio[r,t,f,m,y]*
    Params.TotalAnnualMaxCapacity[r,t,y] *
    Params.CapacityFactor[r,t,l,y] *
    Params.AvailabilityFactor[r,t,y] *
    Params.TotalTechnologyModelPeriodActivityUpperLimit[r,t] *
    Params.TotalTechnologyAnnualActivityUpperLimit[r,t,y] for m ∈ 𝓜 for t ∈ 𝓣)
    if (!ismissing(temp)) && (temp > 0)
      return 1
    else
      return 0
    end
  end

  CanFuelBeUsedOrDemanded = JuMP.Containers.DenseAxisArray(zeros(length(𝓨), length(𝓕), length(𝓡)), 𝓨, 𝓕, 𝓡)
  for y ∈ 𝓨 for f ∈ 𝓕 for r ∈ 𝓡
    temp = (isempty(LoopSetInput[(r,f,y)]) ? 0 : sum(Params.InputActivityRatio[r,t,f,m,y]*
    Params.TotalAnnualMaxCapacity[r,t,y] *
    SumCapacityFactor[r,t,y] *
    Params.AvailabilityFactor[r,t,y] *
    Params.TotalTechnologyModelPeriodActivityUpperLimit[r,t] *
    Params.TotalTechnologyAnnualActivityUpperLimit[r,t,y] for (t,m) ∈ LoopSetInput[(r,f,y)]))
    if (!ismissing(temp)) && (temp > 0) || Params.SpecifiedAnnualDemand[r,f,y] > 0
      CanFuelBeUsedOrDemanded[y,f,r] = 1
    end
  end end end

  function CanFuelBeProducedByTech(y, f, r,t)
    temp = sum(Params.OutputActivityRatio[r,t,f,m,y]*
    Params.TotalAnnualMaxCapacity[r,t,y] *
    SumCapacityFactor[r,t,y] *
    Params.AvailabilityFactor[r,t,y] *
    Params.TotalTechnologyModelPeriodActivityUpperLimit[r,t] *
    Params.TotalTechnologyAnnualActivityUpperLimit[r,t,y] for m ∈ 𝓜)
    if (!ismissing(temp)) && (temp > 0)
      return 1
    else
      return 0
    end
  end

  function CanFuelBeProducedByModeByTech(y, f, r,t,m)
    temp = Params.OutputActivityRatio[r,t,f,m,y]*
    Params.TotalAnnualMaxCapacity[r,t,y] *
    SumCapacityFactor[r,t,y] *
    Params.AvailabilityFactor[r,t,y] *
    Params.TotalTechnologyModelPeriodActivityUpperLimit[r,t] *
    Params.TotalTechnologyAnnualActivityUpperLimit[r,t,y]
    if (!ismissing(temp)) && (temp > 0)
      return 1
    else
      return 0
    end
  end


  CanFuelBeProduced = JuMP.Containers.DenseAxisArray(zeros(length(𝓨), length(𝓕), length(𝓡)), 𝓨, 𝓕, 𝓡)
  for y ∈ 𝓨 for f ∈ 𝓕 for r ∈ 𝓡
    temp = (isempty(LoopSetOutput[(r,f,y)]) ? 0 : sum(Params.OutputActivityRatio[r,t,f,m,y]*
    Params.TotalAnnualMaxCapacity[r,t,y] *
    SumCapacityFactor[r,t,y] *
    Params.AvailabilityFactor[r,t,y] *
    Params.TotalTechnologyModelPeriodActivityUpperLimit[r,t] *
    Params.TotalTechnologyAnnualActivityUpperLimit[r,t,y] for (t,m) ∈ LoopSetOutput[(r,f,y)]))
    if (temp > 0)
      CanFuelBeProduced[y,f,r] = 1
    end
  end end end

  function CanFuelBeProducedInTimeslice(y, l, f, r)
    temp = sum(Params.OutputActivityRatio[r,t,f,m,y]*
    Params.TotalAnnualMaxCapacity[r,t,y] *
    Params.CapacityFactor[r,t,l,y] *
    Params.AvailabilityFactor[r,t,y] *
    Params.TotalTechnologyModelPeriodActivityUpperLimit[r,t] *
    Params.TotalTechnologyAnnualActivityUpperLimit[r,t,y] for m ∈ 𝓜 for t ∈ 𝓣)
    if (!ismissing(temp)) && (temp > 0)
      return 1
    else
      return 0
    end
  end

  # A fuel that can be used/demanded but not produced is time-independent (derived
  # base). On top of that, the per-fuel data tag Par_TagTimeIndependentFuel marks
  # additional fuels as time-independent — replacing the old hard-coded
  # `Info == "reduced"` override list with an input-data parameter.
  TagTimeIndependentFuel = CanFuelBeUsedOrDemanded.*(1 .- CanFuelBeProduced)
  for f ∈ 𝓕
    if Params.TagTimeIndependentFuel[f] == 1
      TagTimeIndependentFuel[:,f,:] .= 1
    end
  end

  IgnoreFuel = JuMP.Containers.DenseAxisArray(zeros(length(𝓨), length(𝓕), length(𝓡)), 𝓨, 𝓕, 𝓡)
  for y ∈ 𝓨 for f ∈ 𝓕 for r ∈ 𝓡
    if CanFuelBeUsedOrDemanded[y,f,r] == 1 && CanFuelBeProduced[y,f,r] == 0
      IgnoreFuel[y,f,r] = 1
    end
  end end end

  function PureDemandFuel(y, f, r);
    if CanFuelBeUsed(y,f,r) == 0 && Params.SpecifiedAnnualDemand[r,f,y] > 0
      return 1
    else
      return 0
    end
  end
  print("IgnoreFuel : ",Dates.now()-start,"\n")

  return (; LoopSetOutput, LoopSetInput, SumCapacityFactor, StorageDummies_techs, techs_by_sector, pairs_by_fuel,
    fuel_rr_by_r1, charge_tm, discharge_tm, CanFuelBeUsedOrDemanded, CanFuelBeProduced, TagTimeIndependentFuel)
end

"""
Stage 2 of the derived quantities: the bound state of TotalCapacityAnnual right after CA1/CA2 and CanBuildTechnology. Later blocks depend on this snapshot being taken here.
"""
function capacity_state(ctx::ModelContext, d)
  @unpack_model ctx
  (; LoopSetOutput, LoopSetInput, SumCapacityFactor, StorageDummies_techs, techs_by_sector, pairs_by_fuel,
     fuel_rr_by_r1, charge_tm, discharge_tm, CanFuelBeUsedOrDemanded, CanFuelBeProduced, TagTimeIndependentFuel) = d

  cap_is_fixed = JuMP.Containers.DenseAxisArray(
      Bool[JuMP.is_fixed(Vars.TotalCapacityAnnual[y,t,r]) for y ∈ 𝓨, t ∈ 𝓣, r ∈ 𝓡], 𝓨, 𝓣, 𝓡)
  cap_fix_val  = JuMP.Containers.DenseAxisArray(
      Float64[cap_is_fixed[y,t,r] ? JuMP.fix_value(Vars.TotalCapacityAnnual[y,t,r]) : 0.0 for y ∈ 𝓨, t ∈ 𝓣, r ∈ 𝓡], 𝓨, 𝓣, 𝓡)
  cap_has_ub   = JuMP.Containers.DenseAxisArray(
      Bool[JuMP.has_upper_bound(Vars.TotalCapacityAnnual[y,t,r]) for y ∈ 𝓨, t ∈ 𝓣, r ∈ 𝓡], 𝓨, 𝓣, 𝓡)
  cap_ub       = JuMP.Containers.DenseAxisArray(
      Float64[cap_has_ub[y,t,r] ? JuMP.upper_bound(Vars.TotalCapacityAnnual[y,t,r]) : 0.0 for y ∈ 𝓨, t ∈ 𝓣, r ∈ 𝓡], 𝓨, 𝓣, 𝓡)

  CanBuildTechnology = JuMP.Containers.DenseAxisArray(zeros(length(𝓨), length(𝓣), length(𝓡)), 𝓨, 𝓣, 𝓡)
  for y ∈ 𝓨 for t ∈ 𝓣 for r ∈ 𝓡
    temp=  (Params.TotalAnnualMaxCapacity[r,t,y] *
    SumCapacityFactor[r,t,y] *
    Params.AvailabilityFactor[r,t,y] *
    Params.TotalTechnologyModelPeriodActivityUpperLimit[r,t] *
    Params.TotalTechnologyAnnualActivityUpperLimit[r,t,y])
    if (temp > 0) && ((!cap_is_fixed[y,t,r] && !cap_has_ub[y,t,r]) || (cap_is_fixed[y,t,r] && cap_fix_val[y,t,r] > 0) || (cap_has_ub[y,t,r] && cap_ub[y,t,r] > 0))
      CanBuildTechnology[y,t,r] = 1
    end
  end end end
  return (; cap_is_fixed, cap_fix_val, cap_has_ub, cap_ub, CanBuildTechnology)
end
