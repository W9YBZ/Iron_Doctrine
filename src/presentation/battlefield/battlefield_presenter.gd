class_name BattlefieldPresenter
extends Node2D

const UNIT_VIEW_SCENE := preload("res://scenes/battlefield/unit_view.tscn")
const SelectionController = preload("res://src/presentation/ui/selection_controller.gd")

@onready var _units_root: Node2D = $Units
@onready var _map_layer = $MapLayer
@onready var _fog_of_war = $FogOfWar
@onready var _threat_overlay = $ThreatOverlay

var _game_session = null
var _selection_controller := SelectionController.new()
var _unit_views: Dictionary = {}


func _ready() -> void:
	var bootstrap := get_node_or_null("/root/Bootstrap")
	if bootstrap != null:
		_game_session = bootstrap.get_game_session()
	if _game_session != null:
		_game_session.selection_changed.connect(_on_selection_changed)
	set_process(true)
	set_process_unhandled_input(true)


func _process(_delta: float) -> void:
	if _game_session == null:
		return
	var state = _game_session.get_battle_state()
	_map_layer.sync_from_battle_state(state)
	_sync_unit_views(state)
	var observation = _game_session.get_observation("blue")
	_fog_of_war.set_snapshot(observation, state.map_size, state.cell_size)
	_threat_overlay.set_contacts(
		observation.get("visible_enemy_units", []),
		_game_session.get_recent_events(6),
		state.all_units()
	)
	queue_redraw()


func _sync_unit_views(state) -> void:
	var seen: Dictionary = {}
	for unit in state.all_units():
		seen[unit.unit_id] = true
		if not _unit_views.has(unit.unit_id):
			var view = UNIT_VIEW_SCENE.instantiate()
			view.clicked.connect(_on_unit_view_clicked)
			_units_root.add_child(view)
			_unit_views[unit.unit_id] = view
		var unit_view = _unit_views[unit.unit_id]
		unit_view.sync_from_unit(unit, state.selected_unit_id == unit.unit_id, state.cell_size)

	for unit_id in _unit_views.keys():
		if seen.has(unit_id):
			continue
		var stale_view: Node = _unit_views[unit_id]
		stale_view.queue_free()
		_unit_views.erase(unit_id)


func _unhandled_input(event: InputEvent) -> void:
	if _game_session == null:
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_game_session.clear_selection()
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_RIGHT and _selection_controller.has_selection():
			var selected_unit = _game_session.get_selected_unit()
			if selected_unit != null and selected_unit.team_id == "blue":
				if event.ctrl_pressed:
					_game_session.issue_occupy_command(selected_unit.unit_id, get_global_mouse_position())
				else:
					_game_session.issue_move_command(selected_unit.unit_id, get_global_mouse_position())
				get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo:
		_handle_command_hotkey(event)


func _on_unit_view_clicked(unit_id: String, button_index: int) -> void:
	if button_index == MOUSE_BUTTON_LEFT:
		_game_session.select_unit(unit_id)
	elif button_index == MOUSE_BUTTON_RIGHT:
		var selected_unit = _game_session.get_selected_unit()
		var clicked_unit = _game_session.get_battle_state().get_unit(unit_id)
		if selected_unit != null and clicked_unit != null and selected_unit.team_id == "blue" and clicked_unit.team_id != selected_unit.team_id:
			_game_session.issue_engage_command(selected_unit.unit_id, clicked_unit.unit_id)


func _on_selection_changed(selected_unit_id: String) -> void:
	_selection_controller.set_selected(selected_unit_id)


func _handle_command_hotkey(event: InputEventKey) -> void:
	var selected_unit = _game_session.get_selected_unit()
	if selected_unit == null or selected_unit.team_id != "blue":
		return

	match event.keycode:
		KEY_H:
			_game_session.issue_hold_command(selected_unit.unit_id)
		KEY_A:
			_game_session.issue_engage_command(selected_unit.unit_id)
		KEY_R:
			_game_session.issue_withdraw_command(selected_unit.unit_id)
		KEY_O:
			_game_session.issue_occupy_nearest_objective(selected_unit.unit_id)
		KEY_SPACE:
			_game_session.release_manual_control(selected_unit.unit_id)
		_:
			return

	get_viewport().set_input_as_handled()


func _draw() -> void:
	if _game_session == null:
		return

	var state = _game_session.get_battle_state()
	if state.map_size == Vector2i.ZERO:
		return

	for objective_name in state.objective_points.keys():
		_draw_objective_capture_overlay(state, str(objective_name))
	_draw_command_markers(state)


func _draw_objective_capture_overlay(state, objective_name: String) -> void:
	var point: Vector2 = state.objective_points[objective_name]
	var control_state: Dictionary = state.ensure_objective_control_state(objective_name)
	var zone_cells: Array = control_state.get("zone_cells", [])
	var capture_threshold_ticks := int(control_state.get("capture_threshold_ticks", 1))
	var controller := str(control_state.get("controller", "neutral"))
	var capture_team := str(control_state.get("capture_team", ""))
	var progress_ticks := int(control_state.get("blue_progress_ticks", 0)) if capture_team == "blue" else int(control_state.get("red_progress_ticks", 0))
	var zone_rect := _objective_zone_rect(state, zone_cells)
	var controller_color := _objective_controller_color(controller)
	var capture_color := _objective_controller_color(capture_team)
	var objective_radius := clampf(float(state.cell_size) * 1.3, 10.0, 24.0)
	var objective_thickness := clampf(float(state.cell_size) * 0.16, 2.0, 3.0)
	var objective_color := Color(0.95, 0.81, 0.3, 0.8)

	if zone_rect.size != Vector2.ZERO:
		draw_rect(zone_rect, Color(controller_color.r, controller_color.g, controller_color.b, 0.08), true)
		draw_rect(zone_rect, Color(objective_color.r, objective_color.g, objective_color.b, 0.4), false, maxf(objective_thickness, 1.0))
		var bar_margin := clampf(float(state.cell_size) * 0.14, 2.0, 6.0)
		var bar_height := clampf(float(state.cell_size) * 0.16, 3.0, 7.0)
		var bar_rect := Rect2(zone_rect.position.x + bar_margin, zone_rect.position.y - bar_height - bar_margin, maxf(zone_rect.size.x - bar_margin * 2.0, 8.0), bar_height)
		draw_rect(bar_rect, Color(0.04, 0.06, 0.09, 0.85), true)
		draw_rect(bar_rect, Color(1, 1, 1, 0.12), false, 1.0)
		if capture_team != "" and capture_threshold_ticks > 0:
			var ratio := clampf(float(progress_ticks) / float(capture_threshold_ticks), 0.0, 1.0)
			var fill_rect := Rect2(bar_rect.position, Vector2(bar_rect.size.x * ratio, bar_rect.size.y))
			draw_rect(fill_rect, Color(capture_color, 0.85), true)
		var label := "%s %s %d/%d" % [objective_name, controller.to_upper(), progress_ticks, capture_threshold_ticks]
		var font := ThemeDB.fallback_font
		if font != null:
			draw_string(font, Vector2(bar_rect.position.x, bar_rect.position.y - 4.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 12, Color(0.94, 0.96, 0.98, 0.95))

	draw_arc(point, objective_radius, 0.0, TAU, 24, objective_color, objective_thickness)


func _objective_zone_rect(state, zone_cells: Array) -> Rect2:
	if zone_cells.is_empty():
		return Rect2()
	var min_x := INF
	var min_y := INF
	var max_x := -INF
	var max_y := -INF
	for cell_value in zone_cells:
		var cell: Vector2i = cell_value
		min_x = minf(min_x, cell.x * state.cell_size)
		min_y = minf(min_y, cell.y * state.cell_size)
		max_x = maxf(max_x, (cell.x + 1) * state.cell_size)
		max_y = maxf(max_y, (cell.y + 1) * state.cell_size)
	return Rect2(Vector2(min_x, min_y), Vector2(max_x - min_x, max_y - min_y))


func _objective_controller_color(controller: String) -> Color:
	match controller:
		"blue":
			return Color(0.3, 0.67, 0.92, 1.0)
		"red":
			return Color(0.9, 0.34, 0.3, 1.0)
		"contested":
			return Color(0.95, 0.82, 0.3, 1.0)
		_:
			return Color(0.72, 0.74, 0.78, 1.0)


func _draw_command_markers(state) -> void:
	var glyph_size := clampf(float(state.cell_size) * 0.34, 5.0, 9.0)
	var line_width := clampf(float(state.cell_size) * 0.075, 1.0, 1.6)
	for unit in state.all_units():
		if not unit.is_alive() or unit.active_command == null or not _should_draw_command_marker(unit, state.selected_unit_id):
			continue
		match unit.active_command.command_type:
			"move":
				_draw_move_command(unit.position, unit.target_position, glyph_size, line_width)
			"hold":
				_draw_hold_command(unit.position, glyph_size, line_width)
			"occupy":
				_draw_occupy_command(unit.position, unit.target_position, glyph_size, line_width)
			"engage":
				var target = state.get_unit(unit.active_command.target_unit_id)
				if target != null and target.is_alive():
					_draw_engage_command(unit.position, target.position, glyph_size, line_width)
			"withdraw":
				_draw_withdraw_command(unit.position, unit.target_position, glyph_size, line_width)


func _draw_move_command(from_point: Vector2, to_point: Vector2, glyph_size: float, line_width: float) -> void:
	var color := Color(0.45, 0.84, 0.95, 0.72)
	draw_line(from_point, to_point, color, line_width, true)
	_draw_arrowhead(to_point, from_point.direction_to(to_point), color, glyph_size)
	_draw_diamond_marker(to_point, color, glyph_size * 0.75, maxf(line_width - 0.5, 1.5))


func _draw_hold_command(position: Vector2, glyph_size: float, line_width: float) -> void:
	var color := Color(0.64, 0.86, 1.0, 0.76)
	var span := glyph_size * 1.35
	var y := position.y + glyph_size * 0.9
	draw_line(Vector2(position.x - span, y), Vector2(position.x + span, y), color, line_width, true)
	draw_line(Vector2(position.x - span, y - glyph_size * 0.55), Vector2(position.x - span, y + glyph_size * 0.35), color, line_width, true)
	draw_line(Vector2(position.x + span, y - glyph_size * 0.55), Vector2(position.x + span, y + glyph_size * 0.35), color, line_width, true)


func _draw_occupy_command(from_point: Vector2, to_point: Vector2, glyph_size: float, line_width: float) -> void:
	var color := Color(0.97, 0.83, 0.34, 0.76)
	draw_line(from_point, to_point, color, line_width, true)
	_draw_flag_marker(to_point, color, glyph_size, line_width)


func _draw_engage_command(from_point: Vector2, to_point: Vector2, glyph_size: float, line_width: float) -> void:
	var color := Color(0.97, 0.34, 0.34, 0.76)
	_draw_dashed_line(from_point, to_point, color, line_width, glyph_size * 1.1, glyph_size * 0.6)
	_draw_crosshair_marker(to_point, color, glyph_size * 0.95, line_width)


func _draw_withdraw_command(from_point: Vector2, to_point: Vector2, glyph_size: float, line_width: float) -> void:
	var color := Color(0.98, 0.64, 0.28, 0.76)
	_draw_dashed_line(from_point, to_point, color, line_width, glyph_size * 1.0, glyph_size * 0.55)
	_draw_arrowhead(to_point, from_point.direction_to(to_point), color, glyph_size)
	_draw_chevron_marker(to_point, from_point.direction_to(to_point), color, glyph_size * 0.8, line_width)


func _draw_dashed_line(from_point: Vector2, to_point: Vector2, color: Color, width: float, dash_length: float, gap_length: float) -> void:
	var delta := to_point - from_point
	var total_length := delta.length()
	if total_length <= 0.001:
		return
	var direction := delta / total_length
	var distance := 0.0
	while distance < total_length:
		var dash_end := minf(distance + dash_length, total_length)
		var segment_from := from_point + direction * distance
		var segment_to := from_point + direction * dash_end
		draw_line(segment_from, segment_to, color, width, true)
		distance += dash_length + gap_length


func _draw_arrowhead(point: Vector2, direction: Vector2, color: Color, size: float) -> void:
	if direction.length() <= 0.001:
		return
	var forward := direction.normalized()
	var left := forward.rotated(PI * 0.78) * size
	var right := forward.rotated(-PI * 0.78) * size
	draw_line(point, point - left, color, maxf(size * 0.22, 1.5), true)
	draw_line(point, point - right, color, maxf(size * 0.22, 1.5), true)


func _draw_diamond_marker(center: Vector2, color: Color, size: float, width: float) -> void:
	var top := center + Vector2(0.0, -size)
	var right := center + Vector2(size, 0.0)
	var bottom := center + Vector2(0.0, size)
	var left := center + Vector2(-size, 0.0)
	draw_line(top, right, color, width, true)
	draw_line(right, bottom, color, width, true)
	draw_line(bottom, left, color, width, true)
	draw_line(left, top, color, width, true)


func _draw_flag_marker(center: Vector2, color: Color, size: float, width: float) -> void:
	var pole_top := center + Vector2(-size * 0.45, -size * 1.1)
	var pole_bottom := center + Vector2(-size * 0.45, size * 0.95)
	draw_line(pole_top, pole_bottom, color, width, true)
	var flag_tip := pole_top + Vector2(size * 0.95, size * 0.35)
	var flag_mid := pole_top + Vector2(0.0, size * 0.7)
	draw_line(pole_top, flag_tip, color, width, true)
	draw_line(flag_tip, flag_mid, color, width, true)
	draw_line(flag_mid, pole_top, color, width, true)
	draw_rect(Rect2(center + Vector2(-size * 0.7, size * 0.3), Vector2(size * 1.4, size * 0.8)), color, false, width)


func _draw_crosshair_marker(center: Vector2, color: Color, size: float, width: float) -> void:
	draw_arc(center, size, 0.0, TAU, 20, color, width)
	draw_line(center + Vector2(-size * 1.2, 0.0), center + Vector2(size * 1.2, 0.0), color, width, true)
	draw_line(center + Vector2(0.0, -size * 1.2), center + Vector2(0.0, size * 1.2), color, width, true)


func _draw_chevron_marker(center: Vector2, direction: Vector2, color: Color, size: float, width: float) -> void:
	if direction.length() <= 0.001:
		return
	var forward := direction.normalized()
	var lateral := forward.orthogonal()
	var tip := center - forward * size * 0.15
	var left := tip - forward * size + lateral * size * 0.7
	var right := tip - forward * size - lateral * size * 0.7
	draw_line(left, tip, color, width, true)
	draw_line(right, tip, color, width, true)


func _should_draw_command_marker(unit, selected_unit_id: String) -> bool:
	return unit.team_id == "blue" or unit.unit_id == selected_unit_id
