# Input readers (src/genesysmod_input.jl): the Excel workbook and the CSV output of the data
# pipeline give the same sets, parameters and time series.
using Test
using GENeSYSMOD
using GENeSYSMOD: open_input, read_table, has_table, read_set, read_sets, read_subsets, create_daa,
    XLSXInput, CSVInput, NoDispatch
const _DF = GENeSYSMOD.DataFrames
const _XL = GENeSYSMOD.XLSX
const _CSV = GENeSYSMOD.CSV

# Write every sheet of workbook `xlsx` to `dir` as `<sheet>_<scenario>.csv`, the layout of the
# CSV output of the data pipeline (GENeSYS_MOD.data, `output_file_format = "csv"`). As pandas
# does there for integer columns with empty cells, `Year` and `Mode_of_operation` are written
# as floats ("2018.0", "1.0"), so the conversion back to integers is exercised too.
function write_pipeline_csv(xlsx, dir, scenario)
    xf = _XL.readxlsx(xlsx)
    for s in _XL.sheetnames(xf)
        df = _DF.DataFrame(_XL.gettable(xf[s]; first_row=1))
        for c in intersect(names(df), ["Year", "Mode_of_operation"])
            df[!, c] = [x isa Number ? Float64(x) : x for x in df[!, c]]
        end
        _CSV.write(joinpath(dir, "$(s)_$(scenario).csv"), df)
    end
    return dir
end

same_daa(a, b) = axes(a) == axes(b) && a.data == b.data

@testset "Input readers (Excel and CSV)" begin
    inputs = joinpath(pkgdir(GENeSYSMOD), "test", "TestData", "Inputs")
    dir = mktempdir()
    write_pipeline_csv(joinpath(inputs, "RegularParameters_testdata.xlsx"), dir, "unit")
    write_pipeline_csv(joinpath(inputs, "Timeseries_testdata.xlsx"), dir, "unit")
    xin = open_input(inputs, "RegularParameters_testdata", "RegularParameters_")
    cin = open_input(dir, "RegularParameters_unit", "RegularParameters_")

    @testset "choice of the format" begin
        @test xin isa XLSXInput
        @test cin isa CSVInput && cin.scenario == "unit"
        @test open_input(dir, "unit", "RegularParameters_") isa CSVInput   # name without the prefix
        @test_throws ErrorException open_input(dir, "RegularParameters_absent", "RegularParameters_")
        # the workbook wins when both exist
        cp(joinpath(inputs, "RegularParameters_testdata.xlsx"), joinpath(dir, "RegularParameters_unit.xlsx"))
        @test open_input(dir, "RegularParameters_unit", "RegularParameters_") isa XLSXInput
        rm(joinpath(dir, "RegularParameters_unit.xlsx"))
    end

    @testset "tables" begin
        for src in (xin, cin)
            @test has_table(src, "Par_AvailabilityFactor")
            @test !has_table(src, "Par_NoSuchSheet")
        end
        @test_throws ErrorException read_table(cin, "Par_NoSuchSheet")
        # integer columns written as floats ("2018.0", "1.0") are read back as integers
        t = read_table(cin, "Par_OutputActivityRatio")
        @test all(x -> x isa Int, t.Year)
        @test all(x -> x isa Int, t.Mode_of_operation)
        # untyped columns, as from Excel (see read_table)
        @test eltype(t.Value) == eltype(read_table(xin, "Par_OutputActivityRatio").Value) == Any
    end

    @testset "sets" begin
        sx = read_table(xin, "Sets"; first_row=1)
        sc = read_table(cin, "Sets")
        # by name, as the former read by column letter, from both formats
        for (col, name) in zip("ABCDEFGHI", ["Region", "Technology", "Storage", "Fuel", "Mode_of_operation",
                                             "Emission", "ModalType", "Sector", "Year"])
            old = _DF.DataFrame(_XL.gettable(xin.file["Sets"], string(col); first_row=1))[!, name]
            @test read_set(sx, name) == old
            @test read_set(sc, name) == old
        end
        run = (elmod_starthour=8, elmod_nthhour=1924)
        a = read_sets(xin, run, NoInfeasibilityTechs(), NoDispatch())
        b = read_sets(cin, run, NoInfeasibilityTechs(), NoDispatch())
        for f in fieldnames(typeof(a))
            @test getfield(a, f) == getfield(b, f)
        end
    end

    @testset "parameters and tags" begin
        s = read_sets(xin, (elmod_starthour=8, elmod_nthhour=1924), NoInfeasibilityTechs(), NoDispatch())
        R, T, F, M, Y, S = s.Region_full, s.Technology, s.Fuel, s.Mode_of_operation, s.Year, s.Storage
        for (sheet, axs) in [("Par_OutputActivityRatio", (R, T, F, M, Y)), ("Par_VariableCost", (R, T, M, Y)),
                             ("Par_AvailabilityFactor", (R, T, Y)), ("Par_TradeRoute", (R, R, F)),
                             ("Par_SpecifiedAnnualDemand", (R, F, Y)), ("Par_EmissionContentPerFuel", (F, s.Emission))]
            @test same_daa(create_daa(xin, sheet, axs...), create_daa(cin, sheet, axs...))
        end
        # a default where the sheet has no row
        a = create_daa(xin, "Par_CapitalCostStorage", R, S, Y; default=0.01)
        @test same_daa(a, create_daa(cin, "Par_CapitalCostStorage", R, S, Y; default=0.01))
        @test count(==(0.01), a.data) > 0
        @test read_subsets(xin, "Par_TagTechnologyToSubsets") == read_subsets(cin, "Par_TagTechnologyToSubsets")
    end

    @testset "time series" begin
        hx = open_input(inputs, "Timeseries_testdata", "Timeseries_")
        hc = open_input(dir, "Timeseries_unit", "Timeseries_")
        @test hc isa CSVInput
        for ts in ("TS_LOAD", "TS_PV_AVG", "TS_WIND_ONSHORE_AVG")
            x, c = read_table(hx, ts), read_table(hc, ts)
            @test names(x) == names(c)
            @test Matrix(x) == Matrix(c)
        end
    end

    @testset "data pipeline output format" begin
        @test_throws ErrorException update_and_process_data(output_file_format="xml")
    end
end
