class_name LocalObservationBridge
extends RefCounted

const GameSession = preload("res://src/app/game_session.gd")

var _game_session: GameSession


func _init(game_session: GameSession) -> void:
	_game_session = game_session


func get_observation(team_id: String) -> Dictionary:
	return _game_session.get_observation(team_id)


func get_recent_events(limit: int = 10) -> Array[Dictionary]:
	return _game_session.get_recent_events(limit)


func get_recent_decisions(limit: int = 10) -> Array[Dictionary]:
	return _game_session.get_recent_decisions(limit)


func get_replay() -> Array[Dictionary]:
	return _game_session.export_replay()
