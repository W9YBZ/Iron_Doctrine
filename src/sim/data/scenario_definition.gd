class_name ScenarioDefinition
extends Resource

const MapDefinition = preload("res://src/sim/data/map_definition.gd")

@export var scenario_id: String = ""
@export var display_name: String = ""
@export var seed: int = 42
@export var map_definition: MapDefinition
@export var map_size: Vector2i = Vector2i(24, 18)
@export var cell_size: int = 64
@export var meters_per_cell: float = 20.0
@export var terrain_rows: PackedStringArray = PackedStringArray()
@export var unit_entries: Array[Dictionary] = []
@export var objectives: PackedStringArray = PackedStringArray()
@export var objective_points: Dictionary = {}
@export var objective_zone_cells: Dictionary = {}
@export var objective_capture_ticks: int = 1
@export var default_blue_doctrine_path: String = ""
@export var default_red_doctrine_path: String = ""


func resolve_map_definition() -> MapDefinition:
	if map_definition != null:
		return map_definition

	var legacy_map := MapDefinition.new()
	legacy_map.map_id = "%s_legacy_map" % scenario_id
	legacy_map.display_name = "%s Legacy Map" % display_name
	legacy_map.map_size = map_size
	legacy_map.cell_size = cell_size
	legacy_map.meters_per_cell = meters_per_cell
	legacy_map.named_anchors = objective_points.duplicate(true)
	legacy_map.ground_rows = _legacy_ground_rows()
	legacy_map.feature_rows = _legacy_feature_rows()
	legacy_map.source_metadata = {
		"source_kind": "legacy_scenario_rows",
		"scenario_id": scenario_id,
	}
	return legacy_map


func _legacy_ground_rows() -> PackedStringArray:
	var rows := PackedStringArray()
	for row in terrain_rows:
		var converted := ""
		for index in range(row.length()):
			var symbol := row.substr(index, 1)
			match symbol:
				"r":
					converted += "r"
				"h":
					converted += "h"
				"u":
					converted += "u"
				"f":
					converted += "."
				"b":
					converted += "."
				_:
					converted += "."
		rows.append(converted)
	return rows


func _legacy_feature_rows() -> PackedStringArray:
	var rows := PackedStringArray()
	for row in terrain_rows:
		var converted := ""
		for index in range(row.length()):
			var symbol := row.substr(index, 1)
			match symbol:
				"f":
					converted += "f"
				"b":
					converted += "b"
				_:
					converted += "."
		rows.append(converted)
	return rows
