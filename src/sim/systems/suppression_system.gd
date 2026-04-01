class_name SuppressionSystem
extends RefCounted

const BattleState = preload("res://src/sim/core/battle_state.gd")
const TickContext = preload("res://src/sim/core/tick_context.gd")


func process(state: BattleState, context: TickContext) -> void:
	for unit in state.all_units():
		if not unit.is_alive():
			continue

		unit.suppression = maxf(0.0, unit.suppression - 8.0 * context.delta_seconds)
		unit.morale = minf(100.0, unit.morale + 4.0 * context.delta_seconds)
		if unit.suppression >= 60.0:
			unit.current_task = "Suppressed"
			var next_alert_time := float(unit.cooldowns.get("suppression_alert_time", 0.0))
			if context.sim_time >= next_alert_time:
				unit.cooldowns["suppression_alert_time"] = context.sim_time + 2.0
				state.append_event("suppression_high", {"unit_id": unit.unit_id, "suppression": snappedf(unit.suppression, 0.1)})
