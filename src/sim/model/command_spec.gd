class_name CommandSpec
extends RefCounted

static var _next_command_id: int = 1

var command_id: String = ""
var command_type: String = "hold"
var unit_id: String = ""
var target_position: Vector2 = Vector2.ZERO
var target_unit_id: String = ""
var target_area: Rect2 = Rect2()
var priority: int = 50
var timeout: float = 0.0
var interruptible: bool = true
var required_conditions: Dictionary = {}
var fallback_action: String = ""
var issuer: String = "system"
var timestamp: float = 0.0
var metadata: Dictionary = {}


func _init() -> void:
	command_id = "cmd_%06d" % _next_command_id
	_next_command_id += 1


static func reset_id_sequence() -> void:
	_next_command_id = 1


static func move_to(unit_id: String, position: Vector2, priority: int = 50, issuer: String = "system") -> CommandSpec:
	var spec = load("res://src/sim/model/command_spec.gd").new()
	spec.command_type = "move"
	spec.unit_id = unit_id
	spec.target_position = position
	spec.priority = priority
	spec.issuer = issuer
	return spec


static func hold_position(unit_id: String, priority: int = 50, issuer: String = "system") -> CommandSpec:
	var spec = load("res://src/sim/model/command_spec.gd").new()
	spec.command_type = "hold"
	spec.unit_id = unit_id
	spec.priority = priority
	spec.issuer = issuer
	return spec


static func withdraw(unit_id: String, position: Vector2, priority: int = 90, issuer: String = "system") -> CommandSpec:
	var spec = load("res://src/sim/model/command_spec.gd").new()
	spec.command_type = "withdraw"
	spec.unit_id = unit_id
	spec.target_position = position
	spec.priority = priority
	spec.issuer = issuer
	return spec


static func engage_target(unit_id: String, target_unit_id: String, priority: int = 70, issuer: String = "system") -> CommandSpec:
	var spec = load("res://src/sim/model/command_spec.gd").new()
	spec.command_type = "engage"
	spec.unit_id = unit_id
	spec.target_unit_id = target_unit_id
	spec.priority = priority
	spec.issuer = issuer
	return spec


static func occupy_position(unit_id: String, position: Vector2, priority: int = 60, issuer: String = "system") -> CommandSpec:
	var spec = load("res://src/sim/model/command_spec.gd").new()
	spec.command_type = "occupy"
	spec.unit_id = unit_id
	spec.target_position = position
	spec.priority = priority
	spec.issuer = issuer
	return spec


func clone() -> CommandSpec:
	var copy = load("res://src/sim/model/command_spec.gd").new()
	copy.command_type = command_type
	copy.unit_id = unit_id
	copy.target_position = target_position
	copy.target_unit_id = target_unit_id
	copy.target_area = target_area
	copy.priority = priority
	copy.timeout = timeout
	copy.interruptible = interruptible
	copy.required_conditions = required_conditions.duplicate(true)
	copy.fallback_action = fallback_action
	copy.issuer = issuer
	copy.timestamp = timestamp
	copy.metadata = metadata.duplicate(true)
	return copy


func to_dict() -> Dictionary:
	return {
		"command_id": command_id,
		"command_type": command_type,
		"unit_id": unit_id,
		"target_position": target_position,
		"target_unit_id": target_unit_id,
		"priority": priority,
		"timeout": timeout,
		"interruptible": interruptible,
		"fallback_action": fallback_action,
		"issuer": issuer,
		"timestamp": timestamp,
		"metadata": metadata.duplicate(true),
	}
