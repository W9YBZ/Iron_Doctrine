extends SceneTree

const SimRunner = preload("res://src/sim/core/sim_runner.gd")
const TerrainDatabase = preload("res://src/sim/data/terrain_database.gd")
const UnitSymbolCatalog = preload("res://src/presentation/battlefield/unit_symbol_catalog.gd")

const DEFAULT_SCENARIO_PATH := "res://data/scenarios/real_map_crossroads_01.tres"
const DEFAULT_OUTPUT_IMAGE_PATH := "res://.logs/capture/real_map_crossroads_snapshot_base.png"
const DEFAULT_OUTPUT_META_PATH := "res://.logs/capture/real_map_crossroads_snapshot.json"

const BACKGROUND_COLOR := Color(0.08, 0.1, 0.12, 1.0)
const OBJECTIVE_COLOR := Color(0.95, 0.82, 0.3, 1.0)
const BLUE_COLOR := Color(0.3, 0.67, 0.92, 1.0)
const RED_COLOR := Color(0.9, 0.34, 0.3, 1.0)
const TARGET_COLOR := Color(1.0, 1.0, 1.0, 0.65)
const ROAD_SURFACE := Color(0.46, 0.43, 0.38, 0.96)
const ROAD_EDGE := Color(0.17, 0.14, 0.12, 0.88)
const ROAD_MARKING := Color(0.87, 0.8, 0.63, 0.84)
const HILL_HIGHLIGHT := Color(0.42, 0.72, 0.78, 0.72)
const BUILDING_OUTLINE := Color(0.95, 0.83, 0.66, 0.68)
const BUILDING_ROOF_FILL := Color(0.44, 0.36, 0.33, 0.08)
const BUILDING_ROOF_RIDGE := Color(0.84, 0.72, 0.64, 0.42)
const BUILDING_ROOF_SEAM := Color(0.28, 0.23, 0.21, 0.28)
const BUILDING_ROOF_SHADOW := Color(0.16, 0.12, 0.1, 0.32)
const BUILDING_ENTRY_MARKER := Color(0.98, 0.94, 0.62, 0.96)
const MOVE_COLOR := Color(0.45, 0.84, 0.95, 0.72)
const HOLD_COLOR := Color(0.64, 0.86, 1.0, 0.76)
const OCCUPY_COLOR := Color(0.97, 0.83, 0.34, 0.76)
const ENGAGE_COLOR := Color(0.97, 0.34, 0.34, 0.76)
const WITHDRAW_COLOR := Color(0.98, 0.64, 0.28, 0.76)


func _init() -> void:
	var args := _parse_args(OS.get_cmdline_user_args())
	var scenario_path := str(args.get("scenario", DEFAULT_SCENARIO_PATH))
	var output_image_path := str(args.get("output-image", DEFAULT_OUTPUT_IMAGE_PATH))
	var output_meta_path := str(args.get("output-meta", DEFAULT_OUTPUT_META_PATH))

	var runner := SimRunner.new()
	runner.load_scenario(scenario_path)
	var terrain_database := TerrainDatabase.new()
	var state = runner.battle_state

	var objective_keys: Array = state.objective_points.keys()
	var primary_objective: Vector2 = state.objective_points.get(objective_keys[0], Vector2(state.cell_size * 4, state.cell_size * 4)) if not objective_keys.is_empty() else Vector2(state.cell_size * 4, state.cell_size * 4)
	runner.issue_command(_make_player_move("blue_tank_1", primary_objective))
	runner.issue_command(_make_player_occupy("blue_inf_1", primary_objective))
	runner.issue_command(_make_player_hold("blue_recon_1"))
	runner.step_ticks(12)

	state = runner.battle_state
	var image := Image.create(
		state.map_size.x * state.cell_size,
		state.map_size.y * state.cell_size,
		false,
		Image.FORMAT_RGBA8
	)
	image.fill(BACKGROUND_COLOR)

	_draw_terrain(image, state, terrain_database)
	_draw_objectives(image, state)
	_draw_command_markers(image, state)
	_draw_units(image, state)

	var image_save_path := ProjectSettings.globalize_path(output_image_path)
	var meta_save_path := ProjectSettings.globalize_path(output_meta_path)
	var image_result := image.save_png(image_save_path)
	if image_result != OK:
		printerr("Failed to save snapshot image to %s" % image_save_path)
		quit(1)
		return

	var meta_file := FileAccess.open(meta_save_path, FileAccess.WRITE)
	if meta_file == null:
		printerr("Failed to save snapshot metadata to %s" % meta_save_path)
		quit(1)
		return
	meta_file.store_string(JSON.stringify(_build_metadata(state, terrain_database), "\t"))
	meta_file.close()

	print("Real-map snapshot exported to %s" % image_save_path)
	quit()


func _parse_args(argv: PackedStringArray) -> Dictionary:
	var parsed := {}
	var index := 0
	while index < argv.size():
		var token := argv[index]
		if token.begins_with("--") and index + 1 < argv.size():
			parsed[token.trim_prefix("--")] = argv[index + 1]
			index += 2
		else:
			index += 1
	return parsed


func _make_player_move(unit_id: String, target_position: Vector2):
	return load("res://src/sim/model/command_spec.gd").move_to(unit_id, target_position, 90, "player")


func _make_player_occupy(unit_id: String, target_position: Vector2):
	return load("res://src/sim/model/command_spec.gd").occupy_position(unit_id, target_position, 95, "player")


func _make_player_hold(unit_id: String):
	return load("res://src/sim/model/command_spec.gd").hold_position(unit_id, 90, "player")


func _draw_terrain(image: Image, state, terrain_database: TerrainDatabase) -> void:
	for y in range(state.map_size.y):
		for x in range(state.map_size.x):
			var cell := Vector2i(x, y)
			var origin := Vector2i(x * state.cell_size, y * state.cell_size)
			var rect := Rect2i(origin, Vector2i.ONE * state.cell_size)
			var tile := terrain_database.get_cell_info(state, cell)
			var ground_type := str(tile.get("ground_type", "open"))
			var is_building := terrain_database.is_building_cell(state, cell)
			var tile_color := terrain_database.tile_color_for_cell(state, cell)
			_fill_rect(image, rect, tile_color)
			if ground_type == "hill":
				_draw_rect_outline(image, rect.grow(-5), HILL_HIGHLIGHT)
				_draw_line(image, Vector2(rect.position.x + 10, rect.position.y + rect.size.y - 14), Vector2(rect.position.x + rect.size.x - 10, rect.position.y + 12), HILL_HIGHLIGHT, 1)
			if terrain_database.has_road_tag(state, cell):
				_draw_road_overlay(image, state, terrain_database, cell)
			if not is_building and ground_type != "road":
				_draw_rect_outline(image, rect, Color(0.0, 0.0, 0.0, 0.18))
	_draw_building_roofs(image, state, terrain_database)
	_draw_building_outlines(image, state, terrain_database)


func _draw_objectives(image: Image, state) -> void:
	var objective_radius := _objective_radius(state.cell_size)
	var cross_radius := _objective_cross_radius(state.cell_size)
	var ring_thickness := _objective_thickness(state.cell_size)
	for objective_id_value in state.objective_points.keys():
		var objective_id := str(objective_id_value)
		var point: Vector2 = state.objective_points[objective_id]
		_draw_objective_capture_overlay(image, state, objective_id)
		_draw_ring(image, point, objective_radius, OBJECTIVE_COLOR, ring_thickness)
		_draw_cross(image, point, cross_radius, OBJECTIVE_COLOR)


func _draw_units(image: Image, state) -> void:
	var icon_max_dimension := _symbol_max_dimension(state.cell_size)
	var target_line_thickness := _target_line_thickness(state.cell_size)
	var target_dot_radius := _target_dot_radius(state.cell_size)
	for unit in state.all_units():
		if not unit.is_alive():
			continue
		_draw_unit_symbol(image, unit.blueprint_id, unit.team_id, unit.position, icon_max_dimension)


func _draw_command_markers(image: Image, state) -> void:
	var glyph_size := clampf(float(state.cell_size) * 0.34, 5.0, 9.0)
	var line_width := clampf(float(state.cell_size) * 0.075, 1.0, 1.6)
	for unit in state.all_units():
		if not unit.is_alive() or unit.active_command == null or not _should_draw_command_marker(unit):
			continue
		match unit.active_command.command_type:
			"move":
				_draw_move_command(image, unit.position, unit.target_position, glyph_size, line_width)
			"hold":
				_draw_hold_command(image, unit.position, glyph_size, line_width)
			"occupy":
				_draw_occupy_command(image, unit.position, unit.target_position, glyph_size, line_width)
			"engage":
				var target = state.get_unit(unit.active_command.target_unit_id)
				if target != null and target.is_alive():
					_draw_engage_command(image, unit.position, target.position, glyph_size, line_width)
			"withdraw":
				_draw_withdraw_command(image, unit.position, unit.target_position, glyph_size, line_width)


func _build_metadata(state, terrain_database: TerrainDatabase) -> Dictionary:
	var metadata: Dictionary = {
		"scenario_id": state.scenario_id,
		"map_id": state.map_definition.map_id if state.map_definition != null else "",
		"meters_per_cell": state.map_definition.meters_per_cell if state.map_definition != null else 20.0,
		"cell_size": state.cell_size,
		"units": [],
		"objectives": [],
	}
	for objective_id in state.objective_points.keys():
		var point: Vector2 = state.objective_points[objective_id]
		var control_state: Dictionary = state.ensure_objective_control_state(str(objective_id))
		metadata["objectives"].append({
			"id": str(objective_id),
			"x": point.x,
			"y": point.y,
			"controller": str(control_state.get("controller", "neutral")),
			"capture_team": str(control_state.get("capture_team", "")),
			"remaining_ticks": int(control_state.get("remaining_ticks", 0)),
			"capture_threshold_ticks": int(control_state.get("capture_threshold_ticks", 0)),
			"zone_cells": control_state.get("zone_cells", []).duplicate(true),
		})
	for unit in state.all_units():
		var cell := terrain_database.world_to_cell(unit.position, state.cell_size)
		metadata["units"].append({
			"unit_id": unit.unit_id,
			"display_name": unit.display_name,
			"team_id": unit.team_id,
			"element_kind": unit.element_kind,
			"x": unit.position.x,
			"y": unit.position.y,
			"cell_x": cell.x,
			"cell_y": cell.y,
			"active_command": unit.active_command.command_type if unit.active_command != null else "none",
			"occupancy_state": unit.occupancy_state,
			"current_ground_type": unit.current_ground_type,
			"path_reason": unit.path_reason,
		})
	return metadata


func _draw_objective_capture_overlay(image: Image, state, objective_id: String) -> void:
	var control_state: Dictionary = state.ensure_objective_control_state(objective_id)
	var zone_cells: Array = control_state.get("zone_cells", [])
	var zone_rect: Rect2i = _objective_zone_rect(state, zone_cells)
	if zone_rect.size == Vector2i.ZERO:
		return
	var controller := str(control_state.get("controller", "neutral"))
	var capture_team := str(control_state.get("capture_team", ""))
	var capture_threshold_ticks := int(control_state.get("capture_threshold_ticks", 1))
	var progress_ticks := int(control_state.get("blue_progress_ticks", 0)) if capture_team == "blue" else int(control_state.get("red_progress_ticks", 0))
	var controller_color := _objective_controller_color(controller)
	var capture_color := _objective_controller_color(capture_team)
	_fill_rect(image, zone_rect, Color(controller_color.r, controller_color.g, controller_color.b, 0.08))
	_draw_rect_outline(image, zone_rect, Color(OBJECTIVE_COLOR.r, OBJECTIVE_COLOR.g, OBJECTIVE_COLOR.b, 0.48))
	var bar_margin := maxi(int(round(state.cell_size * 0.14)), 2)
	var bar_height := maxi(int(round(state.cell_size * 0.16)), 3)
	var bar_rect := Rect2i(Vector2i(zone_rect.position.x + bar_margin, zone_rect.position.y - bar_height - bar_margin), Vector2i(maxi(zone_rect.size.x - bar_margin * 2, 8), bar_height))
	_fill_rect(image, bar_rect, Color(0.04, 0.06, 0.09, 0.85))
	_draw_rect_outline(image, bar_rect, Color(1, 1, 1, 0.12))
	if capture_team != "" and capture_threshold_ticks > 0:
		var fill_width := int(round(float(bar_rect.size.x) * clampf(float(progress_ticks) / float(capture_threshold_ticks), 0.0, 1.0)))
		var fill_rect := Rect2i(bar_rect.position, Vector2i(fill_width, bar_rect.size.y))
		_fill_rect(image, fill_rect, Color(capture_color.r, capture_color.g, capture_color.b, 0.85))


func _objective_zone_rect(state, zone_cells: Array) -> Rect2i:
	if zone_cells.is_empty():
		return Rect2i()
	var min_x: int = state.map_size.x * state.cell_size
	var min_y: int = state.map_size.y * state.cell_size
	var max_x: int = 0
	var max_y: int = 0
	for cell_value in zone_cells:
		var cell: Vector2i = cell_value
		min_x = mini(min_x, cell.x * state.cell_size)
		min_y = mini(min_y, cell.y * state.cell_size)
		max_x = maxi(max_x, (cell.x + 1) * state.cell_size)
		max_y = maxi(max_y, (cell.y + 1) * state.cell_size)
	return Rect2i(Vector2i(min_x, min_y), Vector2i(max_x - min_x, max_y - min_y))


func _objective_controller_color(controller: String) -> Color:
	match controller:
		"blue":
			return BLUE_COLOR
		"red":
			return RED_COLOR
		"contested":
			return OBJECTIVE_COLOR
		_:
			return Color(0.72, 0.74, 0.78, 1.0)


func _symbol_max_dimension(cell_size: int) -> int:
	return maxi(int(round(clampf(float(cell_size) * 1.7, 22.0, 52.0))), 22)


func _objective_radius(cell_size: int) -> int:
	return maxi(int(round(clampf(float(cell_size) * 1.3, 10.0, 26.0))), 8)


func _objective_cross_radius(cell_size: int) -> int:
	return maxi(int(round(clampf(float(cell_size) * 0.5, 6.0, 10.0))), 4)


func _objective_thickness(cell_size: int) -> int:
	return maxi(int(round(clampf(float(cell_size) * 0.16, 2.0, 3.0))), 1)


func _target_line_thickness(cell_size: int) -> int:
	return maxi(int(round(clampf(float(cell_size) * 0.08, 1.0, 2.0))), 1)


func _target_dot_radius(cell_size: int) -> int:
	return maxi(int(round(clampf(float(cell_size) * 0.18, 2.0, 4.0))), 2)


func _draw_unit_symbol(image: Image, blueprint_id: String, team_id: String, center: Vector2, icon_max_dimension: int) -> void:
	var texture := UnitSymbolCatalog.texture_for_unit(blueprint_id, team_id)
	if texture == null:
		var fallback_color := BLUE_COLOR if team_id == "blue" else RED_COLOR
		_draw_filled_circle(image, center, maxi(icon_max_dimension / 4, 3), fallback_color)
		return

	var symbol_image := texture.get_image()
	if symbol_image == null or symbol_image.is_empty():
		return
	var original_width := symbol_image.get_width()
	var original_height := symbol_image.get_height()
	if original_width <= 0 or original_height <= 0:
		return
	var scale := float(icon_max_dimension) / float(maxi(original_width, original_height))
	var draw_width := maxi(int(round(original_width * scale)), 1)
	var draw_height := maxi(int(round(original_height * scale)), 1)
	if symbol_image.get_width() != draw_width or symbol_image.get_height() != draw_height:
		symbol_image.resize(draw_width, draw_height, Image.INTERPOLATE_LANCZOS)

	var anchor_offset_norm_y := UnitSymbolCatalog.anchor_offset_norm_y_for_unit(blueprint_id, team_id)
	var anchor_offset_y := anchor_offset_norm_y * float(icon_max_dimension)
	var top_left := Vector2i(
		int(round(center.x - (symbol_image.get_width() * 0.5))),
		int(round(center.y - (symbol_image.get_height() * 0.5) + anchor_offset_y))
	)
	var source_rect := Rect2i(Vector2i.ZERO, Vector2i(symbol_image.get_width(), symbol_image.get_height()))
	image.blend_rect(symbol_image, source_rect, top_left)


func _draw_move_command(image: Image, from_point: Vector2, to_point: Vector2, glyph_size: float, line_width: float) -> void:
	_draw_line(image, from_point, to_point, MOVE_COLOR, int(round(line_width)))
	_draw_arrowhead_image(image, to_point, from_point.direction_to(to_point), MOVE_COLOR, glyph_size)
	_draw_diamond_marker_image(image, to_point, MOVE_COLOR, glyph_size * 0.75, line_width)


func _draw_hold_command(image: Image, position: Vector2, glyph_size: float, line_width: float) -> void:
	var span := glyph_size * 1.35
	var y := position.y + glyph_size * 0.9
	_draw_line(image, Vector2(position.x - span, y), Vector2(position.x + span, y), HOLD_COLOR, int(round(line_width)))
	_draw_line(image, Vector2(position.x - span, y - glyph_size * 0.55), Vector2(position.x - span, y + glyph_size * 0.35), HOLD_COLOR, int(round(line_width)))
	_draw_line(image, Vector2(position.x + span, y - glyph_size * 0.55), Vector2(position.x + span, y + glyph_size * 0.35), HOLD_COLOR, int(round(line_width)))


func _draw_occupy_command(image: Image, from_point: Vector2, to_point: Vector2, glyph_size: float, line_width: float) -> void:
	_draw_line(image, from_point, to_point, OCCUPY_COLOR, int(round(line_width)))
	_draw_flag_marker_image(image, to_point, OCCUPY_COLOR, glyph_size, line_width)


func _draw_engage_command(image: Image, from_point: Vector2, to_point: Vector2, glyph_size: float, line_width: float) -> void:
	_draw_dashed_line_image(image, from_point, to_point, ENGAGE_COLOR, int(round(line_width)), glyph_size * 1.1, glyph_size * 0.6)
	_draw_crosshair_marker_image(image, to_point, ENGAGE_COLOR, glyph_size * 0.95, line_width)


func _draw_withdraw_command(image: Image, from_point: Vector2, to_point: Vector2, glyph_size: float, line_width: float) -> void:
	_draw_dashed_line_image(image, from_point, to_point, WITHDRAW_COLOR, int(round(line_width)), glyph_size * 1.0, glyph_size * 0.55)
	_draw_arrowhead_image(image, to_point, from_point.direction_to(to_point), WITHDRAW_COLOR, glyph_size)
	_draw_chevron_marker_image(image, to_point, from_point.direction_to(to_point), WITHDRAW_COLOR, glyph_size * 0.8, line_width)


func _fill_rect(image: Image, rect: Rect2i, color: Color) -> void:
	for y in range(rect.position.y, rect.position.y + rect.size.y):
		for x in range(rect.position.x, rect.position.x + rect.size.x):
			_blend_pixel(image, x, y, color)


func _draw_dashed_line_image(image: Image, from_point: Vector2, to_point: Vector2, color: Color, thickness: int, dash_length: float, gap_length: float) -> void:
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
		_draw_line(image, segment_from, segment_to, color, thickness)
		distance += dash_length + gap_length


func _draw_arrowhead_image(image: Image, point: Vector2, direction: Vector2, color: Color, size: float) -> void:
	if direction.length() <= 0.001:
		return
	var forward := direction.normalized()
	var left := forward.rotated(PI * 0.78) * size
	var right := forward.rotated(-PI * 0.78) * size
	var thickness := maxi(int(round(size * 0.22)), 1)
	_draw_line(image, point, point - left, color, thickness)
	_draw_line(image, point, point - right, color, thickness)


func _draw_diamond_marker_image(image: Image, center: Vector2, color: Color, size: float, width: float) -> void:
	var thickness := maxi(int(round(width)), 1)
	var top := center + Vector2(0.0, -size)
	var right := center + Vector2(size, 0.0)
	var bottom := center + Vector2(0.0, size)
	var left := center + Vector2(-size, 0.0)
	_draw_line(image, top, right, color, thickness)
	_draw_line(image, right, bottom, color, thickness)
	_draw_line(image, bottom, left, color, thickness)
	_draw_line(image, left, top, color, thickness)


func _draw_flag_marker_image(image: Image, center: Vector2, color: Color, size: float, width: float) -> void:
	var thickness := maxi(int(round(width)), 1)
	var pole_top := center + Vector2(-size * 0.45, -size * 1.1)
	var pole_bottom := center + Vector2(-size * 0.45, size * 0.95)
	_draw_line(image, pole_top, pole_bottom, color, thickness)
	var flag_tip := pole_top + Vector2(size * 0.95, size * 0.35)
	var flag_mid := pole_top + Vector2(0.0, size * 0.7)
	_draw_line(image, pole_top, flag_tip, color, thickness)
	_draw_line(image, flag_tip, flag_mid, color, thickness)
	_draw_line(image, flag_mid, pole_top, color, thickness)
	_draw_rect_outline(image, Rect2i(
		Vector2i(int(round(center.x - size * 0.7)), int(round(center.y + size * 0.3))),
		Vector2i(maxi(int(round(size * 1.4)), 2), maxi(int(round(size * 0.8)), 2))
	), color)


func _draw_crosshair_marker_image(image: Image, center: Vector2, color: Color, size: float, width: float) -> void:
	var thickness := maxi(int(round(width)), 1)
	_draw_ring(image, center, int(round(size)), color, thickness)
	_draw_line(image, center + Vector2(-size * 1.2, 0.0), center + Vector2(size * 1.2, 0.0), color, thickness)
	_draw_line(image, center + Vector2(0.0, -size * 1.2), center + Vector2(0.0, size * 1.2), color, thickness)


func _draw_chevron_marker_image(image: Image, center: Vector2, direction: Vector2, color: Color, size: float, width: float) -> void:
	if direction.length() <= 0.001:
		return
	var thickness := maxi(int(round(width)), 1)
	var forward := direction.normalized()
	var lateral := forward.orthogonal()
	var tip := center - forward * size * 0.15
	var left := tip - forward * size + lateral * size * 0.7
	var right := tip - forward * size - lateral * size * 0.7
	_draw_line(image, left, tip, color, thickness)
	_draw_line(image, right, tip, color, thickness)


func _should_draw_command_marker(unit) -> bool:
	return unit.team_id == "blue"


func _draw_rect_outline(image: Image, rect: Rect2i, color: Color) -> void:
	for x in range(rect.position.x, rect.position.x + rect.size.x):
		if x < 0 or x >= image.get_width():
			continue
		if rect.position.y >= 0 and rect.position.y < image.get_height():
			_blend_pixel(image, x, rect.position.y, color)
		var bottom := rect.position.y + rect.size.y - 1
		if bottom >= 0 and bottom < image.get_height():
			_blend_pixel(image, x, bottom, color)
	for y in range(rect.position.y, rect.position.y + rect.size.y):
		if y < 0 or y >= image.get_height():
			continue
		if rect.position.x >= 0 and rect.position.x < image.get_width():
			_blend_pixel(image, rect.position.x, y, color)
		var right := rect.position.x + rect.size.x - 1
		if right >= 0 and right < image.get_width():
			_blend_pixel(image, right, y, color)


func _draw_filled_circle(image: Image, center: Vector2, radius: int, color: Color) -> void:
	var center_x := int(round(center.x))
	var center_y := int(round(center.y))
	for y in range(center_y - radius, center_y + radius + 1):
		for x in range(center_x - radius, center_x + radius + 1):
			if x < 0 or y < 0 or x >= image.get_width() or y >= image.get_height():
				continue
			var dx := x - center_x
			var dy := y - center_y
			if dx * dx + dy * dy <= radius * radius:
				_blend_pixel(image, x, y, color)


func _draw_filled_square(image: Image, center: Vector2, half_extent: int, color: Color) -> void:
	var center_x := int(round(center.x))
	var center_y := int(round(center.y))
	for y in range(center_y - half_extent, center_y + half_extent + 1):
		for x in range(center_x - half_extent, center_x + half_extent + 1):
			if x < 0 or y < 0 or x >= image.get_width() or y >= image.get_height():
				continue
			_blend_pixel(image, x, y, color)


func _draw_ring(image: Image, center: Vector2, radius: int, color: Color, thickness: int) -> void:
	var outer_sq := radius * radius
	var inner_radius := maxi(radius - thickness, 0)
	var inner_sq := inner_radius * inner_radius
	var center_x := int(round(center.x))
	var center_y := int(round(center.y))
	for y in range(center_y - radius, center_y + radius + 1):
		for x in range(center_x - radius, center_x + radius + 1):
			if x < 0 or y < 0 or x >= image.get_width() or y >= image.get_height():
				continue
			var dx := x - center_x
			var dy := y - center_y
			var distance_sq := dx * dx + dy * dy
			if distance_sq <= outer_sq and distance_sq >= inner_sq:
				_blend_pixel(image, x, y, color)


func _draw_square_outline(image: Image, center: Vector2, half_extent: int, color: Color, thickness: int) -> void:
	var center_x := int(round(center.x))
	var center_y := int(round(center.y))
	var rect := Rect2i(
		Vector2i(center_x - half_extent, center_y - half_extent),
		Vector2i(half_extent * 2 + 1, half_extent * 2 + 1)
	)
	for offset in range(thickness):
		var outline_rect := rect.grow(-offset)
		if outline_rect.size.x <= 0 or outline_rect.size.y <= 0:
			continue
		_draw_rect_outline(image, outline_rect, color)


func _draw_cross(image: Image, center: Vector2, radius: int, color: Color) -> void:
	_draw_line(image, center + Vector2(-radius, 0), center + Vector2(radius, 0), color, 2)
	_draw_line(image, center + Vector2(0, -radius), center + Vector2(0, radius), color, 2)


func _draw_line(image: Image, from_point: Vector2, to_point: Vector2, color: Color, thickness: int) -> void:
	var x0 := int(round(from_point.x))
	var y0 := int(round(from_point.y))
	var x1 := int(round(to_point.x))
	var y1 := int(round(to_point.y))
	var dx := absi(x1 - x0)
	var dy := -absi(y1 - y0)
	var sx := 1 if x0 < x1 else -1
	var sy := 1 if y0 < y1 else -1
	var err := dx + dy
	while true:
		for offset_y in range(-thickness, thickness + 1):
			for offset_x in range(-thickness, thickness + 1):
				var px := x0 + offset_x
				var py := y0 + offset_y
				if px >= 0 and py >= 0 and px < image.get_width() and py < image.get_height():
					_blend_pixel(image, px, py, color)
		if x0 == x1 and y0 == y1:
			break
		var e2 := 2 * err
		if e2 >= dy:
			err += dy
			x0 += sx
		if e2 <= dx:
			err += dx
			y0 += sy


func _draw_building_outlines(image: Image, state, terrain_database: TerrainDatabase) -> void:
	var inset := maxi(int(round(state.cell_size * 0.1)), 2)
	var thickness := maxi(int(round(state.cell_size * 0.12)), 2)
	for y in range(state.map_size.y):
		for x in range(state.map_size.x):
			var cell := Vector2i(x, y)
			if not terrain_database.is_building_cell(state, cell):
				continue
			var left: int = x * state.cell_size + inset
			var right: int = (x + 1) * state.cell_size - inset
			var top: int = y * state.cell_size + inset
			var bottom: int = (y + 1) * state.cell_size - inset
			if not terrain_database.is_building_cell(state, cell + Vector2i.LEFT):
				_draw_line(image, Vector2(left, top), Vector2(left, bottom), BUILDING_OUTLINE, thickness)
			if not terrain_database.is_building_cell(state, cell + Vector2i.RIGHT):
				_draw_line(image, Vector2(right, top), Vector2(right, bottom), BUILDING_OUTLINE, thickness)
			if not terrain_database.is_building_cell(state, cell + Vector2i.UP):
				_draw_line(image, Vector2(left, top), Vector2(right, top), BUILDING_OUTLINE, thickness)
			if not terrain_database.is_building_cell(state, cell + Vector2i.DOWN):
				_draw_line(image, Vector2(left, bottom), Vector2(right, bottom), BUILDING_OUTLINE, thickness)
	for group_value in _collect_building_groups(state, terrain_database):
		var group: Dictionary = group_value
		_draw_building_entry_marker(image, group, state, inset, thickness)


func _draw_building_roofs(image: Image, state, terrain_database: TerrainDatabase) -> void:
	var inset := maxi(int(round(state.cell_size * 0.1)), 2)
	var thickness := maxi(int(round(state.cell_size * 0.12)), 2)
	for group_value in _collect_building_groups(state, terrain_database):
		var group: Dictionary = group_value
		var min_cell: Vector2i = group.get("min_cell", Vector2i.ZERO)
		var max_cell: Vector2i = group.get("max_cell", Vector2i.ZERO)
		var left: int = min_cell.x * state.cell_size + inset + thickness
		var right: int = (max_cell.x + 1) * state.cell_size - inset - thickness
		var top: int = min_cell.y * state.cell_size + inset + thickness
		var bottom: int = (max_cell.y + 1) * state.cell_size - inset - thickness
		var roof_rect := Rect2i(Vector2i(left, top), Vector2i(maxi(right - left, 2), maxi(bottom - top, 2)))
		_fill_rect(image, roof_rect, BUILDING_ROOF_FILL)
		var width: int = roof_rect.size.x
		var height: int = roof_rect.size.y
		var ridge_thickness := maxi(int(round(thickness * 0.75)), 1)
		var seam_thickness := maxi(int(round(thickness * 0.45)), 1)
		if width >= height:
			var ridge_y: int = int(round(top + height * 0.5))
			_draw_line(image, Vector2(left + thickness, ridge_y), Vector2(right - thickness, ridge_y), BUILDING_ROOF_RIDGE, ridge_thickness)
			if height > int(round(state.cell_size * 0.9)):
				var seam_offset := maxi(int(round(height * 0.24)), 2)
				_draw_line(image, Vector2(left + thickness, ridge_y - seam_offset), Vector2(right - thickness, ridge_y - seam_offset), BUILDING_ROOF_SEAM, seam_thickness)
				_draw_line(image, Vector2(left + thickness, ridge_y + seam_offset), Vector2(right - thickness, ridge_y + seam_offset), BUILDING_ROOF_SEAM, seam_thickness)
		else:
			var ridge_x: int = int(round(left + width * 0.5))
			_draw_line(image, Vector2(ridge_x, top + thickness), Vector2(ridge_x, bottom - thickness), BUILDING_ROOF_RIDGE, ridge_thickness)
			if width > int(round(state.cell_size * 0.9)):
				var seam_offset_x := maxi(int(round(width * 0.24)), 2)
				_draw_line(image, Vector2(ridge_x - seam_offset_x, top + thickness), Vector2(ridge_x - seam_offset_x, bottom - thickness), BUILDING_ROOF_SEAM, seam_thickness)
				_draw_line(image, Vector2(ridge_x + seam_offset_x, top + thickness), Vector2(ridge_x + seam_offset_x, bottom - thickness), BUILDING_ROOF_SEAM, seam_thickness)
		_draw_line(image, Vector2(left, bottom), Vector2(right, bottom), BUILDING_ROOF_SHADOW, seam_thickness)
		_draw_line(image, Vector2(right, top), Vector2(right, bottom), BUILDING_ROOF_SHADOW, seam_thickness)


func _draw_building_entry_marker(image: Image, group: Dictionary, state, inset: int, thickness: int) -> void:
	var entry_side := str(group.get("entry_side", ""))
	if entry_side.is_empty():
		return
	var min_cell: Vector2i = group.get("min_cell", Vector2i.ZERO)
	var max_cell: Vector2i = group.get("max_cell", Vector2i.ZERO)
	var left: int = min_cell.x * state.cell_size + inset
	var right: int = (max_cell.x + 1) * state.cell_size - inset
	var top: int = min_cell.y * state.cell_size + inset
	var bottom: int = (max_cell.y + 1) * state.cell_size - inset
	var center_x: int = int(round((left + right) * 0.5))
	var center_y: int = int(round((top + bottom) * 0.5))
	var door_half := maxi(int(round(minf(float(right - left), float(bottom - top)) * 0.15)), 4)
	match entry_side:
		"west":
			_draw_line(image, Vector2(left, center_y - door_half), Vector2(left, center_y + door_half), BUILDING_ENTRY_MARKER, thickness)
		"east":
			_draw_line(image, Vector2(right, center_y - door_half), Vector2(right, center_y + door_half), BUILDING_ENTRY_MARKER, thickness)
		"north":
			_draw_line(image, Vector2(center_x - door_half, top), Vector2(center_x + door_half, top), BUILDING_ENTRY_MARKER, thickness)
		"south":
			_draw_line(image, Vector2(center_x - door_half, bottom), Vector2(center_x + door_half, bottom), BUILDING_ENTRY_MARKER, thickness)


func _collect_building_groups(state, terrain_database: TerrainDatabase) -> Array:
	var groups: Array = []
	var visited: Dictionary = {}
	for y in range(state.map_size.y):
		for x in range(state.map_size.x):
			var start := Vector2i(x, y)
			var start_key := TerrainDatabase.cell_key(start)
			if visited.has(start_key) or not terrain_database.is_building_cell(state, start):
				continue
			var queue: Array = [start]
			visited[start_key] = true
			var min_cell: Vector2i = start
			var max_cell: Vector2i = start
			var representative_meta: Dictionary = {}
			while not queue.is_empty():
				var current: Vector2i = queue.pop_back()
				var current_meta: Dictionary = terrain_database.feature_metadata_for_cell(state, current)
				if representative_meta.is_empty() and not current_meta.is_empty():
					representative_meta = current_meta
				min_cell = Vector2i(min(min_cell.x, current.x), min(min_cell.y, current.y))
				max_cell = Vector2i(max(max_cell.x, current.x), max(max_cell.y, current.y))
				for direction in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					var neighbor: Vector2i = current + direction
					var neighbor_key := TerrainDatabase.cell_key(neighbor)
					if visited.has(neighbor_key):
						continue
					if not terrain_database.in_bounds(state, neighbor):
						continue
					if not terrain_database.is_building_cell(state, neighbor):
						continue
					visited[neighbor_key] = true
					queue.append(neighbor)
			groups.append({
				"min_cell": min_cell,
				"max_cell": max_cell,
				"entry_side": str(representative_meta.get("entry_side", "")),
			})
	return groups


func _draw_road_overlay(image: Image, state, terrain_database: TerrainDatabase, cell: Vector2i) -> void:
	var cell_size: int = state.cell_size
	var center := terrain_database.cell_to_world(cell, cell_size)
	var lane_half_width: int = maxi(int(round(cell_size * 0.16)), 8)
	var left_connected := _road_neighbor(state, terrain_database, cell + Vector2i.LEFT)
	var right_connected := _road_neighbor(state, terrain_database, cell + Vector2i.RIGHT)
	var up_connected := _road_neighbor(state, terrain_database, cell + Vector2i.UP)
	var down_connected := _road_neighbor(state, terrain_database, cell + Vector2i.DOWN)
	var has_horizontal := left_connected or right_connected
	var has_vertical := up_connected or down_connected
	var is_junction := has_horizontal and has_vertical
	if not has_horizontal and not has_vertical:
		has_horizontal = true
		has_vertical = true
	if has_horizontal:
		var left_x: int = cell.x * cell_size if left_connected else int(round(center.x)) - lane_half_width
		var right_x: int = (cell.x + 1) * cell_size if right_connected else int(round(center.x)) + lane_half_width
		var horizontal_rect := Rect2i(Vector2i(left_x, int(round(center.y)) - lane_half_width), Vector2i(right_x - left_x, lane_half_width * 2))
		_fill_rect(image, horizontal_rect, ROAD_SURFACE)
		if not up_connected:
			_draw_line(image, Vector2(left_x, center.y - lane_half_width), Vector2(right_x, center.y - lane_half_width), ROAD_EDGE, 1)
		if not down_connected:
			_draw_line(image, Vector2(left_x, center.y + lane_half_width), Vector2(right_x, center.y + lane_half_width), ROAD_EDGE, 1)
		var horizontal_mark_y: float = center.y
		var draw_horizontal_mark := false
		if not is_junction:
			if down_connected and not up_connected:
				horizontal_mark_y = float((cell.y + 1) * cell_size)
				draw_horizontal_mark = true
			elif not up_connected and not down_connected:
				draw_horizontal_mark = true
		if draw_horizontal_mark:
			_draw_line(image, Vector2(left_x + 6, horizontal_mark_y), Vector2(right_x - 6, horizontal_mark_y), ROAD_MARKING, 1)
	if has_vertical:
		var top_y: int = cell.y * cell_size if up_connected else int(round(center.y)) - lane_half_width
		var bottom_y: int = (cell.y + 1) * cell_size if down_connected else int(round(center.y)) + lane_half_width
		var vertical_rect := Rect2i(Vector2i(int(round(center.x)) - lane_half_width, top_y), Vector2i(lane_half_width * 2, bottom_y - top_y))
		_fill_rect(image, vertical_rect, ROAD_SURFACE)
		if not left_connected:
			_draw_line(image, Vector2(center.x - lane_half_width, top_y), Vector2(center.x - lane_half_width, bottom_y), ROAD_EDGE, 1)
		if not right_connected:
			_draw_line(image, Vector2(center.x + lane_half_width, top_y), Vector2(center.x + lane_half_width, bottom_y), ROAD_EDGE, 1)
		var vertical_mark_x: float = center.x
		var draw_vertical_mark := false
		if not is_junction:
			if right_connected and not left_connected:
				vertical_mark_x = float((cell.x + 1) * cell_size)
				draw_vertical_mark = true
			elif not left_connected and not right_connected:
				draw_vertical_mark = true
		if draw_vertical_mark:
			_draw_line(image, Vector2(vertical_mark_x, top_y + 6), Vector2(vertical_mark_x, bottom_y - 6), ROAD_MARKING, 1)


func _road_neighbor(state, terrain_database: TerrainDatabase, cell: Vector2i) -> bool:
	return terrain_database.in_bounds(state, cell) and terrain_database.has_road_tag(state, cell)


func _blend_pixel(image: Image, x: int, y: int, src: Color) -> void:
	if x < 0 or y < 0 or x >= image.get_width() or y >= image.get_height():
		return
	if src.a >= 0.999:
		image.set_pixel(x, y, Color(src.r, src.g, src.b, 1.0))
		return
	var dst := image.get_pixel(x, y)
	var out_a := src.a + dst.a * (1.0 - src.a)
	if out_a <= 0.0001:
		image.set_pixel(x, y, Color(0.0, 0.0, 0.0, 0.0))
		return
	var out_r := (src.r * src.a + dst.r * dst.a * (1.0 - src.a)) / out_a
	var out_g := (src.g * src.a + dst.g * dst.a * (1.0 - src.a)) / out_a
	var out_b := (src.b * src.a + dst.b * dst.a * (1.0 - src.a)) / out_a
	image.set_pixel(x, y, Color(out_r, out_g, out_b, out_a))
