class_name DoctrineAsset
extends Resource

const DoctrineRule = preload("res://src/sim/doctrine/doctrine_rule.gd")

@export var doctrine_id: String = ""
@export var display_name: String = ""
@export var description: String = ""
@export var default_stance: String = "cautious"
@export var fallback_mode: String = "hold"
@export var rules: Array[DoctrineRule] = []
