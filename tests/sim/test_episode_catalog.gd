extends "res://tests/test_case.gd"

const EpisodeDatabase = preload("res://src/sim/data/episode_database.gd")


func run() -> void:
	var database := EpisodeDatabase.new()
	var summaries := database.list_episode_summaries()
	expect_true(summaries.size() >= 6, "episode catalog should expose the initial curriculum suite")

	var seen_tags := {}
	for summary_value in summaries:
		var summary: Dictionary = summary_value
		for tag_value in summary.get("task_tags", PackedStringArray()):
			seen_tags[str(tag_value)] = true

	for required_tag in ["recon", "contact", "occupy_building", "road_mobility", "fire_support", "fallback_under_comms_loss"]:
		expect_true(seen_tags.has(required_tag), "curriculum suite should cover tag %s" % required_tag)

	var showcase := database.load_episode("tier3_showcase_village_assault_01")
	expect_true(showcase != null, "episode database should load showcase episodes by id")
	expect_eq(showcase.episode_id, "tier3_showcase_village_assault_01", "loaded showcase episode should preserve its id")
	expect_true(showcase.time_limit_ticks > 0, "episodes should declare a time limit")
	expect_true(not showcase.baseline_command_operations.is_empty(), "showcase episodes should provide a command baseline operation log")
