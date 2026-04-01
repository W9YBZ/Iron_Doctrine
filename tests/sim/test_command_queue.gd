extends "res://tests/test_case.gd"

const UnitState = preload("res://src/sim/model/unit_state.gd")
const CommandSpec = preload("res://src/sim/model/command_spec.gd")


func run() -> void:
	var unit := UnitState.new()
	unit.unit_id = "blue_inf_1"

	var low_priority := CommandSpec.move_to(unit.unit_id, Vector2(64, 64), 20, "test")
	var high_priority := CommandSpec.withdraw(unit.unit_id, Vector2(16, 16), 90, "test")
	unit.enqueue_command(low_priority)
	unit.enqueue_command(high_priority)
	unit.sort_command_queue()

	expect_eq(unit.command_queue[0].command_type, "withdraw", "higher priority command should sort first")
