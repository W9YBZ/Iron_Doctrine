extends SceneTree

const SimRunner = preload("res://src/sim/core/sim_runner.gd")
const TerrainDatabase = preload("res://src/sim/data/terrain_database.gd")
const CommandSpec = preload("res://src/sim/model/command_spec.gd")

const OUTPUT_DIR := "res://.logs/capture/obstacle_detour"
const MANIFEST_FILE := "detour_manifest.json"
const SCENARIO_PATH := "res://data/scenarios/crossroads_contact_01.tres"
const UNIT_ID := "blue_tank_1"
const START_CELL := Vector2i(2, 4)
const GOAL_CELL := Vector2i(8, 4)
const FRAME_STEPS := [0, 8, 16, 24, 32, 40, 48, 56]

const BACKGROUND_COLOR := Color(0.08, 0.1, 0.12, 1.0)
const OBJECTIVE_COLOR := Color(0.95, 0.82, 0.3, 1.0)
const BLUE_COLOR := Color(0.3, 0.67, 0.92, 1.0)
const DIRECT_LINE_COLOR := Color(1.0, 0.45, 0.55, 0.78)
const PATH_LINE_COLOR := Color(0.45, 0.92, 0.95, 0.95)
const PATH_CELL_COLOR := Color(0.45, 0.92, 0.95, 0.22)
const ROAD_SURFACE := Color(0.66, 0.61, 0.52, 0.95)
const ROAD_EDGE := Color(0.29, 0.24, 0.19, 0.9)
const ROAD_MARKING := Color(0.94, 0.9, 0.75, 0.85)
const BUILDING_HIGHLIGHT := Color(0.85, 0.3, 0.25, 0.22)


func _init() -> void:
	var runner := SimRunner.new()
	runner.load_scenario(SCENARIO_PATH)
	var state = runner.battle_state
	var terrain_database := TerrainDatabase.new()
	var output_dir := ProjectSettings.globalize_path(OUTPUT_DIR)
	DirAccess.make_dir_recursive_absolute(output_dir)

	_prepare_demo(state, terrain_database)
	runner.issue_command(CommandSpec.move_to(UNIT_ID, terrain_database.cell_to_world(GOAL_CELL, state.cell_size), 95, "player"))
	runner.step_ticks(1)

	var manifest: Array[Dictionary] = []
	for frame_index in range(FRAME_STEPS.size()):
		var requested_tick: int = FRAME_STEPS[frame_index]
		if requested_tick > 0:
			runner.step_ticks(8)
		var image := _render_frame(state, terrain_database)
		var frame_path := output_dir.path_join("detour_frame_%02d.png" % frame_index)
		var save_result := image.save_png(frame_path)
		if save_result != OK:
			printerr("Failed to save obstacle detour frame %s" % frame_path)
			quit(1)
			return
		manifest.append(_frame_metadata(state, terrain_database, frame_index, requested_tick))

	var manifest_path := output_dir.path_join(MANIFEST_FILE)
	var manifest_file := FileAccess.open(manifest_path, FileAccess.WRITE)
	if manifest_file == null:
		printerr("Failed to write detour manifest %s" % manifest_path)
		quit(1)
		return
	manifest_file.store_string(JSON.stringify(manifest, "\t"))
	manifest_file.close()

	print("Obstacle detour frames exported to %s" % output_dir)
	quit()


func _prepare_demo(state, terrain_database: TerrainDatabase) -> void:
	var keep_unit = state.get_unit(UNIT_ID)
	for unit_id in state.units.keys().duplicate():
		if str(unit_id) != UNIT_ID:
			state.units.erase(unit_id)
	for squad_id in state.squads.keys().duplicate():
		var squad = state.squads[squad_id]
		squad.member_unit_ids = squad.member_unit_ids.filter(func(member_id: String) -> bool:
			return member_id == UNIT_ID
		)
		if squad.member_unit_ids.is_empty():
			state.squads.erase(squad_id)
	state.garrison_occupants.clear()
	state.events.clear()
	state.decision_log.clear()
	state.replay_frames.clear()
	state.issued_commands.clear()
	state.objective_points = {
		"detour_goal": terrain_database.cell_to_world(GOAL_CELL, state.cell_size),
	}
	state.objectives = PackedStringArray(["Demonstrate obstacle detour"])

	keep_unit.position = terrain_database.cell_to_world(START_CELL, state.cell_size)
	keep_unit.target_position = keep_unit.position
	keep_unit.velocity = Vector2.ZERO
	keep_unit.move_speed = 48.0
	keep_unit.suppression = 0.0
	keep_unit.active_command = null
	keep_unit.command_queue.clear()
	keep_unit.manual_control = false
	keep_unit.path_cells.clear()
	keep_unit.path_progress_index = 0
	keep_unit.path_goal_cell = Vector2i(-1, -1)
	keep_unit.path_reason = ""
	keep_unit.path_summary.clear()
	keep_unit.last_path_replan_reason = ""
	keep_unit.current_task = "Idle"


func _render_frame(state, terrain_database: TerrainDatabase) -> Image:
	var image := Image.create(
		state.map_size.x * state.cell_size,
		state.map_size.y * state.cell_size,
		false,
		Image.FORMAT_RGBA8
	)
	image.fill(BACKGROUND_COLOR)
	_draw_terrain(image, state, terrain_database)
	_draw_objective(image, state)
	_draw_direct_line(image, terrain_database, state.cell_size)
	_draw_path(image, state, terrain_database)
	_draw_unit(image, state.get_unit(UNIT_ID))
	return image


func _draw_terrain(image: Image, state, terrain_database: TerrainDatabase) -> void:
	for y in range(state.map_size.y):
		for x in range(state.map_size.x):
			var cell := Vector2i(x, y)
			var origin := Vector2i(x * state.cell_size, y * state.cell_size)
			var tile_color = terrain_database.tile_color_for_cell(state, cell)
			_fill_rect(image, Rect2i(origin, Vector2i.ONE * state.cell_size), tile_color)
			if terrain_database.has_road_tag(state, cell):
				_draw_road_overlay(image, state, terrain_database, cell)
			if terrain_database.is_building_cell(state, cell):
				_fill_rect(image, Rect2i(origin, Vector2i.ONE * state.cell_size), BUILDING_HIGHLIGHT)
			_draw_rect_outline(image, Rect2i(origin, Vector2i.ONE * state.cell_size), Color(0.0, 0.0, 0.0, 0.18))


func _draw_objective(image: Image, state) -> void:
	for point in state.objective_points.values():
		_draw_ring(image, point, 24, OBJECTIVE_COLOR, 3)
		_draw_cross(image, point, 10, OBJECTIVE_COLOR)


func _draw_direct_line(image: Image, terrain_database: TerrainDatabase, cell_size: int) -> void:
	var start_position := terrain_database.cell_to_world(START_CELL, cell_size)
	var goal_position := terrain_database.cell_to_world(GOAL_CELL, cell_size)
	_draw_line(image, start_position, goal_position, DIRECT_LINE_COLOR, 2)


func _draw_path(image: Image, state, terrain_database: TerrainDatabase) -> void:
	var unit = state.get_unit(UNIT_ID)
	if unit == null or unit.path_cells.is_empty():
		return
	for cell in unit.path_cells:
		var origin := Vector2i(cell.x * state.cell_size, cell.y * state.cell_size)
		_fill_rect(image, Rect2i(origin, Vector2i.ONE * state.cell_size), PATH_CELL_COLOR)
	for index in range(unit.path_cells.size() - 1):
		var from_cell: Vector2i = unit.path_cells[index]
		var to_cell: Vector2i = unit.path_cells[index + 1]
		var from_position := terrain_database.cell_to_world(from_cell, state.cell_size)
		var to_position := terrain_database.cell_to_world(to_cell, state.cell_size)
		_draw_line(image, from_position, to_position, PATH_LINE_COLOR, 3)
	for cell in unit.path_cells:
		_draw_ring(image, terrain_database.cell_to_world(cell, state.cell_size), 9, PATH_LINE_COLOR, 2)


func _draw_unit(image: Image, unit) -> void:
	if unit == null or not unit.is_alive():
		return
	var fill_color = BLUE_COLOR.lerp(Color.BLACK, 1.0 - clampf(unit.health / maxf(unit.health_max, 1.0), 0.0, 1.0))
	_draw_filled_circle(image, unit.position, 14, fill_color)
	_draw_ring(image, unit.position, 18, BLUE_COLOR, 3)


func _frame_metadata(state, terrain_database: TerrainDatabase, frame_index: int, requested_tick: int) -> Dictionary:
	var unit = state.get_unit(UNIT_ID)
	var path_cells: Array[Dictionary] = []
	for cell in unit.path_cells:
		path_cells.append({"x": cell.x, "y": cell.y})
	return {
		"frame_index": frame_index,
		"requested_tick": requested_tick,
		"sim_time": snappedf(state.sim_time, 0.1),
		"unit_id": unit.unit_id,
		"display_name": unit.display_name,
		"position": {"x": snappedf(unit.position.x, 0.1), "y": snappedf(unit.position.y, 0.1)},
		"current_cell": {
			"x": terrain_database.world_to_cell(unit.position, state.cell_size).x,
			"y": terrain_database.world_to_cell(unit.position, state.cell_size).y,
		},
		"goal_cell": {"x": GOAL_CELL.x, "y": GOAL_CELL.y},
		"start_cell": {"x": START_CELL.x, "y": START_CELL.y},
		"path_reason": unit.path_reason,
		"path_summary": unit.path_summary.duplicate(true),
		"path_cells": path_cells,
		"command_active": unit.active_command != null,
	}


func _fill_rect(image: Image, rect: Rect2i, color: Color) -> void:
	for y in range(rect.position.y, rect.position.y + rect.size.y):
		for x in range(rect.position.x, rect.position.x + rect.size.x):
			image.set_pixel(x, y, image.get_pixel(x, y).blend(color))


func _draw_rect_outline(image: Image, rect: Rect2i, color: Color) -> void:
	for x in range(rect.position.x, rect.position.x + rect.size.x):
		image.set_pixel(x, rect.position.y, color)
		image.set_pixel(x, rect.position.y + rect.size.y - 1, color)
	for y in range(rect.position.y, rect.position.y + rect.size.y):
		image.set_pixel(rect.position.x, y, color)
		image.set_pixel(rect.position.x + rect.size.x - 1, y, color)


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
				image.set_pixel(x, y, color)


func _draw_ring(image: Image, center: Vector2, radius: int, color: Color, thickness: int) -> void:
	var outer_sq: int = radius * radius
	var inner_radius: int = maxi(radius - thickness, 0)
	var inner_sq: int = inner_radius * inner_radius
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
				image.set_pixel(x, y, color)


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
					image.set_pixel(px, py, color)
		if x0 == x1 and y0 == y1:
			break
		var e2 := 2 * err
		if e2 >= dy:
			err += dy
			x0 += sx
		if e2 <= dx:
			err += dx
			y0 += sy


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
	if not has_horizontal and not has_vertical:
		has_horizontal = true
		has_vertical = true
	if has_horizontal:
		var left_x := cell.x * cell_size if left_connected else int(round(center.x)) - lane_half_width
		var right_x := (cell.x + 1) * cell_size if right_connected else int(round(center.x)) + lane_half_width
		var horizontal_rect := Rect2i(Vector2i(left_x, int(round(center.y)) - lane_half_width), Vector2i(right_x - left_x, lane_half_width * 2))
		_fill_rect(image, horizontal_rect, ROAD_SURFACE)
		_draw_line(image, Vector2(left_x, center.y - lane_half_width), Vector2(right_x, center.y - lane_half_width), ROAD_EDGE, 1)
		_draw_line(image, Vector2(left_x, center.y + lane_half_width), Vector2(right_x, center.y + lane_half_width), ROAD_EDGE, 1)
		_draw_line(image, Vector2(left_x + 6, center.y), Vector2(right_x - 6, center.y), ROAD_MARKING, 1)
	if has_vertical:
		var top_y := cell.y * cell_size if up_connected else int(round(center.y)) - lane_half_width
		var bottom_y := (cell.y + 1) * cell_size if down_connected else int(round(center.y)) + lane_half_width
		var vertical_rect := Rect2i(Vector2i(int(round(center.x)) - lane_half_width, top_y), Vector2i(lane_half_width * 2, bottom_y - top_y))
		_fill_rect(image, vertical_rect, ROAD_SURFACE)
		_draw_line(image, Vector2(center.x - lane_half_width, top_y), Vector2(center.x - lane_half_width, bottom_y), ROAD_EDGE, 1)
		_draw_line(image, Vector2(center.x + lane_half_width, top_y), Vector2(center.x + lane_half_width, bottom_y), ROAD_EDGE, 1)
		_draw_line(image, Vector2(center.x, top_y + 6), Vector2(center.x, bottom_y - 6), ROAD_MARKING, 1)


func _road_neighbor(state, terrain_database: TerrainDatabase, cell: Vector2i) -> bool:
	return terrain_database.in_bounds(state, cell) and terrain_database.has_road_tag(state, cell)
