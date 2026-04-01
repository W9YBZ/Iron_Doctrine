class_name ServiceLocator
extends RefCounted

var _services: Dictionary = {}


func register_service(key: StringName, service: Variant) -> void:
	_services[key] = service


func get_service(key: StringName, default_value: Variant = null) -> Variant:
	return _services.get(key, default_value)


func has_service(key: StringName) -> bool:
	return _services.has(key)

