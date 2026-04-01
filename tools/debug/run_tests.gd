extends SceneTree

const TEST_ROOT := "res://tests"
const REPORT_PATH := "res://.logs/test_results.json"

var _failures: Array[String] = []
var _passes: int = 0
var _results: Array[Dictionary] = []


func _init() -> void:
	var test_files := _collect_test_files(TEST_ROOT)
	if test_files.is_empty():
		printerr("No test files found under %s" % TEST_ROOT)
		quit(1)
		return

	for test_file in test_files:
		_run_test(test_file)

	_write_report()
	_print_suite_summary()

	if _failures.is_empty():
		print("PASS: %s test files" % _passes)
		quit(0)
		return

	printerr("FAIL: %s test file(s) failed" % _failures.size())
	for failure in _failures:
		printerr("  - %s" % failure)
	quit(1)


func _collect_test_files(root_path: String) -> Array[String]:
	var collected: Array[String] = []
	_walk_for_tests(root_path, collected)
	collected.sort()
	return collected


func _walk_for_tests(path: String, collected: Array[String]) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return

	dir.list_dir_begin()
	var entry := dir.get_next()
	while not entry.is_empty():
		if entry.begins_with("."):
			entry = dir.get_next()
			continue

		var full_path := path.path_join(entry)
		if dir.current_is_dir():
			_walk_for_tests(full_path, collected)
		elif entry != "test_case.gd" and entry.begins_with("test_") and entry.ends_with(".gd"):
			collected.append(full_path)

		entry = dir.get_next()
	dir.list_dir_end()


func _run_test(test_file: String) -> void:
	print("RUN  %s" % test_file)
	var script = load(test_file)
	if script == null:
		_failures.append("%s (failed to load)" % test_file)
		_record_result(test_file, false, ["failed to load"])
		return

	var instance = script.new()
	if instance == null:
		_failures.append("%s (failed to instantiate)" % test_file)
		_record_result(test_file, false, ["failed to instantiate"])
		return

	if not instance.has_method("run"):
		_failures.append("%s (missing run())" % test_file)
		_record_result(test_file, false, ["missing run()"])
		return

	instance.run()
	var failures: Array = []
	if instance.has_method("get_failures"):
		failures = instance.get_failures()

	if failures.is_empty():
		_passes += 1
		_record_result(test_file, true, [])
		print("PASS %s" % test_file)
		return

	for failure in failures:
		_failures.append("%s :: %s" % [test_file, failure])
	_record_result(test_file, false, failures)
	print("FAIL %s" % test_file)


func _record_result(test_file: String, passed: bool, failures: Array) -> void:
	_results.append({
		"file": test_file,
		"suite": _suite_name(test_file),
		"status": "passed" if passed else "failed",
		"failures": failures.duplicate(),
	})


func _suite_name(test_file: String) -> String:
	var normalized := test_file.trim_prefix("%s/" % TEST_ROOT)
	var parts := normalized.split("/", false)
	if parts.is_empty():
		return "misc"
	return parts[0]


func _print_suite_summary() -> void:
	var counts := _suite_counts()
	print("Suite summary:")
	for suite_name in counts.keys():
		var summary: Dictionary = counts[suite_name]
		print("  %s: %s passed / %s total" % [
			suite_name,
			summary.get("passed", 0),
			summary.get("total", 0),
		])


func _suite_counts() -> Dictionary:
	var counts: Dictionary = {}
	for result in _results:
		var suite_name := str(result.get("suite", "misc"))
		if not counts.has(suite_name):
			counts[suite_name] = {"passed": 0, "failed": 0, "total": 0}
		var suite_summary: Dictionary = counts[suite_name]
		suite_summary["total"] = int(suite_summary.get("total", 0)) + 1
		if str(result.get("status", "")) == "passed":
			suite_summary["passed"] = int(suite_summary.get("passed", 0)) + 1
		else:
			suite_summary["failed"] = int(suite_summary.get("failed", 0)) + 1
		counts[suite_name] = suite_summary
	return counts


func _write_report() -> void:
	var report_path := ProjectSettings.globalize_path(REPORT_PATH)
	var report_dir := report_path.get_base_dir()
	DirAccess.make_dir_recursive_absolute(report_dir)

	var file := FileAccess.open(report_path, FileAccess.WRITE)
	if file == null:
		printerr("Failed to write test report at %s" % report_path)
		return

	var report := {
		"pass_count": _passes,
		"failure_count": _failures.size(),
		"suite_counts": _suite_counts(),
		"results": _results.duplicate(true),
	}
	file.store_string(JSON.stringify(report, "\t"))
	file.close()
