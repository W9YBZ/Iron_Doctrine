class_name UnitView
extends Area2D

const UnitState = preload("res://src/sim/model/unit_state.gd")
const UnitSymbolCatalog = preload("res://src/presentation/battlefield/unit_symbol_catalog.gd")

signal clicked(unit_id: String, button_index: int)

@onready var _collision_shape: CollisionShape2D = $CollisionShape2D
@onready var _label: Label = $Label

var unit_id: String = ""
var team_id: String = ""
var _blueprint_id: String = ""
var _element_kind: String = "vehicle"
var _health_ratio: float = 1.0
var _selected: bool = false
var _alive: bool = true
var _cell_size: int = 64
var _fill_radius: float = 14.0
var _ring_radius: float = 18.0
var _ring_width: float = 3.0
var _symbol_texture: Texture2D = null
var _symbol_max_dimension: float = 24.0
var _symbol_draw_size: Vector2 = Vector2(24.0, 24.0)
var _symbol_draw_offset: Vector2 = Vector2.ZERO


func _ready() -> void:
	input_pickable = true
	input_event.connect(_on_input_event)


func sync_from_unit(unit: UnitState, selected: bool, cell_size: int) -> void:
	unit_id = unit.unit_id
	team_id = unit.team_id
	_blueprint_id = unit.blueprint_id
	_element_kind = unit.element_kind
	position = unit.position
	_selected = selected
	_alive = unit.is_alive()
	_health_ratio = clampf(unit.health / maxf(unit.health_max, 1.0), 0.0, 1.0)
	_cell_size = max(cell_size, 12)
	_symbol_texture = UnitSymbolCatalog.texture_for_unit(_blueprint_id, team_id)
	_update_display_metrics(unit)
	_label.text = unit.display_name
	var label_scale := clampf(float(_cell_size) / 64.0, 0.65, 1.0)
	_label.scale = Vector2.ONE * label_scale
	var label_width := _label.get_minimum_size().x * label_scale
	_label.position = Vector2(-label_width * 0.5, _symbol_draw_offset.y + (_symbol_draw_size.y * 0.5) + maxf(float(_cell_size) * 0.2, 4.0))
	var circle_shape := _collision_shape.shape as CircleShape2D
	if circle_shape != null:
		var pick_radius := maxf(maxf(_symbol_draw_size.x, _symbol_draw_size.y) * 0.5, _ring_radius) + maxf(float(_cell_size) * 0.12, 2.0)
		circle_shape.radius = minf(unit.selection_radius, pick_radius)
	queue_redraw()


func _draw() -> void:
	if _symbol_texture != null:
		var symbol_rect := Rect2((-_symbol_draw_size * 0.5) + _symbol_draw_offset, _symbol_draw_size)
		draw_texture_rect(_symbol_texture, symbol_rect, false, Color(1.0, 1.0, 1.0, 1.0 if _alive else 0.45))
		if _selected:
			_draw_selection_brackets(symbol_rect)
		return

	var base_color := Color(0.31, 0.67, 0.9, 1.0) if team_id == "blue" else Color(0.88, 0.34, 0.31, 1.0)
	if not _alive:
		base_color = base_color.darkened(0.55)
	var fill_color := base_color.lerp(Color.BLACK, 1.0 - _health_ratio)
	var outline_color := base_color if _selected else Color(0.15, 0.17, 0.18, 0.8)
	if _element_kind == "vehicle":
		var fill_rect := Rect2(Vector2(-_fill_radius, -_fill_radius), Vector2.ONE * (_fill_radius * 2.0))
		var outline_rect := Rect2(Vector2(-_ring_radius, -_ring_radius), Vector2.ONE * (_ring_radius * 2.0))
		draw_rect(fill_rect, fill_color, true)
		if _selected:
			_draw_selection_brackets(outline_rect)
		else:
			draw_rect(outline_rect, outline_color, false, _ring_width)
	else:
		draw_circle(Vector2.ZERO, _fill_radius, fill_color)
		if _selected:
			_draw_selection_brackets(Rect2(Vector2(-_ring_radius, -_ring_radius), Vector2.ONE * (_ring_radius * 2.0)))
		else:
			draw_arc(Vector2.ZERO, _ring_radius, 0.0, TAU, 24, outline_color, _ring_width)


func _update_display_metrics(unit: UnitState) -> void:
	var max_ring_radius := maxf(unit.selection_radius, 6.0)
	_ring_radius = clampf(float(_cell_size) * 0.38, 6.0, max_ring_radius)
	_ring_width = clampf(float(_cell_size) * 0.1, 2.0, 3.5)
	_fill_radius = maxf(_ring_radius - _ring_width, 3.5)
	_symbol_max_dimension = clampf(float(_cell_size) * 1.7, 22.0, 52.0)
	_symbol_draw_size = Vector2(_symbol_max_dimension, _symbol_max_dimension)
	_symbol_draw_offset = Vector2.ZERO
	if _symbol_texture != null:
		var texture_size := _symbol_texture.get_size()
		if texture_size.x > 0.0 and texture_size.y > 0.0:
			var scale := _symbol_max_dimension / maxf(texture_size.x, texture_size.y)
			_symbol_draw_size = texture_size * scale
			var anchor_offset_norm_y := UnitSymbolCatalog.anchor_offset_norm_y_for_unit(_blueprint_id, team_id)
			_symbol_draw_offset.y = anchor_offset_norm_y * _symbol_max_dimension


func _draw_selection_brackets(target_rect: Rect2) -> void:
	var padding := maxf(float(_cell_size) * 0.14, 2.0)
	var bracket_rect := target_rect.grow(padding)
	var color := Color(0.97, 0.87, 0.34, 0.96)
	var shadow := Color(0.05, 0.07, 0.08, 0.55)
	var thickness := maxf(_ring_width - 0.5, 1.5)
	var corner_len := clampf(minf(bracket_rect.size.x, bracket_rect.size.y) * 0.28, 5.0, 12.0)

	_draw_bracket_corner(bracket_rect.position, Vector2.RIGHT, Vector2.DOWN, color, shadow, thickness, corner_len)
	_draw_bracket_corner(Vector2(bracket_rect.end.x, bracket_rect.position.y), Vector2.LEFT, Vector2.DOWN, color, shadow, thickness, corner_len)
	_draw_bracket_corner(Vector2(bracket_rect.position.x, bracket_rect.end.y), Vector2.RIGHT, Vector2.UP, color, shadow, thickness, corner_len)
	_draw_bracket_corner(bracket_rect.end, Vector2.LEFT, Vector2.UP, color, shadow, thickness, corner_len)


func _draw_bracket_corner(origin: Vector2, horizontal_dir: Vector2, vertical_dir: Vector2, color: Color, shadow: Color, thickness: float, corner_len: float) -> void:
	var shadow_offset := Vector2.ONE
	draw_line(origin + shadow_offset, origin + (horizontal_dir * corner_len) + shadow_offset, shadow, thickness + 1.0)
	draw_line(origin + shadow_offset, origin + (vertical_dir * corner_len) + shadow_offset, shadow, thickness + 1.0)
	draw_line(origin, origin + (horizontal_dir * corner_len), color, thickness)
	draw_line(origin, origin + (vertical_dir * corner_len), color, thickness)


func _on_input_event(_viewport: Node, event: InputEvent, _shape_index: int) -> void:
	if event is InputEventMouseButton and event.pressed:
		clicked.emit(unit_id, event.button_index)
		get_viewport().set_input_as_handled()
