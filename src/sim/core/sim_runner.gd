class_name SimRunner
extends RefCounted

const BattleState = preload("res://src/sim/core/battle_state.gd")
const ScenarioLoader = preload("res://src/sim/data/scenario_loader.gd")
const UnitDatabase = preload("res://src/sim/data/unit_database.gd")
const TerrainDatabase = preload("res://src/sim/data/terrain_database.gd")
const CommandSystem = preload("res://src/sim/systems/command_system.gd")
const MovementSystem = preload("res://src/sim/systems/movement_system.gd")
const BuildingOccupancySystem = preload("res://src/sim/systems/building_occupancy_system.gd")
const ObjectiveControlSystem = preload("res://src/sim/systems/objective_control_system.gd")
const VisibilitySystem = preload("res://src/sim/systems/visibility_system.gd")
const DetectionSystem = preload("res://src/sim/systems/detection_system.gd")
const CombatSystem = preload("res://src/sim/systems/combat_system.gd")
const SuppressionSystem = preload("res://src/sim/systems/suppression_system.gd")
const DoctrineSystem = preload("res://src/sim/systems/doctrine_system.gd")
const ReplaySystem = preload("res://src/sim/systems/replay_system.gd")
const TickContext = preload("res://src/sim/core/tick_context.gd")
const CommandSpec = preload("res://src/sim/model/command_spec.gd")
const DoctrineAsset = preload("res://src/sim/doctrine/doctrine_asset.gd")
const DoctrineVariantFactory = preload("res://src/sim/doctrine/doctrine_variant_factory.gd")
const EpisodeSpec = preload("res://src/sim/data/episode_spec.gd")

const TICK_RATE_HZ := 10.0
const FIXED_DELTA := 1.0 / TICK_RATE_HZ

var battle_state := BattleState.new()
var _scenario_loader := ScenarioLoader.new()
var _unit_database := UnitDatabase.new()
var _terrain_database := TerrainDatabase.new()
var _command_system := CommandSystem.new()
var _movement_system := MovementSystem.new()
var _building_occupancy_system := BuildingOccupancySystem.new()
var _objective_control_system := ObjectiveControlSystem.new()
var _visibility_system := VisibilitySystem.new()
var _detection_system := DetectionSystem.new()
var _combat_system := CombatSystem.new()
var _suppression_system := SuppressionSystem.new()
var _doctrine_system := DoctrineSystem.new()
var _replay_system := ReplaySystem.new()
var _accumulator: float = 0.0


func load_default_scenario() -> void:
	load_scenario(ScenarioLoader.DEFAULT_SCENARIO_PATH)


func load_scenario(path: String) -> void:
	var scenario := _scenario_loader.load_scenario(path)
	load_scenario_definition(scenario)


func load_scenario_definition(scenario) -> void:
	battle_state = BattleState.new()
	battle_state.configure_from_scenario(scenario, _unit_database, _terrain_database)


func load_episode(episode: EpisodeSpec, seed_override: int = -1) -> void:
	var scenario := _scenario_loader.load_scenario(episode.scenario_path)
	if scenario == null:
		return
	var scenario_copy = scenario.duplicate(true)
	scenario_copy.seed = seed_override if seed_override >= 0 else episode.seed
	load_scenario_definition(scenario_copy)


func step_frame(delta_seconds: float) -> void:
	_accumulator += delta_seconds
	while _accumulator >= FIXED_DELTA:
		_accumulator -= FIXED_DELTA
		_step_tick()


func step_ticks(tick_count: int) -> void:
	for _index in range(tick_count):
		_step_tick()


func _step_tick() -> void:
	battle_state.tick_count += 1
	battle_state.sim_time += FIXED_DELTA

	var context := TickContext.new()
	context.tick_index = battle_state.tick_count
	context.delta_seconds = FIXED_DELTA
	context.sim_time = battle_state.sim_time

	_doctrine_system.process(battle_state, context)
	_command_system.process(battle_state, context)
	_movement_system.process(battle_state, context)
	_building_occupancy_system.process(battle_state, context)
	_objective_control_system.process(battle_state, context)
	_visibility_system.process(battle_state, context)
	_detection_system.process(battle_state, context)
	_combat_system.process(battle_state, context)
	_suppression_system.process(battle_state, context)
	_replay_system.process(battle_state, context)


func issue_command(command: CommandSpec) -> void:
	var unit := battle_state.get_unit(command.unit_id)
	if unit == null:
		return
	command.timestamp = battle_state.sim_time
	unit.manual_control = command.issuer == "player"
	unit.enqueue_command(command)
	battle_state.append_event("command_queued", {
		"unit_id": unit.unit_id,
		"command_type": command.command_type,
		"issuer": command.issuer,
	})


func release_manual_control(unit_id: String) -> bool:
	var unit := battle_state.get_unit(unit_id)
	if unit == null:
		return false

	unit.manual_control = false
	if unit.active_command != null and unit.active_command.issuer == "player":
		unit.clear_completed_command()

	var retained_queue: Array[CommandSpec] = []
	for queued_command in unit.command_queue:
		if queued_command.issuer != "player":
			retained_queue.append(queued_command)
	unit.command_queue = retained_queue

	battle_state.append_event("manual_control_released", {
		"unit_id": unit.unit_id,
	})
	return true


func set_doctrine(unit_id: String, doctrine_path: String) -> bool:
	var unit := battle_state.get_unit(unit_id)
	if unit == null or doctrine_path.is_empty() or not ResourceLoader.exists(doctrine_path):
		return false
	unit.doctrine = load(doctrine_path) as DoctrineAsset
	return unit.doctrine != null


func set_doctrine_variant(unit_id: String, variant: Dictionary) -> bool:
	var unit := battle_state.get_unit(unit_id)
	if unit == null:
		return false
	var doctrine := DoctrineVariantFactory.build_variant(variant)
	if doctrine == null:
		return false
	unit.doctrine = doctrine
	return true


func get_observation(team_id: String) -> Dictionary:
	return battle_state.build_observation(team_id, _terrain_database).to_dict()


func get_event_log() -> Array[Dictionary]:
	return battle_state.events


func get_decision_log() -> Array[Dictionary]:
	return battle_state.decision_log


func export_replay() -> Array[Dictionary]:
	var frames: Array[Dictionary] = []
	for frame in battle_state.replay_frames:
		frames.append(frame.to_dict())
	return frames
