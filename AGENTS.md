# AGENTS.md — Montage.jl

Montage composes visualizations into composite figures and movies. Three verbs, declared and
exported in [`src/Montage.jl`](src/Montage.jl): `montage` (compare like-for-like across many
things), `storyboard` (one thing over time, static filmstrip), `tableau` (focal panel with
satellites, CairoMakie-only). `record` renders an animated composition. The core stitches SVG files
and has no heavy dependency; movies, `tableau` and PhysiCell support arrive through the six package
extensions in [`ext/`](ext).

Start with [`docs/src/dev/architecture.md`](docs/src/dev/architecture.md) — module map, the data
flow through one call, and the invariants. [`PRD.md`](PRD.md) is the behavioral spec, and the
[README](README.md)'s Implementation Status says what is built. Read the relevant PRD entry before
starting a feature.

## Commands

Always run Julia with a project flag; never edit `Manifest.toml` or add a dependency without asking.

```bash
julia --project=. -e 'using Pkg; Pkg.test()'        # the test suite
julia --project=. test/runtests.jl                  # same suite, directly — needs the test deps (CairoMakie, PhysiCellOutput, Rsvg, Cairo, FFMPEG) loadable, e.g. via TestEnv
julia --project=docs -e 'using Pkg; Pkg.develop(path="."); Pkg.instantiate()'   # once
julia --project=docs docs/make.jl                   # build the docs into docs/build
julia --project=docs -e 'include("docs/journal.jl")'  # regenerate docs/src/dev/journal.md alone
```

Julia 1.13 records that `develop` path in `docs/Project.toml` under `[sources]`. Drop that section
before committing — it is absolute and machine-specific, and CI develops the package itself.

The docs environment deliberately carries every weak dependency, so a build exercises all six
extensions: a missing one is an error in `docs/make.jl`, not a quietly empty API reference. The
quick-start figures are composed during the build, so an API break fails the docs build.

## Working agreement

- **Design first.** Before changing code, write a short design brief (motivation, scope and files,
  proposed architecture against the alternatives, testing strategy, effort and risk) and wait for
  approval.
- **Branches.** Work on `feature/<short-desc>` branched from `main`; never commit feature work to
  `main` directly. Delete a feature branch once it is merged.
- **Review gate.** Present the diff for review and commit only after the maintainer has reviewed
  it. Merge to `main` (prefer `--ff-only`), push or publish only on an explicit request.
- **Release.** Bump `version` in `Project.toml` and `using LocalRegistry; register()` into
  BergmanLabRegistry; CI and TagBot handle the rest. Releasing is the maintainer's call.
- **Done means:** the test suite passes, every exported function has a docstring, the PRD and the
  README's Implementation Status match the code, the docs build clean, and new user-facing behavior
  has a manual page in the tiered style.

## Invariants

- **The core owns every verb and type.** An extension may only *add methods* to functions the core
  already declares. Adding a function in an extension makes it unreachable without that extension.
- **The core takes no heavy dependency.** CairoMakie, PhysiCellOutput, PhysiCellModelManager, Rsvg,
  Cairo and FFMPEG are `[weakdeps]` with matching `[extensions]` entries — never `[deps]`.
- **PhysiCellOutput is the single reader path.** `MontagePhysiCellModelManagerExt` and
  `MontageCairoMakiePCMMExt` stay thin adapters: resolve a simulation id to its output folder, then
  delegate. Do not add a second PhysiCell reader.
- **Parse SVG dimensions, never hardcode them.** PhysiCell's `final.svg` happens to be 1000×1070.
- **`Panel`'s default `transform` is `identity` and must stay free** — an untransformed composition
  is byte-identical to one built with no transform support at all, and a test asserts it.
- **Titles and legends are drawn as real `<text>`**, so figures stay editable in Illustrator and
  PowerPoint. Do not nest a rendered legend image where flat elements will do.
- **A colour range is pooled across every panel and frame, and computed after filtering**, so a
  colour means the same thing everywhere in one figure.
- PCMM's source and the prototype at `~/Research/GeorgetownR01/scripts/StitchFinalSVGs.jl` are
  read-only references. All work stays inside this repository. Treat PCMM's data types
  (`PhysiCellSnapshot`, `PhysiCellSequence`, …) as a read-only boundary, and do not reuse PCMM's
  plotting: it is Plots.jl + RecipesBase, while Montage brings its own CairoMakie stack.
- PCMM ≥ 0.4 depends on PhysiCellOutput, so `using PhysiCellModelManager, Montage` activates both
  PhysiCell extensions. Do not tell users to load PhysiCellOutput as well.

## Conventions

- Functions `camelCase` (`renderMovie`); internal helpers `_camelCase` (`_svgGrid`); types
  `PascalCase`; files `snake_case.jl`. The three verbs are lowercase single words by design.
- `src/montage_verb.jl` is not `montage.jl`: macOS's case-insensitive filesystem would collide it
  with `src/Montage.jl`.
- Every exported name has a docstring with arguments, return value and a runnable example. The docs
  build runs `checkdocs=:all`, so **every** docstring — internal helpers and extension methods
  included — must appear on some page, or the build fails.
- Documentation follows the tiered-docs house style: `!!! tierbrief` / `tierfull` / `tierdev` /
  `tierjournal` blocks, shallowest first, never wrapping a code block. `docs/src/dev/journal.md` is
  generated — edit the `tierjournal` blocks on the pages instead.

## Sharp edges

- The `backend` keyword and `MakieBackend` on `montage`/`storyboard` are vestigial: those verbs are
  SVG-only, and `:makie` errors on purpose. Do not implement it.
- `storyboard` rejects a frame-sequence panel. That is the design — it is the still filmstrip; use
  `montage` for a movie.
- Montage movies go through SVG frames plus FFMPEG; `tableau` movies go through `Makie.record`.
  They are different engines on purpose.

## Decided — do not relitigate

- **The name.** The package is `Montage.jl`, the module `Montage`; the eponymous `montage` function
  is intentional.
- **No `:makie` backend for `montage`/`storyboard`.** It adds nothing; those verbs stay SVG-only.
- **No separate `PhysiCellMontage.jl`.** PhysiCell support ships as Montage extensions, so users
  still type `using Montage`.
- **No Plots.jl backend to shrink PhysiCellDashboard's compiled size.** Without any plotting
  library the build is already 700 MB, above the 500 MB target; swapping CairoMakie for Plots saves
  22% (1.63 GB → 1.27 GB). The remaining levers (`filter_stdlibs`, artifact trimming, the
  PhysiCellOutput dependency chain) are not Montage's.
- **`dashboard` is a reserved verb name.** If it is built, design it around what
  PhysiCellDashboard.jl actually does (HTTP plus a browser serving PNGs from `Montage.tableau`,
  interactive on the client), not an Observable-driven GLMakie view.
