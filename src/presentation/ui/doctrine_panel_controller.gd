class_name DoctrinePanelController
extends PanelContainer

const DebugTextFormatter = preload("res://src/presentation/ui/debug_text_formatter.gd")

@onready var _title_label: Label = $Margin/VBox/TitleLabel
@onready var _detail_label: Label = $Margin/VBox/DetailLabel

var _game_session = null


func _ready() -> void:
	var bootstrap := get_node_or_null("/root/Bootstrap")
	if bootstrap != null:
		_game_session = bootstrap.get_game_session()
	set_process(true)


func _process(_delta: float) -> void:
	if _game_session == null:
		return

	var unit = _game_session.get_selected_unit()
	if unit == null:
		_title_label.text = "Doctrine"
		_detail_label.text = "No unit selected."
		return

	var doctrine_name = unit.doctrine.display_name if unit.doctrine != null else "None"
	var recent_decisions = _game_session.get_recent_decisions(1)
	var decision_text := "No recent doctrine decision."
	if not recent_decisions.is_empty():
		var decision: Dictionary = recent_decisions[0]
		if decision.get("unit_id", "") == unit.unit_id:
			decision_text = "Last rule: %s\nCommand: %s" % [
				decision.get("rule_id", "unknown"),
				decision.get("command", {}).get("command_type", "hold"),
			]

	_title_label.text = "Doctrine: %s" % doctrine_name
	_detail_label.text = "Current task: %s\nManual control: %s\nOccupancy: %s\nVision reason: %s\nPath reason: %s\n%s" % [
		unit.current_task,
		"yes" if unit.manual_control else "no",
		unit.occupancy_state,
		DebugTextFormatter.visibility_summary_text(unit.last_visibility_detail),
		DebugTextFormatter.path_summary_text(unit.path_summary, unit.path_reason),
		decision_text,
	]
