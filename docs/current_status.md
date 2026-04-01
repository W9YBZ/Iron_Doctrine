# Current Status

## Snapshot

- Project state: terrain/combat foundations are in place, the benchmark/sandbox pivot is live, and the first real-map import pipeline is now working end to end.
- Benchmark scope: a curriculum suite of episode specs now sits on top of the existing authored scenarios.
- Engine/runtime: Godot `4.6.1` with a headless-first SSH workflow.
- Formal map scale: imported maps now use `20m` per cell, with `64` Godot units reserved as a render-space cell size.
- Validation entry point: `make check`.
- Latest automated report: `21 passed / 0 failed` across `8 integration` and `13 sim` tests.

## What Works Now

- The battlefield loads terrain, objectives, and blue/red force deployments from `data/scenarios/village_assault_01.tres`.
- The sim can now also load layered-map content from `data/scenarios/crossroads_contact_01.tres`.
- The sim can now also load `data/scenarios/real_map_crossroads_01.tres`, which is generated from frozen local road/building input through the offline compiler path.
- The offline compiler can now also consume a frozen elevation grid and compile cells above a manifest threshold into `hill` ground for movement and visibility.
- Blue units can be selected and given `move`, `hold`, `attack`, `withdraw`, and `occupy` commands.
- Player commands, doctrine commands, and external/API commands flow through the same `CommandSpec` pipeline.
- LOS, detection, combat, simplified damage, suppression, and objective movement all run in the 10 Hz simulation loop.
- Layered terrain now separates ground and feature data, so hills, roads, woods, walls, and buildings affect movement and sight differently.
- Battlefield map rendering now uses `TileMapLayer`-backed ground/feature layers generated from `MapDefinition` instead of drawing terrain tiles directly in `_draw()`.
- Foot units can garrison building cells; vehicles are blocked from entering them.
- Wheeled units now bias toward roads through the path planner instead of approximating road speed with straight-line movement.
- The main HUD and inspector panels now translate path and sight reasons into readable cues such as road-priority routing, hard LOS blocks, and soft concealment.
- Generic units now carry role-specific weapon loadouts and armor profiles, so combat is driven by mounted weapons instead of a single flat damage stat.
- Doctrine objective occupation can now fall back to the nearest authored objective and snap foot units toward nearby garrisonable buildings.
- Doctrine rules can issue commands and recent doctrine decisions are visible in debug-facing UI panels.
- Replay snapshots, recent events, and recent issued commands are exposed in the debug UI and through the local API bridge.
- A local Python SDK can observe the sim, issue commands, step time, inspect replay/events, load benchmark episodes, run baselines, evaluate scores, and export bundles.
- A benchmark runner panel can now load episodes, run command/doctrine baselines, evaluate the current run, export a result bundle, reload the latest exported bundle summary, and explain weighted score drivers, condition summaries, objective control, and main score drags.
- Benchmark episodes now exist as first-class resources with tags, victory conditions, score weights, and baseline tracks.
- The current command-track curriculum suite now resolves to reproducible `success` outcomes across all authored episodes instead of mixing in benchmark timeouts.
- A frozen-input import manifest plus compiled-map JSON contract now exist for real-map ingestion, and repeated import runs are compared against committed expected output for determinism.
- The sample imported map now includes an elevation-derived hill patch, so real-map compilation is no longer limited to flat roads/buildings only.

## Current Validation

- `make headless-check`: boots the project in headless mode and fails on script/runtime errors.
- `make test`: runs the lightweight GDScript test suite.
- `make test-report`: prints the latest per-suite result summary from `.logs/test_results.json`.
- `make python-sdk-check`: compiles the SDK and runs a headless smoke test through the local bridge.
- `make python-sdk-demo`: runs the example Python bot.
- `make python-sdk-benchmark-demo`: runs the curriculum suite command baselines.
- `make real-map-import-check`: replays the frozen import pipeline and verifies the compiled JSON output against the committed sample.
- `make check`: runs the current full validation stack.
- The latest `test_results.json` currently reports `21 passed / 0 failed`.

## Automated Coverage

- `tests/sim`: command queue sorting, doctrine rule evaluation, manual-control release, observation snapshots, nearest-objective helpers, terrain visibility, building garrison rules, road path bias, weapon-resource loading, weapon-selection logic, benchmark episode catalog coverage, and benchmark text-formatting coverage.
- `tests/integration`: village progression, contact/engagement flow, comms-loss fallback, replay determinism, authored crossroads behavior, imported real-map crossroads behavior, benchmark contract export/load coverage, and curriculum command-baseline regression coverage.

## Debug / Demo Assets

- Offline storyboard exports exist under `.logs/capture/sequence/`.
- Annotated storyboard sheets and ingame-style snapshots exist under `.logs/capture/`.
- The Python demo bot lives at `tools/python_sdk/examples/probe_and_push.py`.
- The curriculum baseline runner lives at `tools/python_sdk/examples/run_curriculum_suite.py`.
- An `Arena Track v0` plan plus dry-run scaffold now exists under `docs/arena_track_v0.md` and `tools/python_sdk/training/run_doctrine_arena.py`.
- The sample frozen-input manifest lives at `data/import_manifests/real_map_crossroads_01.json`, with compiled output under `data/compiled_maps/`.

## Known Gaps

- The benchmark curriculum still reuses only a small number of underlying authored scenarios.
- GUI/editor validation still depends on opening the project in a desktop session.
- Bundle loading currently focuses on replay/score/event summaries rather than full map-state scrubbing or side-by-side run comparison.
- Some benchmark baselines still use debug-only staging helpers to guarantee repeatable contact in headless mode.
- The real-map compiler currently supports `roads + buildings + optional elevation-to-hill`; woods and broader land-cover enrichment are not yet in the import path.
- The project still uses a lightweight custom test runner rather than a full Godot-native test plugin.

## Recommended Next Push

- Add `Milestone 13` contract hardening so bundle export gains `bundle_manifest.json`, `schema_version`, and `engine_version`.
- Push `Milestone 18` terrain enrichment beyond the new elevation slice into woods, concealment sources, and richer land-cover.
- Replace the remaining debug-staged benchmark baselines with naturally reproducible authored curriculum episodes.
- Add a side-by-side bundle comparison viewer for baseline vs candidate analysis.
