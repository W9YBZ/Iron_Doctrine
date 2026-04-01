class_name VisibilitySystem
extends RefCounted

const BattleState = preload("res://src/sim/core/battle_state.gd")
const TickContext = preload("res://src/sim/core/tick_context.gd")
const TerrainVisibilityHelper = preload("res://src/sim/core/terrain_visibility_helper.gd")
const TerrainDatabase = preload("res://src/sim/data/terrain_database.gd")

var _visibility_helper := TerrainVisibilityHelper.new()
var _terrain_database := TerrainDatabase.new()


func process(state: BattleState, _context: TickContext) -> void:
	for unit in state.all_units():
		unit.visible_enemy_ids.clear()
		unit.observer_visibility_modifier = _terrain_database.observer_visibility_modifier_for_unit(state, unit)
		unit.effective_vision_range = unit.vision_range * unit.observer_visibility_modifier
		unit.last_visibility_detail = {}
		if not unit.is_alive():
			continue

		var next_results: Dictionary = {}
		var preferred_hidden_result: Dictionary = {}
		for enemy in state.get_enemy_units(unit.team_id):
			if enemy == null or not enemy.is_alive():
				continue
			var result := _visibility_helper.query_visibility(state, unit, enemy)
			next_results[enemy.unit_id] = result
			if bool(result.get("visible", false)):
				unit.visible_enemy_ids.append(enemy.unit_id)
			elif _should_prefer_hidden_result(result, preferred_hidden_result):
				preferred_hidden_result = result.duplicate(true)
			_append_visibility_events(state, unit, enemy, result)

		unit.last_visibility_results = next_results
		if not unit.visible_enemy_ids.is_empty():
			unit.last_visibility_reason = "visible"
			unit.last_visibility_detail = {
				"reason": "visible",
				"visible_enemy_count": unit.visible_enemy_ids.size(),
				"effective_range": snappedf(unit.effective_vision_range, 0.1),
				"observer_modifier": snappedf(unit.observer_visibility_modifier, 0.01),
				"explanation": "enemy visible from current terrain position",
			}
		elif not preferred_hidden_result.is_empty():
			unit.last_visibility_reason = str(preferred_hidden_result.get("reason", "unknown"))
			unit.last_visibility_detail = preferred_hidden_result.duplicate(true)
		else:
			unit.last_visibility_reason = "unknown"
			unit.last_visibility_detail = {"reason": "unknown", "explanation": "no active visibility query"}


func _append_visibility_events(state: BattleState, unit, enemy, result: Dictionary) -> void:
	var enemy_id: String = str(enemy.unit_id)
	var previous: Dictionary = unit.last_visibility_results.get(enemy_id, {})
	var previous_visible := bool(previous.get("visible", false))
	var previous_reason := str(previous.get("reason", ""))
	var current_visible := bool(result.get("visible", false))
	var current_reason := str(result.get("reason", ""))

	if current_visible and not previous_visible:
		unit.last_visibility_reason = current_reason
		return

	if not current_visible and (previous_visible or previous_reason != current_reason):
		unit.last_visibility_reason = current_reason
		state.append_event("contact_lost", {
			"unit_id": unit.unit_id,
			"enemy_id": enemy_id,
			"reason": current_reason,
		})


func _should_prefer_hidden_result(candidate: Dictionary, current_best: Dictionary) -> bool:
	if current_best.is_empty():
		return true
	var candidate_priority := _hidden_reason_priority(str(candidate.get("reason", "unknown")))
	var best_priority := _hidden_reason_priority(str(current_best.get("reason", "unknown")))
	if candidate_priority != best_priority:
		return candidate_priority > best_priority
	return float(candidate.get("distance", INF)) < float(current_best.get("distance", INF))


func _hidden_reason_priority(reason: String) -> int:
	match reason:
		"occluded":
			return 3
		"soft_concealed":
			return 2
		"out_of_range":
			return 1
		_:
			return 0
