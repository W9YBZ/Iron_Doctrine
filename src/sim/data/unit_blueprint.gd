class_name UnitBlueprint
extends Resource

@export var blueprint_id: String = ""
@export var display_name: String = ""
@export var role: String = "line"
@export var mobility_class: String = "foot"
@export var can_garrison: bool = true
@export var visibility_signature: float = 1.0
@export var preferred_terrain_tags: PackedStringArray = PackedStringArray()
@export var suppression_resistance: float = 1.0
@export var element_kind: String = ""
@export var element_count: int = 0
@export var health_per_element: float = 0.0
@export var armor_profile: Dictionary = {
	"front": 0.0,
	"side": 0.0,
	"rear": 0.0,
	"top": 0.0,
}
@export var weapon_loadout: Array[Dictionary] = []
@export var max_health: float = 100.0
@export var move_speed: float = 70.0
@export var vision_range: float = 320.0
@export var attack_range: float = 280.0
@export var damage: float = 12.0
@export var suppression_damage: float = 8.0
@export var starting_ammo: int = 100
@export var selection_radius: float = 18.0


func resolved_element_count() -> int:
	return maxi(element_count, 1)


func resolved_element_kind() -> String:
	if not element_kind.is_empty():
		return element_kind
	return "vehicle" if resolved_element_count() <= 1 else "personnel"


func resolved_health_per_element() -> float:
	if health_per_element > 0.0:
		return health_per_element
	if max_health > 0.0:
		return max_health / float(resolved_element_count())
	return 100.0


func resolved_max_health() -> float:
	return float(resolved_element_count()) * resolved_health_per_element()


func sync_derived_health() -> void:
	max_health = resolved_max_health()
