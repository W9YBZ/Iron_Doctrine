class_name DoctrineSystem
extends RefCounted

const BattleState = preload("res://src/sim/core/battle_state.gd")
const TickContext = preload("res://src/sim/core/tick_context.gd")
const DoctrineConditions = preload("res://src/sim/doctrine/conditions.gd")
const DoctrineActions = preload("res://src/sim/doctrine/actions.gd")


func process(state: BattleState, context: TickContext) -> void:
	for unit in state.all_units():
		if not unit.is_alive():
			continue
		if unit.doctrine == null:
			continue
		if unit.manual_control:
			continue

		var rethink_ready_time := float(unit.cooldowns.get("doctrine_rethink_time", 0.0))
		if context.sim_time < rethink_ready_time:
			continue

		for rule in unit.doctrine.rules:
			if DoctrineConditions.evaluate(unit, state, rule):
				var command := DoctrineActions.build_command(unit, state, rule)
				command.timestamp = context.sim_time
				unit.enqueue_command(command)
				unit.cooldowns["doctrine_rethink_time"] = context.sim_time + 1.5
				state.append_decision(unit.unit_id, rule.rule_id, command)
				break
