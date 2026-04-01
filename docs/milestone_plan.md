# Milestone Plan

## Current Status

- Overall status: gameplay foundations through `Milestone 9` are usable, the benchmark/sandbox pivot is live, and the first real-map import/display pass through `Milestone 17` is now in place.
- Completed foundations: `Milestone 0` through `Milestone 4` are functionally in place.
- Validation status: `Milestone 5` now has replay-oriented integration coverage, deterministic smoke checks, and a single-command `make check` flow.
- API status: `Milestone 6` now includes a local headless bridge, a Python transport client, a smoke test, and a demo bot.
- Current focus: harden benchmark contract versioning, add a manifest-backed bundle schema, turn the current viewer into a stronger comparison tool, and extend the new real-map compiler beyond roads/buildings.

## Milestone 0

Status: done

- Lock a Godot 4.x version for the team
- Keep the scaffold compiling and scene tree stable
- Fill in the top-level docs and project conventions

## Milestone 1

Status: done

- Make the battlefield load the village scenario
- Support selection and movement commands
- Draw terrain, units, and basic objective context

## Milestone 2

Status: done

- Add LOS, detection, and basic combat
- Tune cover, suppression, and simplified damage
- Surface visible contacts clearly in the UI

## Milestone 3

Status: done

- Expand the command queue and interruption rules
- Add hold, attack, withdraw, and occupy behaviors
- Keep player/manual commands flowing through the same command system

## Milestone 4

Status: done, with room for richer feedback polish

- Add doctrine rule evaluation and current-node style feedback
- Improve event log readability and unit debug inspection

## Milestone 5

Status: substantially done

- Replay frames are exported and surfaced in debug UI
- Scenario-level integration tests cover village progression, contact, comms fallback, and replay determinism
- `make test`, `make test-report`, and `make check` provide repeatable verification entry points

- Stabilize replay frames and decision tracing
- Add scenario-level acceptance tests and deterministic checks

## Milestone 6

Status: minimally usable

- Local command and observation bridges now expose replay, events, doctrine changes, and manual-control release
- Python SDK includes a local headless transport, smoke test, and `probe_and_push.py` demo bot
- The headless bridge can replay scripted operation histories deterministically across requests

- Flesh out the local observation and command bridges
- Add a first Python SDK wrapper and headless entry strategy

## Milestone 7

Status: first pass done, explanation/content polish ongoing

- Split authored maps into layered `MapDefinition` resources with `ground_rows` and `feature_rows`
- Make terrain affect vision through effective-range modifiers, soft visibility costs, and hard LOS blockers
- Keep LOS deterministic and explainable through clear result reasons such as `visible`, `out_of_range`, `soft_concealed`, and `occluded`
- Surface terrain-driven visibility context in debug-facing UI and observation payloads

## Milestone 8

Status: first pass done, authored-content polish ongoing

- Treat buildings as explicit features rather than just high-cover tiles
- Allow foot-mobile tactical units to garrison buildings while preventing vehicles from entering them
- Support `occupy` as a building-aware command that transitions units into a `garrisoned` state
- Track occupancy ownership, building capacity, and garrison-related event logging in the sim

## Milestone 9

Status: first pass done, comparison/debug polish ongoing

- Replace straight-line movement with mobility-aware grid pathfinding for `move`, `occupy`, and `withdraw`
- Add `mobility_class` to unit blueprints and use it to bias wheeled, tracked, and foot routing differently
- Make roads matter both for actual movement speed and for route selection
- Keep the path planner and movement execution separate so replay/debug output can explain route choices cleanly

## Milestone 10

Status: in progress

- Upgrade authored scenarios so layered maps, garrisonable buildings, and road networks are part of the default content set
- Add at least one street-block or crossroads scenario that validates building occupation and road-priority movement in authored content
- Improve HUD / replay / event-log feedback so players can tell why something was not seen, why a unit entered a building, and why a vehicle used a road detour
- Reduce reliance on debug-only demo helpers in favor of authored scenarios that naturally produce the same tactical situations

## Milestone 11

Status: substantially done

- Introduce `EpisodeSpec` as the official benchmark unit above `ScenarioDefinition`
- Introduce `EpisodeResult` and result bundles as the official output shape
- Add a curriculum suite of short benchmark episodes with tags, time limits, and baseline tracks
- Extend the Python/headless surface so episodes can be loaded, evaluated, and exported instead of only manually stepped

## Milestone 12

Status: substantially done

- Reframe the Godot shell into a benchmark runner / spectator / inspector
- Add UI for episode browsing, baseline execution, score display, and bundle loading
- Add weighted score explanation, condition summaries, and objective/loss summaries to the benchmark-facing UI
- Keep replay, events, and explanation surfaces useful for both manual sandbox play and benchmark review

## Milestone 13

Status: planned

- Formalize benchmark contract versioning so `v1.x` additive changes and `v2.x` breaking changes are explicit
- Add `schema_version` and `engine_version` metadata to the bundle contract
- Introduce `bundle_manifest.json` as the canonical bundle entry point for UI and Python loaders
- Make bundle consumers fail clearly on unsupported major schema versions

## Milestone 14

Status: planned

- Add baseline-vs-candidate comparison views on top of `EpisodeResult`, events, replay, and decision traces
- Surface per-metric score deltas, victory-condition deltas, and objective/loss deltas in the benchmark viewer
- Add machine-readable comparison summaries to the Python/headless path
- Make regression failures easier to diagnose by showing whether the delta came from score, event ordering, or route behavior

## Milestone 15

Status: planned

- Replace remaining debug-staged baseline helpers with naturally reproducible authored episodes where feasible
- Expand the curriculum so each core benchmark tag has at least one stable authored episode
- Define intended behavior and expected score bands for benchmark baselines
- Keep authored benchmark content stable under deterministic regression coverage

## Milestone 16

Status: first pass done

- Add a frozen-input real-map import path that reads local road/building data without online fetching
- Compile those inputs into a deterministic `Compiled Map JSON` artifact with anchors, metadata, and layered rows
- Import that compiled JSON back into a standard `MapDefinition` so scenarios and episodes can consume it without special cases
- Lock a formal default scale of `20m` per cell while keeping `cell_size = 64` as a render-space concern

## Milestone 17

Status: first pass done

- Switch battlefield map rendering from direct `_draw()` tile painting to `TileMapLayer`-based `GroundLayer` and `FeatureLayer`
- Keep `MapDefinition` as the only authoritative source for routing, LOS, building occupancy, and benchmark evaluation
- Make imported maps load through normal `ScenarioDefinition` content paths instead of debug-only viewers
- Add deterministic validation for the sample frozen-input import and an imported-map integration scenario

## Milestone 18

Status: in progress, first elevation slice landed

- Extend the real-map compiler to ingest elevation, woods, and other land-cover/occlusion inputs
- The first slice is now in place: a frozen elevation grid can compile thresholded cells into `hill` ground that already affects movement and visibility through the existing terrain systems
- Map those new sources into richer `ground_rows`, `feature_rows`, and metadata without breaking the compiled-map contract
- Preserve deterministic import output so generated maps remain benchmark-safe artifacts
- Improve TileMapLayer visuals so imported maps remain readable as terrain complexity increases

## Milestone 7-10 Structure Notes

- Keep the tactical unit granularity at squad / vehicle-element scale; do not split down to single soldiers.
- Model the map as `ground layer + feature layer` so roads, woods, hills, walls, and buildings can combine without overloading one tile type.
- Keep `UnitState` as the authoritative combat element, but extend it with:
  - `mobility_class`
  - `occupancy_state`
  - `occupied_cell`
  - `path_cells`
  - `path_reason`
  - `effective_vision_range`
- Treat terrain visibility as a separate concern from movement:
  - `TerrainVisibilityHelper` handles line sampling and concealment accumulation.
  - `VisibilitySystem` converts that into gameplay-facing visibility results and explanation strings.
- Treat building occupancy as its own system so entering, claiming, releasing, and rejecting garrisons does not get buried inside generic movement logic.
- Treat routing as a dedicated planner concern; movement should only follow a planned path, not decide where to go on the fly.

## Milestone 16-18 Structure Notes

- Real-map inputs remain frozen local artifacts; reproducibility takes precedence over convenient online fetching.
- The import chain is `frozen input -> preprocess -> rasterize -> Compiled Map JSON -> MapDefinition -> ScenarioDefinition/EpisodeSpec`.
- `Compiled Map JSON` is the external/import contract; `MapDefinition` is still the in-engine authority.
- `TileMapLayer` is now the default runtime renderer for maps, but it must remain a pure presentation layer downstream of `MapDefinition`.
- The first import batch began with `roads + buildings`; it now includes an initial elevation-to-hill slice, and further terrain enrichment should extend the contract rather than replace it.
