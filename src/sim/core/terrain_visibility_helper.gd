class_name TerrainVisibilityHelper
extends RefCounted

const TerrainDatabase = preload("res://src/sim/data/terrain_database.gd")
const BattleState = preload("res://src/sim/core/battle_state.gd")

const SOFT_VISIBILITY_THRESHOLD := 1.0

var _terrain_database := TerrainDatabase.new()


func query_visibility(state: BattleState, observer, target) -> Dictionary:
	var observer_cell := _terrain_database.world_to_cell(observer.position, state.cell_size)
	var target_cell := _terrain_database.world_to_cell(target.position, state.cell_size)
	var observer_modifier: float = _terrain_database.observer_visibility_modifier_for_unit(state, observer)
	var target_modifier: float = _terrain_database.target_visibility_modifier_for_unit(state, target)
	var effective_range: float = float(observer.vision_range) * observer_modifier * target_modifier
	var distance: float = observer.position.distance_to(target.position)
	var base_result := {
		"distance": snappedf(distance, 0.1),
		"effective_range": snappedf(effective_range, 0.1),
		"observer_modifier": snappedf(observer_modifier, 0.01),
		"target_modifier": snappedf(target_modifier, 0.01),
		"observer_cell": {"x": observer_cell.x, "y": observer_cell.y},
		"target_cell": {"x": target_cell.x, "y": target_cell.y},
		"observer_ground_type": _terrain_database.get_cell_info(state, observer_cell).get("ground_type", "open"),
		"observer_feature_type": _terrain_database.get_cell_info(state, observer_cell).get("feature_type", "none"),
		"target_ground_type": _terrain_database.get_cell_info(state, target_cell).get("ground_type", "open"),
		"target_feature_type": _terrain_database.get_cell_info(state, target_cell).get("feature_type", "none"),
	}
	if distance > effective_range:
		base_result["visible"] = false
		base_result["reason"] = "out_of_range"
		base_result["visibility_cost"] = 0.0
		base_result["sampled_cells"] = []
		base_result["soft_cells"] = []
		base_result["explanation"] = "target beyond terrain-adjusted sight range"
		return base_result

	var sample_result := _sample_line(state, observer_cell, target_cell)
	if bool(sample_result.get("hard_blocked", false)):
		base_result.merge(sample_result, true)
		base_result["visible"] = false
		base_result["reason"] = "occluded"
		base_result["explanation"] = _occlusion_explanation(sample_result)
		return base_result

	var visibility_cost := float(sample_result.get("visibility_cost", 0.0))
	if visibility_cost > SOFT_VISIBILITY_THRESHOLD:
		base_result.merge(sample_result, true)
		base_result["visible"] = false
		base_result["reason"] = "soft_concealed"
		base_result["explanation"] = _soft_concealment_explanation(sample_result)
		return base_result

	base_result.merge(sample_result, true)
	base_result["visible"] = true
	base_result["reason"] = "visible"
	base_result["explanation"] = "clear line of sight after terrain sampling"
	return base_result


func _sample_line(state: BattleState, from_cell: Vector2i, to_cell: Vector2i) -> Dictionary:
	var traversed_cells := _trace_cells(from_cell, to_cell)
	var sampled_cells: Array[Dictionary] = []
	var soft_cells: Array[Dictionary] = []
	var total_cost := 0.0

	for cell in traversed_cells:
		if cell == from_cell or cell == to_cell:
			continue
		var tile := _terrain_database.get_cell_info(state, cell)
		var cell_info := {
			"x": cell.x,
			"y": cell.y,
			"ground_type": str(tile.get("ground_type", "open")),
			"feature_type": str(tile.get("feature_type", "none")),
		}
		sampled_cells.append(cell_info)
		if _terrain_database.blocks_los_at_cell(state, cell):
			return {
				"hard_blocked": true,
				"visibility_cost": snappedf(total_cost, 0.01),
				"blocking_cell": cell_info,
				"sampled_cells": sampled_cells,
				"soft_cells": soft_cells,
			}
		var cell_cost := _terrain_database.visibility_cost_for_cell(state, cell)
		if cell_cost > 0.0:
			var soft_cell := cell_info.duplicate(true)
			soft_cell["visibility_cost"] = snappedf(cell_cost, 0.01)
			soft_cells.append(soft_cell)
		total_cost += cell_cost

	return {
		"hard_blocked": false,
		"visibility_cost": snappedf(total_cost, 0.01),
		"sampled_cells": sampled_cells,
		"soft_cells": soft_cells,
	}


func _trace_cells(from_cell: Vector2i, to_cell: Vector2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var x0 := from_cell.x
	var y0 := from_cell.y
	var x1 := to_cell.x
	var y1 := to_cell.y
	var dx := absi(x1 - x0)
	var dy := -absi(y1 - y0)
	var sx := 1 if x0 < x1 else -1
	var sy := 1 if y0 < y1 else -1
	var err := dx + dy

	while true:
		var cell := Vector2i(x0, y0)
		if cells.is_empty() or cells[cells.size() - 1] != cell:
			cells.append(cell)
		if x0 == x1 and y0 == y1:
			break
		var e2 := err * 2
		if e2 >= dy:
			err += dy
			x0 += sx
		if e2 <= dx:
			err += dx
			y0 += sy

	return cells


func _occlusion_explanation(sample_result: Dictionary) -> String:
	var cell: Dictionary = sample_result.get("blocking_cell", {})
	return "hard LOS block at (%s,%s) from %s" % [
		cell.get("x", "?"),
		cell.get("y", "?"),
		str(cell.get("feature_type", "terrain")),
	]


func _soft_concealment_explanation(sample_result: Dictionary) -> String:
	var soft_cells: Array = sample_result.get("soft_cells", [])
	var first_cell: Dictionary = soft_cells[0] if not soft_cells.is_empty() else {}
	return "soft concealment accumulated to %.2f across %s cells, starting at (%s,%s)" % [
		float(sample_result.get("visibility_cost", 0.0)),
		soft_cells.size(),
		first_cell.get("x", "?"),
		first_cell.get("y", "?"),
	]
