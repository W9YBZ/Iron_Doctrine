extends "res://tests/test_case.gd"

const GameSession = preload("res://src/app/game_session.gd")


func run() -> void:
	var session := GameSession.new()
	session.load_scenario("res://data/scenarios/benchmark_fair_crossroads_5m_01.tres")

	var changed := session.set_doctrine_variant(
		"blue_tank_1",
		{
			"base_doctrine_path": "res://data/doctrines/assault_default.tres",
			"doctrine_id": "test_assault_variant",
			"display_name": "Test Assault Variant",
			"rule_overrides": {
				"assault_pull_back_when_suppressed": {
					"condition_params": {
						"threshold": 60.0,
					},
					"action_params": {
						"distance": 224.0,
					},
				},
				"assault_engage_spotted_enemy": {
					"priority": 85,
				},
			},
		}
	)
	expect_true(changed, "set_doctrine_variant should accept an in-memory doctrine variant")

	var tank := session.get_battle_state().get_unit("blue_tank_1")
	expect_eq(tank.doctrine.doctrine_id, "test_assault_variant", "variant doctrine id should be applied")
	expect_eq(tank.doctrine.display_name, "Test Assault Variant", "variant display name should be applied")

	var pull_back_rule = _find_rule(tank.doctrine.rules, "assault_pull_back_when_suppressed")
	expect_true(pull_back_rule != null, "variant should keep the base pull-back rule")
	expect_near(
		float(pull_back_rule.condition_params.get("threshold", 0.0)),
		60.0,
		0.01,
		"variant should override nested condition params"
	)
	expect_near(
		float(pull_back_rule.action_params.get("distance", 0.0)),
		224.0,
		0.01,
		"variant should override nested action params"
	)

	var engage_rule = _find_rule(tank.doctrine.rules, "assault_engage_spotted_enemy")
	expect_eq(engage_rule.priority, 85, "variant should override rule priority")

	var red_tank := session.get_battle_state().get_unit("red_tank_1")
	expect_eq(red_tank.doctrine.display_name, "Assault Default", "variant injection should not affect other units")

	expect_true(
		not session.set_doctrine_variant("blue_tank_1", {"base_doctrine_path": "res://missing_doctrine.tres"}),
		"set_doctrine_variant should reject missing base doctrine paths"
	)


func _find_rule(rules: Array, rule_id: String):
	for rule in rules:
		if rule.rule_id == rule_id:
			return rule
	return null
