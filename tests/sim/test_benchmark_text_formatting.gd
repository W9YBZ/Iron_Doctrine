extends "res://tests/test_case.gd"

const DebugTextFormatter = preload("res://src/presentation/ui/debug_text_formatter.gd")


func run() -> void:
	expect_eq(
		DebugTextFormatter.benchmark_metric_label("mission_success"),
		"Mission success",
		"benchmark metric labels should be human-readable"
	)

	var result := {
		"tick_count": 42,
		"time_limit_ticks": 60,
		"command_count": 4,
		"decision_count": 7,
		"event_count": 18,
		"score_breakdown": {
			"mission_success": 0.0,
			"objective_control": 50.0,
			"friendly_survival": 100.0,
		},
	}
	var lines := DebugTextFormatter.benchmark_score_explanation_lines(
		result,
		{
			"mission_success": 3.0,
			"objective_control": 2.0,
			"friendly_survival": 2.0,
		}
	)
	expect_true(lines.size() >= 4, "benchmark score explanation should return multiple explanation lines")
	expect_true(lines[0].find("Ticks 42 / 60") >= 0, "benchmark score explanation should include timing context")
	expect_true(lines[2].find("Mission success") >= 0, "benchmark score explanation should include weighted metric lines")
	expect_true(lines[2].find("weight 3.0") >= 0, "benchmark score explanation should include metric weights")
	expect_true(lines[-1].find("Main score drag") >= 0, "benchmark score explanation should summarize major score drags")

	var condition_text := DebugTextFormatter.benchmark_condition_summary({
		"type": "unit_near_anchor",
		"label": "Blue reaches village center",
		"passed": true,
		"details": {
			"anchor_id": "village_center",
			"distance": 144.0,
			"required_distance": 192.0,
		},
	})
	expect_true(condition_text.find("PASS") >= 0, "condition summaries should include pass/fail state")
	expect_true(condition_text.find("144.0 / 192.0") >= 0, "condition summaries should explain measured progress")

	var objective_text := DebugTextFormatter.benchmark_condition_summary({
		"type": "objective_controller_is",
		"label": "Blue controls the central crossroads",
		"passed": false,
		"details": {
			"anchor_id": "crossroads_center",
			"controller": "contested",
			"required_team": "blue",
		},
	})
	expect_true(objective_text.find("contested controls crossroads_center") >= 0, "objective-controller summaries should explain the current controller")
	expect_true(objective_text.find("need blue") >= 0, "objective-controller summaries should explain the required team")
