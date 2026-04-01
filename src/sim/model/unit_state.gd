class_name UnitState
extends RefCounted

const CommandSpec = preload("res://src/sim/model/command_spec.gd")
const DoctrineAsset = preload("res://src/sim/doctrine/doctrine_asset.gd")
const UnitBlueprint = preload("res://src/sim/data/unit_blueprint.gd")

var blueprint_id: String = ""
var unit_id: String = ""
var display_name: String = ""
var team_id: String = ""
var role: String = ""
var mobility_class: String = "foot"
var can_garrison: bool = true
var visibility_signature: float = 1.0
var preferred_terrain_tags: PackedStringArray = PackedStringArray()
var suppression_resistance: float = 1.0
var element_kind: String = "vehicle"
var element_count: int = 1
var health_per_element: float = 100.0
var armor_profile: Dictionary = {
	"front": 0.0,
	"side": 0.0,
	"rear": 0.0,
	"top": 0.0,
}
var weapon_loadout: Array[Dictionary] = []
var squad_id: String = ""
var position: Vector2 = Vector2.ZERO
var heading: float = 0.0
var velocity: Vector2 = Vector2.ZERO
var move_speed: float = 60.0
var vision_range: float = 320.0
var attack_range: float = 280.0
var health_max: float = 100.0
var health: float = 100.0
var suppression: float = 0.0
var morale: float = 100.0
var ammo: int = 100
var fuel: float = 100.0
var communication_state: String = "normal"
var current_task: String = "Idle"
var detection_state: String = "hidden"
var visibility_state: String = "visible"
var occupancy_state: String = "field"
var occupied_feature_id: String = ""
var occupied_cell: Vector2i = Vector2i(-1, -1)
var occupancy_transition_ticks: int = 0
var pending_garrison_cell: Vector2i = Vector2i(-1, -1)
var target_position: Vector2 = Vector2.ZERO
var target_unit_id: String = ""
var command_queue: Array[CommandSpec] = []
var active_command: CommandSpec = null
var doctrine: DoctrineAsset = null
var visible_enemy_ids: Array[String] = []
var last_known_enemy_positions: Dictionary = {}
var last_visibility_results: Dictionary = {}
var last_visibility_reason: String = "unknown"
var manual_control: bool = false
var cooldowns: Dictionary = {}
var selection_radius: float = 18.0
var path_cells: Array[Vector2i] = []
var path_progress_index: int = 0
var path_goal_cell: Vector2i = Vector2i(-1, -1)
var path_reason: String = ""
var path_summary: Dictionary = {}
var last_path_replan_reason: String = ""
var last_path_plan_tick: int = -1
var effective_vision_range: float = 0.0
var observer_visibility_modifier: float = 1.0
var current_ground_type: String = "open"
var current_feature_type: String = "none"
var current_cover: float = 0.0
var last_visibility_detail: Dictionary = {}
var current_weapon_id: String = ""
var current_weapon_name: String = ""


static func from_blueprint(blueprint: UnitBlueprint, unit_id_value: String, team_id_value: String, squad_id_value: String, position_value: Vector2) -> UnitState:
	var unit = load("res://src/sim/model/unit_state.gd").new()
	unit.blueprint_id = blueprint.blueprint_id
	unit.unit_id = unit_id_value
	unit.display_name = blueprint.display_name
	unit.team_id = team_id_value
	unit.role = blueprint.role
	unit.mobility_class = blueprint.mobility_class
	unit.can_garrison = blueprint.can_garrison
	unit.visibility_signature = blueprint.visibility_signature
	unit.preferred_terrain_tags = blueprint.preferred_terrain_tags.duplicate()
	unit.suppression_resistance = blueprint.suppression_resistance
	unit.element_kind = blueprint.resolved_element_kind()
	unit.element_count = blueprint.resolved_element_count()
	unit.health_per_element = blueprint.resolved_health_per_element()
	unit.armor_profile = blueprint.armor_profile.duplicate(true)
	unit.weapon_loadout = _build_runtime_weapon_loadout(blueprint.weapon_loadout)
	unit.squad_id = squad_id_value
	unit.position = position_value
	unit.move_speed = blueprint.move_speed
	unit.vision_range = blueprint.vision_range
	unit.health_max = blueprint.resolved_max_health()
	unit.health = unit.health_max
	unit.selection_radius = blueprint.selection_radius
	unit.target_position = position_value
	unit.effective_vision_range = blueprint.vision_range
	unit.attack_range = blueprint.attack_range
	unit.ammo = blueprint.starting_ammo
	unit.refresh_combat_stats()
	return unit


func is_alive() -> bool:
	return health > 0.0


func enqueue_command(command: CommandSpec) -> void:
	command_queue.append(command)


func clear_completed_command() -> void:
	active_command = null
	target_unit_id = ""
	current_task = "Idle"
	current_weapon_id = ""
	current_weapon_name = ""
	path_cells.clear()
	path_progress_index = 0
	path_goal_cell = Vector2i(-1, -1)
	path_reason = ""
	path_summary.clear()
	last_path_replan_reason = ""


func sort_command_queue() -> void:
	command_queue.sort_custom(func(a: CommandSpec, b: CommandSpec) -> bool:
		return a.priority > b.priority
	)


func to_summary_dict() -> Dictionary:
	return {
		"blueprint_id": blueprint_id,
		"unit_id": unit_id,
		"display_name": display_name,
		"team_id": team_id,
		"role": role,
		"mobility_class": mobility_class,
		"element_kind": element_kind,
		"element_count": element_count,
		"health_per_element": health_per_element,
		"suppression_resistance": suppression_resistance,
		"armor_profile": armor_profile.duplicate(true),
		"occupancy_state": occupancy_state,
		"occupancy_transition_ticks": occupancy_transition_ticks,
		"position": position,
		"health": health,
		"suppression": suppression,
		"morale": morale,
		"ammo": ammo,
		"current_task": current_task,
		"visible_enemy_ids": visible_enemy_ids.duplicate(),
		"effective_vision_range": effective_vision_range,
		"observer_visibility_modifier": observer_visibility_modifier,
		"current_ground_type": current_ground_type,
		"current_feature_type": current_feature_type,
		"current_cover": current_cover,
		"last_visibility_reason": last_visibility_reason,
		"last_visibility_detail": last_visibility_detail.duplicate(true),
		"path_reason": path_reason,
		"path_summary": path_summary.duplicate(true),
		"current_weapon_id": current_weapon_id,
		"current_weapon_name": current_weapon_name,
		"weapon_summary": weapon_summary(),
	}


func refresh_combat_stats() -> void:
	var total_ammo := 0
	var max_range := 0.0
	for mount_value in weapon_loadout:
		var mount: Dictionary = mount_value
		if not mount.has("current_ammo"):
			mount["current_ammo"] = int(mount.get("ammo_pool", 0))
		total_ammo += int(mount.get("current_ammo", 0))
		max_range = maxf(max_range, float(mount.get("effective_range", 0.0)))
	attack_range = max_range if max_range > 0.0 else attack_range
	ammo = total_ammo


func weapon_summary() -> Array[Dictionary]:
	var summary: Array[Dictionary] = []
	for mount_value in weapon_loadout:
		var mount: Dictionary = mount_value
		summary.append({
			"weapon_id": str(mount.get("weapon_id", "")),
			"display_name": str(mount.get("display_name", mount.get("weapon_id", ""))),
			"mount_role": str(mount.get("mount_role", "primary")),
			"priority": int(mount.get("priority", 0)),
			"current_ammo": int(mount.get("current_ammo", 0)),
			"effective_range": float(mount.get("effective_range", 0.0)),
			"damage": float(mount.get("damage", 0.0)),
			"suppression_damage": float(mount.get("suppression_damage", 0.0)),
			"penetration_mm": float(mount.get("penetration_mm", 0.0)),
			"reload_time_sec": float(mount.get("reload_time_sec", 0.0)),
		})
	return summary


static func _build_runtime_weapon_loadout(source: Array[Dictionary]) -> Array[Dictionary]:
	var runtime_loadout: Array[Dictionary] = []
	for entry_value in source:
		var entry: Dictionary = entry_value.duplicate(true)
		entry["current_ammo"] = int(entry.get("ammo_pool", 0))
		runtime_loadout.append(entry)
	return runtime_loadout
