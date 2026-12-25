extends RefCounted
## Tiny assertion collector for the custom headless test runner.

var checks: int = 0
var failures: Array[String] = []
var suite: String = ""


func begin(name: String) -> void:
	suite = name


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append("[%s] %s" % [suite, message])


func eq(actual: Variant, expected: Variant, message: String) -> void:
	checks += 1
	if actual != expected:
		failures.append("[%s] %s (expected %s, got %s)" % [suite, message, str(expected), str(actual)])


func arr_eq(actual: Variant, expected: Variant, message: String) -> void:
	checks += 1
	if actual != expected:
		failures.append("[%s] %s (expected %s, got %s)" % [suite, message, str(expected), str(actual)])


func dict_has(actual: Variant, key: Variant, message: String) -> void:
	checks += 1
	if typeof(actual) != TYPE_DICTIONARY or not (actual as Dictionary).has(key):
		failures.append("[%s] %s (missing key %s in %s)" % [suite, message, str(key), str(actual)])
