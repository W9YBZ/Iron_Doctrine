class_name ThreatOverlay
extends Node2D

const DebugTextFormatter = preload("res://src/presentation/ui/debug_text_formatter.gd")

var _contacts: Array = []
var _recent_events: Array[Dictionary] = []
var _unit_positions: Dictionary = {}


func set_contacts(contacts: Array, recent_events: Array = [], units: Array = []) -> void:
	_contacts = contacts
	_recent_events = []
	for event in recent_events:
		_recent_events.append(event.duplicate(true))
	_unit_positions.clear()
	for unit in units:
		_unit_positions[unit.unit_id] = unit.position
	queue_redraw()


func _draw() -> void:
	for contact in _contacts:
		var position: Vector2 = contact.get("position", Vector2.ZERO)
		draw_arc(position, 18.0, 0.0, TAU, 24, Color(0.88, 0.35, 0.3, 0.6), 2.0)
		draw_line(position + Vector2(-8, 0), position + Vector2(8, 0), Color(0.95, 0.56, 0.5, 0.7), 2.0)
		draw_line(position + Vector2(0, -8), position + Vector2(0, 8), Color(0.95, 0.56, 0.5, 0.7), 2.0)

	for event in _recent_events:
		var event_type := str(event.get("type", ""))
		if not DebugTextFormatter.is_highlight_event(event_type):
			continue
		_draw_highlight_event(event_type, event.get("payload", {}))


func _draw_highlight_event(event_type: String, payload: Dictionary) -> void:
	match event_type:
		"enemy_spotted":
			_draw_link_highlight(event_type, payload.get("spotter_id", ""), payload.get("enemy_id", ""))
		"weapon_fired":
			_draw_link_highlight(event_type, payload.get("attacker_id", ""), payload.get("target_id", ""))
		"unit_hit":
			_draw_link_highlight(event_type, payload.get("attacker_id", ""), payload.get("target_id", ""))
		"suppression_high":
			_draw_unit_ring(event_type, payload.get("unit_id", ""), 34.0)
		"unit_destroyed":
			_draw_unit_ring(event_type, payload.get("unit_id", ""), 42.0)
			_draw_unit_cross(payload.get("unit_id", ""), DebugTextFormatter.event_color(event_type))


func _draw_link_highlight(event_type: String, from_unit_id: String, to_unit_id: String) -> void:
	if not _unit_positions.has(from_unit_id) or not _unit_positions.has(to_unit_id):
		return
	var from_position: Vector2 = _unit_positions[from_unit_id]
	var to_position: Vector2 = _unit_positions[to_unit_id]
	var color := DebugTextFormatter.event_color(event_type)
	draw_line(from_position, to_position, color, 3.0)
	_draw_ring_at(from_position, 24.0, color)
	_draw_ring_at(to_position, 28.0, color)
	_draw_event_label((from_position + to_position) * 0.5, DebugTextFormatter.event_marker(event_type), color)


func _draw_unit_ring(event_type: String, unit_id: String, radius: float) -> void:
	if not _unit_positions.has(unit_id):
		return
	_draw_ring_at(_unit_positions[unit_id], radius, DebugTextFormatter.event_color(event_type))
	_draw_event_label(_unit_positions[unit_id] + Vector2(24, -28), DebugTextFormatter.event_marker(event_type), DebugTextFormatter.event_color(event_type))


func _draw_unit_cross(unit_id: String, color: Color) -> void:
	if not _unit_positions.has(unit_id):
		return
	var position: Vector2 = _unit_positions[unit_id]
	draw_line(position + Vector2(-16, -16), position + Vector2(16, 16), color, 4.0)
	draw_line(position + Vector2(-16, 16), position + Vector2(16, -16), color, 4.0)


func _draw_ring_at(position: Vector2, radius: float, color: Color) -> void:
	draw_arc(position, radius, 0.0, TAU, 24, color, 3.0)


func _draw_event_label(position: Vector2, text: String, color: Color) -> void:
	var font = ThemeDB.fallback_font
	if font == null:
		return
	var font_size := maxi(ThemeDB.fallback_font_size - 2, 12)
	draw_string(font, position, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, color)
