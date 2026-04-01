extends "res://tests/test_case.gd"

const SimRunner = preload("res://src/sim/core/sim_runner.gd")
const CommandSpec = preload("res://src/sim/model/command_spec.gd")


func run() -> void:
	var runner := SimRunner.new()
	runner.load_default_scenario()

	var unit = runner.battle_state.get_unit("blue_inf_1")
	var hold_command := CommandSpec.hold_position(unit.unit_id, 100, "player")
	runner.issue_command(hold_command)
	runner.step_ticks(1)

	expect_true(unit.manual_control, "player command should enable manual control")
	expect_eq(unit.active_command.command_type, "hold", "hold should become the active player command")

	var released := runner.release_manual_control(unit.unit_id)
	expect_true(released, "manual control release should succeed")
	expect_true(not unit.manual_control, "manual control should be cleared")
	expect_true(unit.active_command == null, "active player command should be cleared when resuming doctrine")

