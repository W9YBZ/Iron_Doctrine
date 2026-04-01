class_name ReplayFrame
extends RefCounted

var tick_index: int = 0
var sim_time: float = 0.0
var unit_snapshots: Array[Dictionary] = []
var visible_events: Array[Dictionary] = []
var command_log: Array[Dictionary] = []


func to_dict() -> Dictionary:
	return {
		"tick_index": tick_index,
		"sim_time": sim_time,
		"unit_snapshots": unit_snapshots.duplicate(true),
		"visible_events": visible_events.duplicate(true),
		"command_log": command_log.duplicate(true),
	}

