class_name MapDefinition
extends Resource

@export var map_id: String = ""
@export var display_name: String = ""
@export var map_size: Vector2i = Vector2i(24, 18)
@export var cell_size: int = 64
@export var meters_per_cell: float = 20.0
@export var ground_rows: PackedStringArray = PackedStringArray()
@export var feature_rows: PackedStringArray = PackedStringArray()
@export var named_anchors: Dictionary = {}
@export var feature_metadata: Dictionary = {}
@export var source_metadata: Dictionary = {}
