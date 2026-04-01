class_name IronDoctrineTestCase
extends RefCounted

var _failures: Array[String] = []


func expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func expect_eq(actual: Variant, expected: Variant, message: String) -> void:
	if actual != expected:
		_failures.append("%s | expected=%s actual=%s" % [message, expected, actual])


func expect_true(condition: bool, message: String) -> void:
	expect(condition, message)


func expect_near(actual: float, expected: float, tolerance: float, message: String) -> void:
	if absf(actual - expected) > tolerance:
		_failures.append("%s | expected=%s actual=%s tolerance=%s" % [message, expected, actual, tolerance])


func get_failures() -> Array[String]:
	return _failures.duplicate()
