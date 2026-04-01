extends "res://tests/test_case.gd"

const UnitDatabase = preload("res://src/sim/data/unit_database.gd")
const WeaponDatabase = preload("res://src/sim/data/weapon_database.gd")

const BLUEPRINT_IDS := [
	"infantry_squad",
	"at_team",
	"tank_section",
	"light_armor",
	"scout_car",
]

const EXPECTED_COMPOSITION := {
	"infantry_squad": {"element_kind": "personnel", "element_count": 9, "health_per_element": 12.0},
	"at_team": {"element_kind": "personnel", "element_count": 6, "health_per_element": 12.0},
	"tank_section": {"element_kind": "vehicle", "element_count": 1, "health_per_element": 180.0},
	"light_armor": {"element_kind": "vehicle", "element_count": 1, "health_per_element": 130.0},
	"scout_car": {"element_kind": "vehicle", "element_count": 1, "health_per_element": 95.0},
}


func run() -> void:
	var unit_database := UnitDatabase.new()
	var weapon_database := WeaponDatabase.new()

	for blueprint_id in BLUEPRINT_IDS:
		var blueprint = unit_database.load_blueprint(blueprint_id)
		var expected_composition: Dictionary = EXPECTED_COMPOSITION.get(blueprint_id, {})
		expect_eq(blueprint.blueprint_id, blueprint_id, "unit database should load the requested blueprint id")
		expect_true(not blueprint.weapon_loadout.is_empty(), "%s should expose at least one mounted weapon" % blueprint_id)
		expect_eq(blueprint.resolved_element_kind(), expected_composition.get("element_kind", ""), "%s should expose the expected element kind" % blueprint_id)
		expect_eq(blueprint.resolved_element_count(), expected_composition.get("element_count", 0), "%s should expose the expected element count" % blueprint_id)
		expect_near(blueprint.resolved_health_per_element(), float(expected_composition.get("health_per_element", 0.0)), 0.001, "%s should expose the expected health per element" % blueprint_id)
		expect_near(blueprint.max_health, blueprint.resolved_max_health(), 0.001, "%s should derive total health from composition" % blueprint_id)

		var ammo_total := 0
		for mount_value in blueprint.weapon_loadout:
			var mount: Dictionary = mount_value
			var weapon_id := str(mount.get("weapon_id", ""))
			var weapon = weapon_database.load_weapon(weapon_id)
			ammo_total += int(mount.get("ammo_pool", 0))

			expect_true(not weapon_id.is_empty(), "%s mount entries should define a weapon id" % blueprint_id)
			expect_eq(weapon.weapon_id, weapon_id, "%s should resolve each weapon id through the weapon database" % blueprint_id)
			expect_true(not str(mount.get("display_name", "")).is_empty(), "%s mounts should be hydrated with display names" % blueprint_id)
			expect_true(float(mount.get("effective_range", 0.0)) > 0.0, "%s mounts should expose effective range" % blueprint_id)
			expect_true(int(mount.get("ammo_per_shot", 0)) >= 1, "%s mounts should define ammo per shot" % blueprint_id)
			expect_true(float(mount.get("reload_time_sec", 0.0)) > 0.0, "%s mounts should define reload time" % blueprint_id)

		expect_eq(blueprint.starting_ammo, ammo_total, "%s should derive starting ammo from its weapon loadout" % blueprint_id)
		expect_true(blueprint.attack_range > 0.0, "%s should derive an attack envelope from its weapon loadout" % blueprint_id)
