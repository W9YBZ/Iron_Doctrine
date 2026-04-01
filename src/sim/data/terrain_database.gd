class_name TerrainDatabase
extends RefCounted

const BattleState = preload("res://src/sim/core/battle_state.gd")
const MapDefinition = preload("res://src/sim/data/map_definition.gd")

var DEFAULT_MOVEMENT_COSTS := {"foot": 1.0, "wheeled": 1.0, "tracked": 1.0}

var GROUND_LIBRARY := {
	".": {
		"name": "open",
		"movement_costs": {"foot": 1.0, "wheeled": 1.0, "tracked": 1.0},
		"observer_modifier": 1.0,
		"target_modifier": 1.0,
		"visibility_cost": 0.0,
		"cover": 0.0,
		"color": Color(0.22, 0.28, 0.2, 1.0),
		"tags": PackedStringArray(["open"]),
	},
	"r": {
		"name": "road",
		"movement_costs": {"foot": 0.95, "wheeled": 0.55, "tracked": 0.75},
		"observer_modifier": 1.04,
		"target_modifier": 1.02,
		"visibility_cost": 0.0,
		"cover": 0.0,
		"color": Color(0.42, 0.39, 0.33, 1.0),
		"tags": PackedStringArray(["road"]),
	},
	"h": {
		"name": "hill",
		"movement_costs": {"foot": 1.1, "wheeled": 1.25, "tracked": 1.15},
		"observer_modifier": 1.18,
		"target_modifier": 1.08,
		"visibility_cost": 0.0,
		"cover": 0.15,
		"color": Color(0.36, 0.34, 0.2, 1.0),
		"tags": PackedStringArray(["hill"]),
	},
	"u": {
		"name": "rough",
		"movement_costs": {"foot": 1.15, "wheeled": 1.7, "tracked": 1.25},
		"observer_modifier": 0.92,
		"target_modifier": 0.9,
		"visibility_cost": 0.15,
		"cover": 0.1,
		"color": Color(0.26, 0.24, 0.18, 1.0),
		"tags": PackedStringArray(["rough"]),
	},
	"f": {
		"name": "forest_ground",
		"movement_costs": {"foot": 1.15, "wheeled": 1.65, "tracked": 1.35},
		"observer_modifier": 0.88,
		"target_modifier": 0.82,
		"visibility_cost": 0.3,
		"cover": 0.2,
		"color": Color(0.17, 0.3, 0.16, 1.0),
		"tags": PackedStringArray(["forest"]),
	},
}

var FEATURE_LIBRARY := {
	".": {
		"name": "none",
		"movement_costs": {"foot": 1.0, "wheeled": 1.0, "tracked": 1.0},
		"observer_modifier": 1.0,
		"target_modifier": 1.0,
		"visibility_cost": 0.0,
		"cover": 0.0,
		"hard_los_block": false,
		"garrison_capacity": 0,
		"passable": {"foot": true, "wheeled": true, "tracked": true},
		"color": Color(0.0, 0.0, 0.0, 0.0),
		"tags": PackedStringArray(),
	},
	"f": {
		"name": "woods_dense",
		"movement_costs": {"foot": 1.1, "wheeled": 1.85, "tracked": 1.45},
		"observer_modifier": 0.82,
		"target_modifier": 0.72,
		"visibility_cost": 0.55,
		"cover": 0.3,
		"hard_los_block": false,
		"garrison_capacity": 0,
		"passable": {"foot": true, "wheeled": true, "tracked": true},
		"color": Color(0.11, 0.24, 0.12, 0.75),
		"tags": PackedStringArray(["forest", "soft_block"]),
	},
	"e": {
		"name": "hedge",
		"movement_costs": {"foot": 1.05, "wheeled": 1.45, "tracked": 1.2},
		"observer_modifier": 0.92,
		"target_modifier": 0.84,
		"visibility_cost": 0.35,
		"cover": 0.25,
		"hard_los_block": false,
		"garrison_capacity": 0,
		"passable": {"foot": true, "wheeled": true, "tracked": true},
		"color": Color(0.2, 0.38, 0.17, 0.8),
		"tags": PackedStringArray(["hedge", "soft_block"]),
	},
	"w": {
		"name": "wall",
		"movement_costs": {"foot": INF, "wheeled": INF, "tracked": INF},
		"observer_modifier": 1.0,
		"target_modifier": 0.8,
		"visibility_cost": 1.2,
		"cover": 0.6,
		"hard_los_block": true,
		"garrison_capacity": 0,
		"passable": {"foot": false, "wheeled": false, "tracked": false},
		"color": Color(0.34, 0.33, 0.31, 0.9),
		"tags": PackedStringArray(["wall", "hard_block"]),
	},
	"b": {
		"name": "building",
		"movement_costs": {"foot": 1.05, "wheeled": INF, "tracked": INF},
		"observer_modifier": 1.08,
		"target_modifier": 0.68,
		"visibility_cost": 1.4,
		"cover": 0.7,
		"hard_los_block": true,
		"garrison_capacity": 1,
		"passable": {"foot": true, "wheeled": false, "tracked": false},
		"color": Color(0.39, 0.31, 0.28, 0.92),
		"tags": PackedStringArray(["building", "hard_block", "garrison"]),
	},
}


static func cell_key(cell: Vector2i) -> String:
	return "%s:%s" % [cell.x, cell.y]


static func cell_from_key(key: String) -> Vector2i:
	var parts := key.split(":")
	if parts.size() != 2:
		return Vector2i(-1, -1)
	return Vector2i(int(parts[0]), int(parts[1]))


func parse_map_definition(map_definition: MapDefinition) -> Dictionary:
	var parsed: Dictionary = {}
	for y in range(map_definition.map_size.y):
		var ground_row := map_definition.ground_rows[y] if y < map_definition.ground_rows.size() else ""
		var feature_row := map_definition.feature_rows[y] if y < map_definition.feature_rows.size() else ""
		for x in range(map_definition.map_size.x):
			var ground_symbol := "."
			var feature_symbol := "."
			if x < ground_row.length():
				ground_symbol = ground_row.substr(x, 1)
			if x < feature_row.length():
				feature_symbol = feature_row.substr(x, 1)
			var cell := Vector2i(x, y)
			var key := cell_key(cell)
			var metadata: Dictionary = {}
			if map_definition.feature_metadata.has(key):
				metadata = (map_definition.feature_metadata[key] as Dictionary).duplicate(true)
			parsed[key] = _build_cell(ground_symbol, feature_symbol, metadata, cell)
	return parsed


func summarize_terrain(terrain_cells: Dictionary) -> Dictionary:
	var summary: Dictionary = {}
	for tile in terrain_cells.values():
		var ground_type: String = tile.get("ground_type", "open")
		var feature_type: String = tile.get("feature_type", "none")
		summary["ground:%s" % ground_type] = int(summary.get("ground:%s" % ground_type, 0)) + 1
		if feature_type != "none":
			summary["feature:%s" % feature_type] = int(summary.get("feature:%s" % feature_type, 0)) + 1
	return summary


func world_to_cell(position: Vector2, cell_size: int) -> Vector2i:
	return Vector2i(floori(position.x / float(cell_size)), floori(position.y / float(cell_size)))


func cell_to_world(cell: Vector2i, cell_size: int) -> Vector2:
	return Vector2((cell.x + 0.5) * cell_size, (cell.y + 0.5) * cell_size)


func in_bounds(state: BattleState, cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < state.map_size.x and cell.y < state.map_size.y


func get_tile_info(state: BattleState, world_position: Vector2) -> Dictionary:
	return get_cell_info(state, world_to_cell(world_position, state.cell_size))


func get_cell_info(state: BattleState, cell: Vector2i) -> Dictionary:
	return state.terrain_cells.get(cell_key(cell), _build_cell(".", "."))


func movement_multiplier_at(state: BattleState, world_position: Vector2, mobility_class: String = "foot") -> float:
	return movement_multiplier_for_cell(state, world_to_cell(world_position, state.cell_size), mobility_class)


func movement_multiplier_for_cell(state: BattleState, cell: Vector2i, mobility_class: String) -> float:
	var movement_cost := movement_cost_for_cell(state, cell, mobility_class)
	if movement_cost == INF:
		return 0.0
	return 1.0 / maxf(movement_cost, 0.01)


func movement_cost_for_cell(state: BattleState, cell: Vector2i, mobility_class: String) -> float:
	var tile := get_cell_info(state, cell)
	var costs: Dictionary = tile.get("movement_cost_by_mobility", DEFAULT_MOVEMENT_COSTS)
	return float(costs.get(mobility_class, 1.0))


func cover_at(state: BattleState, world_position: Vector2) -> float:
	return float(get_tile_info(state, world_position).get("cover", 0.0))


func cover_for_cell(state: BattleState, cell: Vector2i) -> float:
	return float(get_cell_info(state, cell).get("cover", 0.0))


func tile_color_for_cell(state: BattleState, cell: Vector2i) -> Color:
	return get_cell_info(state, cell).get("color", Color.DARK_OLIVE_GREEN)


func blocks_los_at_cell(state: BattleState, cell: Vector2i) -> bool:
	return bool(get_cell_info(state, cell).get("hard_los_block", false))


func observer_visibility_modifier_for_unit(state: BattleState, unit) -> float:
	var cell := world_to_cell(unit.position, state.cell_size)
	var tile := get_cell_info(state, cell)
	var modifier := float(tile.get("observer_modifier", 1.0))
	if unit.occupancy_state == "garrisoned":
		modifier *= 1.05
	return modifier


func target_visibility_modifier_for_unit(state: BattleState, unit) -> float:
	var cell := world_to_cell(unit.position, state.cell_size)
	var tile := get_cell_info(state, cell)
	var modifier := float(tile.get("target_modifier", 1.0))
	if unit.occupancy_state == "garrisoned":
		modifier *= 0.82
	return modifier * maxf(unit.visibility_signature, 0.25)


func visibility_cost_for_cell(state: BattleState, cell: Vector2i) -> float:
	return float(get_cell_info(state, cell).get("visibility_cost", 0.0))


func can_unit_enter_cell(state: BattleState, cell: Vector2i, unit, is_goal: bool = false) -> bool:
	if not in_bounds(state, cell):
		return false
	var tile := get_cell_info(state, cell)
	var passable: Dictionary = tile.get("passable", {})
	if not bool(passable.get(unit.mobility_class, true)):
		return false
	if is_building_cell(state, cell) and unit.mobility_class != "foot":
		return false
	if is_building_cell(state, cell) and state.get_garrison_occupant(cell) != "" and (unit.occupied_cell != cell):
		return false
	if movement_cost_for_cell(state, cell, unit.mobility_class) == INF:
		return false
	return true


func is_building_cell(state: BattleState, cell: Vector2i) -> bool:
	return str(get_cell_info(state, cell).get("feature_type", "none")) == "building"


func is_garrisonable_cell(state: BattleState, cell: Vector2i) -> bool:
	return int(get_cell_info(state, cell).get("garrison_capacity", 0)) > 0


func has_road_tag(state: BattleState, cell: Vector2i) -> bool:
	var tags: PackedStringArray = get_cell_info(state, cell).get("tags", PackedStringArray())
	return tags.has("road")


func feature_id_for_cell(cell: Vector2i) -> String:
	return "feature_%s" % cell_key(cell)


func feature_metadata_for_cell(state: BattleState, cell: Vector2i) -> Dictionary:
	return (get_cell_info(state, cell).get("feature_metadata", {}) as Dictionary).duplicate(true)


func resolve_occupy_target_for_unit(state: BattleState, unit, target_position: Vector2, snap_radius: float = 224.0) -> Vector2:
	if unit == null or not unit.can_garrison or unit.mobility_class != "foot":
		return target_position
	var direct_cell := world_to_cell(target_position, state.cell_size)
	if _cell_can_accept_garrison(state, unit, direct_cell):
		return cell_to_world(direct_cell, state.cell_size)
	var snapped_cell := _nearest_garrison_cell_for_unit(state, unit, target_position, snap_radius)
	if snapped_cell != Vector2i(-1, -1):
		return cell_to_world(snapped_cell, state.cell_size)
	return target_position


func describe_position_context(state: BattleState, position: Vector2) -> Dictionary:
	var cell := world_to_cell(position, state.cell_size)
	var tile := get_cell_info(state, cell)
	return {
		"cell": cell,
		"ground_type": str(tile.get("ground_type", "open")),
		"feature_type": str(tile.get("feature_type", "none")),
		"is_garrisonable": is_garrisonable_cell(state, cell),
		"has_road": has_road_tag(state, cell),
		"feature_metadata": feature_metadata_for_cell(state, cell),
	}


func _nearest_garrison_cell_for_unit(state: BattleState, unit, target_position: Vector2, snap_radius: float) -> Vector2i:
	var best_cell := Vector2i(-1, -1)
	var best_score := INF
	for key in state.terrain_cells.keys():
		var cell := cell_from_key(str(key))
		if not _cell_can_accept_garrison(state, unit, cell):
			continue
		var cell_position := cell_to_world(cell, state.cell_size)
		var anchor_distance := cell_position.distance_to(target_position)
		if anchor_distance > snap_radius:
			continue
		var unit_distance := cell_position.distance_to(unit.position)
		var score := anchor_distance + unit_distance * 0.15
		if score < best_score:
			best_score = score
			best_cell = cell
	return best_cell


func _cell_can_accept_garrison(state: BattleState, unit, cell: Vector2i) -> bool:
	if not is_garrisonable_cell(state, cell):
		return false
	var occupant := state.get_garrison_occupant(cell)
	return occupant.is_empty() or occupant == unit.unit_id


func _build_cell(ground_symbol: String, feature_symbol: String, metadata: Dictionary = {}, cell: Vector2i = Vector2i(-1, -1)) -> Dictionary:
	var ground: Dictionary = (GROUND_LIBRARY.get(ground_symbol, GROUND_LIBRARY["."]) as Dictionary).duplicate(true)
	var feature: Dictionary = (FEATURE_LIBRARY.get(feature_symbol, FEATURE_LIBRARY["."]) as Dictionary).duplicate(true)
	var movement_costs := {}
	for mobility_class in DEFAULT_MOVEMENT_COSTS.keys():
		movement_costs[mobility_class] = float(ground.get("movement_costs", DEFAULT_MOVEMENT_COSTS).get(mobility_class, 1.0)) * float(feature.get("movement_costs", DEFAULT_MOVEMENT_COSTS).get(mobility_class, 1.0))
	var tags := PackedStringArray()
	for tag in ground.get("tags", PackedStringArray()):
		tags.append(tag)
	for tag in feature.get("tags", PackedStringArray()):
		if not tags.has(tag):
			tags.append(tag)
	var color: Color = ground.get("color", Color(0.22, 0.28, 0.2, 1.0))
	var overlay: Color = feature.get("color", Color(0.0, 0.0, 0.0, 0.0))
	if overlay.a > 0.0:
		color = color.lerp(overlay, overlay.a)
	return {
		"cell": cell,
		"ground_symbol": ground_symbol,
		"feature_symbol": feature_symbol,
		"ground_type": ground.get("name", "open"),
		"feature_type": feature.get("name", "none"),
		"movement_cost_by_mobility": movement_costs,
		"observer_modifier": float(ground.get("observer_modifier", 1.0)) * float(feature.get("observer_modifier", 1.0)),
		"target_modifier": float(ground.get("target_modifier", 1.0)) * float(feature.get("target_modifier", 1.0)),
		"visibility_cost": float(ground.get("visibility_cost", 0.0)) + float(feature.get("visibility_cost", 0.0)),
		"cover": maxf(float(ground.get("cover", 0.0)), float(feature.get("cover", 0.0))),
		"hard_los_block": bool(feature.get("hard_los_block", false)),
		"garrison_capacity": int(feature.get("garrison_capacity", 0)),
		"passable": feature.get("passable", {"foot": true, "wheeled": true, "tracked": true}).duplicate(true),
		"color": color,
		"tags": tags,
		"feature_metadata": metadata.duplicate(true),
	}
