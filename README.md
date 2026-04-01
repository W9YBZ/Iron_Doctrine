# Iron Doctrine

Iron Doctrine is a Godot 4 AI-native tactical benchmark/sandbox prototype focused on programmable doctrine, partial information, replayable decision traces, and reproducible scenario episodes.

## Current bootstrap scope

- Godot 4.x project scaffold with a layered `sim / presentation / data` structure
- 2D top-down battlefield prototype
- 10 Hz simulation loop separated from frame rendering
- Shared command pipeline for player input, doctrine automation, and future external APIs
- Layered authored map data, garrisonable buildings, mobility-aware routing, and starter scenario/doctrine resources
- A deterministic real-map import pipeline that compiles frozen local road/building data, plus an optional frozen elevation grid, into authority `MapDefinition` resources at `20m` per cell
- Runtime map rendering now driven by `TileMapLayer` ground/feature layers while `MapDefinition` remains the only authoritative sim input
- A separate weapon-resource layer that lets generic units carry role-specific weapons and ammo pools
- A benchmark layer built around `EpisodeSpec`, `EpisodeResult`, curriculum episodes, result bundles, and baseline tracks

## Current status

- Milestones `0-4` are functionally in place: battlefield loading, commands, LOS/detection/combat, doctrine evaluation, and debug-facing UI readability
- Milestone `5` has practical verification coverage: replay snapshots, deterministic smoke checks, integration tests, and `make check`
- Milestone `6` is minimally usable: the local headless API bridge and Python SDK can now observe, issue commands, step the sim, inspect replay data, and run a demo bot
- Milestones `7-9` now have working foundations: layered maps, terrain-aware visibility, building garrisons, and road-biased pathfinding are live in the prototype
- Milestones `16-17` now have a first pass in place: frozen real-map input can be rasterized into compiled JSON, imported as `MapDefinition`, and rendered through `TileMapLayer`
- The project is now pivoting toward an AI-native benchmark/sandbox workflow with episode metadata, scoring, result bundles, and a benchmark runner panel
- The benchmark runner now explains weighted score drivers, victory conditions, objective control, and loss summaries instead of only printing a raw total
- A concise project snapshot now lives in `docs/current_status.md`

## Core docs

- `docs/current_status.md`: where the project stands right now
- `docs/core_loop.md`: the intended prototype loop
- `docs/data_model.md`: core runtime/data boundaries
- `docs/benchmark_contract.md`: the benchmark episode/result/bundle contract
- `docs/milestone_plan.md`: milestone targets and completion notes
- `docs/arena_track_v0.md`: executable plan for the first doctrine self-play arena lane
- `系统设计文档 v1.0.md`: current implementation-oriented Chinese system design snapshot

## Open the project

1. Install a stable Godot 4.x release on this machine.
2. Open `/home/yuhui/Games/Iron_Doctrine/project.godot`.
3. Run the `main.tscn` scene or the whole project.

## Quick commands

- `make version` shows which Godot binary will be used.
- `make check` runs the current full validation suite: Python SDK compile, headless smoke test, and GDScript tests.
- `make headless-check` runs a headless smoke test and fails on `SCRIPT ERROR` or `ERROR:` output.
- `make headless-verbose` runs the same smoke test with verbose Godot stdout.
- `make headless-log` prints the most recent headless log.
- `make python-sdk-check` verifies the Python SDK scaffold still compiles.
- `make python-sdk-demo` runs the example Python bot against the headless bridge.
- `make python-sdk-benchmark-demo` runs the curriculum-suite command baselines and prints scores.
- `make arena-track-dry-run` validates the Arena Track v0 config scaffold and prints the planned league shape.
- `make arena-track-smoke` runs a tiny live Arena Track v0 league and writes leaderboards plus hall-of-fame artifacts.
- `make arena-track-mirror-dry-run` validates a fully mirrored arena config where blue/red use mirrored doctrine templates and matching search spaces.
- `make arena-track-mirror-smoke` runs a tiny live fully mirrored arena league for symmetry checks.
- `make arena-match-export-smoke` reruns the smoke arena and exports `match_001` as frames, storyboard, and GIF under `.logs/training/arena_track_smoke/media/`.
- `make real-map-import-check` reruns the frozen real-map import verification and compares the generated compiled map to the committed expected output.
- `make real-map-import-sample` regenerates the sample imported map resources from the committed manifest.
- `make test` runs the lightweight GDScript test runner in headless mode.
- `make test-report` prints the latest per-suite test summary from `.logs/test_results.json`.
- Override the binary when needed: `GODOT_BIN=/path/to/godot4 make headless-check`

## What is implemented right now

- Project skeleton, docs, and repeatable headless toolchain
- Two authored prototype scenarios, `village_assault_01` and `crossroads_contact_01`, with terrain, objectives, unit selection, move / hold / attack / withdraw / occupy, and doctrine-driven automation
- A first imported real-map scenario, `real_map_crossroads_01`, generated from frozen local road/building data through the offline compiler pipeline
- Simulation systems for movement, terrain-aware visibility, detection, combat, suppression, command resolution, doctrine issuing, replay snapshots, and recent-event tracing
- Unit blueprints that now carry armor/suppression traits plus mounted weapon loadouts inspired by the docs reference screenshots
- Layered map parsing for ground/features, foot-only building garrisons, and mobility-aware path planning that makes roads matter to vehicles
- `MapDefinition` now carries a formal `meters_per_cell` scale and source metadata so imported maps can stay reproducible without letting display layers become the source of truth
- Battlefield map rendering now comes from generated `GroundLayer` and `FeatureLayer` `TileMapLayer` nodes instead of direct `_draw()` terrain painting
- HUD and inspector panels that now explain sight-loss reasons, route-selection reasons, and per-unit armor/weapon stats in more human-readable terms
- Doctrine objective occupation that can fall back to the nearest authored objective and prefer nearby building cells for foot units
- Battlefield and UI scaffolding with HUD, doctrine panel, replay/debug panel, event log, visible-contact overlays, and combat highlight overlays
- A benchmark runner panel that can load episodes, run command/doctrine baselines, evaluate the current state, export result bundles, reload the latest bundle summary, and explain why a run scored the way it did
- Local headless bridges plus a Python SDK that now supports episode loading, baseline execution, scoring, bundle export, replay/event inspection, doctrine changes, and demo scripts
- The current command-track curriculum baselines now complete as reproducible `success` cases instead of timing out, which makes the suite a more useful benchmark sanity check

## Known limitations

- This repo is currently validated in a headless SSH workflow; GUI editor validation still depends on opening the project in a desktop session
- The prototype still favors architecture clarity over scenario and content depth
- The new terrain/building/pathing rules still need richer UI explanation and more authored scenarios to feel fully player-facing
- The real-map compiler now handles `roads + buildings + optional elevation-to-hill` and still needs woods, richer land-cover, and finer terrain enrichment
- Bundle inspection is now readable, but side-by-side run comparison and full map-state scrubbing are still missing
- Some benchmark baselines still use debug-only staging helpers to guarantee repeatable contact while the authored curriculum suite is still small


# Training usage
固定 tmux 会话名：

- `iron-train`

查看当前会话：

```bash
tmux ls
```

重新连回自动采样会话：

```bash
tmux attach -t iron-train
```

从当前 tmux 暂时退出但不结束程序：

1. 按 `Ctrl+b`
2. 再按 `d`
