class_name HUDController
extends MarginContainer

const DebugTextFormatter = preload("res://src/presentation/ui/debug_text_formatter.gd")
const TerrainDatabase = preload("res://src/sim/data/terrain_database.gd")

@onready var _status_label: Label = $Panel/VBox/StatusLabel
@onready var _selection_label: Label = $Panel/VBox/SelectionLabel
@onready var _command_label: Label = $Panel/VBox/CommandLabel
@onready var _event_label: Label = $Panel/VBox/EventLabel
@onready var _help_label: Label = $Panel/VBox/HelpLabel

var _game_session = null
var _terrain_database := TerrainDatabase.new()


func _ready() -> void:
	var bootstrap := get_node_or_null("/root/Bootstrap")
	if bootstrap != null:
		_game_session = bootstrap.get_game_session()
	_help_label.text = "Left click select | Right click move | Ctrl+Right click occupy | Right click enemy attack | H hold | A attack | R withdraw | O objective | Space resume doctrine | Roads are pale tan lanes"
	set_process(true)


func _process(_delta: float) -> void:
	if _game_session == null:
		return
	var state = _game_session.get_battle_state()
	var episode = _game_session.get_current_episode()
	var last_result: Dictionary = _game_session.get_last_episode_result()
	_status_label.text = "Scenario: %s | Episode: %s | Time: %.1fs | Tick: %s" % [
		state.scenario_name,
		episode.episode_id if episode != null else "sandbox",
		state.sim_time,
		state.tick_count,
	]
	if not last_result.is_empty():
		_status_label.text += "\nScore: %.1f | Outcome: %s | Track: %s" % [
			float(last_result.get("score_total", 0.0)),
			last_result.get("outcome", "unknown"),
			last_result.get("track_type", "command"),
		]
	var selected_unit = _game_session.get_selected_unit()
	if selected_unit == null:
		_selection_label.text = "Selection: none"
		_command_label.text = "Command: no unit selected"
	else:
		var active_command := "IDLE"
		if selected_unit.active_command != null:
			active_command = DebugTextFormatter.command_label(selected_unit.active_command.command_type)
		_selection_label.text = "Selection: %s | Task: %s | Comp: %s | HP: %.0f | Ammo: %s | Supp: %.0f | Contacts: %s\nPosture: %s | Terrain: %s / %s | Armor: %s | Weapon: %s" % [
			DebugTextFormatter.short_unit_name(selected_unit.display_name),
			selected_unit.current_task,
			DebugTextFormatter.composition_summary_text(selected_unit.element_kind, selected_unit.element_count, selected_unit.health_per_element),
			selected_unit.health,
			selected_unit.ammo,
			selected_unit.suppression,
			selected_unit.visible_enemy_ids.size(),
			selected_unit.occupancy_state,
			selected_unit.current_ground_type,
			selected_unit.current_feature_type,
			DebugTextFormatter.armor_summary_text(selected_unit.armor_profile),
			selected_unit.current_weapon_name if not selected_unit.current_weapon_name.is_empty() else "standby",
		]
		_command_label.text = "Command: %s | Mode: %s | Queue: %s\nRoute: %s\nSight: %s" % [
			active_command,
			"manual" if selected_unit.manual_control else "doctrine",
			selected_unit.command_queue.size(),
			_command_context_summary(selected_unit, state),
			_visibility_context_summary(selected_unit),
		]

	var recent_events = _game_session.get_recent_events(8)
	var chosen_event: Dictionary = {}
	for event in recent_events:
		if DebugTextFormatter.is_highlight_event(str(event.get("type", ""))):
			chosen_event = event
	if chosen_event.is_empty() and not recent_events.is_empty():
		chosen_event = recent_events[recent_events.size() - 1]
	if chosen_event.is_empty():
		_event_label.text = "Recent: no events yet"
	else:
		_event_label.text = "Recent: %s" % DebugTextFormatter.format_event(chosen_event, state)


func _command_context_summary(unit, state) -> String:
	var summaries: Array[String] = []
	if unit.active_command != null and unit.active_command.command_type == "occupy":
		var target_info: Dictionary = _terrain_database.describe_position_context(state, unit.target_position)
		if bool(target_info.get("is_garrisonable", false)) and unit.can_garrison:
			summaries.append("building entry target")
		elif bool(target_info.get("has_road", false)):
			summaries.append("objective sits on road")
	if not unit.path_reason.is_empty():
		summaries.append(DebugTextFormatter.path_summary_text(unit.path_summary, unit.path_reason))
	elif unit.manual_control:
		summaries.append("awaiting manual route")
	else:
		summaries.append("no active route")
	return " | ".join(summaries)


func _visibility_context_summary(unit) -> String:
	if not unit.visible_enemy_ids.is_empty():
		return "enemy visible"
	return DebugTextFormatter.visibility_summary_text(unit.last_visibility_detail)
