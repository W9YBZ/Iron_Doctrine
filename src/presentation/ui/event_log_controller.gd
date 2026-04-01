class_name EventLogController
extends PanelContainer

const DebugTextFormatter = preload("res://src/presentation/ui/debug_text_formatter.gd")

@onready var _title_label: Label = $Margin/VBox/TitleLabel
@onready var _log_label: RichTextLabel = $Margin/VBox/LogLabel

var _game_session = null


func _ready() -> void:
	var bootstrap := get_node_or_null("/root/Bootstrap")
	if bootstrap != null:
		_game_session = bootstrap.get_game_session()
	set_process(true)


func _process(_delta: float) -> void:
	if _game_session == null:
		return
	_title_label.text = "Recent Events"
	var lines: Array[String] = []
	var state = _game_session.get_battle_state()
	for event in _game_session.get_recent_events(12):
		lines.append(DebugTextFormatter.format_event(event, state))
	_log_label.text = "\n".join(lines)
