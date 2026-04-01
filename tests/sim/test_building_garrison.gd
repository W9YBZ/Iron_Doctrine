extends "res://tests/test_case.gd"

const SimRunner = preload("res://src/sim/core/sim_runner.gd")
const TerrainDatabase = preload("res://src/sim/data/terrain_database.gd")
const CommandSpec = preload("res://src/sim/model/command_spec.gd")


func run() -> void:
	var runner := SimRunner.new()
	runner.load_default_scenario()

	var terrain_database := TerrainDatabase.new()
	var state = runner.battle_state
	var building_cell := Vector2i(10, 4)
	var building_position := terrain_database.cell_to_world(building_cell, state.cell_size)

	var infantry = state.get_unit("blue_inf_1")
	infantry.position = building_position
	infantry.target_position = building_position
	runner.issue_command(CommandSpec.occupy_position("blue_inf_1", building_position, 99, "player"))
	runner.step_ticks(1)
	expect_eq(infantry.occupancy_state, "entering_building", "foot units should spend a tick entering a building before becoming garrisoned")
	expect_true(_has_event(state.events, "unit_entering_building"), "building occupancy should emit an entering event")
	runner.step_ticks(1)

	expect_eq(infantry.occupancy_state, "garrisoned", "foot units should be able to occupy building cells")
	expect_eq(state.get_garrison_occupant(building_cell), "blue_inf_1", "building occupancy should claim the garrison slot")
	infantry.doctrine = null

	var second_infantry = state.get_unit("blue_inf_2")
	second_infantry.position = terrain_database.cell_to_world(Vector2i(9, 4), state.cell_size)
	second_infantry.target_position = second_infantry.position
	second_infantry.doctrine = null
	runner.issue_command(CommandSpec.occupy_position("blue_inf_2", building_position, 99, "player"))
	runner.step_ticks(1)
	runner.step_ticks(1)

	expect_eq(second_infantry.occupancy_state, "field", "a full building should reject another infantry unit")
	expect_eq(state.get_garrison_occupant(building_cell), "blue_inf_1", "the original infantry unit should keep the building slot")
	expect_true(
		_has_denied_event(state.events, "blue_inf_2", "building_full")
		or _has_path_failure_event(state.events, "blue_inf_2", "goal_blocked"),
		"rejected building entry should fail either at the path layer or at the doorway"
	)

	var tank = state.get_unit("blue_tank_1")
	tank.position = terrain_database.cell_to_world(Vector2i(9, 5), state.cell_size)
	tank.target_position = tank.position
	tank.doctrine = null
	runner.issue_command(CommandSpec.occupy_position("blue_tank_1", building_position, 99, "player"))
	runner.step_ticks(1)

	expect_eq(tank.occupancy_state, "field", "vehicles should not be able to garrison buildings")
	expect_true(_has_path_failure_event(state.events, "blue_tank_1", "goal_blocked"), "vehicle building occupation attempts should fail through the path planner")


func _has_event(events: Array[Dictionary], event_type: String) -> bool:
	for event in events:
		if str(event.get("type", "")) == event_type:
			return true
	return false


func _has_denied_event(events: Array[Dictionary], unit_id: String, reason: String) -> bool:
	for event in events:
		if str(event.get("type", "")) != "building_entry_denied":
			continue
		var payload: Dictionary = event.get("payload", {})
		if str(payload.get("unit_id", "")) == unit_id and str(payload.get("reason", "")) == reason:
			return true
	return false


func _has_path_failure_event(events: Array[Dictionary], unit_id: String, reason: String) -> bool:
	for event in events:
		if str(event.get("type", "")) != "path_planned":
			continue
		var payload: Dictionary = event.get("payload", {})
		if str(payload.get("unit_id", "")) == unit_id and str(payload.get("reason", "")) == reason:
			return true
	return false
