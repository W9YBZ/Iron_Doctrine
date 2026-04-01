class_name MapLayerController
extends Node2D

const TerrainDatabase = preload("res://src/sim/data/terrain_database.gd")

const GROUND_TYPES := ["open", "road", "hill", "rough", "forest_ground"]
const FEATURE_TYPES := ["woods_dense", "hedge", "wall", "building"]
const ROAD_MARKING := Color(0.87, 0.8, 0.63, 0.82)
const ROAD_EDGE := Color(0.15, 0.12, 0.1, 0.74)
const BUILDING_OUTLINE := Color(0.96, 0.84, 0.66, 0.92)
const BUILDING_ROOF_FILL := Color(0.44, 0.36, 0.33, 0.08)
const BUILDING_ROOF_RIDGE := Color(0.84, 0.72, 0.64, 0.42)
const BUILDING_ROOF_SEAM := Color(0.28, 0.23, 0.21, 0.28)
const BUILDING_ROOF_SHADOW := Color(0.16, 0.12, 0.1, 0.32)
const BUILDING_ENTRY_MARKER := Color(0.98, 0.94, 0.62, 0.96)

@onready var _ground_layer = $GroundLayer
@onready var _feature_layer = $FeatureLayer

var _terrain_database := TerrainDatabase.new()
var _cached_signature: String = ""
var _cached_cell_size: int = -1
var _ground_tile_lookup: Dictionary = {}
var _feature_tile_lookup: Dictionary = {}
var _current_state = null


func sync_from_battle_state(state) -> void:
	if state == null:
		return
	_current_state = state
	var signature := "%s|%s|%s|%s" % [
		state.scenario_id,
		state.map_size,
		state.cell_size,
		state.map_definition.map_id if state.map_definition != null else "no_map",
	]
	if signature == _cached_signature:
		return
	_ensure_tile_sets(state.cell_size)
	_populate_layers(state)
	_cached_signature = signature
	queue_redraw()


func _ensure_tile_sets(cell_size: int) -> void:
	if cell_size == _cached_cell_size and _ground_layer.tile_set != null and _feature_layer.tile_set != null:
		return
	_cached_cell_size = cell_size
	_ground_tile_lookup.clear()
	_feature_tile_lookup.clear()
	_ground_layer.tile_set = _build_tile_set(GROUND_TYPES, _ground_tile_lookup, cell_size, false)
	_feature_layer.tile_set = _build_tile_set(FEATURE_TYPES, _feature_tile_lookup, cell_size, true)


func _build_tile_set(type_names: Array, lookup: Dictionary, tile_size: int, is_feature_layer: bool) -> TileSet:
	var image := Image.create(tile_size * type_names.size(), tile_size, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.0, 0.0, 0.0, 0.0))
	for index in range(type_names.size()):
		var type_name := str(type_names[index])
		var rect := Rect2i(Vector2i(index * tile_size, 0), Vector2i(tile_size, tile_size))
		var color := _tile_color(type_name, is_feature_layer)
		_paint_tile(image, rect, color, type_name)
		lookup[type_name] = Vector2i(index, 0)

	var texture := ImageTexture.create_from_image(image)
	var tile_set := TileSet.new()
	tile_set.tile_size = Vector2i(tile_size, tile_size)
	var atlas_source := TileSetAtlasSource.new()
	atlas_source.texture = texture
	atlas_source.texture_region_size = Vector2i(tile_size, tile_size)
	for index in range(type_names.size()):
		atlas_source.create_tile(Vector2i(index, 0))
	tile_set.add_source(atlas_source, 0)
	return tile_set


func _tile_color(type_name: String, is_feature_layer: bool) -> Color:
	var library: Dictionary = _terrain_database.FEATURE_LIBRARY if is_feature_layer else _terrain_database.GROUND_LIBRARY
	for entry_value in library.values():
		var entry: Dictionary = entry_value
		if str(entry.get("name", "")) == type_name:
			return entry.get("color", Color(0.2, 0.2, 0.2, 1.0))
	return Color(0.2, 0.2, 0.2, 1.0)


func _paint_tile(image: Image, rect: Rect2i, base_color: Color, type_name: String) -> void:
	image.fill_rect(rect, base_color)
	match type_name:
		"road":
			return
		"building":
			return
		"wall":
			var outline := base_color.darkened(0.25)
			_draw_rect_outline(image, rect, outline)
			for offset in range(0, rect.size.x):
				var px := rect.position.x + offset
				var py := rect.position.y + offset
				if px < image.get_width() and py < image.get_height():
					image.set_pixel(px, py, Color(0.16, 0.16, 0.16, 1.0))
		"woods_dense", "forest_ground":
			var outline := base_color.darkened(0.25)
			_draw_rect_outline(image, rect, outline)
			for offset in range(6, rect.size.x - 6, 10):
				image.set_pixel(rect.position.x + offset, rect.position.y + 10, Color(0.72, 0.84, 0.72, 0.45))
				image.set_pixel(rect.position.x + offset - 2, rect.position.y + 18, Color(0.72, 0.84, 0.72, 0.4))
		"hedge":
			var outline := base_color.darkened(0.25)
			_draw_rect_outline(image, rect, outline)
			var hedge_y := rect.position.y + rect.size.y / 2
			for x in range(rect.position.x + 4, rect.position.x + rect.size.x - 4):
				image.set_pixel(x, hedge_y, Color(0.85, 0.95, 0.8, 0.6))
		_:
			var outline := base_color.darkened(0.25)
			_draw_rect_outline(image, rect, outline)


func _draw_rect_outline(image: Image, rect: Rect2i, color: Color) -> void:
	for x in range(rect.position.x, rect.position.x + rect.size.x):
		image.set_pixel(x, rect.position.y, color)
		image.set_pixel(x, rect.position.y + rect.size.y - 1, color)
	for y in range(rect.position.y, rect.position.y + rect.size.y):
		image.set_pixel(rect.position.x, y, color)
		image.set_pixel(rect.position.x + rect.size.x - 1, y, color)


func _populate_layers(state) -> void:
	_ground_layer.clear()
	_feature_layer.clear()
	for y in range(state.map_size.y):
		for x in range(state.map_size.x):
			var cell := Vector2i(x, y)
			var tile := _terrain_database.get_cell_info(state, cell)
			var ground_type := str(tile.get("ground_type", "open"))
			var feature_type := str(tile.get("feature_type", "none"))
			if _ground_tile_lookup.has(ground_type):
				_ground_layer.set_cell(cell, 0, _ground_tile_lookup[ground_type])
			if feature_type != "none" and _feature_tile_lookup.has(feature_type):
				_feature_layer.set_cell(cell, 0, _feature_tile_lookup[feature_type])


func _draw() -> void:
	if _current_state == null:
		return
	_draw_road_centerlines(_current_state)
	_draw_building_blocks(_current_state)


func _draw_road_centerlines(state) -> void:
	var lane_half_width := maxf(float(state.cell_size) * 0.16, 4.0)
	var edge_width := maxf(float(state.cell_size) * 0.08, 1.5)
	var mark_width := maxf(float(state.cell_size) * 0.05, 1.0)
	for y in range(state.map_size.y):
		for x in range(state.map_size.x):
			var cell := Vector2i(x, y)
			if not _terrain_database.has_road_tag(state, cell):
				continue
			var center := _terrain_database.cell_to_world(cell, state.cell_size)
			var left_connected := _road_neighbor(state, cell + Vector2i.LEFT)
			var right_connected := _road_neighbor(state, cell + Vector2i.RIGHT)
			var up_connected := _road_neighbor(state, cell + Vector2i.UP)
			var down_connected := _road_neighbor(state, cell + Vector2i.DOWN)
			var has_horizontal := left_connected or right_connected
			var has_vertical := up_connected or down_connected
			var is_junction := has_horizontal and has_vertical
			if not has_horizontal and not has_vertical:
				has_horizontal = true
				has_vertical = true
			if has_horizontal:
				var left_x: float = cell.x * state.cell_size if left_connected else center.x - lane_half_width
				var right_x: float = (cell.x + 1) * state.cell_size if right_connected else center.x + lane_half_width
				if not up_connected:
					draw_line(Vector2(left_x, center.y - lane_half_width), Vector2(right_x, center.y - lane_half_width), ROAD_EDGE, edge_width)
				if not down_connected:
					draw_line(Vector2(left_x, center.y + lane_half_width), Vector2(right_x, center.y + lane_half_width), ROAD_EDGE, edge_width)
				var horizontal_mark_y: float = center.y
				var draw_horizontal_mark := false
				if not is_junction:
					if down_connected and not up_connected:
						horizontal_mark_y = float((cell.y + 1) * state.cell_size)
						draw_horizontal_mark = true
					elif not up_connected and not down_connected:
						draw_horizontal_mark = true
				if draw_horizontal_mark:
					_draw_dashed_line(
						Vector2(left_x + 4, horizontal_mark_y),
						Vector2(right_x - 4, horizontal_mark_y),
						ROAD_MARKING,
						mark_width,
						maxf(float(state.cell_size) * 0.26, 5.0),
						maxf(float(state.cell_size) * 0.24, 4.0)
					)
			if has_vertical:
				var top_y: float = cell.y * state.cell_size if up_connected else center.y - lane_half_width
				var bottom_y: float = (cell.y + 1) * state.cell_size if down_connected else center.y + lane_half_width
				if not left_connected:
					draw_line(Vector2(center.x - lane_half_width, top_y), Vector2(center.x - lane_half_width, bottom_y), ROAD_EDGE, edge_width)
				if not right_connected:
					draw_line(Vector2(center.x + lane_half_width, top_y), Vector2(center.x + lane_half_width, bottom_y), ROAD_EDGE, edge_width)
				var vertical_mark_x: float = center.x
				var draw_vertical_mark := false
				if not is_junction:
					if right_connected and not left_connected:
						vertical_mark_x = float((cell.x + 1) * state.cell_size)
						draw_vertical_mark = true
					elif not left_connected and not right_connected:
						draw_vertical_mark = true
				if draw_vertical_mark:
					_draw_dashed_line(
						Vector2(vertical_mark_x, top_y + 4),
						Vector2(vertical_mark_x, bottom_y - 4),
						ROAD_MARKING,
						mark_width,
						maxf(float(state.cell_size) * 0.26, 5.0),
						maxf(float(state.cell_size) * 0.24, 4.0)
					)


func _draw_building_blocks(state) -> void:
	var inset := maxf(float(state.cell_size) * 0.1, 1.5)
	var thickness := maxf(float(state.cell_size) * 0.12, 2.0)
	for group_value in _collect_building_groups(state):
		var group: Dictionary = group_value
		_draw_building_roof(group, state, inset, thickness)
		_draw_building_entry(group, state, inset, thickness)
	for y in range(state.map_size.y):
		for x in range(state.map_size.x):
			var cell := Vector2i(x, y)
			if not _terrain_database.is_building_cell(state, cell):
				continue
			var left: float = cell.x * state.cell_size + inset
			var right: float = (cell.x + 1) * state.cell_size - inset
			var top: float = cell.y * state.cell_size + inset
			var bottom: float = (cell.y + 1) * state.cell_size - inset
			if not _terrain_database.is_building_cell(state, cell + Vector2i.LEFT):
				draw_line(Vector2(left, top), Vector2(left, bottom), BUILDING_OUTLINE, thickness)
			if not _terrain_database.is_building_cell(state, cell + Vector2i.RIGHT):
				draw_line(Vector2(right, top), Vector2(right, bottom), BUILDING_OUTLINE, thickness)
			if not _terrain_database.is_building_cell(state, cell + Vector2i.UP):
				draw_line(Vector2(left, top), Vector2(right, top), BUILDING_OUTLINE, thickness)
			if not _terrain_database.is_building_cell(state, cell + Vector2i.DOWN):
				draw_line(Vector2(left, bottom), Vector2(right, bottom), BUILDING_OUTLINE, thickness)


func _draw_building_roof(group: Dictionary, state, inset: float, thickness: float) -> void:
	var min_cell: Vector2i = group.get("min_cell", Vector2i.ZERO)
	var max_cell: Vector2i = group.get("max_cell", Vector2i.ZERO)
	var left: float = min_cell.x * state.cell_size + inset + thickness
	var right: float = (max_cell.x + 1) * state.cell_size - inset - thickness
	var top: float = min_cell.y * state.cell_size + inset + thickness
	var bottom: float = (max_cell.y + 1) * state.cell_size - inset - thickness
	var width: float = maxf(right - left, 2.0)
	var height: float = maxf(bottom - top, 2.0)
	var roof_rect: Rect2 = Rect2(Vector2(left, top), Vector2(width, height))
	draw_rect(roof_rect, BUILDING_ROOF_FILL, true)
	var horizontal: bool = width >= height
	var ridge_width: float = maxf(thickness * 0.75, 1.5)
	var seam_width: float = maxf(thickness * 0.45, 1.0)
	if horizontal:
		var ridge_y: float = top + height * 0.5
		draw_line(Vector2(left + thickness, ridge_y), Vector2(right - thickness, ridge_y), BUILDING_ROOF_RIDGE, ridge_width)
		if height > float(state.cell_size) * 0.9:
			var seam_offset: float = height * 0.24
			draw_line(Vector2(left + thickness, ridge_y - seam_offset), Vector2(right - thickness, ridge_y - seam_offset), BUILDING_ROOF_SEAM, seam_width)
			draw_line(Vector2(left + thickness, ridge_y + seam_offset), Vector2(right - thickness, ridge_y + seam_offset), BUILDING_ROOF_SEAM, seam_width)
	else:
		var ridge_x: float = left + width * 0.5
		draw_line(Vector2(ridge_x, top + thickness), Vector2(ridge_x, bottom - thickness), BUILDING_ROOF_RIDGE, ridge_width)
		if width > float(state.cell_size) * 0.9:
			var seam_offset_x: float = width * 0.24
			draw_line(Vector2(ridge_x - seam_offset_x, top + thickness), Vector2(ridge_x - seam_offset_x, bottom - thickness), BUILDING_ROOF_SEAM, seam_width)
			draw_line(Vector2(ridge_x + seam_offset_x, top + thickness), Vector2(ridge_x + seam_offset_x, bottom - thickness), BUILDING_ROOF_SEAM, seam_width)
	draw_line(Vector2(left, bottom), Vector2(right, bottom), BUILDING_ROOF_SHADOW, seam_width)
	draw_line(Vector2(right, top), Vector2(right, bottom), BUILDING_ROOF_SHADOW, seam_width)


func _draw_building_entry(group: Dictionary, state, inset: float, thickness: float) -> void:
	var entry_side := str(group.get("entry_side", ""))
	if entry_side.is_empty():
		return
	var min_cell: Vector2i = group.get("min_cell", Vector2i.ZERO)
	var max_cell: Vector2i = group.get("max_cell", Vector2i.ZERO)
	var left: float = min_cell.x * state.cell_size + inset
	var right: float = (max_cell.x + 1) * state.cell_size - inset
	var top: float = min_cell.y * state.cell_size + inset
	var bottom: float = (max_cell.y + 1) * state.cell_size - inset
	var center_x: float = (left + right) * 0.5
	var center_y: float = (top + bottom) * 0.5
	var door_half: float = maxf(minf(right - left, bottom - top) * 0.15, 4.0)
	match entry_side:
		"west":
			draw_line(Vector2(left, center_y - door_half), Vector2(left, center_y + door_half), BUILDING_ENTRY_MARKER, thickness)
		"east":
			draw_line(Vector2(right, center_y - door_half), Vector2(right, center_y + door_half), BUILDING_ENTRY_MARKER, thickness)
		"north":
			draw_line(Vector2(center_x - door_half, top), Vector2(center_x + door_half, top), BUILDING_ENTRY_MARKER, thickness)
		"south":
			draw_line(Vector2(center_x - door_half, bottom), Vector2(center_x + door_half, bottom), BUILDING_ENTRY_MARKER, thickness)


func _collect_building_groups(state) -> Array:
	var groups: Array = []
	var visited: Dictionary = {}
	for y in range(state.map_size.y):
		for x in range(state.map_size.x):
			var start := Vector2i(x, y)
			var start_key := TerrainDatabase.cell_key(start)
			if visited.has(start_key) or not _terrain_database.is_building_cell(state, start):
				continue
			var queue: Array = [start]
			visited[start_key] = true
			var min_cell: Vector2i = start
			var max_cell: Vector2i = start
			var representative_meta: Dictionary = {}
			while not queue.is_empty():
				var current: Vector2i = queue.pop_back()
				var current_meta: Dictionary = _terrain_database.feature_metadata_for_cell(state, current)
				if representative_meta.is_empty() and not current_meta.is_empty():
					representative_meta = current_meta
				min_cell = Vector2i(min(min_cell.x, current.x), min(min_cell.y, current.y))
				max_cell = Vector2i(max(max_cell.x, current.x), max(max_cell.y, current.y))
				for direction in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					var neighbor: Vector2i = current + direction
					var neighbor_key := TerrainDatabase.cell_key(neighbor)
					if visited.has(neighbor_key):
						continue
					if not _terrain_database.in_bounds(state, neighbor):
						continue
					if not _terrain_database.is_building_cell(state, neighbor):
						continue
					visited[neighbor_key] = true
					queue.append(neighbor)
			groups.append({
				"min_cell": min_cell,
				"max_cell": max_cell,
				"entry_side": str(representative_meta.get("entry_side", "")),
				"label": str(representative_meta.get("label", "")),
			})
	return groups


func _road_neighbor(state, cell: Vector2i) -> bool:
	return _terrain_database.in_bounds(state, cell) and _terrain_database.has_road_tag(state, cell)


func _draw_dashed_line(from_point: Vector2, to_point: Vector2, color: Color, width: float, dash_length: float, gap_length: float) -> void:
	var distance := from_point.distance_to(to_point)
	if distance <= 0.001:
		return
	var direction := (to_point - from_point) / distance
	var traveled := 0.0
	while traveled < distance:
		var start := from_point + direction * traveled
		var end := from_point + direction * minf(traveled + dash_length, distance)
		draw_line(start, end, color, width)
		traveled += dash_length + gap_length
