class_name BuildingOccupancySystem
extends RefCounted

const BattleState = preload("res://src/sim/core/battle_state.gd")
const TickContext = preload("res://src/sim/core/tick_context.gd")
const TerrainDatabase = preload("res://src/sim/data/terrain_database.gd")

var _terrain_database := TerrainDatabase.new()


func process(state: BattleState, _context: TickContext) -> void:
	for unit in state.all_units():
		if not unit.is_alive():
			continue
		if unit.active_command == null:
			continue
		if unit.active_command.command_type != "occupy":
			continue
		if unit.occupancy_state == "garrisoned":
			continue
		if not unit.can_garrison:
			continue

		var target_cell := _terrain_database.world_to_cell(unit.target_position, state.cell_size)
		if not _terrain_database.is_garrisonable_cell(state, target_cell):
			continue
		if unit.position.distance_to(_terrain_database.cell_to_world(target_cell, state.cell_size)) > 4.0:
			continue

		if unit.occupancy_state == "field":
			var existing_occupant := state.get_garrison_occupant(target_cell)
			if not existing_occupant.is_empty() and existing_occupant != unit.unit_id:
				_reject_entry(state, unit, target_cell, "building_full")
				continue
			unit.occupancy_state = "entering_building"
			unit.pending_garrison_cell = target_cell
			unit.occupancy_transition_ticks = 1
			unit.velocity = Vector2.ZERO
			unit.current_task = "Entering Building"
			state.append_event("unit_entering_building", {
				"unit_id": unit.unit_id,
				"cell": {"x": target_cell.x, "y": target_cell.y},
				"feature_id": _terrain_database.feature_id_for_cell(target_cell),
				"feature_metadata": _terrain_database.feature_metadata_for_cell(state, target_cell),
			})
			continue

		if unit.occupancy_state != "entering_building":
			continue
		if unit.pending_garrison_cell != target_cell:
			unit.pending_garrison_cell = target_cell
			unit.occupancy_transition_ticks = 1
			continue
		if unit.occupancy_transition_ticks > 0:
			continue
		if not state.claim_garrison(target_cell, unit):
			_reject_entry(state, unit, target_cell, "building_full")
			continue

		unit.occupancy_state = "garrisoned"
		unit.pending_garrison_cell = Vector2i(-1, -1)
		unit.occupied_cell = target_cell
		unit.occupied_feature_id = _terrain_database.feature_id_for_cell(target_cell)
		unit.position = _terrain_database.cell_to_world(target_cell, state.cell_size)
		unit.velocity = Vector2.ZERO
		unit.current_task = "Garrisoned"
		var completed_command = unit.active_command
		unit.clear_completed_command()
		unit.manual_control = false
		state.append_event("unit_garrisoned", {
			"unit_id": unit.unit_id,
			"cell": {"x": target_cell.x, "y": target_cell.y},
			"feature_id": unit.occupied_feature_id,
			"feature_metadata": _terrain_database.feature_metadata_for_cell(state, target_cell),
		})
		state.append_event("command_completed", {
			"unit_id": unit.unit_id,
			"command_type": completed_command.command_type,
		})


func _reject_entry(state: BattleState, unit, target_cell: Vector2i, reason: String) -> void:
	unit.occupancy_state = "field"
	unit.pending_garrison_cell = Vector2i(-1, -1)
	unit.occupancy_transition_ticks = 0
	unit.velocity = Vector2.ZERO
	unit.current_task = "Entry Blocked"
	if unit.active_command != null and unit.active_command.command_type == "occupy":
		unit.clear_completed_command()
		unit.manual_control = false
	state.append_event("building_entry_denied", {
		"unit_id": unit.unit_id,
		"cell": {"x": target_cell.x, "y": target_cell.y},
		"reason": reason,
		"feature_id": _terrain_database.feature_id_for_cell(target_cell),
		"feature_metadata": _terrain_database.feature_metadata_for_cell(state, target_cell),
	})
