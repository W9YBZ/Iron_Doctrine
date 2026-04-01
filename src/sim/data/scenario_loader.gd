class_name ScenarioLoader
extends RefCounted

const ScenarioDefinition = preload("res://src/sim/data/scenario_definition.gd")
const MapDefinition = preload("res://src/sim/data/map_definition.gd")

const DEFAULT_SCENARIO_PATH := "res://data/scenarios/village_assault_01.tres"


func load_default_scenario() -> ScenarioDefinition:
	return load_scenario(DEFAULT_SCENARIO_PATH)


func load_scenario(path: String) -> ScenarioDefinition:
	if ResourceLoader.exists(path):
		return load(path) as ScenarioDefinition
	return _fallback_scenario()


func _fallback_scenario() -> ScenarioDefinition:
	var scenario := ScenarioDefinition.new()
	var map_definition := MapDefinition.new()
	scenario.scenario_id = "fallback"
	scenario.display_name = "Fallback Skirmish"
	map_definition.map_id = "fallback_map"
	map_definition.display_name = "Fallback Skirmish Map"
	map_definition.map_size = Vector2i(12, 8)
	map_definition.cell_size = 64
	map_definition.meters_per_cell = 20.0
	map_definition.ground_rows = PackedStringArray([
		"...rrr......",
		"...rrr......",
		"........hhhh",
		"........hhhh",
		"......hhhh..",
		"............",
		"............",
		"............",
	])
	map_definition.feature_rows = PackedStringArray([
		"............",
		"............",
		"..fff...bbb.",
		"..fff...bbb.",
		"............",
		"..bbb.......",
		"..bbb.......",
		"............",
	])
	map_definition.named_anchors = {
		"ridge_alpha": Vector2(512, 256),
		"village_center": Vector2(640, 448),
	}
	map_definition.source_metadata = {
		"source_kind": "fallback_builtin",
	}
	scenario.map_definition = map_definition
	scenario.default_blue_doctrine_path = "res://data/doctrines/assault_default.tres"
	scenario.default_red_doctrine_path = "res://data/doctrines/recon_default.tres"
	scenario.objectives = PackedStringArray(["Secure ridge", "Hold village road"])
	scenario.objective_points = {
		"ridge_alpha": Vector2(512, 256),
		"village_center": Vector2(640, 448),
	}
	scenario.unit_entries = [
		{"unit_id": "blue_inf_1", "team_id": "blue", "squad_id": "blue_alpha", "blueprint_id": "infantry_squad", "position": Vector2(128, 448)},
		{"unit_id": "blue_tank_1", "team_id": "blue", "squad_id": "blue_armor", "blueprint_id": "tank_section", "position": Vector2(128, 576)},
		{"unit_id": "red_inf_1", "team_id": "red", "squad_id": "red_alpha", "blueprint_id": "infantry_squad", "position": Vector2(768, 192)},
		{"unit_id": "red_at_1", "team_id": "red", "squad_id": "red_support", "blueprint_id": "at_team", "position": Vector2(704, 384)},
	]
	return scenario
