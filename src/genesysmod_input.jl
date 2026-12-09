# Input data written by the data pipeline (GENeSYS_MOD.data, `Conversion Script`): one Excel
# workbook, or the same tables as CSV files. The rest of the code reads tables by sheet name and
# does not depend on the format.

"""
InputSource - input data of a model run, read table by table with `read_table(source, name)`.

- `XLSXInput`: one workbook, one sheet per table (`RegularParameters_<scenario>.xlsx`,
  `Timeseries_<scenario>.xlsx`).
- `CSVInput`: the CSV output of the data pipeline (`output_file_format = "csv"`): one file
  `<sheet>_<scenario>.csv` per table, all in one folder.
"""
abstract type InputSource end

struct XLSXInput <: InputSource
    file::XLSX.XLSXFile
end

struct CSVInput <: InputSource
    dir::String
    scenario::String
end

csv_path(src::CSVInput, name) = joinpath(src.dir, "$(name)_$(src.scenario).csv")

"""
    has_table(source, name)

Whether the input has the table (sheet) `name`.
"""
has_table(src::XLSXInput, name) = name ∈ XLSX.sheetnames(src.file)
has_table(src::CSVInput, name) = isfile(csv_path(src, name))

# Key columns holding integers. pandas writes an integer column that has empty cells as floats
# ("2018.0", "1.0"); they are read back as integers, as from Excel.
const INTEGER_COLUMNS = ("Year", "Mode_of_operation", "HOUR")

"""
    read_table(source, name; first_row=nothing)

The table (sheet) `name` of the input as a DataFrame. `first_row` is the header row of an Excel
sheet (`nothing`: the first non-empty row); CSV files always have their header in the first row.
"""
read_table(src::XLSXInput, name; first_row=nothing) =
    DataFrame(XLSX.gettable(src.file[name]; first_row=first_row))

function read_table(src::CSVInput, name; first_row=nothing)
    path = csv_path(src, name)
    isfile(path) || error("input table $(name): file not found: $(path)")
    df = CSV.read(path, DataFrame; stringtype=String, pool=false)
    # Untyped columns, as XLSX.gettable returns them, so both formats give the same model to the
    # last bit: sums over typed Float64 columns are vectorised and add in another order.
    for c ∈ names(df)
        col = df[!, c]
        df[!, c] = c ∈ INTEGER_COLUMNS ? Any[x isa AbstractFloat ? Int(x) : x for x ∈ col] : Vector{Any}(col)
    end
    return df
end

"""
    open_input(dir, file, prefix)

The input `file` in folder `dir`: the workbook `<file>.xlsx` if it exists, otherwise the CSV
output of the data pipeline, `<sheet>_<scenario>.csv`, where `scenario` is `file` without
`prefix` (`"RegularParameters_"` or `"Timeseries_"`), as the pipeline names both outputs.
"""
function open_input(dir, file, prefix)
    xlsx = joinpath(dir, file * ".xlsx")
    isfile(xlsx) && return XLSXInput(XLSX.readxlsx(xlsx))
    scenario = startswith(file, prefix) ? file[length(prefix)+1:end] : file
    src = CSVInput(dir, scenario)
    suffix = "_$(scenario).csv"
    isdir(dir) && any(f -> endswith(f, suffix), readdir(dir)) && return src
    error("input $(file): neither $(xlsx) nor CSV files <sheet>$(suffix) in $(dir)")
end

"""
    read_set(sets, name)

The members of set `name`: column `name` of the `Sets` table down to its first empty cell (the
set columns have different lengths).
"""
function read_set(sets::DataFrame, name)
    col = sets[!, name]
    n = something(findfirst(ismissing, col), length(col) + 1) - 1
    return [x for x ∈ col[1:n]]
end
