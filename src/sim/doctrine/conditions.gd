class_name DoctrineConditions
extends RefCounted

const UnitState = preload("res://src/sim/model/unit_state.gd")
const BattleState = preload("res://src/sim/core/battle_state.gd")
const DoctrineRule = preload("res://src/sim/doctrine/doctrine_rule.gd")


static func evaluate(unit: UnitState, state: BattleState, rule: DoctrineRule) -> bool:
	if not rule.enabled:
		return false

	match rule.condition_key:
		"always":
			return true
		"idle":
			return unit.active_command == null and unit.command_queue.is_empty()
		"enemy_visible":
			return not unit.visible_enemy_ids.is_empty()
		"suppression_high":
			return unit.suppression >= float(rule.condition_params.get("threshold", 30.0))
		"ammo_low":
			return unit.ammo <= int(rule.condition_params.get("threshold", 25))
		"comms_lost":
			return unit.communication_state == "lost"
		"under_strength":
			return unit.health / maxf(unit.health_max, 1.0) <= float(rule.condition_params.get("threshold", 0.45))
		"objective_unclaimed":
			var objective_name: String = str(rule.condition_params.get("objective", ""))
			return state.objective_points.has(objective_name)
		_:
			return false
