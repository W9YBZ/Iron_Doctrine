class_name EpisodeSpec
extends Resource

@export var episode_id: String = ""
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var curriculum_tier: int = 1
@export var showcase: bool = false
@export var scenario_path: String = ""
@export var seed: int = 42
@export var time_limit_ticks: int = 120
@export var task_tags: PackedStringArray = PackedStringArray()
@export var allowed_control_mode: String = "both"
@export var starting_doctrine_policy: Dictionary = {"mode": "scenario_defaults"}
@export var initial_unit_overrides: Dictionary = {}
@export var victory_conditions: Array[Dictionary] = []
@export var arena_victory_conditions: Array[Dictionary] = []
@export var score_weights: Dictionary = {}
@export var baseline_command_operations: Array[Dictionary] = []
@export var baseline_doctrine_assignments: Dictionary = {}
@export var briefing_lines: PackedStringArray = PackedStringArray()


func resolved_score_weights() -> Dictionary:
	var defaults := {
		"mission_success": 3.0,
		"objective_control": 2.0,
		"friendly_survival": 2.0,
		"enemy_neutralization": 2.0,
		"time_efficiency": 1.0,
		"command_discipline": 1.0,
		"doctrine_stability": 1.0,
	}
	for key in score_weights.keys():
		defaults[key] = float(score_weights[key])
	return defaults


func to_dict() -> Dictionary:
	return {
		"episode_id": episode_id,
		"display_name": display_name,
		"description": description,
		"curriculum_tier": curriculum_tier,
		"showcase": showcase,
		"scenario_path": scenario_path,
		"seed": seed,
		"time_limit_ticks": time_limit_ticks,
		"task_tags": task_tags.duplicate(),
		"allowed_control_mode": allowed_control_mode,
		"starting_doctrine_policy": starting_doctrine_policy.duplicate(true),
		"initial_unit_overrides": initial_unit_overrides.duplicate(true),
		"victory_conditions": victory_conditions.duplicate(true),
		"arena_victory_conditions": arena_victory_conditions.duplicate(true),
		"score_weights": resolved_score_weights(),
		"baseline_command_operations": baseline_command_operations.duplicate(true),
		"baseline_doctrine_assignments": baseline_doctrine_assignments.duplicate(true),
		"briefing_lines": briefing_lines.duplicate(),
	}
