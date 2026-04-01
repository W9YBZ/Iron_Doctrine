class_name ObjectiveControlSystem
extends RefCounted

const BattleState = preload("res://src/sim/core/battle_state.gd")
const TickContext = preload("res://src/sim/core/tick_context.gd")
const TerrainDatabase = preload("res://src/sim/data/terrain_database.gd")

var _terrain_database := TerrainDatabase.new()


func process(state: BattleState, _context: TickContext) -> void:
	for anchor_id_value in state.objective_points.keys():
		var anchor_id := str(anchor_id_value)
		var control_state := state.ensure_objective_control_state(anchor_id)
		var zone_cells: Array = control_state.get("zone_cells", [])
		var blue_inside := _units_inside_zone(state, zone_cells, "blue")
		var red_inside := _units_inside_zone(state, zone_cells, "red")
		var blue_progress_ticks := int(control_state.get("blue_progress_ticks", 0))
		var red_progress_ticks := int(control_state.get("red_progress_ticks", 0))
		var previous_controller := str(control_state.get("controller", "neutral"))
		var capture_threshold_ticks := int(control_state.get("capture_threshold_ticks", state.objective_capture_ticks))
		var active_team := ""

		if not blue_inside.is_empty() and red_inside.is_empty():
			active_team = "blue"
			blue_progress_ticks = mini(blue_progress_ticks + 1, capture_threshold_ticks)
			red_progress_ticks = 0
		elif not red_inside.is_empty() and blue_inside.is_empty():
			active_team = "red"
			red_progress_ticks = mini(red_progress_ticks + 1, capture_threshold_ticks)
			blue_progress_ticks = 0
		else:
			blue_progress_ticks = 0
			red_progress_ticks = 0

		var controller := previous_controller
		if previous_controller.is_empty():
			controller = "neutral"
		if active_team == "blue" and blue_progress_ticks >= capture_threshold_ticks:
			controller = "blue"
		elif active_team == "red" and red_progress_ticks >= capture_threshold_ticks:
			controller = "red"
		elif previous_controller == "neutral" and blue_inside.is_empty() and red_inside.is_empty():
			controller = "neutral"
		elif previous_controller == "neutral" and not blue_inside.is_empty() and not red_inside.is_empty():
			controller = "contested"

		control_state["controller"] = controller
		control_state["capture_team"] = active_team
		control_state["blue_progress_ticks"] = blue_progress_ticks
		control_state["red_progress_ticks"] = red_progress_ticks
		control_state["blue_inside_ids"] = blue_inside
		control_state["red_inside_ids"] = red_inside
		control_state["remaining_ticks"] = _remaining_ticks(active_team, blue_progress_ticks, red_progress_ticks, capture_threshold_ticks)
		state.objective_control_states[anchor_id] = control_state

		if controller != previous_controller:
			state.append_event("objective_controller_changed", {
				"anchor_id": anchor_id,
				"previous_controller": previous_controller,
				"controller": controller,
				"capture_team": active_team,
				"zone_cells": zone_cells,
			})


func _units_inside_zone(state: BattleState, zone_cells: Array, team_id: String) -> Array[String]:
	var zone_index: Dictionary = {}
	for cell_value in zone_cells:
		var cell: Vector2i = cell_value
		zone_index[TerrainDatabase.cell_key(cell)] = true
	var inside: Array[String] = []
	for unit in state.get_units_for_team(team_id):
		if not unit.is_alive():
			continue
		var unit_cell := unit.occupied_cell if unit.occupancy_state == "garrisoned" and unit.occupied_cell != Vector2i(-1, -1) else _terrain_database.world_to_cell(unit.position, state.cell_size)
		if zone_index.has(TerrainDatabase.cell_key(unit_cell)):
			inside.append(unit.unit_id)
	return inside


func _remaining_ticks(active_team: String, blue_progress_ticks: int, red_progress_ticks: int, capture_threshold_ticks: int) -> int:
	if active_team == "blue":
		return maxi(capture_threshold_ticks - blue_progress_ticks, 0)
	if active_team == "red":
		return maxi(capture_threshold_ticks - red_progress_ticks, 0)
	return capture_threshold_ticks
