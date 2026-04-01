class_name EpisodeResult
extends RefCounted

var episode_id: String = ""
var episode_display_name: String = ""
var scenario_id: String = ""
var seed: int = 42
var agent_id: String = "unknown_agent"
var track_type: String = "command"
var outcome: String = "unknown"
var score_total: float = 0.0
var score_breakdown: Dictionary = {}
var sim_time: float = 0.0
var tick_count: int = 0
var time_limit_ticks: int = 0
var task_tags: PackedStringArray = PackedStringArray()
var unit_losses: Dictionary = {}
var objective_status: Dictionary = {}
var command_count: int = 0
var decision_count: int = 0
var event_count: int = 0
var victory_condition_results: Array[Dictionary] = []
var event_log_ref: String = ""
var replay_ref: String = ""
var decision_trace_ref: String = ""
var observation_trace_ref: String = ""
var bundle_dir: String = ""


func to_dict() -> Dictionary:
	return {
		"episode_id": episode_id,
		"episode_display_name": episode_display_name,
		"scenario_id": scenario_id,
		"seed": seed,
		"agent_id": agent_id,
		"track_type": track_type,
		"outcome": outcome,
		"score_total": score_total,
		"score_breakdown": score_breakdown.duplicate(true),
		"sim_time": sim_time,
		"tick_count": tick_count,
		"time_limit_ticks": time_limit_ticks,
		"task_tags": task_tags.duplicate(),
		"unit_losses": unit_losses.duplicate(true),
		"objective_status": objective_status.duplicate(true),
		"command_count": command_count,
		"decision_count": decision_count,
		"event_count": event_count,
		"victory_condition_results": victory_condition_results.duplicate(true),
		"event_log_ref": event_log_ref,
		"replay_ref": replay_ref,
		"decision_trace_ref": decision_trace_ref,
		"observation_trace_ref": observation_trace_ref,
		"bundle_dir": bundle_dir,
	}
