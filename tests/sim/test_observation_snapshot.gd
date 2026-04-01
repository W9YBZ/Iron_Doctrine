extends "res://tests/test_case.gd"

const TerrainDatabase = preload("res://src/sim/data/terrain_database.gd")
const UnitDatabase = preload("res://src/sim/data/unit_database.gd")
const ScenarioLoader = preload("res://src/sim/data/scenario_loader.gd")
const BattleState = preload("res://src/sim/core/battle_state.gd")


func run() -> void:
	var terrain_database := TerrainDatabase.new()
	var unit_database := UnitDatabase.new()
	var scenario := ScenarioLoader.new().load_default_scenario()

	var state := BattleState.new()
	state.configure_from_scenario(scenario, unit_database, terrain_database)

	var observation := state.build_observation("blue", terrain_database)
	expect_eq(observation.team_id, "blue", "observation should preserve the requesting team")
	expect_true(observation.visible_friendly_units.size() >= 1, "observation should include visible friendlies")
	var first_friendly: Dictionary = observation.visible_friendly_units[0]
	var weapon_summary: Array = first_friendly.get("weapon_summary", [])
	expect_true(not weapon_summary.is_empty(), "observation should expose simplified friendly weapon summaries for debugging and python clients")
	expect_true(first_friendly.has("armor_profile"), "observation should include armor summaries alongside unit status")
