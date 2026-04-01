extends "res://tests/test_case.gd"

const UnitState = preload("res://src/sim/model/unit_state.gd")
const BattleState = preload("res://src/sim/core/battle_state.gd")
const DoctrineRule = preload("res://src/sim/doctrine/doctrine_rule.gd")
const DoctrineConditions = preload("res://src/sim/doctrine/conditions.gd")
const DoctrineActions = preload("res://src/sim/doctrine/actions.gd")
const TerrainDatabase = preload("res://src/sim/data/terrain_database.gd")
const UnitDatabase = preload("res://src/sim/data/unit_database.gd")
const ScenarioLoader = preload("res://src/sim/data/scenario_loader.gd")


func run() -> void:
	var unit := UnitState.new()
	unit.unit_id = "blue_recon_1"
	unit.visible_enemy_ids = ["red_inf_1"]

	var state := BattleState.new()
	var rule := DoctrineRule.new()
	rule.rule_id = "test_withdraw"
	rule.condition_key = "enemy_visible"
	rule.action_key = "withdraw_short"
	rule.priority = 90

	expect_true(DoctrineConditions.evaluate(unit, state, rule), "enemy_visible should match once a contact exists")

	var command := DoctrineActions.build_command(unit, state, rule)
	expect_eq(command.command_type, "withdraw", "recon doctrine should build a withdraw command")

	var terrain_database := TerrainDatabase.new()
	var unit_database := UnitDatabase.new()
	var scenario := ScenarioLoader.new().load_scenario("res://data/scenarios/crossroads_contact_01.tres")
	var configured_state := BattleState.new()
	configured_state.configure_from_scenario(scenario, unit_database, terrain_database)

	var infantry = configured_state.get_unit("blue_inf_1")
	var occupy_rule := DoctrineRule.new()
	occupy_rule.rule_id = "test_occupy_objective"
	occupy_rule.condition_key = "always"
	occupy_rule.action_key = "occupy_objective"
	occupy_rule.action_params = {"objective": "warehouse_block"}

	var occupy_command := DoctrineActions.build_command(infantry, configured_state, occupy_rule)
	var occupy_cell := terrain_database.world_to_cell(occupy_command.target_position, configured_state.cell_size)
	expect_eq(occupy_command.command_type, "occupy", "occupy_objective should still emit an occupy command")
	expect_true(terrain_database.is_garrisonable_cell(configured_state, occupy_cell), "foot doctrine should snap building-capable units to a garrisonable cell near the objective")

	var fallback_rule := DoctrineRule.new()
	fallback_rule.rule_id = "test_missing_objective"
	fallback_rule.condition_key = "always"
	fallback_rule.action_key = "occupy_objective"
	fallback_rule.action_params = {"objective": "village_center"}

	var fallback_command := DoctrineActions.build_command(infantry, configured_state, fallback_rule)
	expect_true(fallback_command.target_position != infantry.position, "missing objective ids should fall back to the nearest authored objective instead of stalling")
