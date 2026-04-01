extends "res://tests/test_case.gd"

const TerrainDatabase = preload("res://src/sim/data/terrain_database.gd")
const UnitDatabase = preload("res://src/sim/data/unit_database.gd")
const ScenarioLoader = preload("res://src/sim/data/scenario_loader.gd")
const BattleState = preload("res://src/sim/core/battle_state.gd")
const TerrainVisibilityHelper = preload("res://src/sim/core/terrain_visibility_helper.gd")


func run() -> void:
	var terrain_database := TerrainDatabase.new()
	var unit_database := UnitDatabase.new()
	var scenario := ScenarioLoader.new().load_scenario("res://data/scenarios/village_assault_01.tres")
	var state := BattleState.new()
	state.configure_from_scenario(scenario, unit_database, terrain_database)

	var observer = state.get_unit("blue_inf_1")
	var target = state.get_unit("red_inf_1")
	var helper := TerrainVisibilityHelper.new()

	observer.position = terrain_database.cell_to_world(Vector2i(1, 3), state.cell_size)
	target.position = terrain_database.cell_to_world(Vector2i(5, 3), state.cell_size)
	var forest_result := helper.query_visibility(state, observer, target)
	expect_eq(str(forest_result.get("reason", "")), "soft_concealed", "dense woods should reduce visibility without becoming a hard LOS wall")
	expect_true((forest_result.get("soft_cells", []) as Array).size() >= 1, "soft concealment should report the contributing terrain cells")
	expect_true(str(forest_result.get("explanation", "")).contains("soft concealment"), "soft concealment should carry a readable explanation")

	observer.position = terrain_database.cell_to_world(Vector2i(9, 5), state.cell_size)
	target.position = terrain_database.cell_to_world(Vector2i(14, 5), state.cell_size)
	var building_result := helper.query_visibility(state, observer, target)
	expect_eq(str(building_result.get("reason", "")), "occluded", "buildings should act as hard LOS blockers")
	expect_eq(int(building_result.get("blocking_cell", {}).get("x", -1)), 10, "hard LOS blocking should identify the blocking cell")
	expect_true(str(building_result.get("explanation", "")).contains("hard LOS block"), "hard blockers should carry a readable explanation")

	observer.position = terrain_database.cell_to_world(Vector2i(19, 2), state.cell_size)
	target.position = terrain_database.cell_to_world(Vector2i(14, 3), state.cell_size)
	var hill_result := helper.query_visibility(state, observer, target)
	expect_true(float(hill_result.get("effective_range", 0.0)) > observer.vision_range, "hill cells should extend effective observation range")
	expect_true(float(hill_result.get("observer_modifier", 1.0)) > 1.0, "hill observers should receive a positive visibility modifier")
