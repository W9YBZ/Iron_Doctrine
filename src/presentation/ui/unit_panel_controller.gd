class_name UnitPanelController
extends PanelContainer

const DebugTextFormatter = preload("res://src/presentation/ui/debug_text_formatter.gd")

@onready var _title_label: Label = $Margin/VBox/TitleLabel
@onready var _detail_label: Label = $Margin/VBox/DetailLabel
@onready var _hold_button: Button = $Margin/VBox/PrimaryButtons/HoldButton
@onready var _attack_button: Button = $Margin/VBox/PrimaryButtons/AttackButton
@onready var _withdraw_button: Button = $Margin/VBox/PrimaryButtons/WithdrawButton
@onready var _occupy_button: Button = $Margin/VBox/PrimaryButtons/OccupyButton
@onready var _resume_button: Button = $Margin/VBox/ResumeButton

var _game_session = null


func _ready() -> void:
	var bootstrap := get_node_or_null("/root/Bootstrap")
	if bootstrap != null:
		_game_session = bootstrap.get_game_session()
	_hold_button.pressed.connect(_on_hold_pressed)
	_attack_button.pressed.connect(_on_attack_pressed)
	_withdraw_button.pressed.connect(_on_withdraw_pressed)
	_occupy_button.pressed.connect(_on_occupy_pressed)
	_resume_button.pressed.connect(_on_resume_pressed)
	set_process(true)


func _process(_delta: float) -> void:
	if _game_session == null:
		return
	var unit = _game_session.get_selected_unit()
	if unit == null:
		_title_label.text = "Unit Inspector"
		_detail_label.text = "Select a blue unit to inspect posture, armor, and weapon loadout."
		_set_command_buttons_enabled(false)
		return

	_title_label.text = unit.display_name
	_detail_label.text = "Team: %s\nRole: %s\nMobility: %s\nComposition: %s\nTask: %s\nManual control: %s\nOccupancy: %s\nTerrain: %s / %s\nHealth: %.0f / %.0f\nSuppression: %.1f\nMorale: %.1f\nVisible contacts: %s\nVision: %.0f -> %.0f\nArmor: %s\nCurrent weapon: %s\nSight note: %s\nPath: %s\nWeapons:\n%s" % [
		unit.team_id,
		unit.role,
		unit.mobility_class,
		DebugTextFormatter.composition_summary_text(unit.element_kind, unit.element_count, unit.health_per_element),
		unit.current_task,
		"yes" if unit.manual_control else "no",
		unit.occupancy_state,
		unit.current_ground_type,
		unit.current_feature_type,
		unit.health,
		unit.health_max,
		unit.suppression,
		unit.morale,
		unit.visible_enemy_ids.size(),
		unit.vision_range,
		unit.effective_vision_range,
		DebugTextFormatter.armor_summary_text(unit.armor_profile),
		unit.current_weapon_name if not unit.current_weapon_name.is_empty() else "not firing",
		DebugTextFormatter.visibility_summary_text(unit.last_visibility_detail),
		DebugTextFormatter.path_summary_text(unit.path_summary, unit.path_reason),
		DebugTextFormatter.weapon_list_text(unit.weapon_summary()),
	]
	_set_command_buttons_enabled(unit.team_id == "blue" and unit.is_alive())


func _set_command_buttons_enabled(enabled: bool) -> void:
	_hold_button.disabled = not enabled
	_attack_button.disabled = not enabled
	_withdraw_button.disabled = not enabled
	_occupy_button.disabled = not enabled
	_resume_button.disabled = not enabled


func _selected_blue_unit() -> Variant:
	if _game_session == null:
		return null
	var unit = _game_session.get_selected_unit()
	if unit == null or unit.team_id != "blue" or not unit.is_alive():
		return null
	return unit


func _on_hold_pressed() -> void:
	var unit = _selected_blue_unit()
	if unit != null:
		_game_session.issue_hold_command(unit.unit_id)


func _on_attack_pressed() -> void:
	var unit = _selected_blue_unit()
	if unit != null:
		_game_session.issue_engage_command(unit.unit_id)


func _on_withdraw_pressed() -> void:
	var unit = _selected_blue_unit()
	if unit != null:
		_game_session.issue_withdraw_command(unit.unit_id)


func _on_occupy_pressed() -> void:
	var unit = _selected_blue_unit()
	if unit != null:
		_game_session.issue_occupy_nearest_objective(unit.unit_id)


func _on_resume_pressed() -> void:
	var unit = _selected_blue_unit()
	if unit != null:
		_game_session.release_manual_control(unit.unit_id)
