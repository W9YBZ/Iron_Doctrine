class_name EpisodeDatabase
extends RefCounted

const EpisodeSpec = preload("res://src/sim/data/episode_spec.gd")

const DEFAULT_EPISODE_DIR := "res://data/episodes"


func list_episode_paths() -> Array[String]:
	var paths: Array[String] = []
	var dir := DirAccess.open(DEFAULT_EPISODE_DIR)
	if dir == null:
		return paths

	dir.list_dir_begin()
	var entry := dir.get_next()
	while not entry.is_empty():
		if not dir.current_is_dir() and entry.ends_with(".tres"):
			paths.append(DEFAULT_EPISODE_DIR.path_join(entry))
		entry = dir.get_next()
	dir.list_dir_end()
	paths.sort()
	return paths


func list_episode_summaries() -> Array[Dictionary]:
	var summaries: Array[Dictionary] = []
	for episode_path in list_episode_paths():
		var spec := load_episode(episode_path)
		if spec == null:
			continue
		summaries.append({
			"episode_id": spec.episode_id,
			"display_name": spec.display_name,
			"path": episode_path,
			"curriculum_tier": spec.curriculum_tier,
			"showcase": spec.showcase,
			"scenario_path": spec.scenario_path,
			"time_limit_ticks": spec.time_limit_ticks,
			"task_tags": spec.task_tags.duplicate(),
			"allowed_control_mode": spec.allowed_control_mode,
		})
	return summaries


func load_episode(path_or_id: String) -> EpisodeSpec:
	var resolved_path := _resolve_episode_path(path_or_id)
	if resolved_path.is_empty() or not ResourceLoader.exists(resolved_path):
		return null
	var resource := load(resolved_path) as EpisodeSpec
	if resource == null:
		return null
	return resource.duplicate(true) as EpisodeSpec


func _resolve_episode_path(path_or_id: String) -> String:
	if path_or_id.begins_with("res://") or path_or_id.begins_with("/"):
		return path_or_id
	if path_or_id.is_empty():
		return ""
	var candidate := DEFAULT_EPISODE_DIR.path_join("%s.tres" % path_or_id)
	if ResourceLoader.exists(candidate):
		return candidate
	return ""
