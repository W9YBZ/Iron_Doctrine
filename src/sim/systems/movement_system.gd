class_name MovementSystem
extends RefCounted

const TerrainDatabase = preload("res://src/sim/data/terrain_database.gd")
const BattleState = preload("res://src/sim/core/battle_state.gd")
const TickContext = preload("res://src/sim/core/tick_context.gd")
const GridPathfinder = preload("res://src/sim/core/grid_pathfinder.gd")

var _terrain_database := TerrainDatabase.new()
var _pathfinder := GridPathfinder.new()


func process(state: BattleState, context: TickContext) -> void:
	for unit in state.all_units():
		_refresh_cell_state(state, unit)
		if unit.occupancy_transition_ticks > 0:
			unit.occupancy_transition_ticks -= 1
			unit.velocity = Vector2.ZERO
			if unit.occupancy_transition_ticks <= 0 and unit.occupancy_state == "exiting_building":
				unit.occupancy_state = "field"
			continue
		if not unit.is_alive():
			unit.velocity = Vector2.ZERO
			continue

		if unit.active_command == null:
			unit.velocity = Vector2.ZERO
			continue

		if unit.active_command.command_type not in ["move", "occupy", "withdraw"]:
			unit.velocity = Vector2.ZERO
			continue

		var goal_cell := _terrain_database.world_to_cell(unit.target_position, state.cell_size)
		var replan_reason := ""
		if unit.path_cells.is_empty():
			_plan_path(state, unit, goal_cell)
		elif unit.path_goal_cell != goal_cell:
			replan_reason = "goal_changed"
			_plan_path(state, unit, goal_cell, replan_reason)
		else:
			replan_reason = _path_requires_replan(state, unit, goal_cell)
			if not replan_reason.is_empty():
				_plan_path(state, unit, goal_cell, replan_reason)
		if unit.path_cells.is_empty():
			unit.velocity = Vector2.ZERO
			continue

		unit.path_progress_index = mini(unit.path_progress_index, unit.path_cells.size() - 1)
		var waypoint_cell: Vector2i = unit.path_cells[unit.path_progress_index]
		var waypoint_position := _terrain_database.cell_to_world(waypoint_cell, state.cell_size)
		var to_waypoint := waypoint_position - unit.position
		if to_waypoint.length() <= 4.0:
			unit.position = waypoint_position
			if unit.path_progress_index < unit.path_cells.size() - 1:
				unit.path_progress_index += 1
				continue
			_finalize_move(state, unit)
			continue

		var current_cell := _terrain_database.world_to_cell(unit.position, state.cell_size)
		var terrain_multiplier := _terrain_database.movement_multiplier_for_cell(state, current_cell, unit.mobility_class)
		var suppression_penalty := clampf(1.0 - unit.suppression / 120.0, 0.35, 1.0)
		var speed := unit.move_speed * terrain_multiplier * suppression_penalty
		var direction := to_waypoint.normalized()
		unit.velocity = direction * speed
		unit.position += unit.velocity * context.delta_seconds
		unit.heading = direction.angle()


func _plan_path(state: BattleState, unit, goal_cell: Vector2i, replan_reason: String = "") -> void:
	var result := _pathfinder.find_path(state, unit, unit.position, unit.target_position)
	var planned_path: Array[Vector2i] = []
	for cell in result.get("cells", []):
		planned_path.append(cell as Vector2i)
	unit.path_cells = planned_path
	unit.path_progress_index = 0
	unit.path_goal_cell = goal_cell
	unit.path_reason = str(result.get("reason", "direct"))
	unit.path_summary = (result.get("summary", {}) as Dictionary).duplicate(true)
	if not replan_reason.is_empty():
		unit.path_summary["replan_reason"] = replan_reason
	unit.last_path_replan_reason = replan_reason
	unit.last_path_plan_tick = state.tick_count
	if unit.path_cells.size() > 1 and unit.path_cells[0] == _terrain_database.world_to_cell(unit.position, state.cell_size):
		unit.path_progress_index = 1
	if unit.path_cells.is_empty():
		state.append_event("path_planned", {
			"unit_id": unit.unit_id,
			"reason": unit.path_reason,
			"path_length": 0,
			"replan_reason": replan_reason,
			"path_summary": unit.path_summary.duplicate(true),
		})
		return
	state.append_event("path_planned", {
		"unit_id": unit.unit_id,
		"reason": unit.path_reason,
		"path_length": unit.path_cells.size(),
		"replan_reason": replan_reason,
		"path_summary": unit.path_summary.duplicate(true),
	})


func _finalize_move(state: BattleState, unit) -> void:
	unit.position = unit.target_position if unit.active_command.command_type != "occupy" else _terrain_database.cell_to_world(unit.path_goal_cell, state.cell_size)
	unit.velocity = Vector2.ZERO
	if unit.active_command.command_type == "occupy" and _terrain_database.is_garrisonable_cell(state, unit.path_goal_cell) and unit.can_garrison:
		return
	var completed_command = unit.active_command
	unit.clear_completed_command()
	unit.manual_control = false
	state.append_event("command_completed", {
		"unit_id": unit.unit_id,
		"command_type": completed_command.command_type,
	})


func _refresh_cell_state(state: BattleState, unit) -> void:
	var cell := _terrain_database.world_to_cell(unit.position, state.cell_size)
	var tile := _terrain_database.get_cell_info(state, cell)
	unit.current_ground_type = str(tile.get("ground_type", "open"))
	unit.current_feature_type = str(tile.get("feature_type", "none"))
	unit.current_cover = float(tile.get("cover", 0.0))


func _path_requires_replan(state: BattleState, unit, goal_cell: Vector2i) -> String:
	if unit.path_progress_index < 0 or unit.path_progress_index >= unit.path_cells.size():
		return "path_cursor_invalid"
	if _terrain_database.is_garrisonable_cell(state, goal_cell):
		var occupant := state.get_garrison_occupant(goal_cell)
		if not occupant.is_empty() and occupant != unit.unit_id:
			return "goal_now_occupied"

	var current_cell := _terrain_database.world_to_cell(unit.position, state.cell_size)
	var next_cell: Vector2i = unit.path_cells[unit.path_progress_index]
	if not _terrain_database.can_unit_enter_cell(state, next_cell, unit, next_cell == goal_cell):
		return "next_cell_blocked"
	if not _cell_appears_in_remaining_path(unit, current_cell):
		return "off_path"
	return ""


func _cell_appears_in_remaining_path(unit, cell: Vector2i) -> bool:
	for index in range(maxi(unit.path_progress_index - 1, 0), unit.path_cells.size()):
		if unit.path_cells[index] == cell:
			return true
	return false
