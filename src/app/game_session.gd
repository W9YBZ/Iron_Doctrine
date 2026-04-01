class_name GameSession
extends RefCounted

const SimRunner = preload("res://src/sim/core/sim_runner.gd")
const BattleState = preload("res://src/sim/core/battle_state.gd")
const UnitState = preload("res://src/sim/model/unit_state.gd")
const CommandSpec = preload("res://src/sim/model/command_spec.gd")
const TerrainDatabase = preload("res://src/sim/data/terrain_database.gd")
const EpisodeSpec = preload("res://src/sim/data/episode_spec.gd")
const EpisodeDatabase = preload("res://src/sim/data/episode_database.gd")
const BenchmarkEvaluator = preload("res://src/sim/benchmark/benchmark_evaluator.gd")
const BenchmarkBundleIO = preload("res://src/sim/benchmark/benchmark_bundle_io.gd")
const EpisodeResult = preload("res://src/sim/benchmark/episode_result.gd")

signal scenario_loaded
signal selection_changed(selected_unit_id: String)
signal events_updated
signal benchmark_updated

var _sim_runner := SimRunner.new()
var _terrain_database := TerrainDatabase.new()
var _episode_database := EpisodeDatabase.new()
var _benchmark_evaluator := BenchmarkEvaluator.new()
var _benchmark_bundle_io := BenchmarkBundleIO.new()
var _current_episode: EpisodeSpec = null
var _current_episode_path: String = ""
var _last_episode_result: EpisodeResult = null
var _loaded_benchmark_bundle: Dictionary = {}
var _baseline_results: Dictionary = {}


func load_default_scenario() -> void:
	_current_episode = null
	_current_episode_path = ""
	_last_episode_result = null
	_loaded_benchmark_bundle.clear()
	_baseline_results.clear()
	_sim_runner.load_default_scenario()
	scenario_loaded.emit()
	events_updated.emit()
	benchmark_updated.emit()


func load_scenario(path: String) -> void:
	_current_episode = null
	_current_episode_path = ""
	_last_episode_result = null
	_loaded_benchmark_bundle.clear()
	_baseline_results.clear()
	_sim_runner.load_scenario(path)
	scenario_loaded.emit()
	events_updated.emit()
	benchmark_updated.emit()


func load_episode(path_or_id: String, seed_override: int = -1) -> bool:
	var episode := _episode_database.load_episode(path_or_id)
	if episode == null:
		return false
	_current_episode = episode
	_current_episode_path = path_or_id
	_last_episode_result = null
	_loaded_benchmark_bundle.clear()
	_baseline_results.clear()
	_sim_runner.load_episode(episode, seed_override)
	_apply_initial_unit_overrides(episode)
	scenario_loaded.emit()
	events_updated.emit()
	benchmark_updated.emit()
	return true


func step(delta_seconds: float) -> void:
	var previous_event_count := _sim_runner.battle_state.events.size()
	_sim_runner.step_frame(delta_seconds)
	if _sim_runner.battle_state.events.size() != previous_event_count:
		events_updated.emit()
		benchmark_updated.emit()


func step_ticks(tick_count: int) -> void:
	var previous_event_count := _sim_runner.battle_state.events.size()
	_sim_runner.step_ticks(tick_count)
	if _sim_runner.battle_state.events.size() != previous_event_count:
		events_updated.emit()
		benchmark_updated.emit()


func get_battle_state() -> BattleState:
	return _sim_runner.battle_state


func get_units() -> Array[UnitState]:
	return _sim_runner.battle_state.all_units()


func get_selected_unit() -> UnitState:
	var unit_id := _sim_runner.battle_state.selected_unit_id
	if unit_id.is_empty():
		return null
	return _sim_runner.battle_state.get_unit(unit_id)


func select_unit(unit_id: String) -> void:
	_sim_runner.battle_state.selected_unit_id = unit_id
	selection_changed.emit(unit_id)


func clear_selection() -> void:
	select_unit("")


func issue_move_command(unit_id: String, position: Vector2, priority: int = 80, issuer: String = "player") -> void:
	var command := CommandSpec.move_to(unit_id, position, priority, issuer)
	_sim_runner.issue_command(command)
	events_updated.emit()
	benchmark_updated.emit()


func issue_hold_command(unit_id: String, priority: int = 100, issuer: String = "player") -> void:
	var command := CommandSpec.hold_position(unit_id, priority, issuer)
	_sim_runner.issue_command(command)
	events_updated.emit()
	benchmark_updated.emit()


func issue_engage_command(unit_id: String, target_unit_id: String = "", priority: int = 90, issuer: String = "player") -> bool:
	var unit := _sim_runner.battle_state.get_unit(unit_id)
	if unit == null:
		return false

	var resolved_target_id := target_unit_id
	if resolved_target_id.is_empty():
		resolved_target_id = _find_closest_visible_enemy_id(unit)
	if resolved_target_id.is_empty():
		return false

	var command := CommandSpec.engage_target(unit_id, resolved_target_id, priority, issuer)
	_sim_runner.issue_command(command)
	events_updated.emit()
	benchmark_updated.emit()
	return true


func issue_withdraw_command(unit_id: String, priority: int = 95, issuer: String = "player") -> bool:
	var unit := _sim_runner.battle_state.get_unit(unit_id)
	if unit == null:
		return false

	var command := CommandSpec.withdraw(unit_id, _build_withdraw_position(unit), priority, issuer)
	_sim_runner.issue_command(command)
	events_updated.emit()
	benchmark_updated.emit()
	return true


func issue_occupy_command(unit_id: String, position: Vector2, priority: int = 85, issuer: String = "player") -> void:
	var command := CommandSpec.occupy_position(unit_id, position, priority, issuer)
	_sim_runner.issue_command(command)
	events_updated.emit()
	benchmark_updated.emit()


func issue_occupy_nearest_objective(unit_id: String, priority: int = 85, issuer: String = "player") -> bool:
	var unit := _sim_runner.battle_state.get_unit(unit_id)
	if unit == null:
		return false

	var objective_position = _find_nearest_objective_position(unit.position)
	if objective_position == null:
		return false

	var resolved_position: Vector2 = _terrain_database.resolve_occupy_target_for_unit(_sim_runner.battle_state, unit, objective_position)
	issue_occupy_command(unit_id, resolved_position, priority, issuer)
	return true


func release_manual_control(unit_id: String) -> bool:
	var released := _sim_runner.release_manual_control(unit_id)
	if released:
		events_updated.emit()
		benchmark_updated.emit()
	return released


func issue_command(command: CommandSpec) -> void:
	_sim_runner.issue_command(command)
	events_updated.emit()
	benchmark_updated.emit()


func set_doctrine(unit_id: String, doctrine_path: String) -> bool:
	var changed := _sim_runner.set_doctrine(unit_id, doctrine_path)
	if changed:
		events_updated.emit()
		benchmark_updated.emit()
	return changed


func set_doctrine_variant(unit_id: String, variant: Dictionary) -> bool:
	var changed := _sim_runner.set_doctrine_variant(unit_id, variant)
	if changed:
		events_updated.emit()
		benchmark_updated.emit()
	return changed


func get_observation(team_id: String) -> Dictionary:
	return _sim_runner.get_observation(team_id)


func get_recent_events(limit: int = 10) -> Array[Dictionary]:
	var events := _sim_runner.get_event_log()
	return events.slice(maxi(events.size() - limit, 0), events.size())


func get_recent_decisions(limit: int = 10) -> Array[Dictionary]:
	var decisions := _sim_runner.get_decision_log()
	return decisions.slice(maxi(decisions.size() - limit, 0), decisions.size())


func export_replay() -> Array[Dictionary]:
	return _sim_runner.export_replay()


func get_episode_catalog() -> Array[Dictionary]:
	return _episode_database.list_episode_summaries()


func get_current_episode() -> EpisodeSpec:
	return _current_episode


func get_last_episode_result() -> Dictionary:
	return _last_episode_result.to_dict() if _last_episode_result != null else {}


func get_loaded_benchmark_bundle() -> Dictionary:
	return _loaded_benchmark_bundle.duplicate(true)


func get_baseline_result(track_type: String) -> Dictionary:
	return _baseline_results.get(track_type, {})


func evaluate_current_episode(agent_id: String = "manual_user", track_type: String = "command") -> Dictionary:
	if _current_episode == null:
		return {}
	_last_episode_result = _benchmark_evaluator.evaluate(_sim_runner.battle_state, _current_episode, agent_id, track_type)
	benchmark_updated.emit()
	return _last_episode_result.to_dict()


func export_current_result_bundle(output_dir: String = "", agent_id: String = "manual_user", track_type: String = "command") -> Dictionary:
	if _current_episode == null:
		return {}
	if _last_episode_result == null or _last_episode_result.agent_id != agent_id or _last_episode_result.track_type != track_type:
		evaluate_current_episode(agent_id, track_type)
	if _last_episode_result == null:
		return {}

	var observation_trace := [
		{
			"team_id": "blue",
			"snapshot": get_observation("blue"),
		},
		{
			"team_id": "red",
			"snapshot": get_observation("red"),
		},
	]
	var export_result := _benchmark_bundle_io.export_bundle(
		_current_episode,
		_last_episode_result,
		_sim_runner.get_event_log(),
		export_replay(),
		_sim_runner.get_decision_log(),
		observation_trace,
		output_dir
	)
	_loaded_benchmark_bundle = _benchmark_bundle_io.load_bundle(str(export_result.get("bundle_dir", "")))
	benchmark_updated.emit()
	return export_result


func load_latest_result_bundle() -> Dictionary:
	if _current_episode == null:
		return {}
	var bundle_dir := _benchmark_bundle_io.latest_bundle_dir_for_episode(_current_episode.episode_id)
	_loaded_benchmark_bundle = _benchmark_bundle_io.load_bundle(bundle_dir)
	benchmark_updated.emit()
	return _loaded_benchmark_bundle.duplicate(true)


func run_episode_baseline(track_type: String = "command", agent_id: String = "baseline") -> Dictionary:
	if _current_episode == null:
		return {}
	var episode_path := _current_episode_path if not _current_episode_path.is_empty() else _current_episode.episode_id
	if not load_episode(episode_path, _current_episode.seed):
		return {}

	if track_type == "command":
		for operation_value in _current_episode.baseline_command_operations:
			var operation: Dictionary = operation_value
			var operation_result := apply_operation(operation)
			if not bool(operation_result.get("ok", false)):
				return operation_result
		if _sim_runner.battle_state.tick_count < _current_episode.time_limit_ticks:
			step_ticks(_current_episode.time_limit_ticks - _sim_runner.battle_state.tick_count)
	else:
		for unit_id_value in _current_episode.baseline_doctrine_assignments.keys():
			set_doctrine(str(unit_id_value), str(_current_episode.baseline_doctrine_assignments[unit_id_value]))
		step_ticks(_current_episode.time_limit_ticks)

	var result := evaluate_current_episode(agent_id, track_type)
	_baseline_results[track_type] = result.duplicate(true)
	benchmark_updated.emit()
	return result


func apply_operation(operation: Dictionary) -> Dictionary:
	var operation_type := str(operation.get("op", ""))
	match operation_type:
		"issue_command":
			var target_position := _dict_to_vector2(operation.get("target_position", {}))
			var command_issued := false
			match str(operation.get("command_type", "")):
				"move":
					issue_move_command(str(operation.get("unit_id", "")), target_position, int(operation.get("priority", 80)), str(operation.get("issuer", "benchmark_command_baseline")))
					command_issued = true
				"hold":
					issue_hold_command(str(operation.get("unit_id", "")), int(operation.get("priority", 100)), str(operation.get("issuer", "benchmark_command_baseline")))
					command_issued = true
				"withdraw":
					command_issued = issue_withdraw_command(str(operation.get("unit_id", "")), int(operation.get("priority", 95)), str(operation.get("issuer", "benchmark_command_baseline")))
				"occupy":
					if target_position != Vector2.ZERO:
						issue_occupy_command(str(operation.get("unit_id", "")), target_position, int(operation.get("priority", 85)), str(operation.get("issuer", "benchmark_command_baseline")))
						command_issued = true
					else:
						command_issued = issue_occupy_nearest_objective(str(operation.get("unit_id", "")), int(operation.get("priority", 85)), str(operation.get("issuer", "benchmark_command_baseline")))
				"engage":
					command_issued = issue_engage_command(str(operation.get("unit_id", "")), str(operation.get("target_unit_id", "")), int(operation.get("priority", 90)), str(operation.get("issuer", "benchmark_command_baseline")))
			return {
				"ok": command_issued,
				"op": operation_type,
			}
		"set_doctrine":
			return {
				"ok": set_doctrine(str(operation.get("unit_id", "")), str(operation.get("doctrine_path", ""))),
				"op": operation_type,
			}
		"set_doctrine_variant":
			return {
				"ok": set_doctrine_variant(str(operation.get("unit_id", "")), operation.get("variant", {})),
				"op": operation_type,
			}
		"release_manual_control":
			return {
				"ok": release_manual_control(str(operation.get("unit_id", ""))),
				"op": operation_type,
			}
		"debug_set_unit_position":
			var unit = _sim_runner.battle_state.get_unit(str(operation.get("unit_id", "")))
			if unit == null:
				return {"ok": false, "error": "unknown unit_id", "op": operation_type}
			var position := _dict_to_vector2(operation.get("position", {}))
			unit.position = position
			unit.target_position = position
			unit.velocity = Vector2.ZERO
			return {"ok": true, "op": operation_type}
		"step_ticks":
			step_ticks(int(operation.get("tick_count", 0)))
			return {"ok": true, "op": operation_type}
		"step_seconds":
			step(float(operation.get("delta_seconds", 0.0)))
			return {"ok": true, "op": operation_type}
		"run_baseline":
			var baseline_result := run_episode_baseline(
				str(operation.get("track_type", "command")),
				str(operation.get("agent_id", "baseline"))
			)
			return {
				"ok": not baseline_result.is_empty(),
				"op": operation_type,
				"result": baseline_result,
			}
		_:
			return {"ok": false, "error": "unsupported op", "op": operation_type}


func _find_closest_visible_enemy_id(unit: UnitState) -> String:
	var closest_enemy_id := ""
	var closest_distance := INF
	for enemy_id in unit.visible_enemy_ids:
		var enemy := _sim_runner.battle_state.get_unit(enemy_id)
		if enemy == null or not enemy.is_alive():
			continue
		var distance := unit.position.distance_to(enemy.position)
		if distance < closest_distance:
			closest_distance = distance
			closest_enemy_id = enemy.unit_id
	return closest_enemy_id


func _build_withdraw_position(unit: UnitState) -> Vector2:
	var closest_enemy_id := _find_closest_visible_enemy_id(unit)
	if closest_enemy_id.is_empty():
		return unit.position + Vector2.LEFT * 160.0

	var enemy := _sim_runner.battle_state.get_unit(closest_enemy_id)
	var direction := (unit.position - enemy.position).normalized()
	if direction.is_zero_approx():
		direction = Vector2.LEFT
	return unit.position + direction * 160.0


func _find_nearest_objective_position(origin: Vector2) -> Variant:
	var closest_position = null
	var closest_distance := INF
	for objective_position in _sim_runner.battle_state.objective_points.values():
		var distance := origin.distance_to(objective_position)
		if distance < closest_distance:
			closest_distance = distance
			closest_position = objective_position
	return closest_position


func _apply_initial_unit_overrides(episode: EpisodeSpec) -> void:
	for unit_id_value in episode.initial_unit_overrides.keys():
		var unit_id := str(unit_id_value)
		var unit = _sim_runner.battle_state.get_unit(unit_id)
		if unit == null:
			continue
		var overrides: Dictionary = episode.initial_unit_overrides[unit_id]
		for key_value in overrides.keys():
			var key := str(key_value)
			match key:
				"communication_state":
					unit.communication_state = str(overrides[key])
				"manual_control":
					unit.manual_control = bool(overrides[key])
				"position":
					unit.position = _dict_to_vector2(overrides[key])
					unit.target_position = unit.position
				"target_position":
					unit.target_position = _dict_to_vector2(overrides[key])
				"doctrine_path":
					set_doctrine(unit_id, str(overrides[key]))


func _dict_to_vector2(value: Variant) -> Vector2:
	if value is Dictionary:
		return Vector2(float(value.get("x", 0.0)), float(value.get("y", 0.0)))
	if value is Array and value.size() >= 2:
		return Vector2(float(value[0]), float(value[1]))
	return Vector2.ZERO
