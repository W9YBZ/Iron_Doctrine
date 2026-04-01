extends "res://tests/test_case.gd"

const GameSession = preload("res://src/app/game_session.gd")

const EPISODE_ID := "tier1_road_dash_01"
const TEST_BUNDLE_DIR := "user://benchmark_contract_test"


func run() -> void:
	var first_session := GameSession.new()
	expect_true(first_session.load_episode(EPISODE_ID), "game session should load benchmark episodes by id")

	var first_result := first_session.run_episode_baseline("command", "baseline_command")
	expect_true(not first_result.is_empty(), "running a command baseline should produce an episode result")
	expect_true(first_result.has("score_breakdown"), "episode results should expose a score breakdown")
	expect_true(first_result.has("objective_status"), "episode results should expose objective status")
	expect_true(first_result.has("victory_condition_results"), "episode results should record victory-condition evaluation")

	var export_result := first_session.export_current_result_bundle(TEST_BUNDLE_DIR, "baseline_command", "command")
	expect_true(not export_result.is_empty(), "benchmark export should return bundle metadata")
	expect_true(FileAccess.file_exists(str(export_result.get("result_path", ""))), "result bundle export should write result.json")

	var loaded_bundle := first_session.load_latest_result_bundle()
	expect_true(not loaded_bundle.is_empty(), "benchmark export should be loadable through the latest bundle path")
	expect_true(not loaded_bundle.get("result", {}).is_empty(), "loaded bundle should contain result payload")

	var second_session := GameSession.new()
	expect_true(second_session.load_episode(EPISODE_ID), "second session should load the same benchmark episode")
	var second_result := second_session.run_episode_baseline("command", "baseline_command")

	expect_eq(str(first_result.get("outcome", "")), str(second_result.get("outcome", "")), "identical benchmark baselines should agree on outcome")
	expect_eq(
		JSON.stringify(first_result.get("score_breakdown", {})),
		JSON.stringify(second_result.get("score_breakdown", {})),
		"identical benchmark baselines should agree on score breakdown"
	)
	expect_near(
		float(first_result.get("score_total", 0.0)),
		float(second_result.get("score_total", 0.0)),
		0.01,
		"identical benchmark baselines should agree on total score"
	)
