class_name ReplayController
extends PanelContainer

const DebugTextFormatter = preload("res://src/presentation/ui/debug_text_formatter.gd")

@onready var _title_label: Label = $Margin/VBox/TitleLabel
@onready var _summary_label: Label = $Margin/VBox/SummaryLabel
@onready var _event_label: RichTextLabel = $Margin/VBox/EventLabel

var _game_session = null


func _ready() -> void:
	var bootstrap := get_node_or_null("/root/Bootstrap")
	if bootstrap != null:
		_game_session = bootstrap.get_game_session()
	set_process(true)


func _process(_delta: float) -> void:
	if _game_session == null:
		return
	var loaded_bundle: Dictionary = _game_session.get_loaded_benchmark_bundle()
	if not loaded_bundle.is_empty():
		_render_loaded_bundle(loaded_bundle)
		return
	var state = _game_session.get_battle_state()
	var blue_contact_count := 0
	var red_contact_count := 0
	for unit in state.all_units():
		if unit.team_id == "blue":
			blue_contact_count += unit.visible_enemy_ids.size()
		else:
			red_contact_count += unit.visible_enemy_ids.size()

	_title_label.text = "Replay / Debug"
	_summary_label.text = "Replay frames: %s | Decisions: %s | Events: %s\nVisible contacts: blue %s / red %s | Last snapshot: %.1fs" % [
		state.replay_frames.size(),
		state.decision_log.size(),
		state.events.size(),
		blue_contact_count,
		red_contact_count,
		state.replay_frames[-1].sim_time if not state.replay_frames.is_empty() else 0.0,
	]

	var lines: Array[String] = ["Recent combat / command flow:"]
	for event in _game_session.get_recent_events(6):
		lines.append(DebugTextFormatter.format_event(event, state))

	lines.append("")
	lines.append("Issued commands:")
	var recent_commands = state.issued_commands.slice(maxi(state.issued_commands.size() - 4, 0), state.issued_commands.size())
	for entry in recent_commands:
		var command: Dictionary = entry.get("command", {})
		lines.append("[%.1f] %s -> %s" % [
			entry.get("time", 0.0),
			DebugTextFormatter.short_unit_name(_unit_name_for_command(state, command)),
			DebugTextFormatter.command_label(str(command.get("command_type", "none"))),
		])
	_event_label.text = "\n".join(lines)


func _render_loaded_bundle(loaded_bundle: Dictionary) -> void:
	var result: Dictionary = loaded_bundle.get("result", {})
	var replay: Array = loaded_bundle.get("replay", [])
	var events: Array = loaded_bundle.get("events", [])
	_title_label.text = "Replay / Bundle"
	_summary_label.text = "Loaded bundle: %s | %s | score %.1f\nReplay frames: %s | Events: %s" % [
		result.get("agent_id", "agent"),
		result.get("outcome", "unknown"),
		float(result.get("score_total", 0.0)),
		replay.size(),
		events.size(),
	]
	var lines: Array[String] = ["Loaded event timeline:"]
	for event_value in events.slice(maxi(events.size() - 6, 0), events.size()):
		var event: Dictionary = event_value
		lines.append(DebugTextFormatter.format_event(event, null))
	_event_label.text = "\n".join(lines)


func _unit_name_for_command(state, command: Dictionary) -> String:
	var unit_id := str(command.get("unit_id", ""))
	var unit = state.get_unit(unit_id)
	if unit == null:
		return unit_id
	return unit.display_name
