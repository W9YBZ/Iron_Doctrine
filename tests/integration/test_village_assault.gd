extends "res://tests/test_case.gd"

const SimRunner = preload("res://src/sim/core/sim_runner.gd")


func run() -> void:
	var runner := SimRunner.new()
	runner.load_default_scenario()
	var initial_positions: Dictionary = {}
	for unit in runner.battle_state.get_units_for_team("blue"):
		initial_positions[unit.unit_id] = unit.position

	runner.step_ticks(60)

	var state := runner.battle_state
	expect_eq(state.scenario_id, "village_assault_01", "default scenario should load village_assault_01")
	expect_true(state.replay_frames.size() >= 8, "replay system should capture multiple snapshots during the scenario")
	expect_true(state.decision_log.size() >= 4, "scenario should record multiple doctrine decisions")
	expect_true(_has_event(state.events, "command_started"), "scenario should start commands through the command system")
	expect_true(_has_event(state.events, "command_completed"), "scenario should complete at least one queued command")
	expect_true(_blue_units_have_advanced(state, initial_positions), "blue force should advance away from initial deployment")
	expect_true(_blue_force_has_objective_targets(state), "blue doctrines should steer units toward scenario objectives")


func _has_event(events: Array[Dictionary], event_type: String) -> bool:
	for event in events:
		if str(event.get("type", "")) == event_type:
			return true
	return false


func _blue_units_have_advanced(state, initial_positions: Dictionary) -> bool:
	var moved_units := 0
	for unit in state.get_units_for_team("blue"):
		var initial_position: Vector2 = initial_positions.get(unit.unit_id, unit.position)
		if unit.position.distance_to(initial_position) >= 48.0:
			moved_units += 1
	return moved_units >= 2


func _blue_force_has_objective_targets(state) -> bool:
	var village_center: Vector2 = state.objective_points.get("village_center", Vector2.ZERO)
	var ridge_alpha: Vector2 = state.objective_points.get("ridge_alpha", Vector2.ZERO)
	var has_village_push := false
	var has_ridge_probe := false
	for unit in state.get_units_for_team("blue"):
		if unit.target_position.distance_to(village_center) <= 4.0:
			has_village_push = true
		if unit.target_position.distance_to(ridge_alpha) <= 4.0:
			has_ridge_probe = true
	return has_village_push and has_ridge_probe
