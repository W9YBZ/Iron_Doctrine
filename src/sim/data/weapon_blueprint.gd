class_name WeaponBlueprint
extends Resource

@export var weapon_id: String = ""
@export var display_name: String = ""
@export var weapon_class: String = "general"
@export var effective_range: float = 260.0
@export var damage: float = 10.0
@export var suppression_damage: float = 8.0
@export var penetration_mm: float = 0.0
@export var reload_time_sec: float = 1.0
@export var aim_time_sec: float = 1.0
@export var dispersion: float = 1.0
@export var ammo_per_shot: int = 1
@export var burst_size: int = 1
@export var shell_trajectory: String = "direct"
@export var preferred_target_type: String = "general"
@export var supply_weight: float = 0.0
@export var direct_shot_range: float = 0.0
@export var magazine_size: int = 0
@export var high_alt_range: float = 0.0
@export var low_alt_range: float = 0.0
