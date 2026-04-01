class_name ReplaySystem
extends RefCounted

const BattleState = preload("res://src/sim/core/battle_state.gd")
const TickContext = preload("res://src/sim/core/tick_context.gd")
const ReplayFrame = preload("res://src/sim/model/replay_frame.gd")

var snapshot_interval_ticks: int = 5


func process(state: BattleState, context: TickContext) -> void:
	if context.tick_index % snapshot_interval_ticks != 0:
		return

	var frame := ReplayFrame.new()
	frame.tick_index = context.tick_index
	frame.sim_time = context.sim_time
	for unit in state.all_units():
		frame.unit_snapshots.append(unit.to_summary_dict())
	frame.visible_events = state.events.slice(maxi(state.events.size() - 6, 0), state.events.size())
	frame.command_log = state.issued_commands.slice(maxi(state.issued_commands.size() - 6, 0), state.issued_commands.size())
	state.replay_frames.append(frame)
	if state.replay_frames.size() > 120:
		state.replay_frames.pop_front()
