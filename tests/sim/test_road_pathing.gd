extends "res://tests/test_case.gd"

const TerrainDatabase = preload("res://src/sim/data/terrain_database.gd")
const UnitDatabase = preload("res://src/sim/data/unit_database.gd")
const BattleState = preload("res://src/sim/core/battle_state.gd")
const GridPathfinder = preload("res://src/sim/core/grid_pathfinder.gd")
const ScenarioDefinition = preload("res://src/sim/data/scenario_definition.gd")
const MapDefinition = preload("res://src/sim/data/map_definition.gd")


func run() -> void:
	var terrain_database := TerrainDatabase.new()
	var unit_database := UnitDatabase.new()
	var scenario := ScenarioDefinition.new()
	var map_definition := MapDefinition.new()
	map_definition.map_id = "road_bias_test_map"
	map_definition.display_name = "Road Bias Test Map"
	map_definition.map_size = Vector2i(10, 5)
	map_definition.cell_size = 64
	map_definition.ground_rows = PackedStringArray([
		"..........",
		"..........",
		"rrrrrrrrrr",
		"..........",
		"..........",
	])
	map_definition.feature_rows = PackedStringArray([
		"..........",
		"..........",
		"..........",
		"..........",
		"..........",
	])
	scenario.scenario_id = "road_bias_test"
	scenario.display_name = "Road Bias Test"
	scenario.map_definition = map_definition
	scenario.unit_entries = [
		{
			"unit_id": "blue_inf_1",
			"team_id": "blue",
			"squad_id": "blue_alpha",
			"blueprint_id": "infantry_squad",
			"position": Vector2(32, 96),
		},
		{
			"unit_id": "blue_recon_1",
			"team_id": "blue",
			"squad_id": "blue_recon",
			"blueprint_id": "scout_car",
			"position": Vector2(32, 96),
		},
	]
	var state := BattleState.new()
	state.configure_from_scenario(scenario, unit_database, terrain_database)

	var start_cell := Vector2i(0, 1)
	var goal_cell := Vector2i(9, 1)
	var start_position := terrain_database.cell_to_world(start_cell, state.cell_size)
	var goal_position := terrain_database.cell_to_world(goal_cell, state.cell_size)

	var wheeled = state.get_unit("blue_recon_1")
	var foot = state.get_unit("blue_inf_1")
	wheeled.position = start_position
	foot.position = start_position

	var pathfinder := GridPathfinder.new()
	var wheeled_result := pathfinder.find_path(state, wheeled, start_position, goal_position)
	var foot_result := pathfinder.find_path(state, foot, start_position, goal_position)

	var wheeled_road_cells := _count_road_cells(wheeled_result.get("cells", []), terrain_database, state)
	var foot_road_cells := _count_road_cells(foot_result.get("cells", []), terrain_database, state)

	expect_eq(str(wheeled_result.get("reason", "")), "road_priority", "wheeled units should prefer road routes when a meaningful road exists")
	expect_true(bool(wheeled_result.get("road_bias", false)), "wheeled routing should report road usage")
	expect_eq(str(foot_result.get("reason", "")), "direct", "foot units should not detour just to hug a road")
	expect_true(wheeled_road_cells > foot_road_cells, "wheeled paths should include more road cells than foot paths on the same route")
	expect_eq(foot_road_cells, 0, "foot units should stay off-road when the road path is a meaningful detour")
	expect_true(int(wheeled_result.get("summary", {}).get("road_cells_used", 0)) > 0, "path summaries should report road usage explicitly")
	expect_true(float(wheeled_result.get("summary", {}).get("estimated_cost", 0.0)) > 0.0, "path summaries should include estimated route cost")


func _count_road_cells(path_cells: Array, terrain_database: TerrainDatabase, state: BattleState) -> int:
	var count := 0
	for cell_value in path_cells:
		if terrain_database.has_road_tag(state, cell_value as Vector2i):
			count += 1
	return count
