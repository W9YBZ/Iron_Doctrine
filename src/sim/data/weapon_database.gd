class_name WeaponDatabase
extends RefCounted

const WeaponBlueprint = preload("res://src/sim/data/weapon_blueprint.gd")

const WEAPON_PATHS := {
	"ak_74m": "res://data/weapons/ak_74m.tres",
	"gp_34": "res://data/weapons/gp_34.tres",
	"pkp": "res://data/weapons/pkp.tres",
	"svd": "res://data/weapons/svd.tres",
	"rpg_7v_pg7vl": "res://data/weapons/rpg_7v_pg7vl.tres",
	"t72_125mm_ap_mango": "res://data/weapons/t72_125mm_ap_mango.tres",
	"t72_125mm_heat": "res://data/weapons/t72_125mm_heat.tres",
	"t72_125mm_he": "res://data/weapons/t72_125mm_he.tres",
	"pkt_762": "res://data/weapons/pkt_762.tres",
	"kord_hmg": "res://data/weapons/kord_hmg.tres",
	"autocannon_30mm": "res://data/weapons/autocannon_30mm.tres",
	"coax_mg_762": "res://data/weapons/coax_mg_762.tres",
}

var _cache: Dictionary = {}


func load_weapon(weapon_id: String) -> WeaponBlueprint:
	if _cache.has(weapon_id):
		return _cache[weapon_id] as WeaponBlueprint
	var path: String = WEAPON_PATHS.get(weapon_id, "")
	if not path.is_empty() and ResourceLoader.exists(path):
		var weapon := load(path) as WeaponBlueprint
		_cache[weapon_id] = weapon
		return weapon
	var fallback := _fallback_weapon(weapon_id)
	_cache[weapon_id] = fallback
	return fallback


func _fallback_weapon(weapon_id: String) -> WeaponBlueprint:
	var weapon := WeaponBlueprint.new()
	weapon.weapon_id = weapon_id
	weapon.display_name = weapon_id.capitalize()
	return weapon
