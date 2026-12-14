# The precomputed conditions and subsets of the constraint blocks (src/equations/derived.jl,
# conditions.jl) against the expressions they replaced, copied here as they were written in each
# block, for every index of the test data. The state is taken where genesysmod_equ takes it: the
# capacity snapshot right after CA1/CA2.

using Test
using GENeSYSMOD
using JuMP
using Ipopt
const G = GENeSYSMOD

# a and b give the same value, or both throw the same kind of exception
function same(a, b)
    ra = try (:ok, a()) catch e; (:err, typeof(e)) end
    rb = try (:ok, b()) catch e; (:err, typeof(e)) end
    return isequal(ra, rb)
end

# every combination of the given collections for which the two functions disagree
mismatches(a, b, sets...) = [idx for idx in Iterators.product(sets...) if !same(() -> a(idx...), () -> b(idx...))]

@testset "precomputed conditions" begin
    s = Switch(; elmod_daystep=80, elmod_hourstep=4, DNLPsolver=Ipopt.Optimizer, threads=0,
        inputdir=joinpath(pkgdir(GENeSYSMOD), "test", "TestData", "Inputs"), resultdir=mktempdir(),
        data_file="RegularParameters_testdata", hourly_data_file="Timeseries_testdata", model_region="europe",
        switch_infeasibility_tech=NoInfeasibilityTechs(), switch_base_year_bounds=0, switch_peaking_capacity=0,
        elmod_starthour=0)
    model, Sets, Params, Emp_Sets, Maps, Vars, Settings, _ = G._build_inputs(s)
    ctx = G.ModelContext(model, Sets, Params, Vars, Emp_Sets, Settings, s, Maps, 0, nothing, nothing,
        G.model_options(s), String[])
    # the steps of genesysmod_equ up to the capacity snapshot
    G.add_objective!(ctx)
    d = G.compute_derived(ctx)
    G.add_capacity_accumulation!(ctx, d)
    cs = G.capacity_state(ctx, d)
    (; cap_is_fixed, cap_fix_val, cap_has_ub, cap_ub) = cs
    𝓡, 𝓣, 𝓨, 𝓕, 𝓛, 𝓢, 𝓜𝓽 = Sets.Region_full, Sets.Technology, Sets.Year, Sets.Fuel, Sets.Timeslice, Sets.Storage, Sets.ModalType
    Tags = Params.Tags
    c = d.Subsets

    @testset "the test data exercise both outcomes" begin
        @test 0 < count(d.TechAvailable.data) < length(d.TechAvailable.data)
        @test 0 < count(cs.CapAllowed.data) < length(cs.CapAllowed.data)
        @test any(isempty, values(d.TechVintages)) || any(v -> length(v) < length(𝓨), values(d.TechVintages))
    end

    @testset "technology available" begin
        AF, TAMC, TTMPAUL, CF = Params.AvailabilityFactor, Params.TotalAnnualMaxCapacity,
            Params.TotalTechnologyModelPeriodActivityUpperLimit, Params.CapacityFactor
        # CA3a
        @test isempty(mismatches((r,t,l,y) -> CF[r,t,l,y] > 0 && AF[r,t,y] > 0 && TAMC[r,t,y] > 0 && TTMPAUL[r,t] > 0,
            (r,t,l,y) -> CF[r,t,l,y] > 0 && d.TechAvailable[r,t,y], 𝓡, 𝓣, 𝓛, 𝓨))
        # CA4
        @test isempty(mismatches(
            (r,t,l,y) -> (sum(CF[r,t,l,yy] for yy ∈ 𝓨 if y-yy < Params.OperationalLife[t] && y-yy >= 0) > 0 || CF[r,t,l,s.StartYear] > 0) && TTMPAUL[r,t] > 0 && AF[r,t,y] > 0 && TAMC[r,t,y] > 0,
            (r,t,l,y) -> (sum(CF[r,t,l,yy] for yy ∈ d.TechVintages[(y,t)]) > 0 || CF[r,t,l,s.StartYear] > 0) && d.TechAvailable[r,t,y],
            𝓡, 𝓣, 𝓛, 𝓨))
        # CA3b
        @test isempty(mismatches((y,t,r,l) -> (CF[r,t,l,y] > 0) && (AF[r,t,y] > 0) && (TAMC[r,t,y] > 0) && (TTMPAUL[r,t] > 0),
            (y,t,r,l) -> (CF[r,t,l,y] > 0) && d.TechAvailable[r,t,y], 𝓨, 𝓣, 𝓡, 𝓛))
        # ACC2 / ACC3 (with the capacity snapshot)
        for (ratio, pairs) in ((Params.OutputActivityRatio, Maps.Set_Tech_FuelOut), (Params.InputActivityRatio, Maps.Set_Tech_FuelIn))
            orig(y, tf, r) = (t = tf[1]; f = tf[2];
                sum(ratio[r,t,f,m,y] for m ∈ Sets.Mode_of_operation) > 0 && AF[r,t,y] > 0 && TAMC[r,t,y] > 0 && TTMPAUL[r,t] > 0 &&
                ((cap_has_ub[y,t,r] && cap_ub[y,t,r] > 0) || (!cap_has_ub[y,t,r] && !cap_is_fixed[y,t,r]) || (cap_is_fixed[y,t,r] && cap_fix_val[y,t,r] > 0)))
            new(y, tf, r) = (t = tf[1]; f = tf[2];
                sum(ratio[r,t,f,m,y] for m ∈ Sets.Mode_of_operation) > 0 && d.TechAvailable[r,t,y] && cs.CapAllowed[y,t,r])
            @test isempty(mismatches(orig, new, 𝓨, collect(pairs), 𝓡))
        end
        # ramping R1 (with its precedence), R2/R3, RC1/RC2
        RU, RD, PCC, Disp = Params.RampingUpFactor, Params.RampingDownFactor, Params.ProductionChangeCost, Tags.TagDispatchableTechnology
        @test isempty(mismatches(
            (y,t,r) -> Disp[t]==1 && (RU[t,y] != 0 || RD[t,y] != 0 && AF[r,t,y] > 0 && TAMC[r,t,y] > 0 && TTMPAUL[r,t] > 0),
            (y,t,r) -> Disp[t]==1 && (RU[t,y] != 0 || RD[t,y] != 0 && d.TechAvailable[r,t,y]), 𝓨, 𝓣, 𝓡))
        for X in (RU, RD, PCC)
            @test isempty(mismatches(
                (y,t,r) -> Disp[t]==1 && X[t,y] != 0 && AF[r,t,y] > 0 && TAMC[r,t,y] > 0 && TTMPAUL[r,t] > 0,
                (y,t,r) -> Disp[t]==1 && X[t,y] != 0 && d.TechAvailable[r,t,y], 𝓨, 𝓣, 𝓡))
        end
        # PC4 (without its start-year term, which is unchanged)
        @test isempty(mismatches(
            (y,t,r) -> Tags.TagTechnologyToSector[t,"Power"]==1 && AF[r,t,y]<=1 && Disp[t]==1 && AF[r,t,y] > 0 &&
                TAMC[r,t,y] > 0 && TTMPAUL[r,t] > 0 && ((cap_has_ub[y,t,r] && cap_ub[y,t,r] > 0) ||
                (!cap_has_ub[y,t,r] && !cap_is_fixed[y,t,r]) || (cap_is_fixed[y,t,r] && cap_fix_val[y,t,r] > 0)),
            (y,t,r) -> Tags.TagTechnologyToSector[t,"Power"]==1 && AF[r,t,y]<=1 && Disp[t]==1 && d.TechAvailable[r,t,y] &&
                cs.CapAllowed[y,t,r], 𝓨, 𝓣, 𝓡))
    end

    @testset "capacity allowed by the snapshot" begin
        # CA5 / ACC2 / ACC3 / PC4 form
        @test isempty(mismatches(
            (y,t,r) -> (cap_has_ub[y,t,r] && cap_ub[y,t,r] > 0) || (!cap_has_ub[y,t,r] && !cap_is_fixed[y,t,r]) || (cap_is_fixed[y,t,r] && cap_fix_val[y,t,r] > 0),
            (y,t,r) -> cs.CapAllowed[y,t,r], 𝓨, 𝓣, 𝓡))
        # CanBuildTechnology form
        @test isempty(mismatches(
            (y,t,r) -> (Params.TotalAnnualMaxCapacity[r,t,y] * d.SumCapacityFactor[r,t,y] * Params.AvailabilityFactor[r,t,y] *
                Params.TotalTechnologyModelPeriodActivityUpperLimit[r,t] * Params.TotalTechnologyAnnualActivityUpperLimit[r,t,y] > 0) &&
                ((!cap_is_fixed[y,t,r] && !cap_has_ub[y,t,r]) || (cap_is_fixed[y,t,r] && cap_fix_val[y,t,r] > 0) || (cap_has_ub[y,t,r] && cap_ub[y,t,r] > 0)),
            (y,t,r) -> cs.CanBuildTechnology[y,t,r] == 1, 𝓨, 𝓣, 𝓡))
    end

    @testset "vintages" begin
        OL, OLS = Params.OperationalLife, Params.OperationalLifeStorage
        @test isempty(mismatches((y,t) -> [yy for yy ∈ 𝓨 if (y - yy < OL[t]) && (y-yy>= 0)], (y,t) -> d.TechVintages[(y,t)], 𝓨, 𝓣))  # CA1
        @test isempty(mismatches((y,t) -> [yy for yy ∈ 𝓨 if y-yy < OL[t] && y-yy >= 0], (y,t) -> d.TechVintages[(y,t)], 𝓨, 𝓣))     # CA4
        @test isempty(mismatches((y,t) -> [yy for yy ∈ 𝓨 if (y-yy < OL[t]) && (y-yy >= 0)], (y,t) -> d.TechVintages[(y,t)], 𝓨, 𝓣)) # OC2
        @test isempty(mismatches((s_,y) -> [yy for yy ∈ 𝓨 if (OLS[s_] >= y-yy && y-yy >= 0)], (s_,y) -> d.StorageVintages[(s_,y)], 𝓢, 𝓨))
        # the vintage sums of the blocks, in their own order
        r, t = first(𝓡), first(𝓣)
        @test all(sum(Params.FixedCost[r,t,yy] for yy ∈ 𝓨 if (y-yy < OL[t]) && (y-yy >= 0); init=0.0) ===
                  sum(Params.FixedCost[r,t,yy] for yy ∈ d.TechVintages[(y,t)]; init=0.0) for y ∈ 𝓨)
    end

    @testset "technology and fuel subsets" begin
        TS = Tags.TagTechnologyToSubsets
        produced(f) = [x for (x,y) ∈ Maps.Set_Tech_FuelOut if y == f]   # SC4/SC5, CCS1 (and RE1: [t for (t,y) ∈ ... if y == f])
        for f ∈ 𝓕
            @test G.techs_producing(c, f) == produced(f)
            @test G.techs_using(c, f) == [x for (x,y) ∈ Maps.Set_Tech_FuelIn if y == f]
            for tag in ("StorageDummies", "Renewables", "CCS")
                @test G.producing_tagged(c, f, tag) == intersect(produced(f), TS[tag])
            end
            @test G.fuel_has_tag(c, f, "TransportFuels") == (f ∈ Tags.TagFuelToSubsets["TransportFuels"])
            for r ∈ 𝓡
                @test G.trade_partners(c, f, r) == [z for (ff,x,z) in Maps.Set_Fuel_Regions if ff == f && x == r]
            end
        end
        @test G.produced_fuels(c) == unique([y for (x,y) ∈ Maps.Set_Tech_FuelOut])
        @test G.tradable_fuels(c) == [f for f ∈ 𝓕 if Tags.TagCanFuelBeTraded[f] != 0]
        for t ∈ 𝓣
            @test G.fuels_produced_by(c, t) == [y for (x,y) ∈ Maps.Set_Tech_FuelOut if x == t]
            for tag in ("PhaseInSet", "PhaseOutSet")
                @test G.tech_has_tag(c, t, tag) == (t ∈ TS[tag])
            end
        end
        @test G.techs_tagged(c, "Renewables") == intersect(Sets.Technology, TS["Renewables"])
        @test G.techs_tagged(c, "CCS") == intersect(𝓣, TS["CCS"])
        @test G.techs_untagged(c, "StorageDummies") == setdiff(𝓣, TS["StorageDummies"])
        @test G.using_untagged(c, "Power", "StorageDummies") ==
            setdiff([x for (x,y) ∈ Maps.Set_Tech_FuelIn if y == "Power"], TS["StorageDummies"])
        @test G.fuels_tagged(c, "TransportFuels") == intersect(Sets.Fuel, Tags.TagFuelToSubsets["TransportFuels"])
        gas = intersect(𝓕, Tags.TagFuelToSubsets["GasFuels"])
        @test G.fuels_tagged(c, "GasFuels") == gas
        for (r,rr) ∈ unique([(y,z) for (x,y,z) ∈ Maps.Set_Fuel_Regions if x in gas])
            @test [x for (x,y,z) ∈ Maps.Set_Fuel_Regions if (y == r) && (z == rr) && (x in gas)] ==
                  [x for (x,y,z) ∈ Maps.Set_Fuel_Regions if (y == r) && (z == rr) && (x in G.fuels_tagged(c, "GasFuels"))]
        end
        # transport T2/T3 conditions
        for mt ∈ 𝓜𝓽
            @test G.modal_type_used(c, mt) == (sum(Tags.TagTechnologyToModalType[:,:,mt]) != 0)
        end
        @test isempty(mismatches((r,f,y) -> sum(Params.OutputActivityRatio[r,:,f,:,y]) != 0,
            (r,f,y) -> G.fuel_output_nonzero(c, r, f, y), 𝓡, 𝓕, 𝓨))
        # a kept list is the same object on every call, and the calls above did not change it
        @test G.techs_tagged(c, "CCS") === G.techs_tagged(c, "CCS") == intersect(𝓣, TS["CCS"])
        # a tag the data lacks fails where the original expression failed: on use
        @test_throws KeyError G.techs_tagged(c, "NoSuchTag")
        @test_throws KeyError G.producing_tagged(c, "Power", "NoSuchTag")
        @test_throws KeyError G.tech_has_tag(c, first(𝓣), "NoSuchTag")
    end
end
