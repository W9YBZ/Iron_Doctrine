class_name CombatSystem
extends RefCounted

const TerrainDatabase = preload("res://src/sim/data/terrain_database.gd")
const WeaponDatabase = preload("res://src/sim/data/weapon_database.gd")
const BattleState = preload("res://src/sim/core/battle_state.gd")
const TickContext = preload("res://src/sim/core/tick_context.gd")
const UnitState = preload("res://src/sim/model/unit_state.gd")

var _terrain_database := TerrainDatabase.new()
var _weapon_database := WeaponDatabase.new()


func process(state: BattleState, context: TickContext) -> void:
	for unit in state.all_units():
		if not unit.is_alive():
			continue
		if unit.visible_enemy_ids.is_empty():
			continue
		if unit.ammo <= 0:
			continue

		var target := _pick_target(unit, state)
		if target == null:
			continue

		var distance := unit.position.distance_to(target.position)
		var weapon_choice := _pick_weapon(unit, target, distance)
		if weapon_choice.is_empty():
			continue

		var ready_time := float(unit.cooldowns.get("weapon_ready_time", 0.0))
		if context.sim_time < ready_time:
			continue

		var mount_index := int(weapon_choice.get("mount_index", -1))
		if mount_index < 0 or mount_index >= unit.weapon_loadout.size():
			continue
		var mount: Dictionary = unit.weapon_loadout[mount_index]
		var weapon_id := str(mount.get("weapon_id", ""))
		var weapon = _weapon_database.load_weapon(weapon_id)
		var ammo_before := int(mount.get("current_ammo", 0))
		if ammo_before < weapon.ammo_per_shot:
			continue

		var cover := _terrain_database.cover_at(state, target.position)
		var damage_result := _resolve_damage(weapon, unit, target, cover)
		var damage := float(damage_result.get("damage", 0.0))
		var suppression_damage := float(damage_result.get("suppression_damage", 0.0))
		var ammo_after: int = ammo_before - weapon.ammo_per_shot
		mount["current_ammo"] = ammo_after
		unit.weapon_loadout[mount_index] = mount
		unit.current_weapon_id = weapon.weapon_id
		unit.current_weapon_name = weapon.display_name
		unit.refresh_combat_stats()

		state.append_event("weapon_fired", {
			"attacker_id": unit.unit_id,
			"target_id": target.unit_id,
			"weapon_id": weapon.weapon_id,
			"weapon_name": weapon.display_name,
			"ammo_before": ammo_before,
			"ammo_after": ammo_after,
			"mount_role": mount.get("mount_role", "primary"),
		})

		target.health = maxf(0.0, target.health - damage)
		target.suppression = minf(100.0, target.suppression + suppression_damage / maxf(target.suppression_resistance, 0.25))
		target.morale = maxf(0.0, target.morale - suppression_damage * 0.3)
		unit.cooldowns["weapon_ready_time"] = context.sim_time + weapon.reload_time_sec + weapon.aim_time_sec * 0.35

		state.append_event("unit_hit", {
			"attacker_id": unit.unit_id,
			"target_id": target.unit_id,
			"weapon_id": weapon.weapon_id,
			"weapon_name": weapon.display_name,
			"damage": snappedf(damage, 0.1),
			"suppression_damage": snappedf(suppression_damage, 0.1),
			"penetration_mm": snappedf(float(damage_result.get("penetration_mm", weapon.penetration_mm)), 0.1),
			"armor_aspect": damage_result.get("armor_aspect", ""),
		})

		if not target.is_alive():
			target.current_task = "Destroyed"
			target.visible_enemy_ids.clear()
			target.command_queue.clear()
			target.active_command = null
			state.append_event("unit_destroyed", {
				"unit_id": target.unit_id,
				"by": unit.unit_id,
				"weapon_name": weapon.display_name,
			})


func _pick_target(unit: UnitState, state: BattleState) -> UnitState:
	if not unit.target_unit_id.is_empty():
		var forced_target := state.get_unit(unit.target_unit_id)
		if forced_target != null and forced_target.is_alive():
			return forced_target
	var closest: UnitState = null
	var closest_distance := INF
	for enemy_id in unit.visible_enemy_ids:
		var enemy := state.get_unit(enemy_id)
		if enemy == null or not enemy.is_alive():
			continue
		var distance := unit.position.distance_to(enemy.position)
		if distance < closest_distance:
			closest = enemy
			closest_distance = distance
	return closest


func _pick_weapon(unit: UnitState, target: UnitState, distance: float) -> Dictionary:
	var target_type := _target_type(target)
	var best_choice: Dictionary = {}
	var best_score := -INF
	for index in range(unit.weapon_loadout.size()):
		var mount: Dictionary = unit.weapon_loadout[index]
		var ammo := int(mount.get("current_ammo", 0))
		var ammo_per_shot := maxi(int(mount.get("ammo_per_shot", 1)), 1)
		if ammo < ammo_per_shot:
			continue
		var effective_range := float(mount.get("effective_range", unit.attack_range))
		if distance > effective_range:
			continue
		var preferred_target_type := str(mount.get("preferred_target_type", "general"))
		var suitability := _weapon_suitability(preferred_target_type, target_type)
		var score := float(suitability) * 100000.0
		score += float(mount.get("priority", 0)) * 100.0
		score += _target_preference_bonus(preferred_target_type, target_type)
		score += maxf(effective_range - distance, 0.0) * 0.1
		score += float(mount.get("damage", 0.0)) * 0.5
		score += float(mount.get("suppression_damage", 0.0)) * 0.2
		if score > best_score:
			best_score = score
			best_choice = {
				"mount_index": index,
				"score": score,
			}
	return best_choice


func _target_preference_bonus(preferred_target_type: String, target_type: String) -> float:
	match preferred_target_type:
		"armor":
			return 360.0 if target_type == "armor" else -80.0
		"soft":
			return 360.0 if target_type == "soft" else -60.0
		"general":
			return 180.0
		_:
			return 0.0


func _weapon_suitability(preferred_target_type: String, target_type: String) -> int:
	if preferred_target_type == target_type:
		return 2
	if preferred_target_type == "general":
		return 1
	return 0


func _target_type(target: UnitState) -> String:
	if target.mobility_class != "foot":
		return "armor"
	for armor_value in target.armor_profile.values():
		if float(armor_value) > 0.0:
			return "armor"
	return "soft"


func _resolve_damage(weapon, attacker: UnitState, target: UnitState, cover: float) -> Dictionary:
	var target_type := _target_type(target)
	if target_type == "soft":
		return {
			"damage": weapon.damage * (1.0 - cover),
			"suppression_damage": weapon.suppression_damage * (1.0 + cover * 0.5),
			"penetration_mm": weapon.penetration_mm,
			"armor_aspect": "",
		}

	var armor_aspect := _armor_aspect(attacker, target)
	var armor_value := float(target.armor_profile.get(armor_aspect, target.armor_profile.get("front", 0.0)))
	var terrain_modifier := 1.0 - cover * 0.35
	var penetration_ratio: float = 0.0 if armor_value <= 0.0 else float(weapon.penetration_mm) / armor_value
	var damage_scale := 0.0
	if penetration_ratio >= 1.1:
		damage_scale = 1.0
	elif penetration_ratio >= 0.85:
		damage_scale = 0.55
	elif penetration_ratio >= 0.45:
		damage_scale = 0.15
	else:
		damage_scale = 0.0

	var damage: float = float(weapon.damage) * damage_scale * terrain_modifier
	var suppression_damage: float = float(weapon.suppression_damage) * maxf(0.45, 1.0 - damage_scale * 0.35)
	if damage_scale == 0.0 and weapon.preferred_target_type == "soft":
		suppression_damage *= 0.5
	return {
		"damage": damage,
		"suppression_damage": suppression_damage,
		"penetration_mm": weapon.penetration_mm,
		"armor_aspect": armor_aspect,
	}


func _armor_aspect(attacker: UnitState, target: UnitState) -> String:
	var to_attacker := (attacker.position - target.position).normalized()
	if to_attacker.is_zero_approx():
		return "front"
	var facing := Vector2.RIGHT.rotated(target.heading)
	var dot := facing.dot(to_attacker)
	if dot >= 0.55:
		return "front"
	if dot <= -0.55:
		return "rear"
	return "side"
