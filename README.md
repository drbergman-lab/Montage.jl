# Montage

[![Stable](https://img.shields.io/badge/docs-stable-blue.svg)](https://drbergman-lab.github.io/Montage.jl/stable/)
[![Dev](https://img.shields.io/badge/docs-dev-blue.svg)](https://drbergman-lab.github.io/Montage.jl/dev/)
[![Build Status](https://github.com/drbergman-lab/Montage.jl/actions/workflows/CI.yml/badge.svg?branch=main)](https://github.com/drbergman-lab/Montage.jl/actions/workflows/CI.yml?query=branch%3Amain)
[![Coverage](https://codecov.io/gh/drbergman-lab/Montage.jl/branch/main/graph/badge.svg)](https://codecov.io/gh/drbergman-lab/Montage.jl)

Compose PhysiCell visualizations into intentionally-structured composite figures — and movies.

## What it does

Montage gives you three verbs for the three distinct things you might want a composite figure to say. Static or animated is a mostly separate choice: `montage` and `tableau` each render a still figure or a movie, while `storyboard` is deliberately static — it *is* the filmstrip.

| Verb | Use it to… | Looks like |
|------|-----------|-----------|
| `montage` | **compare** like-for-like across many things | uniform grid of equal panels |
| `storyboard` | show **one thing evolving over time** | ordered sequence of frames |
| `tableau` | show how **heterogeneous parts of one state relate** spatially | focal panel + satellite panels |

- **`montage`** — e.g. the final state of every simulation in a batch, side by side.
- **`storyboard`** — e.g. one simulation's time course as an ordered, timestamp-titled strip (a static filmstrip for a poster or paper).
- **`tableau`** — e.g. one simulation at one time: the cell layer centered, each substrate's heatmap (with colorbar) arranged around it, all sharing a spatial extent.

**Movies** (a headline feature): a `montage` movie animates every panel through time simultaneously — compare dynamics across simulations, or play one simulation's own frames; a `tableau` movie animates the whole composed scene together.

## Usage

```julia
using Montage

# Still montage: one image per panel, uniform titled grid → writes montage.svg
montage([Panel("a/final.svg"; title="A"), Panel("b/final.svg"; title="B")]; output="grid.svg")

# Montage of movies: give each panel a frame sequence → one call writes the movie
using Rsvg, Cairo, FFMPEG                              # unlocks the movie extension
montage([Panel(framesA; title="A"), Panel(framesB; title="B")]; output="compare.mp4", framerate=15)
```

### PhysiCell simulations

Package extensions drive the verbs straight from PhysiCell output. There are two front doors, and
they share one reader: simulation ids through
[PhysiCellModelManager.jl](https://github.com/drbergman-lab/PhysiCellModelManager.jl) (PCMM), and
output-folder paths through
[PhysiCellOutput.jl](https://github.com/drbergman-lab/PhysiCellOutput.jl) for people who do not use
PCMM. PCMM depends on PhysiCellOutput, so one `using` line is enough:

```julia
using PhysiCellModelManager, Montage

# montage: compare across sims. `index` decides still image vs. movie
montage(Simulation, simulationIDs())                             # final state of every sim, gridded + written
montage(Simulation, [1, 2, 3]; index=:initial, output=nothing)   # initial states, returned as a string
montage(sampling)                                                # or hand it a trial, and its sims are used

# storyboard: one sim's time evolution as a static filmstrip with timestamp titles
storyboard(Simulation, 32)                                       # 4 evenly-spaced frames
storyboard(Simulation, 32; index=[:initial, 30, 60, :final])     # explicit timepoints

# tableau: one state, cells centered with substrate heatmaps around (needs CairoMakie)
using CairoMakie
tableau(Simulation, 32)                                          # still → tableau.png
tableau(Simulation, 32; index=:all, output="tableau.mp4")        # movie: the scene over time

using Rsvg, Cairo, FFMPEG                                         # movie extension
montage(Simulation, [1, 2, 22, 32]; index=:all, output="compare.mp4", framerate=15)  # their movies, in lockstep
```

Without PCMM, point the same verbs at an output folder:

```julia
using PhysiCellOutput, Montage

montage(PhysiCellSequence.(["runA/output", "runB/output"]))      # final state of each run
storyboard(PhysiCellSequence("runA/output"); n_snapshots=6)
```

Both doors take the same figure keywords — `cell_types` and `include_dead` choose which cells are
drawn, `color` repaints them by any cells-table column, and a cell-type legend in PhysiCell's own
colours is included by default.

The core never depends on PhysiCellModelManager, PhysiCellOutput or CairoMakie — install and use
Montage on generic image inputs without them; each extension activates when you load its packages.

## Installation

```julia-repl
pkg> registry add https://github.com/drbergman-lab/BergmanLabRegistry
pkg> add Montage
```

Montage is registered in the [BergmanLabRegistry](https://github.com/drbergman-lab/BergmanLabRegistry),
alongside [PhysiCellModelManager.jl](https://github.com/drbergman-lab/PhysiCellModelManager.jl) and
[PhysiCellOutput.jl](https://github.com/drbergman-lab/PhysiCellOutput.jl), so the registry only
needs adding once.

## Documentation

The [manual](https://drbergman-lab.github.io/Montage.jl/dev/) covers each verb, movies, the
PhysiCell methods and the API reference. Its pages carry a **detail selector** — Code, Brief, Full,
Dev, Journal — so the same page serves a reader who wants only the call and one who wants the
reasoning, the extension contracts, or the dated design notes.

For contributors: [`docs/src/dev/architecture.md`](docs/src/dev/architecture.md) is the module map
and data flow, [AGENTS.md](AGENTS.md) has the exact commands, [PRD.md](PRD.md) the behavioral spec,
and [progress.md](progress.md) the session journal.

## Implementation Status

> For Claude Code sessions: this section is the authoritative record of what has been built. Update it as features are completed. See [PRD.md](PRD.md) for behavioral specifications and [progress.md](progress.md) for decision rationale.

### Completed

- [x] Core types — `Panel` (content + optional title), backend selector types (`SVGBackend`/`MakieBackend`), loose-input normalization
- [x] SVG string-stitch backend — nested-`<svg>` `viewBox` scaling, parsed (not hardcoded) intrinsic dims, uniform grid from max aspect ratio; ported from the prototype
- [x] `montage` (core) — uniform titled grid on the `:svg` backend; `backend`/`panel_width`/`title_height`/`pad`/`output` kwargs; title band reserved only if any panel is titled; `:makie` errors until CairoMakie is loaded
- [x] `montage` regression — verified against the prototype on the dev project (7-col grid of 40 titled sims, scaled cleanly, no clipping)
- [x] One-call movies — a panel whose content is a frame sequence makes `montage` render a movie directly (writing `.mp4`); `output=nothing` returns a `MontageSpec` for `record` to animate. Frames aligned by index, truncated to shortest
- [x] Movie extension (`MontageMovieExt`, weakdeps `Rsvg`/`Cairo`/`FFMPEG`) — montage-of-movies via SVG-frame + FFMPEG; verified end-to-end on 4 real sims (2×2 grid, 25 frames, panels evolving in lockstep with PhysiCell styling)
- [x] `storyboard` (core) — ordered static filmstrip, single-row default with `ncols` wrap; shares the `_svgGrid` builder with `montage`; rejects animated panels (static only)
- [x] PCMM extension (`MontagePhysiCellModelManagerExt`, weakdep `PhysiCellModelManager`) — `montage(::Type{Simulation}, ids)` (`index` picks still-grid vs. movie) and `storyboard(::Type{Simulation}, sim_id)` (`index` vector or `n_snapshots`; timestamp titles); writes by default with `overwrite` guard; also accepts trial objects / `PCMMOutput`s / vectors directly (resolved to their sims); verified end-to-end on the dev project
- [x] `tableau` — CairoMakie backend: focal cell-scatter centered, satellite substrate heatmaps + colorbars auto-ringed around it, shared spatial extent. `MontageCairoMakieExt` (weakdep `CairoMakie`) is the data-agnostic layout engine + public generic `tableau(focal, satellites)`; `MontageCairoMakiePCMMExt` (weakdeps `CairoMakie` + `PhysiCellModelManager`) adds `tableau(::Type{Simulation}, sim_id)`. Verified end-to-end on the dev project
- [x] `tableau` movies — `index=:all`/vector/range animates the scene over snapshots via `Makie.record` (fixed colorscale per substrate, stable legend, animated `t=…` title); writes `.mp4`. Verified end-to-end on the dev project
- [x] Cell-type legend for `montage`/`storyboard` — entries parsed from each run's `output/legend.svg` (which lists every cell type the *config* defines, with PhysiCell's own colors) and unioned across panels: one small file per simulation, independent of frame count. **Drawn** as flat circles + labels rather than nested as an `<svg>`, so it stays editable in Illustrator/PowerPoint; authored at the panel-title size and wrapped to fit. `:auto` uses the free cells trailing the last row when there are any — costing no space — else a band below. On by default with PhysiCellOutput/PCMM loaded; `legend=nothing` opts out and is byte-identical to before. One fixed legend covers every movie frame. `legend` (content: entries, a path, or `:auto`) and `legend_position` (placement) are orthogonal kwargs
- [x] `tableau` cell selection + colouring — `cell_types`/`include_dead` choose which cells are drawn; `color` colours them by any cells-table column, switching between a labelled-series **legend** (categorical, e.g. the `cell_type_name` default) and a **colorbar** (continuous, e.g. `:pressure`), with `color_mode` to force the choice and `cell_colormap` kept separate from the substrates' `colormap`. The layout engine gained `focal_colorbar_label` so the focal panel can carry its own colorbar. Cells are drawn in **PhysiCell's own colours** (from `legend.svg`, via the core-declared `_cellTypeLegend` hook), so a tableau matches a montage/storyboard of the same run; colours also stay fixed under filtering, and movie colorranges are fixed globally after filtering. Verified end-to-end on the dev project
- [x] `tableau` stills that line up — the legend lists every cell type the config defines (an absent type gets an empty series), so a still of any snapshot and a movie carry one and the same legend; `colorbar_ticklabelspace` (threaded from the generic `tableau` to every `Colorbar`) fixes the width reserved for colorbar tick labels, so a series of stills with differing colorranges keeps one layout; the PhysiCell methods leave the satellite colorbars unlabelled, since the panel title already names the substrate. Built for PhysiCellDashboard, which renders a run one still at a time
- [x] Cell filtering for `montage`/`storyboard` — `cell_types`/`include_dead` restrict which cells are drawn by dropping the non-matching `<g id="cell…" type=… dead=…>` groups from each snapshot SVG (no re-rendering); PhysiCell's "N agents" caption is corrected to the number shown and the legend narrows to the kept types. Built on a new general core seam: `Panel(…; transform)`, a function `SVG text -> SVG text` applied before placement, defaulting to a verifiably free `identity`, and accepting a per-frame `Vector` for movies. Core stays free of any PhysiCell or colour knowledge
- [x] Colouring cells by data in `montage`/`storyboard` — `color` names any cells-table column and repaints each cell along `colormap` by joining `id="cell…"` to the `ID` column and rewriting its fill; the cell-type legend is replaced by a **colorbar** (one gradient rect plus flat text, so it stays editable). The range is pooled across every panel and frame and computed after filtering, so a colour means the same thing throughout the figure. Colormaps are a small built-in set (`:viridis`/`:plasma`/`:grays`) to keep this path dependency-free — `tableau` has Makie's full set. Core gained a third legend form, a draw function, so it can place a colorbar without knowing what one is
- [x] `montage` grid shape — `ncols` kwarg on `montage` (default `nothing` keeps the near-square `ceil(sqrt(n))` layout) threads through stills, `MontageSpec`, and movie frames; panels listed row-major fill a conditions-by-replicates grid
- [x] Layout control documented on the PhysiCell front doors — `montage(::Type{Simulation}, …)` and `montage(seqs)` always forwarded `ncols` through `kwargs...`, but neither docstring said so, so the only way to find it was the core verb. Both now name it
- [x] `tableau` grid shape — `ncols` and `focal_position` on every `tableau` method (generic, snapshot, sequence, `Simulation`), so all three verbs take the same `ncols`. `ncols` columns, rows enough for the focal plus its satellites, focal in the middle cell unless `focal_position` names another, satellites filling the rest in reading order; left unset, the automatic ring is unchanged. The grid arithmetic (`_ringSlots`) moved from `MontageCairoMakieExt` into the core, where the test suite reaches it without CairoMakie; the extension only draws into the cells it is handed. Verified end-to-end on the dev project
- [x] One `using` line for PhysiCell — `[compat] PhysiCellModelManager = "0.4, 0.5, 0.6"`. PCMM 0.4 took PhysiCellOutput as a dependency, so loading PCMM loads PhysiCellOutput too and both PhysiCell extensions activate without the user naming it; verified on PCMM 0.4.0 and 0.5.1
- [x] Documentation site — Documenter manual with a reader-selectable detail tier (Code/Brief/Full/Dev/Journal), a PhysiCell page covering both front doors, all six extensions, an API reference that renders the extension docstrings too, `dev/architecture.md`, and a journal generated from the pages' dated design notes. Quick-start figures are composed at build time, so an API break fails the docs build
- [x] Core test suite — SVG-backend verbs (montage, storyboard) + movie spec + legend placement on hand-written SVGs; no heavy deps
- [x] Extension tests — `test/extensions.jl`, run after the core suite: the CairoMakie, PhysiCellOutput, CairoMakie+PhysiCellOutput and movie extensions, on a trimmed copy of PhysiCellOutput's fixture (`test/fixtures/physicell`). The two PhysiCellModelManager-gated adapters are left to the docs build, which loads all six

### Planned

- [ ] Time-based frame alignment — align movie frames by simulation time (nearest snapshot on a common grid), not just index (see [PRD.md](PRD.md))
