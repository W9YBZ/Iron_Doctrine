extends "res://tests/test_case.gd"

const SimRunner = preload("res://src/sim/core/sim_runner.gd")
const DoctrineAsset = preload("res://src/sim/doctrine/doctrine_asset.gd")
const DoctrineRule = preload("res://src/sim/doctrine/doctrine_rule.gd")


func run() -> void:
	var runner := SimRunner.new()
	runner.load_default_scenario()
	var unit := runner.battle_state.get_unit("blue_recon_1")
	unit.doctrine = _build_comms_loss_doctrine()
	unit.communication_state = "lost"
	runner.step_ticks(2)

	expect_true(unit.doctrine != null, "recon unit should retain a doctrine")
	expect_true(unit.active_command != null, "comms-loss fallback should enqueue a doctrine command")
	expect_eq(unit.active_command.command_type, "hold", "comms-loss doctrine should push the unit into hold posture")
	expect_true(_has_decision_for_rule(runner.battle_state.decision_log, unit.unit_id, "fallback_hold_when_comms_lost"), "decision log should record the fallback rule evaluation")


func _build_comms_loss_doctrine() -> DoctrineAsset:
	var doctrine := DoctrineAsset.new()
	doctrine.doctrine_id = "test_comms_fallback"
	doctrine.display_name = "Test Comms Fallback"

	var rule := DoctrineRule.new()
	rule.rule_id = "fallback_hold_when_comms_lost"
	rule.priority = 100
	rule.condition_key = "comms_lost"
	rule.action_key = "hold_position"
	doctrine.rules = [rule]
	return doctrine


func _has_decision_for_rule(decision_log: Array[Dictionary], unit_id: String, rule_id: String) -> bool:
	for entry in decision_log:
		if str(entry.get("unit_id", "")) == unit_id and str(entry.get("rule_id", "")) == rule_id:
			return true
	return false
