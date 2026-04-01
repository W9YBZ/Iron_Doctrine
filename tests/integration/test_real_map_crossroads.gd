extends "res://tests/test_case.gd"

const SimRunner = preload("res://src/sim/core/sim_runner.gd")
const TerrainDatabase = preload("res://src/sim/data/terrain_database.gd")
const CommandSpec = preload("res://src/sim/model/command_spec.gd")

const SCENARIO_PATH := "res://data/scenarios/real_map_crossroads_01.tres"


func run() -> void:
	var runner := SimRunner.new()
	runner.load_scenario(SCENARIO_PATH)
	var state = runner.battle_state
	var terrain_database := TerrainDatabase.new()

	expect_eq(state.map_definition.map_id, "real_map_crossroads_01", "real map scenario should resolve the imported map")
	expect_near(state.map_definition.meters_per_cell, 20.0, 0.001, "imported maps should expose the formal meters_per_cell scale")
	expect_eq(str(state.map_definition.source_metadata.get("source_kind", "")), "frozen_real_map_import", "imported maps should retain source metadata")
	expect_eq(str(state.map_definition.source_metadata.get("elevation_input", "")), "data/frozen_inputs/real_map_crossroads_01/elevation_grid.json", "imported maps should retain the frozen elevation input path")
	expect_true(terrain_database.has_road_tag(state, Vector2i(8, 4)), "crossroads cell should import as road")
	expect_true(terrain_database.is_building_cell(state, Vector2i(4, 4)), "crossroads house should import as building")
	expect_true(terrain_database.is_building_cell(state, Vector2i(12, 8)), "warehouse block should import as building")
	expect_eq(str(terrain_database.get_cell_info(state, Vector2i(2, 3)).get("ground_type", "")), "hill", "elevation grid should compile to hill ground")
	expect_true(float(terrain_database.movement_cost_for_cell(state, Vector2i(2, 3), "wheeled")) > float(terrain_database.movement_cost_for_cell(state, Vector2i(0, 0), "wheeled")), "hill cells should be more expensive for wheeled movement than open ground")

	var recon = state.get_unit("blue_recon_1")
	expect_true(float(terrain_database.observer_visibility_modifier_for_unit(state, recon)) > 1.0, "a unit starting on an imported hill cell should gain observer visibility benefit")

	runner.issue_command(CommandSpec.move_to("blue_tank_1", terrain_database.cell_to_world(Vector2i(8, 4), state.cell_size), 95, "player"))
	runner.step_ticks(1)

	var tank = state.get_unit("blue_tank_1")
	expect_true(not tank.path_cells.is_empty(), "tank should plan a path on the imported real map")
	expect_eq(tank.path_reason, "road_assist", "tank should still recognize the imported road corridor")
	expect_true(float(tank.path_summary.get("detour_ratio", 1.0)) > 1.0, "tank path should detour around the imported building block")
	for path_cell in tank.path_cells:
		expect_true(not terrain_database.is_building_cell(state, path_cell), "planned path should not route through imported buildings")
