class_name DetectionSystem
extends RefCounted

const BattleState = preload("res://src/sim/core/battle_state.gd")
const TickContext = preload("res://src/sim/core/tick_context.gd")


func process(state: BattleState, _context: TickContext) -> void:
	for unit in state.all_units():
		if not unit.is_alive():
			unit.detection_state = "destroyed"
			continue

		var newly_spotted: Array[String] = []
		for enemy_id in unit.visible_enemy_ids:
			if not unit.last_known_enemy_positions.has(enemy_id):
				newly_spotted.append(enemy_id)
			unit.last_known_enemy_positions[enemy_id] = state.get_unit(enemy_id).position

		unit.detection_state = "engaged" if not unit.visible_enemy_ids.is_empty() else "hidden"
		for enemy_id in newly_spotted:
			state.append_event("enemy_spotted", {
				"spotter_id": unit.unit_id,
				"enemy_id": enemy_id,
			})
