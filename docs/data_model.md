# Data Model Notes

## Core runtime types

- `UnitState`: authoritative state for a squad or vehicle element
- `SquadState`: grouping and ownership metadata for command targeting
- `CommandSpec`: normalized command object shared by player, doctrine, and future API sources
- `ObservationSnapshot`: filtered information returned to a team or external client
- `ReplayFrame`: periodic snapshot used for deterministic replay analysis

## Static content

- `UnitBlueprint`: unit stat template loaded from `data/units`, now including composition fields, armor profile, suppression resistance, and mounted weapon loadout
- `WeaponBlueprint`: reusable weapon stat template loaded from `data/weapons`
- `MapDefinition`: layered ground/feature map resource loaded from `data/maps`, now including `meters_per_cell` and `source_metadata`
- `ScenarioDefinition`: scenario wrapper that points at a map resource, objectives, and unit placements
- `DoctrineAsset`: reusable rule set loaded from `data/doctrines`

## Import pipeline types

- `Import Manifest`: offline configuration for a frozen real-map ingest job, including input paths, AOI bounds, scale, and output targets
- `Compiled Map JSON`: deterministic intermediate artifact between the external importer and the Godot-side `MapDefinition` importer
- `source_metadata`: provenance dictionary stored on imported maps so runtime content can be traced back to frozen local inputs without the sim depending on those raw files

## Benchmark content

- `EpisodeSpec`: benchmark task wrapper above `ScenarioDefinition`, including tags, seed, time limit, victory conditions, score weights, and baseline tracks
- `EpisodeResult`: canonical benchmark output shape shared by headless export and Godot UI
- `BenchmarkBundleIO`: exporter/loader for `episode_spec.json`, `result.json`, `events.json`, `replay.json`, `decisions.json`, and optional `observation_trace.json`

## Combat data split

- `UnitBlueprint` owns unit-level properties such as `element_kind`, `element_count`, `health_per_element`, derived `max_health`, `move_speed`, `vision_range`, `mobility_class`, `armor_profile`, and `weapon_loadout`.
- `WeaponBlueprint` owns firepower properties such as `effective_range`, `damage`, `suppression_damage`, `penetration_mm`, `reload_time_sec`, and `preferred_target_type`.
- `UnitState` keeps the resolved composition, a runtime copy of the weapon loadout with per-mount ammo, the currently selected weapon, and summary data exposed through observations/debug UI.

## Separation rule

- `src/sim` owns authoritative rules and state transitions.
- `scenes` owns view composition and interaction nodes.
- `data` owns content resources and should not contain game logic.
- `tools/import` owns the offline real-map compiler path, but it must emit deterministic artifacts that resolve back into `MapDefinition` instead of introducing a second runtime map contract.
- `TileMapLayer` is now the preferred runtime map display path, but it is strictly downstream of `MapDefinition` and must never become the authoritative gameplay source.
- `tools/python_sdk` owns external benchmark/sandbox access, but it must stay downstream of the in-engine contract instead of defining a separate one.
