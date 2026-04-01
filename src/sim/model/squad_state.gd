class_name SquadState
extends RefCounted

var squad_id: String = ""
var team_id: String = ""
var display_name: String = ""
var member_unit_ids: Array[String] = []
var stance: String = "cautious"
var active_doctrine_id: String = ""


func to_dict() -> Dictionary:
	return {
		"squad_id": squad_id,
		"team_id": team_id,
		"display_name": display_name,
		"member_unit_ids": member_unit_ids.duplicate(),
		"stance": stance,
		"active_doctrine_id": active_doctrine_id,
	}

