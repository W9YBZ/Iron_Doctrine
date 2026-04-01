# Test Scaffold

The project currently uses a lightweight headless GDScript runner in `tools/debug/run_tests.gd`.

Latest summary from `.logs/test_results.json`:

1. `20 passed / 0 failed`
2. `integration: 7 / 7`
3. `sim: 13 / 13`

Coverage today:

1. `tests/sim`: command queue, doctrine rules, manual-control release, observation snapshots, objective commands, terrain-aware visibility, building garrison rules, road-biased path planning, weapon-resource loading, weapon-selection logic, benchmark episode catalog coverage, and benchmark text formatting.
2. `tests/integration`: village progression, contact/engagement flow, comms-loss doctrine fallback, replay determinism, the authored crossroads scenario for building/road behavior, benchmark contract export/load coverage, and curriculum command-baseline regression coverage.

Recommended next step:

1. Keep these tests as the fast smoke/integration layer.
2. Optionally add a Godot-native plugin runner such as GUT or WAT for richer editor-facing assertions.
3. Grow `tests/integration` alongside new scenarios, bundle comparison coverage, replay acceptance criteria, and more terrain-specific edge cases.
