class_name LOSSystem
extends RefCounted

const TerrainDatabase = preload("res://src/sim/data/terrain_database.gd")
const BattleState = preload("res://src/sim/core/battle_state.gd")
const TickContext = preload("res://src/sim/core/tick_context.gd")

var _terrain_database := TerrainDatabase.new()


func process(state: BattleState, _context: TickContext) -> void:
	for unit in state.all_units():
		unit.visible_enemy_ids.clear()
		if not unit.is_alive():
			continue

		for enemy in state.get_enemy_units(unit.team_id):
			if not enemy.is_alive():
				continue
			var distance := unit.position.distance_to(enemy.position)
			if distance > unit.vision_range:
				continue
			if _terrain_database.has_line_of_sight(state, unit.position, enemy.position):
				unit.visible_enemy_ids.append(enemy.unit_id)
