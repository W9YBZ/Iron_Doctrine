class_name DebugTextFormatter
extends RefCounted

const BENCHMARK_SCORE_ORDER := [
	"mission_success",
	"objective_control",
	"friendly_survival",
	"enemy_neutralization",
	"time_efficiency",
	"command_discipline",
	"doctrine_stability",
]


static func short_unit_name(display_name: String) -> String:
	var short_name := display_name
	var replacements := {
		"Infantry ": "INF-",
		"Recon ": "REC-",
		"Scout ": "SCT-",
		"Tank ": "TNK-",
		"Militia ": "MIL-",
		"Light ": "LT-",
	}
	for source in replacements.keys():
		short_name = short_name.replace(source, replacements[source])
	return short_name


static func command_label(command_type: String) -> String:
	match command_type:
		"move":
			return "MOVE"
		"occupy":
			return "OCCUPY"
		"withdraw":
			return "WITHDRAW"
		"engage":
			return "ATTACK"
		"hold":
			return "HOLD"
		"none", "":
			return "IDLE"
		_:
			return command_type.to_upper()


static func visibility_reason_text(reason: String) -> String:
	match reason:
		"visible":
			return "contact in sight"
		"out_of_range":
			return "target beyond effective range"
		"soft_concealed":
			return "soft concealment from woods or hedge"
		"occluded":
			return "hard blocked by wall or building"
		"unknown", "":
			return "no recent sighting reason"
		_:
			return reason.replace("_", " ")


static func visibility_summary_text(detail: Dictionary) -> String:
	if detail.is_empty():
		return visibility_reason_text("unknown")
	var reason := str(detail.get("reason", "unknown"))
	match reason:
		"occluded":
			var blocking_cell: Dictionary = detail.get("blocking_cell", {})
			return "%s at (%s,%s)" % [
				visibility_reason_text(reason),
				blocking_cell.get("x", "?"),
				blocking_cell.get("y", "?"),
			]
		"soft_concealed":
			return "%s, cost %.2f across %s cells" % [
				visibility_reason_text(reason),
				float(detail.get("visibility_cost", 0.0)),
				(detail.get("soft_cells", []) as Array).size(),
			]
		"out_of_range":
			return "%s (%.0f / %.0f)" % [
				visibility_reason_text(reason),
				float(detail.get("distance", 0.0)),
				float(detail.get("effective_range", 0.0)),
			]
		"visible":
			return visibility_reason_text(reason)
		_:
			var explanation := str(detail.get("explanation", ""))
			return explanation if not explanation.is_empty() else visibility_reason_text(reason)


static func path_reason_text(path_reason: String) -> String:
	match path_reason:
		"road_priority":
			return "using road priority for wheeled speed"
		"road_assist":
			return "using roads where tracked movement benefits"
		"mixed_route":
			return "mixing road and cross-country movement"
		"same_cell":
			return "already at the destination cell"
		"goal_blocked":
			return "target cell is blocked"
		"no_path":
			return "no valid route to target"
		"out_of_bounds":
			return "target lies outside the map"
		"direct", "":
			return "taking the most direct route"
		_:
			return path_reason.replace("_", " ")


static func path_summary_text(path_summary: Dictionary, path_reason: String = "") -> String:
	if path_summary.is_empty():
		return path_reason_text(path_reason)
	var parts: Array[String] = [path_reason_text(str(path_summary.get("reason", path_reason)))]
	if path_summary.has("path_length"):
		parts.append("%s cells" % int(path_summary.get("path_length", 0)))
	if path_summary.has("estimated_cost"):
		parts.append("cost %.2f" % float(path_summary.get("estimated_cost", 0.0)))
	var road_cells := int(path_summary.get("road_cells_used", 0))
	if road_cells > 0:
		parts.append("%s road" % road_cells)
	var offroad_cells := int(path_summary.get("offroad_cells_used", 0))
	if offroad_cells > 0:
		parts.append("%s off-road" % offroad_cells)
	var replan_reason := str(path_summary.get("replan_reason", ""))
	if not replan_reason.is_empty():
		parts.append("replan: %s" % replan_reason.replace("_", " "))
	return " | ".join(parts)


static func armor_summary_text(armor_profile: Dictionary) -> String:
	var front := float(armor_profile.get("front", 0.0))
	var side := float(armor_profile.get("side", 0.0))
	var rear := float(armor_profile.get("rear", 0.0))
	var top := float(armor_profile.get("top", 0.0))
	if front <= 0.0 and side <= 0.0 and rear <= 0.0 and top <= 0.0:
		return "none"
	return "F%.0f / S%.0f / R%.0f / T%.0f" % [front, side, rear, top]


static func composition_summary_text(element_kind: String, element_count: int, health_per_element: float) -> String:
	var safe_count := maxi(element_count, 1)
	var safe_kind := element_kind if not element_kind.is_empty() else "element"
	var noun := safe_kind
	match safe_kind:
		"personnel":
			noun = "member" if safe_count == 1 else "members"
		"vehicle":
			noun = "vehicle" if safe_count == 1 else "vehicles"
		_:
			noun = safe_kind if safe_count == 1 else "%ss" % safe_kind
	return "%s %s x %.0f HP" % [safe_count, noun, health_per_element]


static func weapon_summary_line(weapon_summary: Dictionary) -> String:
	var display_name := str(weapon_summary.get("display_name", weapon_summary.get("weapon_id", "weapon")))
	return "%s [%s] rng %.0f | dmg %.0f | pen %.0f | rld %.1fs | ammo %s" % [
		display_name,
		str(weapon_summary.get("mount_role", "primary")),
		float(weapon_summary.get("effective_range", 0.0)),
		float(weapon_summary.get("damage", 0.0)),
		float(weapon_summary.get("penetration_mm", 0.0)),
		float(weapon_summary.get("reload_time_sec", 0.0)),
		int(weapon_summary.get("current_ammo", 0)),
	]


static func weapon_list_text(weapon_summaries: Array) -> String:
	if weapon_summaries.is_empty():
		return "  none"
	var lines: Array[String] = []
	for weapon_summary_value in weapon_summaries:
		var weapon_summary: Dictionary = weapon_summary_value
		lines.append("  - %s" % weapon_summary_line(weapon_summary))
	return "\n".join(lines)


static func event_marker(event_type: String) -> String:
	match event_type:
		"enemy_spotted":
			return "SPOT"
		"weapon_fired":
			return "FIRE"
		"unit_hit":
			return "HIT"
		"suppression_high":
			return "SUP"
		"unit_destroyed":
			return "KILL"
		"contact_lost":
			return "LOST"
		"unit_garrisoned":
			return "BLDG"
		"unit_entering_building":
			return "ENTER"
		"unit_ungarrisoned":
			return "EXIT"
		"building_entry_denied":
			return "FULL"
		"path_planned":
			return "PATH"
		"command_started":
			return "CMD"
		"command_completed":
			return "DONE"
		"manual_control_released":
			return "AUTO"
		_:
			return event_type.to_upper()


static func event_color(event_type: String) -> Color:
	match event_type:
		"enemy_spotted":
			return Color("ffd166")
		"weapon_fired":
			return Color("f6bd60")
		"unit_hit":
			return Color("ff6b6b")
		"suppression_high":
			return Color("f2994a")
		"unit_destroyed":
			return Color("ff4d6d")
		"contact_lost":
			return Color("f7b267")
		"unit_garrisoned":
			return Color("8bd3dd")
		"unit_entering_building":
			return Color("74c69d")
		"unit_ungarrisoned":
			return Color("b8c0ff")
		"building_entry_denied":
			return Color("f4a261")
		"path_planned":
			return Color("a8dadc")
		"command_started":
			return Color("8ecae6")
		"command_completed":
			return Color("6fcf97")
		"manual_control_released":
			return Color("cdb4db")
		_:
			return Color("b9c2cf")


static func is_highlight_event(event_type: String) -> bool:
	return event_type in ["enemy_spotted", "weapon_fired", "unit_hit", "suppression_high", "unit_destroyed", "contact_lost", "unit_entering_building", "unit_garrisoned", "building_entry_denied", "path_planned"]


static func format_event(event: Dictionary, state) -> String:
	var event_type := str(event.get("type", "event"))
	var event_time := float(event.get("time", 0.0))
	var payload: Dictionary = event.get("payload", {})
	var time_prefix := "[%.1f] " % event_time

	match event_type:
		"scenario_loaded":
			return "%sScenario loaded: %s (%s units)" % [
				time_prefix,
				payload.get("scenario_id", "unknown"),
				payload.get("unit_count", 0),
			]
		"command_queued":
			return "%s%s queued %s" % [
				time_prefix,
				_unit_name(state, payload.get("unit_id", "")),
				command_label(str(payload.get("command_type", "none"))),
			]
		"command_started":
			return "%s%s started %s" % [
				time_prefix,
				_unit_name(state, payload.get("unit_id", "")),
				command_label(str(payload.get("command_type", "none"))),
			]
		"command_completed":
			return "%s%s completed %s" % [
				time_prefix,
				_unit_name(state, payload.get("unit_id", "")),
				command_label(str(payload.get("command_type", "none"))),
			]
		"command_timeout":
			return "%s%s timed out on %s" % [
				time_prefix,
				_unit_name(state, payload.get("unit_id", "")),
				command_label(str(payload.get("command_type", "none"))),
			]
		"manual_control_released":
			return "%s%s returned to doctrine control" % [
				time_prefix,
				_unit_name(state, payload.get("unit_id", "")),
			]
		"enemy_spotted":
			return "%s%s spotted %s" % [
				time_prefix,
				_unit_name(state, payload.get("spotter_id", "")),
				_unit_name(state, payload.get("enemy_id", "")),
			]
		"weapon_fired":
			return "%s%s fired %s at %s (%s -> %s)" % [
				time_prefix,
				_unit_name(state, payload.get("attacker_id", "")),
				payload.get("weapon_name", payload.get("weapon_id", "weapon")),
				_unit_name(state, payload.get("target_id", "")),
				payload.get("ammo_before", "?"),
				payload.get("ammo_after", "?"),
			]
		"unit_hit":
			return "%s%s hit %s with %s for %s" % [
				time_prefix,
				_unit_name(state, payload.get("attacker_id", "")),
				_unit_name(state, payload.get("target_id", "")),
				payload.get("weapon_name", payload.get("weapon_id", "weapon")),
				payload.get("damage", 0),
			]
		"suppression_high":
			return "%s%s suppressed (%s)" % [
				time_prefix,
				_unit_name(state, payload.get("unit_id", "")),
				payload.get("suppression", 0),
			]
		"unit_destroyed":
			return "%s%s destroyed %s with %s" % [
				time_prefix,
				_unit_name(state, payload.get("by", "")),
				_unit_name(state, payload.get("unit_id", "")),
				payload.get("weapon_name", "unknown weapon"),
			]
		"contact_lost":
			return "%s%s lost %s (%s)" % [
				time_prefix,
				_unit_name(state, payload.get("unit_id", "")),
				_unit_name(state, payload.get("enemy_id", "")),
				visibility_reason_text(str(payload.get("reason", "unknown"))),
			]
		"unit_garrisoned":
			return "%s%s entered building (%s,%s)" % [
				time_prefix,
				_unit_name(state, payload.get("unit_id", "")),
				payload.get("cell", {}).get("x", 0),
				payload.get("cell", {}).get("y", 0),
			]
		"unit_entering_building":
			return "%s%s entering building (%s,%s)" % [
				time_prefix,
				_unit_name(state, payload.get("unit_id", "")),
				payload.get("cell", {}).get("x", 0),
				payload.get("cell", {}).get("y", 0),
			]
		"unit_ungarrisoned":
			return "%s%s exited building (%s,%s)" % [
				time_prefix,
				_unit_name(state, payload.get("unit_id", "")),
				payload.get("cell", {}).get("x", 0),
				payload.get("cell", {}).get("y", 0),
			]
		"building_entry_denied":
			return "%s%s denied building entry at (%s,%s): %s" % [
				time_prefix,
				_unit_name(state, payload.get("unit_id", "")),
				payload.get("cell", {}).get("x", 0),
				payload.get("cell", {}).get("y", 0),
				str(payload.get("reason", "blocked")).replace("_", " "),
			]
		"path_planned":
			return "%s%s planned path: %s (%s cells)" % [
				time_prefix,
				_unit_name(state, payload.get("unit_id", "")),
				path_summary_text(payload.get("path_summary", {}), str(payload.get("reason", "direct"))),
				payload.get("path_length", 0),
			]
		_:
			return "%s%s" % [time_prefix, event_type]


static func _unit_name(state, unit_id: Variant) -> String:
	var unit_id_text := str(unit_id)
	if unit_id_text.is_empty() or state == null:
		return unit_id_text
	var unit = state.get_unit(unit_id_text)
	if unit == null:
		return unit_id_text
	return short_unit_name(unit.display_name)


static func benchmark_metric_label(metric_key: String) -> String:
	match metric_key:
		"mission_success":
			return "Mission success"
		"objective_control":
			return "Objective control"
		"friendly_survival":
			return "Friendly survival"
		"enemy_neutralization":
			return "Enemy neutralization"
		"time_efficiency":
			return "Time efficiency"
		"command_discipline":
			return "Command discipline"
		"doctrine_stability":
			return "Doctrine stability"
		_:
			return metric_key.replace("_", " ").capitalize()


static func benchmark_metric_hint(metric_key: String) -> String:
	match metric_key:
		"mission_success":
			return "pass all episode victory conditions"
		"objective_control":
			return "finish closer to or inside key anchors"
		"friendly_survival":
			return "keep blue force health and presence high"
		"enemy_neutralization":
			return "damage or destroy red units"
		"time_efficiency":
			return "finish earlier inside the tick budget"
		"command_discipline":
			return "avoid unnecessary manual command spam"
		"doctrine_stability":
			return "let doctrine carry more of the run"
		_:
			return "contributes to the weighted episode score"


static func benchmark_score_explanation_lines(result: Dictionary, score_weights: Dictionary, max_drag_lines: int = 3) -> Array[String]:
	var lines: Array[String] = []
	var tick_count := int(result.get("tick_count", 0))
	var time_limit_ticks := int(result.get("time_limit_ticks", 0))
	lines.append("Ticks %s / %s | Commands %s | Decisions %s | Events %s" % [
		tick_count,
		time_limit_ticks,
		int(result.get("command_count", 0)),
		int(result.get("decision_count", 0)),
		int(result.get("event_count", 0)),
	])

	var breakdown: Dictionary = result.get("score_breakdown", {})
	if breakdown.is_empty():
		lines.append("No score breakdown available.")
		return lines

	var weight_total := 0.0
	var entries: Array[Dictionary] = []
	for metric_key in BENCHMARK_SCORE_ORDER:
		if not breakdown.has(metric_key):
			continue
		var weight := float(score_weights.get(metric_key, 1.0))
		weight_total += weight
		entries.append({
			"key": metric_key,
			"label": benchmark_metric_label(metric_key),
			"hint": benchmark_metric_hint(metric_key),
			"score": clampf(float(breakdown.get(metric_key, 0.0)), 0.0, 100.0),
			"weight": weight,
		})

	if entries.is_empty():
		lines.append("No weighted benchmark metrics found.")
		return lines

	weight_total = maxf(weight_total, 0.001)
	lines.append("Weighted score drivers:")
	var drags: Array[Dictionary] = []
	for entry_value in entries:
		var entry: Dictionary = entry_value
		var metric_score := float(entry.get("score", 0.0))
		var metric_weight := float(entry.get("weight", 1.0))
		var contribution := metric_score * metric_weight / weight_total
		var missing := (100.0 - metric_score) * metric_weight / weight_total
		entry["contribution"] = snappedf(contribution, 0.1)
		entry["missing"] = snappedf(missing, 0.1)
		drags.append(entry)
		var line := "%s: %.1f with weight %.1f -> +%.1f" % [
			entry.get("label", "metric"),
			metric_score,
			metric_weight,
			float(entry.get("contribution", 0.0)),
		]
		if missing > 0.05:
			line += " | leaves %.1f on the table" % float(entry.get("missing", 0.0))
		line += " | %s" % entry.get("hint", "")
		lines.append(line)

	drags.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.get("missing", 0.0)) > float(b.get("missing", 0.0))
	)
	var drag_summaries: Array[String] = []
	for index in range(mini(max_drag_lines, drags.size())):
		var drag: Dictionary = drags[index]
		var missing_score := float(drag.get("missing", 0.0))
		if missing_score <= 0.05:
			continue
		drag_summaries.append("%s -%.1f" % [drag.get("label", "metric"), missing_score])
	if not drag_summaries.is_empty():
		lines.append("Main score drag: %s" % ", ".join(drag_summaries))
	return lines


static func benchmark_condition_summary(condition_result: Dictionary) -> String:
	if condition_result.is_empty():
		return "UNKNOWN | missing condition result"
	var status := "PASS" if bool(condition_result.get("passed", false)) else "FAIL"
	var label := str(condition_result.get("label", condition_result.get("type", "condition")))
	var detail_text := _benchmark_condition_detail_text(
		str(condition_result.get("type", "")),
		condition_result.get("details", {})
	)
	if detail_text.is_empty():
		return "%s | %s" % [status, label]
	return "%s | %s | %s" % [status, label, detail_text]


static func benchmark_objective_summary_lines(objective_status: Dictionary) -> Array[String]:
	var lines: Array[String] = []
	var objective_keys := objective_status.keys()
	objective_keys.sort()
	for objective_key_value in objective_keys:
		var objective_key := str(objective_key_value)
		var objective: Dictionary = objective_status.get(objective_key, {})
		var occupant_label := str(objective.get("occupant_id", ""))
		if occupant_label.is_empty():
			occupant_label = str(objective.get("occupant_team", ""))
		if occupant_label.is_empty():
			occupant_label = "none"
		lines.append("%s: %s ctrl | blue %.1f | red %.1f | occupant %s" % [
			objective_key,
			str(objective.get("controller", "contested")),
			float(objective.get("blue_distance", 0.0)),
			float(objective.get("red_distance", 0.0)),
			occupant_label,
		])
	return lines


static func benchmark_loss_summary_text(unit_losses: Dictionary) -> String:
	if unit_losses.is_empty():
		return "No loss summary."
	return "Blue alive %.2f (%s destroyed) | Red alive %.2f (%s destroyed)" % [
		float(unit_losses.get("blue_alive_ratio", 0.0)),
		int(unit_losses.get("blue_destroyed", 0)),
		float(unit_losses.get("red_alive_ratio", 0.0)),
		int(unit_losses.get("red_destroyed", 0)),
	]


static func _benchmark_condition_detail_text(condition_type: String, details: Variant) -> String:
	var detail_dict: Dictionary = details if details is Dictionary else {}
	match condition_type:
		"objective_controller_is":
			return "%s controls %s | need %s" % [
				str(detail_dict.get("controller", "unknown")),
				str(detail_dict.get("anchor_id", "anchor")),
				str(detail_dict.get("required_team", "team")),
			]
		"event_count_at_least":
			return "%s / %s %s" % [
				int(detail_dict.get("observed", 0)),
				int(detail_dict.get("required", 0)),
				str(detail_dict.get("event_type", "events")),
			]
		"unit_near_anchor":
			return "%.1f / %.1f to %s" % [
				float(detail_dict.get("distance", 0.0)),
				float(detail_dict.get("required_distance", 0.0)),
				str(detail_dict.get("anchor_id", "anchor")),
			]
		"friendly_garrison_anchor":
			return "occupant %s at %s" % [
				str(detail_dict.get("occupant", "none")),
				str(detail_dict.get("anchor_id", "anchor")),
			]
		"friendly_alive_ratio_at_least", "enemy_loss_ratio_at_least":
			return "%.2f / %.2f for %s" % [
				float(detail_dict.get("ratio", 0.0)),
				float(detail_dict.get("required", 0.0)),
				str(detail_dict.get("team_id", "team")),
			]
		"enemy_contact":
			return "contact %s" % ("yes" if bool(detail_dict.get("contact_detected", false)) else "no")
		_:
			var raw_text := str(detail_dict)
			return "" if raw_text == "{}" else raw_text
