class_name UnitDatabase
extends RefCounted

const UnitBlueprint = preload("res://src/sim/data/unit_blueprint.gd")
const WeaponDatabase = preload("res://src/sim/data/weapon_database.gd")

const BLUEPRINT_PATHS := {
	"infantry_squad": "res://data/units/infantry_squad.tres",
	"tank_section": "res://data/units/tank_section.tres",
	"scout_car": "res://data/units/scout_car.tres",
	"at_team": "res://data/units/at_team.tres",
	"light_armor": "res://data/units/light_armor.tres",
}

var _weapon_database := WeaponDatabase.new()


func load_blueprint(blueprint_id: String) -> UnitBlueprint:
	var path: String = BLUEPRINT_PATHS.get(blueprint_id, "")
	if not path.is_empty() and ResourceLoader.exists(path):
		var resource := load(path) as UnitBlueprint
		var blueprint := resource.duplicate(true) as UnitBlueprint
		_hydrate_weapon_loadout(blueprint)
		_finalize_blueprint(blueprint)
		return blueprint
	return _fallback_blueprint(blueprint_id)


func _fallback_blueprint(blueprint_id: String) -> UnitBlueprint:
	var blueprint := UnitBlueprint.new()
	blueprint.blueprint_id = blueprint_id
	blueprint.display_name = blueprint_id.capitalize()
	_hydrate_weapon_loadout(blueprint)
	_finalize_blueprint(blueprint)
	return blueprint


func _hydrate_weapon_loadout(blueprint: UnitBlueprint) -> void:
	var hydrated: Array[Dictionary] = []
	for entry_value in blueprint.weapon_loadout:
		var entry: Dictionary = entry_value.duplicate(true)
		var weapon_id := str(entry.get("weapon_id", ""))
		if weapon_id.is_empty():
			continue
		var weapon = _weapon_database.load_weapon(weapon_id)
		entry["display_name"] = weapon.display_name
		entry["weapon_class"] = weapon.weapon_class
		entry["effective_range"] = weapon.effective_range
		entry["damage"] = weapon.damage
		entry["suppression_damage"] = weapon.suppression_damage
		entry["penetration_mm"] = weapon.penetration_mm
		entry["reload_time_sec"] = weapon.reload_time_sec
		entry["aim_time_sec"] = weapon.aim_time_sec
		entry["dispersion"] = weapon.dispersion
		entry["ammo_per_shot"] = weapon.ammo_per_shot
		entry["burst_size"] = weapon.burst_size
		entry["shell_trajectory"] = weapon.shell_trajectory
		entry["preferred_target_type"] = weapon.preferred_target_type
		entry["supply_weight"] = weapon.supply_weight
		entry["direct_shot_range"] = weapon.direct_shot_range
		entry["magazine_size"] = weapon.magazine_size
		entry["high_alt_range"] = weapon.high_alt_range
		entry["low_alt_range"] = weapon.low_alt_range
		hydrated.append(entry)
	blueprint.weapon_loadout = hydrated
	if not hydrated.is_empty():
		var max_range := 0.0
		var total_damage := 0.0
		var total_suppression := 0.0
		var total_ammo := 0
		for mount in hydrated:
			max_range = maxf(max_range, float(mount.get("effective_range", 0.0)))
			total_damage = maxf(total_damage, float(mount.get("damage", 0.0)))
			total_suppression = maxf(total_suppression, float(mount.get("suppression_damage", 0.0)))
			total_ammo += int(mount.get("ammo_pool", 0))
		blueprint.attack_range = max_range
		blueprint.damage = total_damage
		blueprint.suppression_damage = total_suppression
		blueprint.starting_ammo = total_ammo


func _finalize_blueprint(blueprint: UnitBlueprint) -> void:
	blueprint.sync_derived_health()
