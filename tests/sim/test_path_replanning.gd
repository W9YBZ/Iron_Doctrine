extends "res://tests/test_case.gd"

const SimRunner = preload("res://src/sim/core/sim_runner.gd")
const TerrainDatabase = preload("res://src/sim/data/terrain_database.gd")
const CommandSpec = preload("res://src/sim/model/command_spec.gd")

const SCENARIO_PATH := "res://data/scenarios/crossroads_contact_01.tres"


func run() -> void:
	var runner := SimRunner.new()
	runner.load_scenario(SCENARIO_PATH)

	var terrain_database := TerrainDatabase.new()
	var state = runner.battle_state
	var unit = state.get_unit("blue_recon_1")
	var goal := terrain_database.cell_to_world(Vector2i(15, 1), state.cell_size)

	runner.issue_command(CommandSpec.move_to(unit.unit_id, goal, 96, "player"))
	runner.step_ticks(1)

	unit.position = terrain_database.cell_to_world(Vector2i(2, 8), state.cell_size)
	runner.step_ticks(1)

	expect_true(_has_replan_event(state.events, unit.unit_id, "off_path"), "movement should replan when a unit drifts off its cached route")
	expect_eq(str(unit.path_summary.get("replan_reason", "")), "off_path", "unit path summaries should retain the last replan reason")


func _has_replan_event(events: Array[Dictionary], unit_id: String, replan_reason: String) -> bool:
	for event in events:
		if str(event.get("type", "")) != "path_planned":
			continue
		var payload: Dictionary = event.get("payload", {})
		if str(payload.get("unit_id", "")) != unit_id:
			continue
		if str(payload.get("replan_reason", "")) == replan_reason:
			return true
	return false
