extends "res://tests/test_case.gd"

const GameSession = preload("res://src/app/game_session.gd")

const EPISODE_ID := "fair_crossroads_doctrine_train_01"


func run() -> void:
	var baseline_session := GameSession.new()
	expect_true(baseline_session.load_episode(EPISODE_ID), "training episode should load by id")

	var baseline_result := baseline_session.run_episode_baseline("doctrine", "baseline_doctrine")
	expect_true(not baseline_result.is_empty(), "training episode should produce a doctrine baseline result")
	expect_eq(str(baseline_result.get("track_type", "")), "doctrine", "training episode baseline should evaluate as doctrine track")
	expect_eq(
		baseline_result.get("objective_status", {}).size(),
		1,
		"training episode should only score the central objective so objective-control reward stays discriminative"
	)

	var loss_condition_present := false

	var condition_types: Array[String] = []
	for condition_value in baseline_result.get("victory_condition_results", []):
		var condition: Dictionary = condition_value
		condition_types.append(str(condition.get("type", "")))
		if str(condition.get("type", "")) == "enemy_loss_ratio_at_least":
			loss_condition_present = true
	expect_true(condition_types.has("objective_controller_is"), "training episode should expose the new objective-controller condition")
	expect_true(loss_condition_present, "training episode should require blue to inflict red losses")

	var scripted_session := GameSession.new()
	expect_true(scripted_session.load_episode(EPISODE_ID), "scripted session should also load training episode")
	var blue_inf = scripted_session.get_battle_state().get_unit("blue_inf_1")
	blue_inf.position = Vector2(376.0, 248.0)
	blue_inf.target_position = blue_inf.position
	scripted_session.issue_hold_command("blue_inf_1", 100, "test_probe")
	scripted_session.step_ticks(49)

	var early_result := scripted_session.evaluate_current_episode("scripted_probe_early", "doctrine")
	for condition_value in early_result.get("victory_condition_results", []):
		var condition: Dictionary = condition_value
		if str(condition.get("type", "")) == "objective_controller_is":
			expect_true(not bool(condition.get("passed", false)), "blue should not control the crossroads before the capture timer completes")

	scripted_session.step_ticks(1)

	var scripted_result := scripted_session.evaluate_current_episode("scripted_probe", "doctrine")
	var controller_passed := false
	for condition_value in scripted_result.get("victory_condition_results", []):
		var condition: Dictionary = condition_value
		if str(condition.get("type", "")) == "objective_controller_is":
			controller_passed = bool(condition.get("passed", false))
			expect_eq(
				str(condition.get("details", {}).get("controller", "")),
				"blue",
				"objective-controller condition should explain who currently controls the anchor"
			)
	expect_true(controller_passed, "placing a blue unit on the crossroads should satisfy objective_controller_is")
