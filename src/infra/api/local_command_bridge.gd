class_name LocalCommandBridge
extends RefCounted

const GameSession = preload("res://src/app/game_session.gd")
const CommandSpec = preload("res://src/sim/model/command_spec.gd")

var _game_session: GameSession


func _init(game_session: GameSession) -> void:
	_game_session = game_session


func issue_command(unit_id: String, command_type: String, target_position: Vector2 = Vector2.ZERO, target_unit_id: String = "", priority: int = 50, issuer: String = "api") -> bool:
	var unit = _game_session.get_battle_state().get_unit(unit_id)
	if unit == null:
		return false

	match command_type:
		"move":
			_game_session.issue_move_command(unit_id, target_position, priority, issuer)
			return true
		"hold":
			_game_session.issue_hold_command(unit_id, priority, issuer)
			return true
		"withdraw":
			if target_position != Vector2.ZERO:
				var command := CommandSpec.withdraw(unit_id, target_position, priority, issuer)
				_game_session.issue_command(command)
				return true
			return _game_session.issue_withdraw_command(unit_id, priority, issuer)
		"occupy":
			if target_position != Vector2.ZERO:
				_game_session.issue_occupy_command(unit_id, target_position, priority, issuer)
				return true
			return _game_session.issue_occupy_nearest_objective(unit_id, priority, issuer)
		"engage":
			return _game_session.issue_engage_command(unit_id, target_unit_id, priority, issuer)

	var command := CommandSpec.new()
	command.unit_id = unit_id
	command.command_type = command_type
	command.target_position = target_position
	command.target_unit_id = target_unit_id
	command.priority = priority
	command.issuer = issuer
	_game_session.issue_command(command)
	return true


func set_doctrine(unit_id: String, doctrine_path: String) -> bool:
	return _game_session.set_doctrine(unit_id, doctrine_path)


func set_doctrine_variant(unit_id: String, variant: Dictionary) -> bool:
	return _game_session.set_doctrine_variant(unit_id, variant)


func release_manual_control(unit_id: String) -> bool:
	return _game_session.release_manual_control(unit_id)


func step_ticks(tick_count: int) -> void:
	_game_session.step_ticks(maxi(tick_count, 0))


func issue_command_request(request: Dictionary) -> Dictionary:
	var target_position := _dict_to_vector2(request.get("target_position", {}))
	var success := issue_command(
		str(request.get("unit_id", "")),
		str(request.get("command_type", "")),
		target_position,
		str(request.get("target_unit_id", "")),
		int(request.get("priority", 50)),
		str(request.get("issuer", "api"))
	)
	return {
		"ok": success,
		"unit_id": str(request.get("unit_id", "")),
		"command_type": str(request.get("command_type", "")),
	}


func _dict_to_vector2(value: Variant) -> Vector2:
	if value is Dictionary:
		return Vector2(float(value.get("x", 0.0)), float(value.get("y", 0.0)))
	if value is Array and value.size() >= 2:
		return Vector2(float(value[0]), float(value[1]))
	return Vector2.ZERO
