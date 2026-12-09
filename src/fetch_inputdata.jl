"""
    update_and_process_data(; settings_file=nothing, scenario_option="Europe_EnVis_Green",
                            datadir=nothing, resultdir=nothing, output_format="long", processing_option="both",
                            output_file_format="excel")
Fetches the latest changes from the GENeSYS_MOD.data repository, merges them, and processes the data using a Python function.
# Arguments
- `settings_file::Union{String, Nothing}`: Absolute path to the settings file. If `nothing`, defaults to "Set_filter_file.xlsx" in the current directory.
- `scenario_option::String`: Scenario option for the processing function. Default is "Europe_EnVis_Green".
- `datadir::Union{String, Nothing}`: Directory of the data repository. If `nothing`, defaults to "GENeSYS_MOD.data" in the current directory.
- `resultdir::Union{String, Nothing}`: Directory to save the output files. If `nothing`, the files are not moved and can be found in GENeSYS_MOD.data/Output.
- `output_format::String`: Format of the output data, "long" or "wide". Default is "long".
- `processing_option::String`: Specifies what data to process. Options are "parameters_only", "timeseries_only", or "both". Default is "both".
- `debugging_output::Bool`: Specifies if there should be more information in case of a code error. Default is `false`.
- `data_base_region::String`: Specifies the base region using a country code. If values are missing in other regions, the base region's values will be used as fallback. Default is "DE".
- `output_file_format::String`: "excel" (default): one workbook each for the parameters and the time series. "csv": one file `<sheet>_<scenario>.csv` per sheet; with `resultdir` they are moved into the folder `<scenario>_<time>` there. The model reads either (see `data_file`).
# Returns
- `result::Bool`: `true` if the process completes successfully.
# Description
1. Fetches the latest changes from the `GENeSYS_MOD.data` repository.
2. Attempts to merge the changes up to 3 times.
3. Calls the Python `master_function` to process the data.
4. Moves the output files to the specified `resultdir` if provided and based on the `processing_option`.
5. Returns `true` if the process completes successfully.
# Example
```julia
result = update_and_process_data(settings_file="path/to/Set_filter_file.xlsx", scenario_option="Test_Scenario",
                                 datadir="path/to/data", resultdir="path/to/save", output_format="wide",
                                 processing_option="parameters_only")
```
"""
function update_and_process_data(;settings_file = nothing, scenario_option = "Europe_EnVis_Green",
     datadir = nothing, resultdir = nothing, output_format = "long", processing_option = "both", debugging_output = false, data_base_region = "DE",
     output_file_format = "excel")
    output_file_format ∈ ("excel", "csv") || error("output_file_format must be \"excel\" or \"csv\", got \"$(output_file_format)\"")
    # Pull latest changes
    if isnothing(datadir)
        println("No path to data directory given, using default: ",joinpath(@__DIR__, "..", "GENeSYS_MOD.data"))
        start_dir = pwd()
        repo_dir = joinpath(@__DIR__, "..", "GENeSYS_MOD.data")
        mkpath(repo_dir)
    else
        println("Path to data directory: ",datadir)
        start_dir = datadir
        repo_dir = start_dir
    end
    
    cd(repo_dir)
    
    if !isdir(joinpath(repo_dir, ".git"))
        println("Data repo not found — cloning from GitHub...")
        LibGit2.clone("https://github.com/GENeSYS-MOD/GENeSYS_MOD.data", repo_dir)
        println("Clone successful")
    else
        repo = LibGit2.GitRepo(repo_dir)
        LibGit2.fetch(repo)
        println("Fetch successful")
        limit = 3
        for i in 1:limit
            try
                LibGit2.merge!(repo)
                println("Merge successful")
                break
            catch e
                if i != limit
                    println("Retrying... ($i/$limit)")
                    sleep(3)
                else
                    println(e)
                    println("Merge failed! Continuing without merging.")
                end
            end
        end
    end

    # Call Python processing function
    @pyexec """
import sys
import os
from pathlib import Path
import subprocess

cwd = Path(os.getcwd())
script_path = str(cwd/'Conversion Script')
if script_path not in sys.path:
    sys.path.append(script_path)
from functions.function_import import master_function
"""
    cd(joinpath(pwd(), "Conversion Script"))
    master_function = PythonCall.pyimport("functions.function_import").master_function

    if isnothing(settings_file)
        settings_file = joinpath(pwd(),"Set_filter_file.xlsx")
    end

    result = master_function(settings_file,output_file_format, output_format, processing_option, scenario_option, debugging_output, data_base_region)

    _time = Dates.format(now(), "dd_mm_yyyy_THHMM")
    if !isnothing(resultdir) && output_file_format == "excel"
        if processing_option ∈ ["parameters_only", "both"]
            mv(joinpath("..","Output","output_excel","RegularParameters_$scenario_option.xlsx"),
            joinpath(resultdir,"RegularParameters_$(scenario_option)_$(_time).xlsx"))
        end
        if processing_option ∈ ["timeseries_only", "both"]
            mv(joinpath("..","Output","output_excel","Timeseries_$scenario_option.xlsx"),
            joinpath(resultdir,"Timeseries_$(scenario_option)_$(_time).xlsx"))
        end
    elseif !isnothing(resultdir)
        # CSV: one folder per run, the files keep the names the pipeline gives them
        # (<sheet>_<scenario>.csv), which the model reads with inputdir = that folder and
        # data_file = "RegularParameters_<scenario>", hourly_data_file = "Timeseries_<scenario>"
        csvdir = joinpath("..","Output","output_csv")
        dest = mkpath(joinpath(resultdir, "$(scenario_option)_$(_time)"))
        for f ∈ readdir(csvdir)
            endswith(f, "_$(scenario_option).csv") || continue
            wanted = startswith(f, "TS_") ? processing_option ∈ ["timeseries_only", "both"] :
                                            processing_option ∈ ["parameters_only", "both"]
            wanted && mv(joinpath(csvdir, f), joinpath(dest, f))
        end
    end

    cd(start_dir)
    return true
end

"""
    fetch_data_release(; version_tag::String="latest", dataset_name::String="MiddleEarth", dest_dir::AbstractString=pwd())

Download GENeSYS-MOD input data files from a GitHub release of the data repository.

# Arguments
- `version_tag::String`: The version tag of the data release to download. Defaults to "latest", which uses `LATEST_DATA_VERSION`.
- `dataset_name::String`: The name of the dataset to download. Defaults to "MiddleEarth".
- `dest_dir::AbstractString`: The destination directory where the files will be saved. Defaults to the current working directory.

# Downloads
- `RegularParameters_<dataset_name>.xlsx`: Regular parameters file for the specified dataset
- `Timeseries_<dataset_name>.xlsx`: Timeseries data file for the specified dataset

# Errors
Throws an error if either file fails to download, including the URL and error details.

# Examples
```julia
fetch_data_release(version_tag="v1.0.5", dataset_name="Europe_EnVis_Green", dest_dir="path/to/save")
```
"""
function fetch_data_release(;version_tag::String="latest", dataset_name::String="MiddleEarth", dest_dir::AbstractString=pwd())
    if version_tag == "latest"
        version_tag = LATEST_DATA_VERSION
    end

    regpar_file_url = "https://github.com/GENeSYS-MOD/GENeSYS_MOD.data/releases/download/$version_tag/RegularParameters_$dataset_name.xlsx"
    timeserie_file_url = "https://github.com/GENeSYS-MOD/GENeSYS_MOD.data/releases/download/$version_tag/Timeseries_$dataset_name.xlsx"

    try
        Downloads.download(regpar_file_url, joinpath(dest_dir, "RegularParameters_$dataset_name.xlsx"))
    catch e
        error("Failed to download Regular Parameters file from $regpar_file_url. Error: $e")
    end
    try
        Downloads.download(timeserie_file_url, joinpath(dest_dir, "Timeseries_$dataset_name.xlsx"))
    catch e
        error("Failed to download Timeseries file from $timeserie_file_url. Error: $e")
    end

end
