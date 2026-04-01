class_name ObservationSnapshot
extends RefCounted

var team_id: String = ""
var visible_friendly_units: Array[Dictionary] = []
var visible_enemy_units: Array[Dictionary] = []
var last_known_enemy_contacts: Array[Dictionary] = []
var visibility_explanations: Array[Dictionary] = []
var terrain_summary: Array[Dictionary] = []
var objectives: Array[String] = []
var active_tasks: Array[Dictionary] = []
var available_support: Array[String] = []
var current_time: float = 0.0


func to_dict() -> Dictionary:
	return {
		"team_id": team_id,
		"visible_friendly_units": visible_friendly_units.duplicate(true),
		"visible_enemy_units": visible_enemy_units.duplicate(true),
		"last_known_enemy_contacts": last_known_enemy_contacts.duplicate(true),
		"visibility_explanations": visibility_explanations.duplicate(true),
		"terrain_summary": terrain_summary.duplicate(true),
		"objectives": objectives.duplicate(),
		"active_tasks": active_tasks.duplicate(true),
		"available_support": available_support.duplicate(),
		"current_time": current_time,
	}
