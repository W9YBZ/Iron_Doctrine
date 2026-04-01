class_name CommandSystem
extends RefCounted

const BattleState = preload("res://src/sim/core/battle_state.gd")
const TickContext = preload("res://src/sim/core/tick_context.gd")
const CommandSpec = preload("res://src/sim/model/command_spec.gd")
const UnitState = preload("res://src/sim/model/unit_state.gd")
const TerrainDatabase = preload("res://src/sim/data/terrain_database.gd")

var _terrain_database := TerrainDatabase.new()


func process(state: BattleState, context: TickContext) -> void:
	for unit in state.all_units():
		if not unit.is_alive():
			continue

		if unit.active_command != null and unit.active_command.command_type == "engage":
			var engaged_target := state.get_unit(unit.active_command.target_unit_id)
			if engaged_target == null or not engaged_target.is_alive():
				var completed_engage_command = unit.active_command
				unit.clear_completed_command()
				unit.manual_control = false
				state.append_event("command_completed", {
					"unit_id": unit.unit_id,
					"command_type": completed_engage_command.command_type,
				})

		if unit.active_command != null and unit.active_command.timeout > 0.0:
			if context.sim_time - unit.active_command.timestamp >= unit.active_command.timeout:
				state.append_event("command_timeout", {"unit_id": unit.unit_id, "command_type": unit.active_command.command_type})
				unit.clear_completed_command()

		if not unit.command_queue.is_empty():
			unit.sort_command_queue()
			var next_command: CommandSpec = unit.command_queue[0]
			var should_replace := unit.active_command == null
			if unit.active_command != null and unit.active_command.interruptible and next_command.priority > unit.active_command.priority:
				should_replace = true
			if should_replace:
				unit.active_command = unit.command_queue.pop_front()
				unit.active_command.timestamp = context.sim_time
				_apply_command(unit, state)


func _apply_command(unit: UnitState, state: BattleState) -> void:
	if unit.active_command == null:
		return

	match unit.active_command.command_type:
		"move":
			_release_garrison_if_needed(unit, state)
			unit.target_position = unit.active_command.target_position
			unit.current_task = "Moving"
		"occupy":
			_release_garrison_if_needed(unit, state)
			unit.target_position = unit.active_command.target_position
			unit.current_task = "Occupying"
		"withdraw":
			_release_garrison_if_needed(unit, state)
			unit.target_position = unit.active_command.target_position
			unit.current_task = "Withdrawing"
		"hold":
			unit.target_position = unit.position
			unit.velocity = Vector2.ZERO
			unit.current_task = "Holding"
		"engage":
			unit.target_unit_id = unit.active_command.target_unit_id
			unit.current_task = "Engaging"
		_:
			unit.current_task = "Idle"

	state.record_issued_command(unit.active_command)
	state.append_event("command_started", {
		"unit_id": unit.unit_id,
		"command_type": unit.active_command.command_type,
		"issuer": unit.active_command.issuer,
	})


func _release_garrison_if_needed(unit: UnitState, state: BattleState) -> void:
	if unit.occupancy_state != "garrisoned":
		return
	var previous_cell := unit.occupied_cell
	state.release_garrison(unit)
	unit.occupancy_state = "exiting_building"
	unit.occupancy_transition_ticks = 1
	unit.current_task = "Exiting Building"
	state.append_event("unit_ungarrisoned", {
		"unit_id": unit.unit_id,
		"cell": {"x": previous_cell.x, "y": previous_cell.y},
	})
	unit.position = _terrain_database.cell_to_world(previous_cell, state.cell_size)
