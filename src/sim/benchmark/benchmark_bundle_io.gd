class_name BenchmarkBundleIO
extends RefCounted

const EpisodeSpec = preload("res://src/sim/data/episode_spec.gd")
const EpisodeResult = preload("res://src/sim/benchmark/episode_result.gd")

const DEFAULT_BUNDLE_ROOT := "user://benchmark_runs"
const PROJECT_LATEST_ROOT := "res://.logs/benchmark_runs/latest"


func export_bundle(
	episode: EpisodeSpec,
	result: EpisodeResult,
	events: Array[Dictionary],
	replay: Array[Dictionary],
	decisions: Array[Dictionary],
	observation_trace: Array = [],
	output_dir: String = ""
) -> Dictionary:
	var bundle_dir := _resolve_bundle_dir(episode, output_dir)
	_ensure_dir(bundle_dir)

	var episode_spec_path := bundle_dir.path_join("episode_spec.json")
	var result_path := bundle_dir.path_join("result.json")
	var events_path := bundle_dir.path_join("events.json")
	var replay_path := bundle_dir.path_join("replay.json")
	var decisions_path := bundle_dir.path_join("decisions.json")
	var observation_path := bundle_dir.path_join("observation_trace.json")

	_write_json(episode_spec_path, episode.to_dict())
	result.event_log_ref = "events.json"
	result.replay_ref = "replay.json"
	result.decision_trace_ref = "decisions.json"
	result.observation_trace_ref = "observation_trace.json" if not observation_trace.is_empty() else ""
	result.bundle_dir = ProjectSettings.globalize_path(bundle_dir)
	_write_json(result_path, result.to_dict())
	_write_json(events_path, {"events": events.duplicate(true)})
	_write_json(replay_path, {"replay": replay.duplicate(true)})
	_write_json(decisions_path, {"decisions": decisions.duplicate(true)})
	if not observation_trace.is_empty():
		_write_json(observation_path, {"observation_trace": observation_trace.duplicate(true)})

	var latest_dir := _latest_dir_for_episode(episode.episode_id)
	_ensure_dir(latest_dir)
	_write_json(latest_dir.path_join("episode_spec.json"), episode.to_dict())
	_write_json(latest_dir.path_join("result.json"), result.to_dict())
	_write_json(latest_dir.path_join("events.json"), {"events": events.duplicate(true)})
	_write_json(latest_dir.path_join("replay.json"), {"replay": replay.duplicate(true)})
	_write_json(latest_dir.path_join("decisions.json"), {"decisions": decisions.duplicate(true)})
	if not observation_trace.is_empty():
		_write_json(latest_dir.path_join("observation_trace.json"), {"observation_trace": observation_trace.duplicate(true)})

	return {
		"bundle_dir": ProjectSettings.globalize_path(bundle_dir),
		"episode_spec_path": ProjectSettings.globalize_path(episode_spec_path),
		"result_path": ProjectSettings.globalize_path(result_path),
		"latest_bundle_dir": ProjectSettings.globalize_path(latest_dir),
	}


func load_bundle(bundle_dir: String) -> Dictionary:
	var resolved_dir := _normalize_path(bundle_dir)
	var result := {
		"bundle_dir": ProjectSettings.globalize_path(resolved_dir),
		"episode_spec": _read_json_object(resolved_dir.path_join("episode_spec.json")),
		"result": _read_json_object(resolved_dir.path_join("result.json")),
		"events": _read_json_array_or_nested(resolved_dir.path_join("events.json"), "events"),
		"replay": _read_json_array_or_nested(resolved_dir.path_join("replay.json"), "replay"),
		"decisions": _read_json_array_or_nested(resolved_dir.path_join("decisions.json"), "decisions"),
		"observation_trace": _read_json_array_or_nested(resolved_dir.path_join("observation_trace.json"), "observation_trace"),
	}
	return result


func latest_bundle_dir_for_episode(episode_id: String) -> String:
	return ProjectSettings.globalize_path(_latest_dir_for_episode(episode_id))


func _resolve_bundle_dir(episode: EpisodeSpec, output_dir: String) -> String:
	if not output_dir.is_empty():
		return _normalize_path(output_dir)
	return "%s/%s" % [DEFAULT_BUNDLE_ROOT, episode.episode_id]


func _latest_dir_for_episode(episode_id: String) -> String:
	return "%s/%s" % [PROJECT_LATEST_ROOT, episode_id]


func _normalize_path(path: String) -> String:
	if path.begins_with("res://") or path.begins_with("user://"):
		return path
	return ProjectSettings.localize_path(path) if path.begins_with(ProjectSettings.globalize_path("res://").get_base_dir()) else path


func _ensure_dir(dir_path: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir_path))


func _write_json(path: String, payload: Variant) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("Failed to open JSON output path %s" % path)
		return
	file.store_string(JSON.stringify(payload, "\t"))
	file.close()


func _read_json_object(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


func _read_json_array_or_nested(path: String, key: String) -> Array:
	if not FileAccess.file_exists(path):
		return []
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Array:
		return parsed
	if parsed is Dictionary:
		var value: Variant = parsed.get(key, [])
		return value if value is Array else []
	return []
