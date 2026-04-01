class_name BattleState
extends RefCounted

const ReplayFrame = preload("res://src/sim/model/replay_frame.gd")
const MapDefinition = preload("res://src/sim/data/map_definition.gd")
const ScenarioDefinition = preload("res://src/sim/data/scenario_definition.gd")
const UnitDatabase = preload("res://src/sim/data/unit_database.gd")
const TerrainDatabase = preload("res://src/sim/data/terrain_database.gd")
const UnitState = preload("res://src/sim/model/unit_state.gd")
const DoctrineAsset = preload("res://src/sim/doctrine/doctrine_asset.gd")
const SquadState = preload("res://src/sim/model/squad_state.gd")
const ObservationSnapshot = preload("res://src/sim/model/observation_snapshot.gd")
const CommandSpec = preload("res://src/sim/model/command_spec.gd")

var scenario_id: String = ""
var scenario_name: String = ""
var seed: int = 42
var map_definition: MapDefinition = null
var map_size: Vector2i = Vector2i(1, 1)
var cell_size: int = 64
var terrain_cells: Dictionary = {}
var garrison_occupants: Dictionary = {}
var objective_points: Dictionary = {}
var objectives: PackedStringArray = PackedStringArray()
var objective_zone_cells: Dictionary = {}
var objective_capture_ticks: int = 1
var objective_control_states: Dictionary = {}
var units: Dictionary = {}
var squads: Dictionary = {}
var events: Array[Dictionary] = []
var decision_log: Array[Dictionary] = []
var replay_frames: Array[ReplayFrame] = []
var issued_commands: Array[Dictionary] = []
var selected_unit_id: String = ""
var tick_count: int = 0
var sim_time: float = 0.0


func configure_from_scenario(scenario: ScenarioDefinition, unit_database: UnitDatabase, terrain_database: TerrainDatabase) -> void:
	scenario_id = scenario.scenario_id
	scenario_name = scenario.display_name
	seed = scenario.seed
	map_definition = scenario.resolve_map_definition()
	map_size = map_definition.map_size
	cell_size = map_definition.cell_size
	objective_points = scenario.objective_points.duplicate(true)
	objectives = scenario.objectives
	objective_zone_cells = scenario.objective_zone_cells.duplicate(true)
	objective_capture_ticks = maxi(scenario.objective_capture_ticks, 1)
	terrain_cells = terrain_database.parse_map_definition(map_definition)
	garrison_occupants.clear()
	objective_control_states.clear()
	units.clear()
	squads.clear()
	events.clear()
	decision_log.clear()
	replay_frames.clear()
	issued_commands.clear()
	selected_unit_id = ""
	tick_count = 0
	sim_time = 0.0
	CommandSpec.reset_id_sequence()

	for entry in scenario.unit_entries:
		var blueprint_id: String = str(entry.get("blueprint_id", "infantry_squad"))
		var blueprint := unit_database.load_blueprint(blueprint_id)
		var unit := UnitState.from_blueprint(
			blueprint,
			str(entry.get("unit_id", blueprint_id)),
			str(entry.get("team_id", "blue")),
			str(entry.get("squad_id", entry.get("unit_id", blueprint_id))),
			entry.get("position", Vector2.ZERO)
		)
		var doctrine_path: String = str(entry.get("doctrine_path", ""))
		if doctrine_path.is_empty():
			doctrine_path = scenario.default_blue_doctrine_path if unit.team_id == "blue" else scenario.default_red_doctrine_path
		if not doctrine_path.is_empty() and ResourceLoader.exists(doctrine_path):
			unit.doctrine = load(doctrine_path) as DoctrineAsset
		units[unit.unit_id] = unit

		if not squads.has(unit.squad_id):
			var squad := SquadState.new()
			squad.squad_id = unit.squad_id
			squad.team_id = unit.team_id
			squad.display_name = "%s Squad" % unit.squad_id.capitalize()
			squad.active_doctrine_id = unit.doctrine.doctrine_id if unit.doctrine != null else ""
			squads[unit.squad_id] = squad
		var existing_squad: SquadState = squads[unit.squad_id]
		existing_squad.member_unit_ids.append(unit.unit_id)

	append_event("scenario_loaded", {
		"scenario_id": scenario_id,
		"unit_count": units.size(),
	})
	_initialize_objective_control_states()


func get_unit(unit_id: String) -> UnitState:
	return units.get(unit_id)


func all_units() -> Array[UnitState]:
	var result: Array[UnitState] = []
	for unit in units.values():
		result.append(unit as UnitState)
	return result


func get_units_for_team(team_id: String) -> Array[UnitState]:
	var result: Array[UnitState] = []
	for unit in units.values():
		if unit.team_id == team_id:
			result.append(unit as UnitState)
	return result


func get_enemy_units(team_id: String) -> Array[UnitState]:
	var result: Array[UnitState] = []
	for unit in units.values():
		if unit.team_id != team_id:
			result.append(unit as UnitState)
	return result


func append_event(event_type: String, payload: Dictionary = {}) -> void:
	events.append({
		"tick": tick_count,
		"time": sim_time,
		"type": event_type,
		"payload": payload.duplicate(true),
	})
	if events.size() > 250:
		events.pop_front()


func append_decision(unit_id: String, rule_id: String, command: CommandSpec) -> void:
	decision_log.append({
		"tick": tick_count,
		"time": sim_time,
		"unit_id": unit_id,
		"rule_id": rule_id,
		"command": command.to_dict(),
	})
	if decision_log.size() > 250:
		decision_log.pop_front()


func record_issued_command(command: CommandSpec) -> void:
	issued_commands.append({
		"tick": tick_count,
		"time": sim_time,
		"command": command.to_dict(),
	})
	if issued_commands.size() > 250:
		issued_commands.pop_front()


func build_observation(team_id: String, terrain_database: TerrainDatabase) -> ObservationSnapshot:
	var snapshot := ObservationSnapshot.new()
	snapshot.team_id = team_id
	snapshot.current_time = sim_time
	snapshot.objectives.clear()
	for objective in objectives:
		snapshot.objectives.append(objective)
	snapshot.available_support = []
	snapshot.visibility_explanations.clear()

	var visible_enemy_ids: Dictionary = {}
	for unit in get_units_for_team(team_id):
		if not unit.is_alive():
			continue
		snapshot.visible_friendly_units.append(unit.to_summary_dict())
		snapshot.active_tasks.append({
			"unit_id": unit.unit_id,
			"task": unit.current_task,
		})
		for enemy_id in unit.visible_enemy_ids:
			visible_enemy_ids[enemy_id] = true
		for contact_id in unit.last_known_enemy_positions.keys():
			snapshot.last_known_enemy_contacts.append({
				"unit_id": contact_id,
				"position": unit.last_known_enemy_positions[contact_id],
			})
		for enemy_id_value in unit.last_visibility_results.keys():
			var enemy_id := str(enemy_id_value)
			var result: Dictionary = unit.last_visibility_results[enemy_id]
			if bool(result.get("visible", false)):
				continue
			snapshot.visibility_explanations.append({
				"observer_id": unit.unit_id,
				"enemy_id": enemy_id,
				"reason": result.get("reason", "unknown"),
				"effective_range": result.get("effective_range", unit.vision_range),
				"distance": result.get("distance", 0.0),
				"visibility_cost": result.get("visibility_cost", 0.0),
				"blocking_cell": result.get("blocking_cell", {}),
				"soft_cells": result.get("soft_cells", []),
				"sampled_cells": result.get("sampled_cells", []),
				"explanation": result.get("explanation", ""),
			})
		if not unit.last_visibility_detail.is_empty():
			snapshot.visibility_explanations.append({
				"observer_id": unit.unit_id,
				"enemy_id": "",
				"reason": unit.last_visibility_detail.get("reason", unit.last_visibility_reason),
				"effective_range": unit.last_visibility_detail.get("effective_range", unit.effective_vision_range),
				"distance": unit.last_visibility_detail.get("distance", 0.0),
				"visibility_cost": unit.last_visibility_detail.get("visibility_cost", 0.0),
				"blocking_cell": unit.last_visibility_detail.get("blocking_cell", {}),
				"soft_cells": unit.last_visibility_detail.get("soft_cells", []),
				"sampled_cells": unit.last_visibility_detail.get("sampled_cells", []),
				"explanation": unit.last_visibility_detail.get("explanation", ""),
				"summary": true,
			})

	for enemy_id_value in visible_enemy_ids.keys():
		var enemy_id := str(enemy_id_value)
		var enemy := get_unit(enemy_id)
		if enemy != null and enemy.is_alive():
			snapshot.visible_enemy_units.append(enemy.to_summary_dict())

	snapshot.terrain_summary.append({
		"map_size": map_size,
		"cell_size": cell_size,
		"meters_per_cell": map_definition.meters_per_cell if map_definition != null else 20.0,
		"dominant_tiles": terrain_database.summarize_terrain(terrain_cells),
	})
	return snapshot


func get_garrison_occupant(cell: Vector2i) -> String:
	return str(garrison_occupants.get(TerrainDatabase.cell_key(cell), ""))


func claim_garrison(cell: Vector2i, unit: UnitState) -> bool:
	var key := TerrainDatabase.cell_key(cell)
	var existing := str(garrison_occupants.get(key, ""))
	if not existing.is_empty() and existing != unit.unit_id:
		return false
	if unit.occupancy_state == "garrisoned" and unit.occupied_cell != cell:
		release_garrison(unit)
	garrison_occupants[key] = unit.unit_id
	return true


func release_garrison(unit: UnitState) -> void:
	if unit.occupied_cell == Vector2i(-1, -1):
		unit.occupancy_state = "field"
		unit.occupied_feature_id = ""
		unit.pending_garrison_cell = Vector2i(-1, -1)
		unit.occupancy_transition_ticks = 0
		return
	var key := TerrainDatabase.cell_key(unit.occupied_cell)
	if str(garrison_occupants.get(key, "")) == unit.unit_id:
		garrison_occupants.erase(key)
	unit.occupancy_state = "field"
	unit.occupied_cell = Vector2i(-1, -1)
	unit.occupied_feature_id = ""
	unit.pending_garrison_cell = Vector2i(-1, -1)
	unit.occupancy_transition_ticks = 0


func ensure_objective_control_state(anchor_id: String) -> Dictionary:
	if objective_control_states.has(anchor_id):
		return (objective_control_states[anchor_id] as Dictionary).duplicate(true)
	var control_state := {
		"anchor_id": anchor_id,
		"controller": "neutral",
		"capture_team": "",
		"capture_threshold_ticks": objective_capture_ticks,
		"blue_progress_ticks": 0,
		"red_progress_ticks": 0,
		"remaining_ticks": objective_capture_ticks,
		"zone_cells": get_objective_zone_cells(anchor_id),
		"blue_inside_ids": [],
		"red_inside_ids": [],
	}
	objective_control_states[anchor_id] = control_state
	return control_state.duplicate(true)


func get_objective_zone_cells(anchor_id: String) -> Array:
	if objective_zone_cells.has(anchor_id):
		return _normalize_zone_cells(objective_zone_cells[anchor_id])
	if not objective_points.has(anchor_id):
		return []
	var anchor_position: Vector2 = objective_points[anchor_id]
	return [Vector2i(floori(anchor_position.x / float(cell_size)), floori(anchor_position.y / float(cell_size)))]


func _initialize_objective_control_states() -> void:
	for anchor_id_value in objective_points.keys():
		var anchor_id := str(anchor_id_value)
		objective_control_states[anchor_id] = {
			"anchor_id": anchor_id,
			"controller": "neutral",
			"capture_team": "",
			"capture_threshold_ticks": objective_capture_ticks,
			"blue_progress_ticks": 0,
			"red_progress_ticks": 0,
			"remaining_ticks": objective_capture_ticks,
			"zone_cells": get_objective_zone_cells(anchor_id),
			"blue_inside_ids": [],
			"red_inside_ids": [],
		}


func _normalize_zone_cells(raw_zone_value: Variant) -> Array:
	var normalized: Array = []
	if typeof(raw_zone_value) != TYPE_ARRAY:
		return normalized
	for cell_value in raw_zone_value:
		if cell_value is Vector2i:
			normalized.append(cell_value)
		elif cell_value is Vector2:
			normalized.append(Vector2i(int(cell_value.x), int(cell_value.y)))
		elif typeof(cell_value) == TYPE_DICTIONARY:
			normalized.append(Vector2i(int(cell_value.get("x", 0)), int(cell_value.get("y", 0))))
	return normalized
