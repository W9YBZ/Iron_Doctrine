extends "res://tests/test_case.gd"

const SimRunner = preload("res://src/sim/core/sim_runner.gd")
const CommandSpec = preload("res://src/sim/model/command_spec.gd")


func run() -> void:
	var runner := SimRunner.new()
	runner.load_default_scenario()
	_stage_contact_demo(runner)

	runner.issue_command(CommandSpec.move_to("blue_inf_1", Vector2(768, 704), 90, "player"))
	runner.issue_command(CommandSpec.occupy_position("blue_inf_2", Vector2(896, 640), 95, "player"))
	runner.issue_command(CommandSpec.move_to("blue_tank_1", Vector2(848, 736), 90, "player"))
	runner.issue_command(CommandSpec.move_to("blue_recon_1", Vector2(928, 544), 90, "player"))
	runner.step_ticks(12)
	runner.issue_command(CommandSpec.engage_target("blue_tank_1", "red_inf_1", 99, "player"))
	runner.step_ticks(12)
	runner.issue_command(CommandSpec.engage_target("blue_recon_1", "red_inf_1", 99, "player"))
	runner.step_ticks(36)

	var state = runner.battle_state
	expect_true(_has_event(state.events, "enemy_spotted"), "contact demo should produce a spotting event")
	expect_true(_has_event(state.events, "unit_hit"), "contact demo should produce a combat hit event")
	expect_true(state.replay_frames.size() >= 8, "contact demo should emit replay snapshots")
	expect_true(_replay_contains_event(runner.export_replay(), "unit_hit"), "replay export should retain combat events")


func _stage_contact_demo(runner: SimRunner) -> void:
	var tank = runner.battle_state.get_unit("blue_tank_1")
	if tank != null:
		tank.position = Vector2(760, 760)
		tank.target_position = tank.position

	var recon = runner.battle_state.get_unit("blue_recon_1")
	if recon != null:
		recon.position = Vector2(860, 560)
		recon.target_position = recon.position


func _has_event(events: Array[Dictionary], event_type: String) -> bool:
	for event in events:
		if str(event.get("type", "")) == event_type:
			return true
	return false


func _replay_contains_event(replay_frames: Array[Dictionary], event_type: String) -> bool:
	for frame in replay_frames:
		for event in frame.get("visible_events", []):
			if str(event.get("type", "")) == event_type:
				return true
	return false
