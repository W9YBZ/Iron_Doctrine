class_name DoctrineRule
extends Resource

@export var rule_id: String = ""
@export var description: String = ""
@export var enabled: bool = true
@export var priority: int = 50
@export var condition_key: String = "always"
@export var condition_params: Dictionary = {}
@export var action_key: String = "hold_position"
@export var action_params: Dictionary = {}

