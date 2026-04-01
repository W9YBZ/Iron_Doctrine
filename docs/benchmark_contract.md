# Benchmark Contract

## Versioning discipline

- `v1.0 = implementation snapshot`
  - documents the currently implemented benchmark contract and artifact layout
- `v1.1 = additive update`
  - may add fields, files, or metadata without invalidating existing loaders and bundles
- `v2.0 = contract-breaking change`
  - required when `EpisodeSpec`, `EpisodeResult`, bundle layout, replay shape, or score semantics change incompatibly

Breaking changes should be treated as benchmark contract changes, not just internal refactors.

## Official unit

- Official benchmark unit: `EpisodeSpec`
- Each episode fixes:
  - `scenario_path`
  - `seed`
  - `time_limit_ticks`
  - `task_tags`
  - `allowed_control_mode`
  - `victory_conditions`
  - `score_weights`
  - optional `initial_unit_overrides`
  - optional baseline command/doctrine setup

## Result shape

- Official result type: `EpisodeResult`
- Every result includes:
  - `episode_id`
  - `scenario_id`
  - `agent_id`
  - `track_type`
  - `outcome`
  - `score_total`
  - `score_breakdown`
  - `sim_time`
  - `tick_count`
  - `time_limit_ticks`
  - `unit_losses`
  - `objective_status`
  - `victory_condition_results`
  - `command_count`
  - `decision_count`
  - `event_count`
  - `event_log_ref / replay_ref / decision_trace_ref`
  - optional `observation_trace_ref`

## Scoring

- `score_total` is a linear weighted average over the current score metrics.
- Current score metrics are:
  - `mission_success`
  - `objective_control`
  - `friendly_survival`
  - `enemy_neutralization`
  - `time_efficiency`
  - `command_discipline`
  - `doctrine_stability`
- The benchmark viewer now explains:
  - per-metric contribution
  - the biggest score drags
  - victory-condition pass/fail state
  - objective and loss summaries

## Tracks

- `command`: high-level API commands such as `move / hold / engage / withdraw / occupy`
- `doctrine`: authored or programmatically assigned doctrine policies with minimal external intervention

## Bundle layout

Current `v1.0` implementation exports:

- `episode_spec.json`
- `result.json`
- `events.json`
- `replay.json`
- `decisions.json`
- optional `observation_trace.json`

Recommended next additive contract hardening:

- add `bundle_manifest.json` as the canonical entry point
- include `schema_version`
- include `engine_version`
- let `bundle_manifest.json` enumerate artifact paths and types so UI and Python loaders can check compatibility before reading the rest of the bundle

## Current baseline workflow

1. Load an episode.
2. Run either the command or doctrine baseline.
3. Evaluate the current state into an `EpisodeResult`.
4. Export a result bundle.
5. Load the latest exported bundle back into the UI for score/explanation inspection.

## Map import compatibility

- Real-map ingestion is intentionally downstream of the benchmark contract.
- Frozen local road/building inputs compile into `MapDefinition`, then flow into `ScenarioDefinition` and `EpisodeSpec` exactly like authored maps.
- This means the benchmark bundle/result schema does not need to branch for imported maps; reproducibility still depends on the final compiled map artifact, not on online map fetching.
