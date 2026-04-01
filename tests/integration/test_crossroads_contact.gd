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
	var building_position := terrain_database.cell_to_world(Vector2i(4, 5), state.cell_size)
	var recon_goal := terrain_database.cell_to_world(Vector2i(15, 1), state.cell_size)
	var initial_recon_position: Vector2 = state.get_unit("blue_recon_1").position

	runner.issue_command(CommandSpec.occupy_position("blue_inf_1", building_position, 97, "player"))
	runner.issue_command(CommandSpec.move_to("blue_recon_1", recon_goal, 96, "player"))

	runner.step_ticks(1)
	expect_true(_has_path_event(state.events, "blue_recon_1", "road_priority"), "crossroads scenario should plan a road-priority route for wheeled recon")

	var infantry = state.get_unit("blue_inf_1")
	var recon = state.get_unit("blue_recon_1")
	var infantry_entered_building := false
	for _tick in range(40):
		runner.step_ticks(1)
		if infantry.occupancy_state == "garrisoned":
			infantry_entered_building = true
			break

	expect_eq(state.scenario_id, "crossroads_contact_01", "integration test should exercise the authored crossroads scenario")
	expect_true(infantry_entered_building, "blue infantry should be able to enter the warehouse block")
	expect_true(_has_event(state.events, "unit_garrisoned"), "crossroads scenario should emit a garrison event")
	expect_true(recon.position.distance_to(initial_recon_position) >= 32.0, "recon vehicle should make visible progress along the road network even if contact interrupts the move early")


func _has_event(events: Array[Dictionary], event_type: String) -> bool:
	for event in events:
		if str(event.get("type", "")) == event_type:
			return true
	return false


func _has_path_event(events: Array[Dictionary], unit_id: String, reason: String) -> bool:
	for event in events:
		if str(event.get("type", "")) != "path_planned":
			continue
		var payload: Dictionary = event.get("payload", {})
		if str(payload.get("unit_id", "")) == unit_id and str(payload.get("reason", "")) == reason:
			return true
	return false
