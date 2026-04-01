extends SceneTree

const GameSession = preload("res://src/app/game_session.gd")
const LocalCommandBridge = preload("res://src/infra/api/local_command_bridge.gd")
const LocalObservationBridge = preload("res://src/infra/api/local_observation_bridge.gd")

const DEFAULT_SCENARIO_PATH := "res://data/scenarios/village_assault_01.tres"


func _init() -> void:
	var args := _parse_args(OS.get_cmdline_user_args())
	var request_file := str(args.get("request_file", ""))
	var response_file := str(args.get("response_file", ""))
	if request_file.is_empty() or response_file.is_empty():
		_write_response(response_file, {"ok": false, "error": "missing request_file or response_file"})
		quit(1)
		return

	var request_text := FileAccess.get_file_as_string(request_file)
	if request_text.is_empty():
		_write_response(response_file, {"ok": false, "error": "request file is empty"})
		quit(1)
		return

	var request = JSON.parse_string(request_text)
	if request == null or not (request is Dictionary):
		_write_response(response_file, {"ok": false, "error": "request file did not contain a JSON object"})
		quit(1)
		return

	var session := GameSession.new()
	var episode_path := str(request.get("episode_path", request.get("episode_id", "")))
	var seed_override := int(request.get("seed_override", -1))
	if not episode_path.is_empty():
		if not session.load_episode(episode_path, seed_override):
			_write_response(response_file, {"ok": false, "error": "failed to load episode: %s" % episode_path})
			quit(1)
			return
	else:
		var scenario_path := str(request.get("scenario_path", DEFAULT_SCENARIO_PATH))
		session.load_scenario(scenario_path)
	var command_bridge := LocalCommandBridge.new(session)
	var observation_bridge := LocalObservationBridge.new(session)

	for operation in request.get("operations", []):
		var operation_result := _apply_operation(operation, session)
		if not bool(operation_result.get("ok", false)):
			_write_response(response_file, operation_result)
			quit(1)
			return

	var response := _handle_request(request.get("request", {}), session, command_bridge, observation_bridge)
	_write_response(response_file, response)
	quit(0 if bool(response.get("ok", false)) else 1)


func _apply_operation(operation: Variant, session: GameSession) -> Dictionary:
	if not (operation is Dictionary):
		return {"ok": false, "error": "operation must be a dictionary"}
	return session.apply_operation(operation)


func _handle_request(request: Variant, session: GameSession, command_bridge: LocalCommandBridge, observation_bridge: LocalObservationBridge) -> Dictionary:
	if not (request is Dictionary):
		return {"ok": false, "error": "request must be a dictionary"}

	var request_type := str(request.get("op", ""))
	match request_type:
		"get_observation":
			return {"ok": true, "result": observation_bridge.get_observation(str(request.get("team_id", "blue")))}
		"get_recent_events":
			return {"ok": true, "result": observation_bridge.get_recent_events(int(request.get("limit", 10)))}
		"get_recent_decisions":
			return {"ok": true, "result": observation_bridge.get_recent_decisions(int(request.get("limit", 10)))}
		"get_replay":
			return {"ok": true, "result": observation_bridge.get_replay()}
		"get_episode_catalog":
			return {"ok": true, "result": session.get_episode_catalog()}
		"get_current_episode":
			var episode = session.get_current_episode()
			return {"ok": true, "result": episode.to_dict() if episode != null else {}}
		"issue_command":
			return command_bridge.issue_command_request(request)
		"set_doctrine":
			return {
				"ok": command_bridge.set_doctrine(
					str(request.get("unit_id", "")),
					str(request.get("doctrine_path", ""))
				),
			}
		"set_doctrine_variant":
			return {
				"ok": command_bridge.set_doctrine_variant(
					str(request.get("unit_id", "")),
					request.get("variant", {})
				),
			}
		"release_manual_control":
			return {"ok": command_bridge.release_manual_control(str(request.get("unit_id", "")))}
		"debug_set_unit_position":
			return session.apply_operation(request)
		"evaluate_episode":
			return {
				"ok": true,
				"result": session.evaluate_current_episode(
					str(request.get("agent_id", "api_agent")),
					str(request.get("track_type", "command"))
				),
			}
		"export_result_bundle":
			return {
				"ok": true,
				"result": session.export_current_result_bundle(
					str(request.get("output_dir", "")),
					str(request.get("agent_id", "api_agent")),
					str(request.get("track_type", "command"))
				),
			}
		"load_latest_result_bundle":
			return {"ok": true, "result": session.load_latest_result_bundle()}
		"run_baseline":
			return {
				"ok": true,
				"result": session.run_episode_baseline(
					str(request.get("track_type", "command")),
					str(request.get("agent_id", "baseline"))
				),
			}
		"get_state_summary":
			return {"ok": true, "result": _build_state_summary(session)}
		_:
			return {"ok": false, "error": "unsupported request: %s" % request_type}


func _build_state_summary(session: GameSession) -> Dictionary:
	var state = session.get_battle_state()
	var summary := {
		"scenario_id": state.scenario_id,
		"sim_time": state.sim_time,
		"tick_count": state.tick_count,
		"events": state.events.size(),
		"decisions": state.decision_log.size(),
		"current_episode": session.get_current_episode().to_dict() if session.get_current_episode() != null else {},
		"last_episode_result": session.get_last_episode_result(),
		"units": [],
	}
	for unit in state.all_units():
		summary["units"].append({
			"unit_id": unit.unit_id,
			"team_id": unit.team_id,
			"position": {"x": snappedf(unit.position.x, 0.1), "y": snappedf(unit.position.y, 0.1)},
			"health": snappedf(unit.health, 0.1),
			"current_task": unit.current_task,
			"active_command": unit.active_command.command_type if unit.active_command != null else "none",
		})
	return summary


func _parse_args(args: PackedStringArray) -> Dictionary:
	var parsed := {}
	var index := 0
	while index < args.size():
		var token := args[index]
		if token == "--request-file" and index + 1 < args.size():
			parsed["request_file"] = args[index + 1]
			index += 2
			continue
		if token == "--response-file" and index + 1 < args.size():
			parsed["response_file"] = args[index + 1]
			index += 2
			continue
		index += 1
	return parsed


func _write_response(response_file: String, payload: Dictionary) -> void:
	if response_file.is_empty():
		if payload.get("ok", false):
			print(JSON.stringify(payload))
		else:
			printerr(JSON.stringify(payload))
		return

	var file := FileAccess.open(response_file, FileAccess.WRITE)
	if file == null:
		printerr("Failed to open response path %s" % response_file)
		return
	file.store_string(JSON.stringify(payload, "\t"))
	file.close()
