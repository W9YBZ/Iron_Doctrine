class_name SelectionController
extends RefCounted

var selected_unit_id: String = ""


func set_selected(unit_id: String) -> void:
	selected_unit_id = unit_id


func clear() -> void:
	selected_unit_id = ""


func has_selection() -> bool:
	return not selected_unit_id.is_empty()

