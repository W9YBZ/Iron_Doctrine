class_name DoctrineVariantFactory
extends RefCounted

const DoctrineAsset = preload("res://src/sim/doctrine/doctrine_asset.gd")
const DoctrineRule = preload("res://src/sim/doctrine/doctrine_rule.gd")


static func build_variant(variant: Dictionary) -> DoctrineAsset:
	var base_path := str(variant.get("base_doctrine_path", ""))
	if base_path.is_empty() or not ResourceLoader.exists(base_path):
		return null

	var base_asset := load(base_path) as DoctrineAsset
	if base_asset == null:
		return null

	var doctrine := base_asset.duplicate(true) as DoctrineAsset
	if doctrine == null:
		return null

	var doctrine_id := str(variant.get("doctrine_id", ""))
	if not doctrine_id.is_empty():
		doctrine.doctrine_id = doctrine_id

	var display_name := str(variant.get("display_name", ""))
	if not display_name.is_empty():
		doctrine.display_name = display_name

	var description := str(variant.get("description", ""))
	if not description.is_empty():
		doctrine.description = description

	var rule_overrides: Dictionary = variant.get("rule_overrides", {})
	for rule in doctrine.rules:
		_apply_rule_override(rule, rule_overrides.get(rule.rule_id, {}))
	return doctrine


static func _apply_rule_override(rule: DoctrineRule, override_value: Variant) -> void:
	if not (override_value is Dictionary):
		return

	var override_dict: Dictionary = override_value
	if override_dict.has("enabled"):
		rule.enabled = bool(override_dict.get("enabled", rule.enabled))
	if override_dict.has("priority"):
		rule.priority = int(override_dict.get("priority", rule.priority))
	if override_dict.has("condition_key"):
		rule.condition_key = str(override_dict.get("condition_key", rule.condition_key))
	if override_dict.has("action_key"):
		rule.action_key = str(override_dict.get("action_key", rule.action_key))
	if override_dict.has("condition_params"):
		rule.condition_params = _merged_dictionary(rule.condition_params, override_dict.get("condition_params", {}))
	if override_dict.has("action_params"):
		rule.action_params = _merged_dictionary(rule.action_params, override_dict.get("action_params", {}))


static func _merged_dictionary(base_value: Variant, override_value: Variant) -> Dictionary:
	var merged: Dictionary = {}
	if base_value is Dictionary:
		merged = (base_value as Dictionary).duplicate(true)
	if override_value is Dictionary:
		for key in (override_value as Dictionary).keys():
			merged[key] = (override_value as Dictionary)[key]
	return merged
