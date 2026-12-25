extends SceneTree
## Headless core test runner.
## Usage: godot --headless --path . --script res://tests/run_tests.gd

const TestContext = preload("res://tests/test_ctx.gd")
const TEST_SCRIPTS: Array = [
	preload("res://tests/test_feed.gd"),
	preload("res://tests/test_corridors.gd"),
	preload("res://tests/test_rules.gd"),
	preload("res://tests/test_solver.gd"),
	preload("res://tests/test_validator.gd"),
	preload("res://tests/test_properties.gd"),
	preload("res://tests/test_timer.gd"),
	preload("res://tests/test_layout_generator.gd"),
	preload("res://tests/test_save.gd"),
	preload("res://tests/test_scoring.gd"),
	preload("res://tests/test_calibration.gd"),
	preload("res://tests/test_progression.gd"),
	preload("res://tests/test_pipeline.gd"),
]


func _initialize() -> void:
	var ctx = TestContext.new()
	var start_checks: int = 0
	print("Running Operator core tests (Godot %s)" % Engine.get_version_info()["string"])
	for script in TEST_SCRIPTS:
		var checks_before: int = ctx.checks
		var failures_before: int = ctx.failures.size()
		script.run(ctx)
		var suite_checks: int = ctx.checks - checks_before
		var suite_failures: int = ctx.failures.size() - failures_before
		var status: String = "PASS" if suite_failures == 0 else "FAIL"
		print("  %s  %-24s %4d checks, %d failure(s)" % [status, str(ctx.suite), suite_checks, suite_failures])
	if ctx.failures.is_empty():
		print("All tests passed: %d checks, 0 failures" % ctx.checks)
		quit(0)
	else:
		print("FAILED: %d checks, %d failure(s)" % [ctx.checks, ctx.failures.size()])
		for failure in ctx.failures:
			print("  - " + failure)
		quit(1)
