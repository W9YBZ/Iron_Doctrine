class_name GridPathfinder
extends RefCounted

const TerrainDatabase = preload("res://src/sim/data/terrain_database.gd")
const BattleState = preload("res://src/sim/core/battle_state.gd")

var _terrain_database := TerrainDatabase.new()


func find_path(state: BattleState, unit, from_position: Vector2, to_position: Vector2) -> Dictionary:
	var start := _terrain_database.world_to_cell(from_position, state.cell_size)
	var goal := _terrain_database.world_to_cell(to_position, state.cell_size)
	if not _terrain_database.in_bounds(state, start) or not _terrain_database.in_bounds(state, goal):
		return {"cells": [], "reason": "out_of_bounds", "road_bias": false, "summary": _build_summary(state, unit, [], start, goal, 0.0, "out_of_bounds")}
	if start == goal:
		return {"cells": [start], "reason": "same_cell", "road_bias": false, "summary": _build_summary(state, unit, [start], start, goal, 0.0, "same_cell")}
	if not _terrain_database.can_unit_enter_cell(state, goal, unit, true):
		return {"cells": [], "reason": "goal_blocked", "road_bias": false, "summary": _build_summary(state, unit, [], start, goal, INF, "goal_blocked")}

	var open_set: Array[Vector2i] = [start]
	var came_from: Dictionary = {}
	var g_score: Dictionary = {TerrainDatabase.cell_key(start): 0.0}
	var f_score: Dictionary = {TerrainDatabase.cell_key(start): _heuristic(start, goal)}

	while not open_set.is_empty():
		open_set.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			return float(f_score.get(TerrainDatabase.cell_key(a), INF)) < float(f_score.get(TerrainDatabase.cell_key(b), INF))
		)
		var current: Vector2i = open_set.pop_front()
		if current == goal:
			var cells := _reconstruct_path(came_from, current)
			var total_cost := float(g_score.get(TerrainDatabase.cell_key(current), 0.0))
			var reason := _path_reason(state, unit, cells)
			return {
				"cells": cells,
				"reason": reason,
				"road_bias": _path_has_roads(state, cells),
				"summary": _build_summary(state, unit, cells, start, goal, total_cost, reason),
			}

		for neighbor in _neighbors(current):
			if not _terrain_database.can_unit_enter_cell(state, neighbor, unit, neighbor == goal):
				continue
			var tentative_g := float(g_score.get(TerrainDatabase.cell_key(current), INF)) + _step_cost(state, unit, current, neighbor)
			var neighbor_key := TerrainDatabase.cell_key(neighbor)
			if tentative_g < float(g_score.get(neighbor_key, INF)):
				came_from[neighbor_key] = current
				g_score[neighbor_key] = tentative_g
				f_score[neighbor_key] = tentative_g + _heuristic(neighbor, goal)
				if not open_set.has(neighbor):
					open_set.append(neighbor)

	return {"cells": [], "reason": "no_path", "road_bias": false, "summary": _build_summary(state, unit, [], start, goal, INF, "no_path")}


func _step_cost(state: BattleState, unit, from_cell: Vector2i, to_cell: Vector2i) -> float:
	var base_cost := _terrain_database.movement_cost_for_cell(state, to_cell, unit.mobility_class)
	if base_cost == INF:
		return INF
	var road_discount := 0.0
	if _terrain_database.has_road_tag(state, to_cell):
		match unit.mobility_class:
			"wheeled":
				road_discount = 0.35
			"tracked":
				road_discount = 0.18
			"foot":
				road_discount = 0.05
			_:
				road_discount = 0.0
	var rough_penalty := 0.0
	if not _terrain_database.has_road_tag(state, to_cell) and unit.mobility_class == "wheeled":
		rough_penalty = 0.2
	return maxf(base_cost - road_discount + rough_penalty, 0.1)


func _heuristic(from_cell: Vector2i, to_cell: Vector2i) -> float:
	return absi(from_cell.x - to_cell.x) + absi(from_cell.y - to_cell.y)


func _reconstruct_path(came_from: Dictionary, current: Vector2i) -> Array[Vector2i]:
	var path: Array[Vector2i] = [current]
	var cursor := current
	while came_from.has(TerrainDatabase.cell_key(cursor)):
		cursor = came_from[TerrainDatabase.cell_key(cursor)]
		path.push_front(cursor)
	return path


func _neighbors(cell: Vector2i) -> Array[Vector2i]:
	return [
		cell + Vector2i.LEFT,
		cell + Vector2i.RIGHT,
		cell + Vector2i.UP,
		cell + Vector2i.DOWN,
	]


func _path_has_roads(state: BattleState, path_cells: Array[Vector2i]) -> bool:
	for cell in path_cells:
		if _terrain_database.has_road_tag(state, cell):
			return true
	return false


func _path_reason(state: BattleState, unit, path_cells: Array[Vector2i]) -> String:
	if path_cells.size() <= 1:
		return "direct"
	if _path_has_roads(state, path_cells):
		match unit.mobility_class:
			"wheeled":
				return "road_priority"
			"tracked":
				return "road_assist"
			_:
				return "mixed_route"
	return "direct"


func _build_summary(state: BattleState, unit, path_cells: Array[Vector2i], start: Vector2i, goal: Vector2i, total_cost: float, reason: String) -> Dictionary:
	var road_cells_used := 0
	for cell in path_cells:
		if _terrain_database.has_road_tag(state, cell):
			road_cells_used += 1
	var path_steps := maxi(path_cells.size() - 1, 0)
	var direct_steps := maxi(_heuristic(start, goal), 1)
	return {
		"reason": reason,
		"mobility_class": unit.mobility_class,
		"path_length": path_cells.size(),
		"path_steps": path_steps,
		"road_cells_used": road_cells_used,
		"offroad_cells_used": maxi(path_cells.size() - road_cells_used, 0),
		"estimated_cost": 0.0 if total_cost == INF else snappedf(total_cost, 0.01),
		"detour_ratio": snappedf(float(path_steps) / float(direct_steps), 0.01),
		"start_cell": {"x": start.x, "y": start.y},
		"goal_cell": {"x": goal.x, "y": goal.y},
	}
