extends "res://tests/test_case.gd"

const SimRunner = preload("res://src/sim/core/sim_runner.gd")
const CommandSpec = preload("res://src/sim/model/command_spec.gd")


func run() -> void:
	var first_signature := _run_signature()
	var second_signature := _run_signature()

	expect_eq(
		JSON.stringify(first_signature),
		JSON.stringify(second_signature),
		"identical scripted runs should produce deterministic replay signatures"
	)
	expect_true(first_signature.get("combat_event_count", 0) >= 1, "determinism check should exercise a real combat exchange")


func _run_signature() -> Dictionary:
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
	runner.step_ticks(48)

	var state = runner.battle_state
	return {
		"units": _unit_summary(state.all_units()),
		"events": _event_summary(state.events),
		"commands": _command_summary(state.issued_commands),
		"decisions": _decision_summary(state.decision_log),
		"replay": _replay_summary(runner.export_replay()),
		"combat_event_count": _count_events(state.events, "unit_hit"),
	}


func _stage_contact_demo(runner: SimRunner) -> void:
	var tank = runner.battle_state.get_unit("blue_tank_1")
	if tank != null:
		tank.position = Vector2(760, 760)
		tank.target_position = tank.position

	var recon = runner.battle_state.get_unit("blue_recon_1")
	if recon != null:
		recon.position = Vector2(860, 560)
		recon.target_position = recon.position


func _unit_summary(units: Array) -> Array[Dictionary]:
	var summaries: Array[Dictionary] = []
	for unit in units:
		summaries.append({
			"unit_id": unit.unit_id,
			"position": [snappedf(unit.position.x, 0.1), snappedf(unit.position.y, 0.1)],
			"health": snappedf(unit.health, 0.1),
			"suppression": snappedf(unit.suppression, 0.1),
			"task": unit.current_task,
			"active_command": unit.active_command.command_type if unit.active_command != null else "none",
		})
	summaries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("unit_id", "")) < str(b.get("unit_id", ""))
	)
	return summaries


func _event_summary(events: Array[Dictionary]) -> Array[Dictionary]:
	var summaries: Array[Dictionary] = []
	for event in events:
		var payload: Dictionary = event.get("payload", {})
		summaries.append({
			"time": snappedf(float(event.get("time", 0.0)), 0.1),
			"type": str(event.get("type", "")),
			"unit_id": str(payload.get("unit_id", "")),
			"attacker_id": str(payload.get("attacker_id", "")),
			"target_id": str(payload.get("target_id", "")),
			"spotter_id": str(payload.get("spotter_id", "")),
			"enemy_id": str(payload.get("enemy_id", "")),
			"command_type": str(payload.get("command_type", "")),
			"damage": snappedf(float(payload.get("damage", 0.0)), 0.1),
		})
	return summaries


func _command_summary(commands: Array[Dictionary]) -> Array[Dictionary]:
	var summaries: Array[Dictionary] = []
	for entry in commands:
		var command: Dictionary = entry.get("command", {})
		summaries.append({
			"time": snappedf(float(entry.get("time", 0.0)), 0.1),
			"unit_id": str(command.get("unit_id", "")),
			"command_type": str(command.get("command_type", "")),
			"issuer": str(command.get("issuer", "")),
			"target_unit_id": str(command.get("target_unit_id", "")),
			"target_position": [
				snappedf(float(command.get("target_position", Vector2.ZERO).x), 0.1),
				snappedf(float(command.get("target_position", Vector2.ZERO).y), 0.1),
			],
			"command_id": str(command.get("command_id", "")),
		})
	return summaries


func _decision_summary(decisions: Array[Dictionary]) -> Array[Dictionary]:
	var summaries: Array[Dictionary] = []
	for decision in decisions:
		var command: Dictionary = decision.get("command", {})
		summaries.append({
			"time": snappedf(float(decision.get("time", 0.0)), 0.1),
			"unit_id": str(decision.get("unit_id", "")),
			"rule_id": str(decision.get("rule_id", "")),
			"command_type": str(command.get("command_type", "")),
		})
	return summaries


func _replay_summary(frames: Array[Dictionary]) -> Array[Dictionary]:
	var summaries: Array[Dictionary] = []
	for frame in frames:
		var event_types: Array[String] = []
		for event in frame.get("visible_events", []):
			event_types.append(str(event.get("type", "")))
		summaries.append({
			"tick_index": int(frame.get("tick_index", 0)),
			"sim_time": snappedf(float(frame.get("sim_time", 0.0)), 0.1),
			"event_types": event_types,
			"command_count": frame.get("command_log", []).size(),
		})
	return summaries


func _count_events(events: Array[Dictionary], event_type: String) -> int:
	var count := 0
	for event in events:
		if str(event.get("type", "")) == event_type:
			count += 1
	return count
