using Documenter, GENeSYSMOD

# The release notes page is the NEWS.md of the package, copied at each build (not tracked in docs/).
cp(joinpath(@__DIR__, "..", "NEWS.md"), joinpath(@__DIR__, "src", "manual", "NEWS.md"); force=true)

DocMeta.setdocmeta!(GENeSYSMOD, :DocTestSetup, :(using GENeSYSMOD); recursive=true)

makedocs(
    sitename = "GENeSYSMOD.jl",
    format = Documenter.HTML(;
        prettyurls = get(ENV, "CI", "false") == "true",
        edit_link = "main",
        assets = ["assets/custom.css"],
    ),
    modules = [GENeSYSMOD],
    pages = [
        "Home" => "index.md",
        "Manual" => Any[
            "Getting started" => "manual/quick-start.md",
            "Example" => "manual/simple-example.md",
            "Switches" => "manual/switches.md",
            "Input data" => "manual/input-data.md",
            "Results" => "manual/outputs.md",
            "Dispatch runs" => "manual/dispatch.md",
            "Developing GENeSYSMOD.jl" => "manual/development.md",
            "Release notes" => "manual/NEWS.md",
        ],
        "Library" => Any[
            "Public" => "library/public.md",
            "Internals" => "library/internals.md",
        ],
    ],
)

deploydocs(
    repo = "github.com/GENeSYS-MOD/GENeSYSMOD.jl.git",
    devbranch = "main",
)
