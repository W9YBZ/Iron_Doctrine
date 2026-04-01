extends "res://tests/test_case.gd"

const CombatSystem = preload("res://src/sim/systems/combat_system.gd")
const TickContext = preload("res://src/sim/core/tick_context.gd")
const TerrainDatabase = preload("res://src/sim/data/terrain_database.gd")
const UnitDatabase = preload("res://src/sim/data/unit_database.gd")
const BattleState = preload("res://src/sim/core/battle_state.gd")
const ScenarioDefinition = preload("res://src/sim/data/scenario_definition.gd")
const MapDefinition = preload("res://src/sim/data/map_definition.gd")


func run() -> void:
	_test_infantry_prefers_soft_firepower()
	_test_at_team_prefers_rpg_against_armor()
	_test_tank_swaps_shell_type_by_target()
	_test_reload_cadence_and_ammo_consumption()


func _test_infantry_prefers_soft_firepower() -> void:
	var state := _build_duel_state("infantry_squad", "infantry_squad")
	var attacker = state.get_unit("blue_test")
	var target = state.get_unit("red_test")
	_prepare_shot(attacker, target)

	_run_combat_tick(state, 0.0)

	expect_eq(attacker.current_weapon_id, "pkp", "infantry squads should prefer their support gun against soft targets in range")
	expect_true(_find_weapon_fired_event(state.events, "blue_test").get("weapon_id", "") == "pkp", "weapon_fired events should record the chosen infantry weapon")


func _test_at_team_prefers_rpg_against_armor() -> void:
	var state := _build_duel_state("at_team", "scout_car")
	var attacker = state.get_unit("blue_test")
	var target = state.get_unit("red_test")
	_prepare_shot(attacker, target)

	_run_combat_tick(state, 0.0)

	expect_eq(attacker.current_weapon_id, "rpg_7v_pg7vl", "AT teams should choose the RPG against armored targets")


func _test_tank_swaps_shell_type_by_target() -> void:
	var armor_state := _build_duel_state("tank_section", "light_armor")
	var armor_attacker = armor_state.get_unit("blue_test")
	var armor_target = armor_state.get_unit("red_test")
	_prepare_shot(armor_attacker, armor_target)

	_run_combat_tick(armor_state, 0.0)
	expect_eq(armor_attacker.current_weapon_id, "t72_125mm_ap_mango", "tank sections should prefer AP against armored targets")

	var soft_state := _build_duel_state("tank_section", "infantry_squad")
	var soft_attacker = soft_state.get_unit("blue_test")
	var soft_target = soft_state.get_unit("red_test")
	_prepare_shot(soft_attacker, soft_target)

	_run_combat_tick(soft_state, 0.0)
	expect_eq(soft_attacker.current_weapon_id, "t72_125mm_he", "tank sections should switch to HE against infantry targets")


func _test_reload_cadence_and_ammo_consumption() -> void:
	var state := _build_duel_state("infantry_squad", "infantry_squad")
	var attacker = state.get_unit("blue_test")
	var target = state.get_unit("red_test")
	_prepare_shot(attacker, target)

	var initial_ammo := _mount_ammo(attacker, "pkp")
	_run_combat_tick(state, 0.0)
	var ammo_after_first := _mount_ammo(attacker, "pkp")
	_run_combat_tick(state, 0.1)
	var ammo_after_blocked := _mount_ammo(attacker, "pkp")
	_run_combat_tick(state, 6.0)
	var ammo_after_second := _mount_ammo(attacker, "pkp")

	expect_eq(initial_ammo - ammo_after_first, 1, "a successful shot should consume ammo_per_shot from the chosen mount")
	expect_eq(ammo_after_first, ammo_after_blocked, "reload timing should block immediate follow-up shots")
	expect_eq(ammo_after_blocked - ammo_after_second, 1, "the same weapon should fire again once reload time has elapsed")
	expect_eq(_count_weapon_fired_events(state.events, "blue_test"), 2, "reload cadence should yield exactly two shots across the staged firing window")


func _build_duel_state(attacker_blueprint_id: String, target_blueprint_id: String) -> BattleState:
	var terrain_database := TerrainDatabase.new()
	var unit_database := UnitDatabase.new()
	var scenario := ScenarioDefinition.new()
	var map_definition := MapDefinition.new()
	map_definition.map_id = "weapon_test_map"
	map_definition.display_name = "Weapon Test Map"
	map_definition.map_size = Vector2i(8, 4)
	map_definition.cell_size = 64
	map_definition.ground_rows = PackedStringArray([
		"........",
		"........",
		"........",
		"........",
	])
	map_definition.feature_rows = PackedStringArray([
		"........",
		"........",
		"........",
		"........",
	])
	scenario.scenario_id = "weapon_test"
	scenario.display_name = "Weapon Test"
	scenario.map_definition = map_definition
	scenario.unit_entries = [
		{
			"unit_id": "blue_test",
			"team_id": "blue",
			"squad_id": "blue_test",
			"blueprint_id": attacker_blueprint_id,
			"position": Vector2(96, 96),
		},
		{
			"unit_id": "red_test",
			"team_id": "red",
			"squad_id": "red_test",
			"blueprint_id": target_blueprint_id,
			"position": Vector2(224, 96),
		},
	]

	var state := BattleState.new()
	state.configure_from_scenario(scenario, unit_database, terrain_database)
	return state


func _prepare_shot(attacker, target) -> void:
	attacker.visible_enemy_ids.clear()
	attacker.visible_enemy_ids.append(target.unit_id)
	target.visible_enemy_ids.clear()
	attacker.cooldowns.clear()
	target.cooldowns.clear()
	attacker.current_weapon_id = ""
	attacker.current_weapon_name = ""


func _run_combat_tick(state: BattleState, sim_time: float) -> void:
	var context := TickContext.new()
	context.tick_index = 1
	context.sim_time = sim_time
	context.delta_seconds = 0.1
	state.sim_time = sim_time
	CombatSystem.new().process(state, context)


func _find_weapon_fired_event(events: Array[Dictionary], attacker_id: String) -> Dictionary:
	for index in range(events.size() - 1, -1, -1):
		var event: Dictionary = events[index]
		if str(event.get("type", "")) != "weapon_fired":
			continue
		var payload: Dictionary = event.get("payload", {})
		if str(payload.get("attacker_id", "")) == attacker_id:
			return payload
	return {}


func _count_weapon_fired_events(events: Array[Dictionary], attacker_id: String) -> int:
	var count := 0
	for event in events:
		if str(event.get("type", "")) != "weapon_fired":
			continue
		var payload: Dictionary = event.get("payload", {})
		if str(payload.get("attacker_id", "")) == attacker_id:
			count += 1
	return count


func _mount_ammo(unit, weapon_id: String) -> int:
	for mount_value in unit.weapon_loadout:
		var mount: Dictionary = mount_value
		if str(mount.get("weapon_id", "")) == weapon_id:
			return int(mount.get("current_ammo", 0))
	return -1
