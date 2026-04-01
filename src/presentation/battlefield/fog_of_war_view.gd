class_name FogOfWarView
extends Node2D

var _snapshot: Dictionary = {}
var _map_size: Vector2i = Vector2i.ZERO
var _cell_size: int = 64


func set_snapshot(snapshot: Dictionary, map_size: Vector2i, cell_size: int) -> void:
	_snapshot = snapshot
	_map_size = map_size
	_cell_size = cell_size
	queue_redraw()


func _draw() -> void:
	if _map_size == Vector2i.ZERO:
		return

	var rect := Rect2(Vector2.ZERO, Vector2(_map_size.x * _cell_size, _map_size.y * _cell_size))
	draw_rect(rect, Color(0.03, 0.04, 0.05, 0.14))

	for unit in _snapshot.get("visible_friendly_units", []):
		draw_circle(unit.get("position", Vector2.ZERO), 34.0, Color(0.32, 0.63, 0.88, 0.08))
		draw_arc(unit.get("position", Vector2.ZERO), 48.0, 0.0, TAU, 24, Color(0.62, 0.77, 0.92, 0.25), 2.0)

