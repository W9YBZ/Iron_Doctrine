extends "res://tests/test_case.gd"

const GameSession = preload("res://src/app/game_session.gd")

const EPISODE_IDS := [
	"tier1_recon_probe_01",
	"tier1_occupy_warehouse_01",
	"tier1_road_dash_01",
	"tier2_comms_fallback_01",
	"tier2_fire_support_push_01",
	"tier3_showcase_village_assault_01",
]


func run() -> void:
	for episode_id in EPISODE_IDS:
		var session := GameSession.new()
		expect_true(session.load_episode(episode_id), "episode %s should load by id" % episode_id)
		var result := session.run_episode_baseline("command", "baseline_command")
		expect_true(not result.is_empty(), "episode %s should produce a command baseline result" % episode_id)
		expect_eq(str(result.get("outcome", "")), "success", "episode %s command baseline should succeed" % episode_id)
