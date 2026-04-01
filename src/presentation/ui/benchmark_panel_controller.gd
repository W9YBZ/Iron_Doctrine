class_name BenchmarkPanelController
extends PanelContainer

const DebugTextFormatter = preload("res://src/presentation/ui/debug_text_formatter.gd")
const SCORE_KEYS := [
	"mission_success",
	"objective_control",
	"friendly_survival",
	"enemy_neutralization",
	"time_efficiency",
	"command_discipline",
	"doctrine_stability",
]

@onready var _title_label: Label = $Margin/VBox/TitleLabel
@onready var _episode_label: Label = $Margin/VBox/EpisodeLabel
@onready var _episode_picker: OptionButton = $Margin/VBox/PickerRow/EpisodePicker
@onready var _load_button: Button = $Margin/VBox/PickerRow/LoadButton
@onready var _command_button: Button = $Margin/VBox/ActionRow/CommandBaselineButton
@onready var _doctrine_button: Button = $Margin/VBox/ActionRow/DoctrineBaselineButton
@onready var _evaluate_button: Button = $Margin/VBox/ActionRow/EvaluateButton
@onready var _export_button: Button = $Margin/VBox/BundleRow/ExportButton
@onready var _load_latest_button: Button = $Margin/VBox/BundleRow/LoadLatestButton
@onready var _result_label: RichTextLabel = $Margin/VBox/ResultLabel

var _game_session = null
var _catalog: Array[Dictionary] = []


func _ready() -> void:
	var bootstrap := get_node_or_null("/root/Bootstrap")
	if bootstrap != null:
		_game_session = bootstrap.get_game_session()
	_load_button.pressed.connect(_on_load_pressed)
	_command_button.pressed.connect(_on_command_baseline_pressed)
	_doctrine_button.pressed.connect(_on_doctrine_baseline_pressed)
	_evaluate_button.pressed.connect(_on_evaluate_pressed)
	_export_button.pressed.connect(_on_export_pressed)
	_load_latest_button.pressed.connect(_on_load_latest_pressed)
	_refresh_catalog()
	set_process(true)


func _process(_delta: float) -> void:
	if _game_session == null:
		return
	_refresh_catalog_if_needed()
	_title_label.text = "Benchmark Runner"
	_episode_label.text = _episode_summary_text()
	_result_label.text = _result_summary_text()


func _refresh_catalog() -> void:
	if _game_session == null:
		return
	_catalog = _game_session.get_episode_catalog()
	var selected_path := ""
	if _episode_picker.item_count > 0:
		selected_path = str(_episode_picker.get_item_metadata(_episode_picker.selected))
	_episode_picker.clear()
	for entry in _catalog:
		var label := "[T%s] %s" % [entry.get("curriculum_tier", 1), entry.get("display_name", entry.get("episode_id", "episode"))]
		if bool(entry.get("showcase", false)):
			label += " [showcase]"
		_episode_picker.add_item(label)
		_episode_picker.set_item_metadata(_episode_picker.item_count - 1, str(entry.get("path", "")))
	if _episode_picker.item_count == 0:
		return
	for index in range(_episode_picker.item_count):
		if str(_episode_picker.get_item_metadata(index)) == selected_path:
			_episode_picker.select(index)
			return
	_episode_picker.select(0)


func _refresh_catalog_if_needed() -> void:
	var latest_catalog: Array[Dictionary] = []
	if _game_session != null:
		latest_catalog = _game_session.get_episode_catalog()
	if latest_catalog.size() != _catalog.size():
		_refresh_catalog()


func _episode_summary_text() -> String:
	if _game_session == null:
		return "Episode: unavailable"
	var episode = _game_session.get_current_episode()
	if episode == null:
		return "Episode: none loaded\nUse the picker below to load a benchmark episode."
	return "Episode: %s\nTier %s | Tags: %s | Time limit: %s ticks | Control: %s\nWeights: %s" % [
		episode.display_name,
		episode.curriculum_tier,
		", ".join(episode.task_tags),
		episode.time_limit_ticks,
		episode.allowed_control_mode,
		_weight_summary_text(episode.resolved_score_weights()),
	]


func _result_summary_text() -> String:
	if _game_session == null:
		return "Benchmark result pending."
	var lines: Array[String] = []
	var last_result: Dictionary = _game_session.get_last_episode_result()
	if last_result.is_empty():
		lines.append("No benchmark result yet.")
	else:
		lines.append_array(_render_result_block("Current result", last_result, _current_score_weights()))

	var command_baseline: Dictionary = _game_session.get_baseline_result("command")
	var doctrine_baseline: Dictionary = _game_session.get_baseline_result("doctrine")
	if not command_baseline.is_empty() or not doctrine_baseline.is_empty():
		lines.append("")
		lines.append("Baselines:")
		if not command_baseline.is_empty():
			lines.append("  command baseline: %.1f (%s)" % [float(command_baseline.get("score_total", 0.0)), command_baseline.get("outcome", "unknown")])
		if not doctrine_baseline.is_empty():
			lines.append("  doctrine baseline: %.1f (%s)" % [float(doctrine_baseline.get("score_total", 0.0)), doctrine_baseline.get("outcome", "unknown")])
		if not command_baseline.is_empty() and not doctrine_baseline.is_empty():
			lines.append("  delta: %.1f" % (float(command_baseline.get("score_total", 0.0)) - float(doctrine_baseline.get("score_total", 0.0))))

	var loaded_bundle: Dictionary = _game_session.get_loaded_benchmark_bundle()
	if not loaded_bundle.is_empty():
		lines.append("")
		lines.append_array(_render_result_block("Loaded bundle", loaded_bundle.get("result", {}), _bundle_score_weights(loaded_bundle)))
	return "\n".join(lines)


func _on_load_pressed() -> void:
	if _game_session == null or _episode_picker.item_count == 0:
		return
	var path := str(_episode_picker.get_item_metadata(_episode_picker.selected))
	if not path.is_empty():
		_game_session.load_episode(path)


func _on_command_baseline_pressed() -> void:
	if _game_session != null:
		_game_session.run_episode_baseline("command", "baseline_command")


func _on_doctrine_baseline_pressed() -> void:
	if _game_session != null:
		_game_session.run_episode_baseline("doctrine", "baseline_doctrine")


func _on_evaluate_pressed() -> void:
	if _game_session != null:
		_game_session.evaluate_current_episode("manual_user", "command")


func _on_export_pressed() -> void:
	if _game_session == null:
		return
	var last_result: Dictionary = _game_session.get_last_episode_result()
	var agent_id := str(last_result.get("agent_id", "manual_user"))
	var track_type := str(last_result.get("track_type", "command"))
	_game_session.export_current_result_bundle("", agent_id, track_type)


func _on_load_latest_pressed() -> void:
	if _game_session != null:
		_game_session.load_latest_result_bundle()


func _render_result_block(title: String, result: Dictionary, score_weights: Dictionary) -> Array[String]:
	var lines: Array[String] = []
	if result.is_empty():
		return lines
	lines.append("%s:" % title)
	lines.append("  %s | score %.1f | %s | %s" % [
		result.get("outcome", "unknown"),
		float(result.get("score_total", 0.0)),
		result.get("track_type", "command"),
		result.get("agent_id", "agent"),
	])
	for line in DebugTextFormatter.benchmark_score_explanation_lines(result, score_weights):
		lines.append("  %s" % line)

	var condition_results: Array = result.get("victory_condition_results", [])
	if not condition_results.is_empty():
		lines.append("  Victory conditions:")
		for condition_result_value in condition_results:
			var condition_result: Dictionary = condition_result_value
			lines.append("    %s" % DebugTextFormatter.benchmark_condition_summary(condition_result))

	var objective_status: Dictionary = result.get("objective_status", {})
	if not objective_status.is_empty():
		lines.append("  Objectives:")
		for objective_line in DebugTextFormatter.benchmark_objective_summary_lines(objective_status):
			lines.append("    %s" % objective_line)

	var unit_losses: Dictionary = result.get("unit_losses", {})
	if not unit_losses.is_empty():
		lines.append("  Losses: %s" % DebugTextFormatter.benchmark_loss_summary_text(unit_losses))
	return lines


func _current_score_weights() -> Dictionary:
	if _game_session == null:
		return {}
	var episode = _game_session.get_current_episode()
	return episode.resolved_score_weights() if episode != null else {}


func _bundle_score_weights(loaded_bundle: Dictionary) -> Dictionary:
	var episode_spec: Dictionary = loaded_bundle.get("episode_spec", {})
	return (episode_spec.get("score_weights", {}) as Dictionary).duplicate(true)


func _weight_summary_text(score_weights: Dictionary) -> String:
	if score_weights.is_empty():
		return "default linear weights"
	var parts: Array[String] = []
	for key in SCORE_KEYS:
		if not score_weights.has(key):
			continue
		parts.append("%s x%.1f" % [
			DebugTextFormatter.benchmark_metric_label(key),
			float(score_weights.get(key, 0.0)),
		])
	return ", ".join(parts)
