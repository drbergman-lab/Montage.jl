# Package-extension tests.
#
# Included by runtests.jl *after* the core suite: loading these packages is what activates the
# extensions, and the core suite asserts the helpful errors a user sees without them.
#
# Covered: MontageCairoMakieExt, MontagePhysiCellOutputExt, MontageCairoMakiePhysiCellOutputExt,
# MontageMovieExt. The two PhysiCellModelManager-gated extensions are thin id → output-folder
# adapters over these and need a live PCMM project to exercise, so PCMM is not a test dependency.

using CairoMakie
using PhysiCellOutput
import Rsvg, Cairo, FFMPEG      # loaded for MontageMovieExt only; their exports are not needed

# A trimmed copy of PhysiCellOutput's test fixture (one cell type, "default"; one substrate,
# "substrate"; snapshots 0–2 plus initial/final). Only the .xml/.mat data is committed — the
# snapshot SVGs and legend.svg the SVG verbs read are generated from that data by `_physicellRun`.
const PC_FIXTURE = joinpath(@__DIR__, "fixtures", "physicell", "output")

# PhysiCell names its snapshot SVGs differently from its data files.
_fixtureSVGName(index::Symbol) = "$(index).svg"
_fixtureSVGName(index::Integer) = "snapshot" * lpad(index, 8, '0') * ".svg"

"""
A PhysiCell-style snapshot SVG for `snap`: one `<g id="cellN" type=… dead=…>` group per cell (the
tagging the SVG verbs filter and recolour on) and the "N agents" caption they rewrite.
"""
function _fixtureSVG(snap)
    c = snap.cells
    io = IOBuffer()
    println(io, """<?xml version="1.0" standalone="no"?>""")
    println(io, """<svg width="200" height="220" xmlns="http://www.w3.org/2000/svg">""")
    println(io, """<rect x="0" y="0" width="200" height="220" fill="white"/>""")
    println(io, """<text x="10" y="15" font-family="Arial" font-size="10">$(length(c.ID)) agents</text>""")
    println(io, """<g id="tissue">""")
    println(io, """<g id="cells">""")
    for (id, x, y, t, dead) in zip(c.ID, c.position_1, c.position_2, c.cell_type_name, c.dead)
        cx, cy = 100 + 2x, 120 - 2y                 # the fixture domain is [-50, 50]²
        println(io, """  <g id="cell$id" type="$t" dead="$dead">""")
        println(io, """    <circle cx="$cx" cy="$cy" r="4" fill="grey" stroke="black" stroke-width="0.5"/>""")
        println(io, """    <circle cx="$cx" cy="$cy" r="1.5" fill="black"/>""")
        println(io, """  </g>""")
    end
    println(io, "</g>\n</g>\n</svg>")
    return String(take!(io))
end

# PhysiCell's legend.svg layout: per type, a cytoplasm circle, a nucleus circle, then the label.
# Besides the fixture's real "default" type it lists a second, "other", that has no cells — the
# configured-but-absent case the legends and cell-type filters are written to handle.
const _FIXTURE_LEGEND = """
<svg width="300" height="100" xmlns="http://www.w3.org/2000/svg">
<circle cx="20" cy="20" r="15" fill="grey" stroke="black"/> <circle cx="20" cy="20" r="5" fill="black"/> <text x="45" y="28" font-family="Arial" font-size="20">default</text>
<circle cx="20" cy="60" r="15" fill="red" stroke="black"/> <circle cx="20" cy="60" r="5" fill="black"/> <text x="45" y="68" font-family="Arial" font-size="20">other</text>
</svg>
"""

"""
Copy the fixture into `<root>/<name>/output`, add the SVGs PhysiCell would have written next to
it, and return that output folder.
"""
function _physicellRun(root, name)
    folder = joinpath(root, name, "output")
    mkpath(folder)
    for f in readdir(PC_FIXTURE)
        cp(joinpath(PC_FIXTURE, f), joinpath(folder, f))
    end
    for index in (:initial, :final, 0, 1, 2)
        snap = PhysiCellSnapshot(folder, index; include_cells = true)
        write(joinpath(folder, _fixtureSVGName(index)), _fixtureSVG(snap))
    end
    write(joinpath(folder, "legend.svg"), _FIXTURE_LEGEND)
    return folder
end

_countBlocks(fig, T) = count(b -> b isa T, fig.content)

# One cell's group — not the `id="cells"` layer that wraps them.
const CELL_GROUP = r"id=\"cell\d+\""

@testset "Montage extensions" begin
    root = mktempdir()
    runA = _physicellRun(root, "runA")
    runB = _physicellRun(root, "runB")
    final_cells = PhysiCellSnapshot(runA, :final; include_cells = true).cells

    @testset "extensions load" begin
        for ext in (:MontageCairoMakieExt, :MontagePhysiCellOutputExt,
                    :MontageCairoMakiePhysiCellOutputExt, :MontageMovieExt)
            @test Base.get_extension(Montage, ext) !== nothing
        end
    end

    @testset "MontageCairoMakieExt — generic tableau" begin
        Z = reshape(collect(1.0:9.0), 3, 3)
        focal = ax -> scatter!(ax, [1, 2, 3], [1, 2, 3]; label = "pts")
        sats = [ax -> heatmap!(ax, 1:3, 1:3, Z), ax -> heatmap!(ax, 1:3, 1:3, 2Z)]
        fig = tableau(focal, sats; satellite_titles = ["a", "b"], output = nothing)
        @test fig isa Figure
        @test _countBlocks(fig, Axis) == 3              # focal + one per satellite
        @test _countBlocks(fig, Colorbar) == 2          # one per satellite
        @test _countBlocks(fig, Legend) == 1            # :auto → a free cell of the 3×3 ring

        # a focal colorbar adds one more, and an explicit grid still draws every panel
        fig2 = tableau(ax -> heatmap!(ax, 1:3, 1:3, Z), sats; focal_colorbar_label = "v",
                       legend = nothing, ncols = 3, output = nothing)
        @test _countBlocks(fig2, Colorbar) == 3
        @test _countBlocks(fig2, Axis) == 3
        @test _countBlocks(fig2, Legend) == 0

        # writes by path, then refuses to overwrite
        out = joinpath(mktempdir(), "generic.png")
        @test tableau(focal, sats; output = out, size = (400, 400)) == out
        @test isfile(out)
        @test_throws ErrorException tableau(focal, sats; output = out)
    end

    @testset "MontagePhysiCellOutputExt — montage/storyboard from folders" begin
        seqA, seqB = PhysiCellSequence(runA), PhysiCellSequence(runB)
        @test length(seqA.snapshots) == 3

        svg = montage(seqA; output = nothing)
        @test svg isa String
        @test count("<svg", svg) == 2                   # root + the one panel; legend is flat
        @test occursin(">runA<", svg)                   # titled by run name
        @test occursin(">default<", svg) && occursin(">other<", svg)   # legend from legend.svg
        @test count(CELL_GROUP, svg) == length(final_cells.ID)

        two = montage([seqA, seqB]; output = nothing)
        @test count("<svg", two) == 3
        @test occursin(">runA<", two) && occursin(">runB<", two)

        # a vector of snapshots → one panel each
        snaps = [PhysiCellSnapshot(runA, 0), PhysiCellSnapshot(runA, 2)]
        @test count("<svg", montage(snaps; output = nothing)) == 3

        # filtering drops the cell groups, fixes the caption, and narrows the legend
        none = montage(seqA; cell_types = "other", output = nothing)
        @test !occursin(CELL_GROUP, none)
        @test occursin(">0 agents<", none)
        @test occursin(">other<", none) && !occursin(">default<", none)
        alive = montage(seqA; include_dead = false, output = nothing)
        n_alive = count(!, final_cells.dead)
        @test count(CELL_GROUP, alive) == n_alive
        @test occursin(">$(n_alive) agents<", alive)

        # colouring by a numeric column swaps the cell-type key for a colorbar
        colored = montage(seqA; color = :total_volume, output = nothing)
        @test occursin("montage-cbar", colored)
        @test occursin("fill=\"rgb(", colored)
        @test !occursin(">other<", colored)

        # index=:all → a movie spec, one frame per snapshot
        spec = montage([seqA, seqB]; index = :all, output = nothing)
        @test spec isa MontageSpec
        @test spec.nframes == 3

        # storyboard: asks for 4 frames by default, gets the 3 the run has
        sb = storyboard(seqA; output = nothing)
        @test count("<svg", sb) == 4
        @test occursin(">t = 0.0<", sb) && occursin(">t = 2880.0<", sb)
        sb2 = storyboard(seqA; index = [:initial, 1], output = nothing)
        @test count("<svg", sb2) == 3
        @test occursin(">t = 1440.0<", sb2)
    end

    @testset "MontageCairoMakiePhysiCellOutputExt — data-driven tableau" begin
        snap = PhysiCellSnapshot(runA, :final)            # lazy: tableau loads what it needs
        fig = tableau(snap; output = nothing)
        @test fig isa Figure
        @test _countBlocks(fig, Axis) == 2                # cells + the one substrate
        @test _countBlocks(fig, Colorbar) == 1
        @test _countBlocks(fig, Legend) == 1

        # a numeric column → a focal colorbar instead of a legend
        cont = tableau(snap; color = :total_volume, legend = nothing, output = nothing)
        @test _countBlocks(cont, Colorbar) == 2
        @test _countBlocks(cont, Legend) == 0

        # a type that is configured but absent draws an empty panel rather than erroring
        @test tableau(snap; cell_types = "other", output = nothing) isa Figure
        @test_throws ErrorException tableau(snap; cell_types = "not_a_type", output = nothing)
        @test_throws ErrorException tableau(snap; substrates = ["not_a_substrate"], output = nothing)

        seq = PhysiCellSequence(runA)
        @test tableau(seq; index = 1, output = nothing) isa Figure

        dir = mktempdir()
        still = joinpath(dir, "tableau.png")
        @test tableau(seq; output = still, size = (500, 500)) == still
        @test isfile(still)
        movie = joinpath(dir, "tableau.mp4")
        @test tableau(seq; index = :all, output = movie, size = (500, 500)) == movie
        @test filesize(movie) > 0
        @test_throws ErrorException tableau(seq; index = :all, output = nothing)
    end

    @testset "MontageMovieExt — record" begin
        sq = """<svg width="100" height="100" xmlns="http://www.w3.org/2000/svg"><rect width="100" height="100" fill="red"/></svg>"""
        dir = mktempdir()
        paths = [joinpath(dir, "f$i.svg") for i in 1:2]
        foreach(p -> write(p, sq), paths)
        spec = montage([Panel(paths; title = "A")]; output = nothing)

        mp4 = joinpath(dir, "m.mp4")
        @test Montage.record(spec, mp4; framerate = 2) == mp4
        @test filesize(mp4) > 0
        gif = joinpath(dir, "m.gif")
        @test Montage.record(spec, gif; framerate = 2) == gif
        @test filesize(gif) > 0
        @test_throws ErrorException Montage.record(spec, mp4)    # non-clobber guard

        # one-call movie from PhysiCell folders: MontagePhysiCellOutputExt → record
        pc = joinpath(dir, "pc.mp4")
        montage(PhysiCellSequence(runA); index = :all, output = pc, framerate = 2)
        @test filesize(pc) > 0
    end
end
