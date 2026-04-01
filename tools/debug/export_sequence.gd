extends SceneTree

const SimRunner = preload("res://src/sim/core/sim_runner.gd")
const TerrainDatabase = preload("res://src/sim/data/terrain_database.gd")

const OUTPUT_DIR := "res://.logs/capture/sequence"
const SCENARIO_PATH := "res://data/scenarios/crossroads_contact_01.tres"
const FRAME_COUNT := 12
const TICKS_PER_FRAME := 12
const MANIFEST_FILE := "sequence_manifest.json"

const BACKGROUND_COLOR := Color(0.08, 0.1, 0.12, 1.0)
const OBJECTIVE_COLOR := Color(0.95, 0.82, 0.3, 1.0)
const BLUE_COLOR := Color(0.3, 0.67, 0.92, 1.0)
const RED_COLOR := Color(0.9, 0.34, 0.3, 1.0)
const TARGET_COLOR := Color(1.0, 1.0, 1.0, 0.65)
const ROAD_SURFACE := Color(0.66, 0.61, 0.52, 0.95)
const ROAD_EDGE := Color(0.29, 0.24, 0.19, 0.9)
const ROAD_MARKING := Color(0.94, 0.9, 0.75, 0.85)


func _init() -> void:
	var runner = SimRunner.new()
	runner.load_scenario(SCENARIO_PATH)
	var terrain_database = TerrainDatabase.new()
	var output_dir = ProjectSettings.globalize_path(OUTPUT_DIR)
	DirAccess.make_dir_recursive_absolute(output_dir)
	var manifest: Array[Dictionary] = []

	_seed_feature_demo(runner, terrain_database)

	for frame_index in range(FRAME_COUNT):
		if frame_index == 3:
			runner.issue_command(_make_player_engage("blue_tank_1", "red_armor_1"))
		elif frame_index == 5:
			runner.issue_command(_make_player_engage("blue_recon_1", "red_inf_1"))
		if frame_index == 6:
			runner.release_manual_control("blue_inf_1")
		elif frame_index == 8:
			runner.release_manual_control("blue_tank_1")
		elif frame_index == 9:
			runner.release_manual_control("blue_inf_2")

		if frame_index > 0:
			runner.step_ticks(TICKS_PER_FRAME)

		var battle_state = runner.battle_state
		var image = Image.create(
			battle_state.map_size.x * battle_state.cell_size,
			battle_state.map_size.y * battle_state.cell_size,
			false,
			Image.FORMAT_RGBA8
		)
		image.fill(BACKGROUND_COLOR)
		_draw_terrain(image, battle_state, terrain_database)
		_draw_objectives(image, battle_state)
		_draw_units(image, battle_state)

		var frame_path = output_dir.path_join("frame_%02d.png" % frame_index)
		var result: int = image.save_png(frame_path)
		if result != OK:
			printerr("Failed to save frame %s" % frame_path)
			quit(1)
			return
		manifest.append(_build_frame_metadata(frame_index, battle_state))

	var manifest_path = output_dir.path_join(MANIFEST_FILE)
	var manifest_file = FileAccess.open(manifest_path, FileAccess.WRITE)
	if manifest_file == null:
		printerr("Failed to open manifest path %s" % manifest_path)
		quit(1)
		return
	manifest_file.store_string(JSON.stringify(manifest, "\t"))
	manifest_file.close()

	print("Sequence exported to %s" % output_dir)
	quit()


func _seed_feature_demo(runner: SimRunner, terrain_database: TerrainDatabase) -> void:
	runner.issue_command(_make_player_occupy("blue_inf_1", terrain_database.cell_to_world(Vector2i(4, 5), runner.battle_state.cell_size)))
	runner.issue_command(_make_player_occupy("blue_inf_2", terrain_database.cell_to_world(Vector2i(10, 7), runner.battle_state.cell_size)))
	runner.issue_command(_make_player_move("blue_tank_1", terrain_database.cell_to_world(Vector2i(12, 4), runner.battle_state.cell_size)))
	runner.issue_command(_make_player_move("blue_recon_1", terrain_database.cell_to_world(Vector2i(15, 1), runner.battle_state.cell_size)))


func _make_player_move(unit_id: String, target_position: Vector2):
	var command = load("res://src/sim/model/command_spec.gd").move_to(unit_id, target_position, 90, "player")
	return command


func _make_player_occupy(unit_id: String, target_position: Vector2):
	var command = load("res://src/sim/model/command_spec.gd").occupy_position(unit_id, target_position, 95, "player")
	return command


func _make_player_engage(unit_id: String, target_unit_id: String):
	var command = load("res://src/sim/model/command_spec.gd").engage_target(unit_id, target_unit_id, 99, "player")
	return command


func _draw_terrain(image: Image, battle_state, terrain_database: TerrainDatabase) -> void:
	for y in range(battle_state.map_size.y):
		for x in range(battle_state.map_size.x):
			var cell = Vector2i(x, y)
			var origin = Vector2i(x * battle_state.cell_size, y * battle_state.cell_size)
			var tile_color = terrain_database.tile_color_for_cell(battle_state, cell)
			_fill_rect(image, Rect2i(origin, Vector2i.ONE * battle_state.cell_size), tile_color)
			if terrain_database.has_road_tag(battle_state, cell):
				_draw_road_overlay(image, battle_state, terrain_database, cell)
			_draw_rect_outline(image, Rect2i(origin, Vector2i.ONE * battle_state.cell_size), Color(0.0, 0.0, 0.0, 0.18))


func _draw_objectives(image: Image, battle_state) -> void:
	for point in battle_state.objective_points.values():
		_draw_ring(image, point, 26, OBJECTIVE_COLOR, 3)
		_draw_cross(image, point, 10, OBJECTIVE_COLOR)


func _draw_units(image: Image, battle_state) -> void:
	for unit in battle_state.all_units():
		if not unit.is_alive():
			continue

		var unit_color = BLUE_COLOR if unit.team_id == "blue" else RED_COLOR
		var fill_color = unit_color.lerp(Color.BLACK, 1.0 - clampf(unit.health / maxf(unit.health_max, 1.0), 0.0, 1.0))
		_draw_filled_circle(image, unit.position, 14, fill_color)
		_draw_ring(image, unit.position, 18, unit_color, 3)

		if unit.active_command != null and unit.active_command.command_type in ["move", "occupy", "withdraw"]:
			_draw_line(image, unit.position, unit.target_position, TARGET_COLOR, 2)
			_draw_filled_circle(image, unit.target_position, 4, TARGET_COLOR)
		elif unit.active_command != null and unit.active_command.command_type == "engage":
			var target = battle_state.get_unit(unit.active_command.target_unit_id)
			if target != null:
				_draw_line(image, unit.position, target.position, TARGET_COLOR, 2)


func _fill_rect(image: Image, rect: Rect2i, color: Color) -> void:
	for y in range(rect.position.y, rect.position.y + rect.size.y):
		for x in range(rect.position.x, rect.position.x + rect.size.x):
			image.set_pixel(x, y, color)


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


func _draw_road_overlay(image: Image, battle_state, terrain_database: TerrainDatabase, cell: Vector2i) -> void:
	var cell_size: int = battle_state.cell_size
	var center := terrain_database.cell_to_world(cell, cell_size)
	var lane_half_width: int = maxi(int(round(cell_size * 0.16)), 8)
	var left_connected := _road_neighbor(battle_state, terrain_database, cell + Vector2i.LEFT)
	var right_connected := _road_neighbor(battle_state, terrain_database, cell + Vector2i.RIGHT)
	var up_connected := _road_neighbor(battle_state, terrain_database, cell + Vector2i.UP)
	var down_connected := _road_neighbor(battle_state, terrain_database, cell + Vector2i.DOWN)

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


func _road_neighbor(battle_state, terrain_database: TerrainDatabase, cell: Vector2i) -> bool:
	return terrain_database.in_bounds(battle_state, cell) and terrain_database.has_road_tag(battle_state, cell)


func _build_frame_metadata(frame_index: int, battle_state) -> Dictionary:
	var metadata: Dictionary = {
		"frame_index": frame_index,
		"sim_time": snappedf(battle_state.sim_time, 0.1),
		"map_size": {
			"x": battle_state.map_size.x,
			"y": battle_state.map_size.y,
		},
		"cell_size": battle_state.cell_size,
		"objectives": [],
		"blue_units": [],
		"red_units": [],
		"recent_events": [],
		"recent_event_details": [],
	}

	for objective_id in battle_state.objective_points.keys():
		var point: Vector2 = battle_state.objective_points[objective_id]
		metadata["objectives"].append({
			"objective_id": objective_id,
			"position": _serialize_vector2(point),
		})

	for unit in battle_state.all_units():
		var summary := {
			"unit_id": unit.unit_id,
			"display_name": unit.display_name,
			"team_id": unit.team_id,
			"position": _serialize_vector2(unit.position),
			"task": unit.current_task,
			"manual_control": unit.manual_control,
			"health": int(round(unit.health)),
			"suppression": int(round(unit.suppression)),
			"visible_contacts": unit.visible_enemy_ids.size(),
			"active_command": unit.active_command.command_type if unit.active_command != null else "none",
			"target_position": _serialize_vector2(unit.target_position),
			"target_unit_id": unit.active_command.target_unit_id if unit.active_command != null else "",
			"occupancy_state": unit.occupancy_state,
			"current_ground_type": unit.current_ground_type,
			"current_feature_type": unit.current_feature_type,
			"path_reason": unit.path_reason,
			"last_visibility_reason": unit.last_visibility_reason,
			"effective_vision_range": int(round(unit.effective_vision_range)),
			"vision_range": int(round(unit.vision_range)),
		}
		if unit.team_id == "blue":
			metadata["blue_units"].append(summary)
		else:
			metadata["red_units"].append(summary)

	var start_index := maxi(battle_state.events.size() - 18, 0)
	for event_index in range(start_index, battle_state.events.size()):
		var event: Dictionary = battle_state.events[event_index]
		metadata["recent_events"].append("%0.1fs %s" % [event.get("time", 0.0), event.get("type", "event")])
		metadata["recent_event_details"].append({
			"time": snappedf(float(event.get("time", 0.0)), 0.1),
			"type": str(event.get("type", "event")),
			"payload": event.get("payload", {}).duplicate(true),
		})

	return metadata


func _serialize_vector2(value: Vector2) -> Dictionary:
	return {
		"x": snappedf(value.x, 0.1),
		"y": snappedf(value.y, 0.1),
	}
