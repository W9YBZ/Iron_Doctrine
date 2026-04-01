extends "res://tests/test_case.gd"

const GameSession = preload("res://src/app/game_session.gd")


func run() -> void:
	var session := GameSession.new()
	session.load_default_scenario()

	var unit = session.get_battle_state().get_unit("blue_inf_1")
	var issued := session.issue_occupy_nearest_objective(unit.unit_id)
	session.step(0.2)

	expect_true(issued, "occupy-nearest-objective helper should issue a command")
	expect_true(unit.manual_control, "occupy helper should count as player manual control")
	expect_eq(unit.active_command.command_type, "occupy", "nearest objective helper should enqueue an occupy command")
	expect_true(unit.target_position != unit.position, "occupy should target an objective position away from the current location")
