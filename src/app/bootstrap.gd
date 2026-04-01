extends Node

const ServiceLocator = preload("res://src/app/service_locator.gd")
const GameSession = preload("res://src/app/game_session.gd")
const LocalCommandBridge = preload("res://src/infra/api/local_command_bridge.gd")
const LocalObservationBridge = preload("res://src/infra/api/local_observation_bridge.gd")

signal bootstrapped

var _services := ServiceLocator.new()
var _game_session := GameSession.new()


func _ready() -> void:
	_services.register_service(&"game_session", _game_session)
	_services.register_service(&"command_bridge", LocalCommandBridge.new(_game_session))
	_services.register_service(&"observation_bridge", LocalObservationBridge.new(_game_session))
	_game_session.load_default_scenario()
	set_process(true)
	bootstrapped.emit()


func _process(delta: float) -> void:
	_game_session.step(delta)


func get_game_session() -> GameSession:
	return _game_session


func get_service(key: StringName, default_value: Variant = null) -> Variant:
	return _services.get_service(key, default_value)
