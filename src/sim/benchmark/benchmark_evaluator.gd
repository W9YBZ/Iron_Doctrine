class_name BenchmarkEvaluator
extends RefCounted

const BattleState = preload("res://src/sim/core/battle_state.gd")
const EpisodeSpec = preload("res://src/sim/data/episode_spec.gd")
const EpisodeResult = preload("res://src/sim/benchmark/episode_result.gd")


func evaluate(state: BattleState, episode: EpisodeSpec, agent_id: String = "unknown_agent", track_type: String = "command") -> EpisodeResult:
	var result := EpisodeResult.new()
	result.episode_id = episode.episode_id
	result.episode_display_name = episode.display_name
	result.scenario_id = state.scenario_id
	result.seed = episode.seed
	result.agent_id = agent_id
	result.track_type = track_type
	result.sim_time = snappedf(state.sim_time, 0.1)
	result.tick_count = state.tick_count
	result.time_limit_ticks = episode.time_limit_ticks
	result.task_tags = episode.task_tags.duplicate()
	result.command_count = state.issued_commands.size()
	result.decision_count = state.decision_log.size()
	result.event_count = state.events.size()
	result.objective_status = _build_objective_status(state)
	result.unit_losses = _build_unit_losses(state)
	result.victory_condition_results = _evaluate_victory_conditions(state, episode)

	var mission_success := 100.0 if _all_conditions_met(result.victory_condition_results) else 0.0
	var objective_control := _objective_control_score(result.objective_status)
	var friendly_survival := _friendly_survival_score(state)
	var enemy_neutralization := _enemy_neutralization_score(state)
	var time_efficiency := _time_efficiency_score(state, episode, mission_success > 0.0)
	var command_discipline := _command_discipline_score(state)
	var doctrine_stability := _doctrine_stability_score(state)

	result.score_breakdown = {
		"mission_success": snappedf(mission_success, 0.1),
		"objective_control": snappedf(objective_control, 0.1),
		"friendly_survival": snappedf(friendly_survival, 0.1),
		"enemy_neutralization": snappedf(enemy_neutralization, 0.1),
		"time_efficiency": snappedf(time_efficiency, 0.1),
		"command_discipline": snappedf(command_discipline, 0.1),
		"doctrine_stability": snappedf(doctrine_stability, 0.1),
	}

	var weights := episode.resolved_score_weights()
	var weighted_sum := 0.0
	var weight_total := 0.0
	for key in result.score_breakdown.keys():
		var weight := float(weights.get(key, 0.0))
		if weight <= 0.0:
			continue
		weighted_sum += float(result.score_breakdown[key]) * weight
		weight_total += weight
	result.score_total = snappedf(weighted_sum / maxf(weight_total, 0.001), 0.1)

	if mission_success > 0.0:
		result.outcome = "success"
	elif _friendly_alive_ratio(state, "blue") <= 0.0:
		result.outcome = "failure"
	elif state.tick_count >= episode.time_limit_ticks:
		result.outcome = "timeout"
	else:
		result.outcome = "incomplete"
	return result


func _evaluate_victory_conditions(state: BattleState, episode: EpisodeSpec) -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	for condition_value in episode.victory_conditions:
		var condition: Dictionary = condition_value
		var condition_type := str(condition.get("type", "unknown"))
		results.append({
			"type": condition_type,
			"label": str(condition.get("label", condition_type)),
			"passed": _condition_passed(state, condition),
			"details": _condition_details(state, condition),
		})
	return results


func _condition_passed(state: BattleState, condition: Dictionary) -> bool:
	match str(condition.get("type", "")):
		"enemy_contact":
			return _enemy_contact_detected(state, str(condition.get("team_id", "blue")))
		"objective_controller_is":
			return _objective_controller(state, str(condition.get("anchor_id", ""))) == str(condition.get("team_id", "blue"))
		"event_count_at_least":
			return _event_count(state, str(condition.get("event_type", ""))) >= int(condition.get("count", 1))
		"unit_near_anchor":
			return _unit_near_anchor(
				state,
				str(condition.get("unit_id", "")),
				str(condition.get("anchor_id", "")),
				float(condition.get("distance", 96.0))
			)
		"friendly_garrison_anchor":
			return _friendly_garrison_anchor(
				state,
				str(condition.get("anchor_id", "")),
				str(condition.get("team_id", "blue"))
			)
		"friendly_alive_ratio_at_least":
			return _friendly_alive_ratio(state, str(condition.get("team_id", "blue"))) >= float(condition.get("ratio", 0.5))
		"enemy_loss_ratio_at_least":
			return _enemy_loss_ratio(state, str(condition.get("team_id", "blue"))) >= float(condition.get("ratio", 0.3))
		"survive_until_limit":
			return _friendly_alive_ratio(state, str(condition.get("team_id", "blue"))) > 0.0
		_:
			return false


func _condition_details(state: BattleState, condition: Dictionary) -> Dictionary:
	var condition_type := str(condition.get("type", ""))
	match condition_type:
		"objective_controller_is":
			var anchor_id := str(condition.get("anchor_id", ""))
			return {
				"anchor_id": anchor_id,
				"controller": _objective_controller(state, anchor_id),
				"required_team": str(condition.get("team_id", "blue")),
			}
		"event_count_at_least":
			return {
				"event_type": str(condition.get("event_type", "")),
				"observed": _event_count(state, str(condition.get("event_type", ""))),
				"required": int(condition.get("count", 1)),
			}
		"unit_near_anchor":
			var unit_id := str(condition.get("unit_id", ""))
			var anchor_id := str(condition.get("anchor_id", ""))
			return {
				"unit_id": unit_id,
				"anchor_id": anchor_id,
				"distance": _distance_to_anchor(state, unit_id, anchor_id),
				"required_distance": float(condition.get("distance", 96.0)),
			}
		"friendly_garrison_anchor":
			var anchor_id := str(condition.get("anchor_id", ""))
			return {
				"anchor_id": anchor_id,
				"occupant": _anchor_garrison_team(state, anchor_id),
			}
		"friendly_alive_ratio_at_least":
			var team_id := str(condition.get("team_id", "blue"))
			return {
				"team_id": team_id,
				"ratio": snappedf(_friendly_alive_ratio(state, team_id), 0.01),
				"required": float(condition.get("ratio", 0.5)),
			}
		"enemy_loss_ratio_at_least":
			var attacker_team_id := str(condition.get("team_id", "blue"))
			return {
				"team_id": attacker_team_id,
				"ratio": snappedf(_enemy_loss_ratio(state, attacker_team_id), 0.01),
				"required": float(condition.get("ratio", 0.3)),
			}
		"enemy_contact":
			return {
				"team_id": str(condition.get("team_id", "blue")),
				"contact_detected": _enemy_contact_detected(state, str(condition.get("team_id", "blue"))),
			}
		_:
			return {}


func _all_conditions_met(results: Array[Dictionary]) -> bool:
	if results.is_empty():
		return false
	for result_value in results:
		var result: Dictionary = result_value
		if not bool(result.get("passed", false)):
			return false
	return true


func _build_objective_status(state: BattleState) -> Dictionary:
	var status := {}
	for anchor_id in state.objective_points.keys():
		var anchor_position: Vector2 = state.objective_points[anchor_id]
		var blue_distance := _closest_team_distance(state, "blue", anchor_position)
		var red_distance := _closest_team_distance(state, "red", anchor_position)
		var control_state := state.ensure_objective_control_state(str(anchor_id))
		var controller := str(control_state.get("controller", "neutral"))
		status[anchor_id] = {
			"blue_distance": snappedf(blue_distance, 0.1),
			"red_distance": snappedf(red_distance, 0.1),
			"occupant_id": "",
			"occupant_team": "",
			"controller": controller,
			"capture_team": str(control_state.get("capture_team", "")),
			"remaining_ticks": int(control_state.get("remaining_ticks", 0)),
			"capture_threshold_ticks": int(control_state.get("capture_threshold_ticks", 0)),
			"zone_cells": control_state.get("zone_cells", []).duplicate(true),
			"blue_inside_ids": control_state.get("blue_inside_ids", []).duplicate(true),
			"red_inside_ids": control_state.get("red_inside_ids", []).duplicate(true),
		}
	return status


func _objective_controller(state: BattleState, anchor_id: String) -> String:
	if not state.objective_points.has(anchor_id):
		return "unknown"
	return str(state.ensure_objective_control_state(anchor_id).get("controller", "neutral"))


func _build_unit_losses(state: BattleState) -> Dictionary:
	return {
		"blue_destroyed": _destroyed_count(state, "blue"),
		"red_destroyed": _destroyed_count(state, "red"),
		"blue_alive_ratio": snappedf(_friendly_alive_ratio(state, "blue"), 0.01),
		"red_alive_ratio": snappedf(_friendly_alive_ratio(state, "red"), 0.01),
	}


func _objective_control_score(objective_status: Dictionary) -> float:
	if objective_status.is_empty():
		return 0.0
	var score := 0.0
	for objective_value in objective_status.values():
		var objective: Dictionary = objective_value
		match str(objective.get("controller", "contested")):
			"blue":
				score += 100.0
			"contested":
				score += 50.0
			_:
				score += 0.0
	return score / objective_status.size()


func _friendly_survival_score(state: BattleState) -> float:
	return _team_health_ratio(state, "blue") * 100.0


func _enemy_neutralization_score(state: BattleState) -> float:
	return (1.0 - _team_health_ratio(state, "red")) * 100.0


func _time_efficiency_score(state: BattleState, episode: EpisodeSpec, mission_succeeded: bool) -> float:
	if not mission_succeeded:
		return 0.0
	var ratio := float(state.tick_count) / maxf(float(episode.time_limit_ticks), 1.0)
	return clampf((1.0 - ratio) * 100.0, 0.0, 100.0)


func _command_discipline_score(state: BattleState) -> float:
	var blue_units := maxi(state.get_units_for_team("blue").size(), 1)
	var command_events := 0
	for entry in state.issued_commands:
		var command: Dictionary = entry.get("command", {})
		if str(command.get("issuer", "")) in ["player", "api", "python_demo", "python_sdk_smoke", "benchmark_command_baseline"]:
			command_events += 1
	var commands_per_unit := float(command_events) / blue_units
	return clampf(100.0 - maxf(commands_per_unit - 2.0, 0.0) * 20.0, 0.0, 100.0)


func _doctrine_stability_score(state: BattleState) -> float:
	var intrusive_commands := 0
	for entry in state.issued_commands:
		var command: Dictionary = entry.get("command", {})
		if str(command.get("issuer", "")) in ["player", "api", "python_demo", "python_sdk_smoke", "benchmark_command_baseline"]:
			intrusive_commands += 1
	return clampf(100.0 - intrusive_commands * 25.0, 0.0, 100.0)


func _enemy_contact_detected(state: BattleState, team_id: String) -> bool:
	for unit in state.get_units_for_team(team_id):
		if not unit.visible_enemy_ids.is_empty():
			return true
	return false


func _event_count(state: BattleState, event_type: String) -> int:
	var count := 0
	for event in state.events:
		if str(event.get("type", "")) == event_type:
			count += 1
	return count


func _unit_near_anchor(state: BattleState, unit_id: String, anchor_id: String, required_distance: float) -> bool:
	return _distance_to_anchor(state, unit_id, anchor_id) <= required_distance


func _distance_to_anchor(state: BattleState, unit_id: String, anchor_id: String) -> float:
	var unit = state.get_unit(unit_id)
	if unit == null or not state.objective_points.has(anchor_id):
		return INF
	return unit.position.distance_to(state.objective_points[anchor_id])


func _friendly_garrison_anchor(state: BattleState, anchor_id: String, team_id: String) -> bool:
	return _anchor_garrison_team(state, anchor_id) == team_id


func _anchor_garrison_team(state: BattleState, anchor_id: String) -> String:
	var control_state := state.ensure_objective_control_state(anchor_id)
	for unit_id_value in control_state.get("blue_inside_ids", []):
		var blue_unit = state.get_unit(str(unit_id_value))
		if blue_unit != null and blue_unit.occupancy_state == "garrisoned":
			return "blue"
	for unit_id_value in control_state.get("red_inside_ids", []):
		var red_unit = state.get_unit(str(unit_id_value))
		if red_unit != null and red_unit.occupancy_state == "garrisoned":
			return "red"
	if not state.objective_points.has(anchor_id):
		return ""
	var anchor_position: Vector2 = state.objective_points[anchor_id]
	var cell := Vector2i(floori(anchor_position.x / float(state.cell_size)), floori(anchor_position.y / float(state.cell_size)))
	var occupant_id := state.get_garrison_occupant(cell)
	if occupant_id.is_empty():
		return ""
	var occupant = state.get_unit(occupant_id)
	return occupant.team_id if occupant != null else ""


func _friendly_alive_ratio(state: BattleState, team_id: String) -> float:
	var units := state.get_units_for_team(team_id)
	if units.is_empty():
		return 0.0
	var alive := 0
	for unit in units:
		if unit.is_alive():
			alive += 1
	return float(alive) / units.size()


func _enemy_loss_ratio(state: BattleState, attacker_team_id: String) -> float:
	var enemy_team_id := "red" if attacker_team_id == "blue" else "blue"
	return 1.0 - _friendly_alive_ratio(state, enemy_team_id)


func _team_health_ratio(state: BattleState, team_id: String) -> float:
	var total_health := 0.0
	var total_max_health := 0.0
	for unit in state.get_units_for_team(team_id):
		total_health += maxf(unit.health, 0.0)
		total_max_health += maxf(unit.health_max, 0.0)
	return 0.0 if total_max_health <= 0.0 else total_health / total_max_health


func _closest_team_distance(state: BattleState, team_id: String, anchor_position: Vector2) -> float:
	var closest := INF
	for unit in state.get_units_for_team(team_id):
		if not unit.is_alive():
			continue
		closest = minf(closest, unit.position.distance_to(anchor_position))
	return closest


func _destroyed_count(state: BattleState, team_id: String) -> int:
	var count := 0
	for unit in state.get_units_for_team(team_id):
		if not unit.is_alive():
			count += 1
	return count
