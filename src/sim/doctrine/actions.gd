class_name DoctrineActions
extends RefCounted

const UnitState = preload("res://src/sim/model/unit_state.gd")
const BattleState = preload("res://src/sim/core/battle_state.gd")
const DoctrineRule = preload("res://src/sim/doctrine/doctrine_rule.gd")
const CommandSpec = preload("res://src/sim/model/command_spec.gd")
const TerrainDatabase = preload("res://src/sim/data/terrain_database.gd")


static func build_command(unit: UnitState, state: BattleState, rule: DoctrineRule) -> CommandSpec:
	match rule.action_key:
		"hold_position":
			return CommandSpec.hold_position(unit.unit_id, rule.priority, "doctrine")
		"advance_to_position":
			var target: Vector2 = rule.action_params.get("target_position", unit.position)
			return CommandSpec.move_to(unit.unit_id, target, rule.priority, "doctrine")
		"occupy_position":
			var occupy_target: Vector2 = _resolve_occupy_target(unit, state, rule.action_params.get("target_position", unit.position))
			return CommandSpec.occupy_position(unit.unit_id, occupy_target, rule.priority, "doctrine")
		"occupy_objective":
			var objective_name: String = str(rule.action_params.get("objective", ""))
			var point: Vector2 = _resolve_objective_point(unit, state, objective_name)
			point = _resolve_occupy_target(unit, state, point)
			return CommandSpec.occupy_position(unit.unit_id, point, rule.priority, "doctrine")
		"occupy_anchor_then_objective":
			var stage_anchor: String = str(rule.action_params.get("anchor", ""))
			var final_objective: String = str(rule.action_params.get("objective", ""))
			var handoff_distance: float = float(rule.action_params.get("handoff_distance", 96.0))
			var stage_point: Vector2 = _resolve_objective_point(unit, state, stage_anchor)
			var final_point: Vector2 = _resolve_objective_point(unit, state, final_objective)
			var target_point := stage_point
			if unit.position.distance_to(stage_point) <= handoff_distance:
				target_point = final_point
			target_point = _resolve_occupy_target(unit, state, target_point)
			return CommandSpec.occupy_position(unit.unit_id, target_point, rule.priority, "doctrine")
		"withdraw_short":
			var distance: float = float(rule.action_params.get("distance", 160.0))
			var fallback: Vector2 = unit.position + Vector2.LEFT * distance
			var enemy = _closest_visible_enemy(unit, state)
			if enemy != null:
				var away: Vector2 = (unit.position - enemy.position).normalized()
				if away.is_zero_approx():
					away = Vector2.LEFT
				fallback = unit.position + away * distance
			return CommandSpec.withdraw(unit.unit_id, fallback, rule.priority, "doctrine")
		"engage_closest_visible":
			var target_unit = _closest_visible_enemy(unit, state)
			if target_unit != null:
				return CommandSpec.engage_target(unit.unit_id, target_unit.unit_id, rule.priority, "doctrine")
			return CommandSpec.hold_position(unit.unit_id, rule.priority, "doctrine")
		_:
			return CommandSpec.hold_position(unit.unit_id, rule.priority, "doctrine")


static func _closest_visible_enemy(unit: UnitState, state: BattleState) -> UnitState:
	var closest: UnitState = null
	var closest_distance := INF
	for enemy_id in unit.visible_enemy_ids:
		var enemy := state.get_unit(enemy_id)
		if enemy == null or not enemy.is_alive():
			continue
		var distance := unit.position.distance_to(enemy.position)
		if distance < closest_distance:
			closest_distance = distance
			closest = enemy
	return closest


static func _resolve_objective_point(unit: UnitState, state: BattleState, objective_name: String) -> Vector2:
	if not objective_name.is_empty() and state.objective_points.has(objective_name):
		return state.objective_points[objective_name]
	if not objective_name.is_empty() and state.map_definition != null and state.map_definition.named_anchors.has(objective_name):
		return state.map_definition.named_anchors[objective_name]
	var fallback := unit.position
	var closest_distance := INF
	for point in state.objective_points.values():
		var distance := unit.position.distance_to(point)
		if distance < closest_distance:
			closest_distance = distance
			fallback = point
	if state.map_definition != null:
		for point in state.map_definition.named_anchors.values():
			var distance := unit.position.distance_to(point)
			if distance < closest_distance:
				closest_distance = distance
				fallback = point
	return fallback


static func _resolve_occupy_target(unit: UnitState, state: BattleState, raw_target: Vector2) -> Vector2:
	var terrain_database := TerrainDatabase.new()
	return terrain_database.resolve_occupy_target_for_unit(state, unit, raw_target)
