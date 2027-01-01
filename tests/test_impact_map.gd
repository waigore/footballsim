extends GdToolsTest


const SELECTOR := "res://tools/ci/select_impacted_tests.py"
const HUBS := "res://tools/arch/arch_test_hubs.toml"


func _run(args: Array) -> Dictionary:
	var out: Array = []
	var code := OS.execute("python3",
		[ProjectSettings.globalize_path(SELECTOR)] + args, out, false)
	return {"code": code, "text": "\n".join(out).strip_edges()}


func _selection(path: String) -> String:
	var result := _run([path])
	assert_eq(result["code"], 0, "the selector failed on %s: %s" % [path, result["text"]])
	return str(result["text"])


func _lines(text: String) -> Array:
	var out: Array = []
	for line in text.split("\n"):
		if not line.strip_edges().is_empty():
			out.append(line.strip_edges())
	return out


func test_check_complete_enforces_the_graph_caps() -> void:
	var result := _run(["--check-complete"])
	assert_eq(result["code"], 0,
		"the graph failed --check-complete (a non-hub file has 0 suites without "
		+ "a hub, more than 15 suites, or a bad hub pin): %s" % result["text"])


func test_a_suite_edit_runs_only_that_suite() -> void:
	var suites := _lines(_selection("tests/test_league_save.gd"))
	assert_eq(suites, ["tests/test_league_save.gd"],
		"editing one suite pulled in more: %s" % JSON.stringify(suites))


func test_a_leaf_takes_its_direct_suite() -> void:
	var suites := _lines(_selection("scripts/data/pl_stats.gd"))
	assert_true(suites.has("tests/test_pl_stats.gd"),
		"a pl_stats edit lost its own suite: %s" % JSON.stringify(suites))


func test_a_heavy_db_suite_edit_still_runs_that_suite() -> void:
	var suites := _lines(_selection("tests/test_fast_detail.gd"))
	assert_eq(suites, ["tests/test_fast_detail.gd"],
		"editing a heavy DB suite directly must still run it: %s" % JSON.stringify(suites))


func test_a_hub_runs_its_pinned_list() -> void:
	var suites := _lines(_selection("scripts/data/pl_db.gd"))
	assert_false(suites.is_empty(), "a hub edit selected no suite")
	assert_true(suites.size() <= 15,
		"a hub edit expanded to %d suites; hubs pin at most 15" % suites.size())
	assert_false(suites.has("ALL"), "a hub edit may never select ALL")


func test_hub_internals_inherit_the_hub_list() -> void:
	var suites := _lines(_selection("scripts/data/pl_repository_doors.gd"))
	assert_false(suites.is_empty(),
		"a hub-internal edit found no suite and no hub to inherit")
	assert_true(suites.size() <= 15,
		"a hub-internal edit expanded to %d suites" % suites.size())


func test_the_static_table_covers_project_files() -> void:
	var suites := _lines(_selection("project.godot"))
	assert_eq(suites, ["tests/test_hud_chrome.gd"],
		"project.godot lost its static rule: %s" % JSON.stringify(suites))


func test_a_support_fixture_uses_the_graph() -> void:
	var suites := _lines(_selection("tests/support/season_mint.gd"))
	assert_false(suites.is_empty(), "a support fixture edit selected no suite")
	assert_true(suites.size() <= 15,
		"a support fixture edit expanded to %d suites" % suites.size())


func test_selection_is_deterministic() -> void:
	var first := _selection("scripts/data/pl_repository_doors.gd")
	var second := _selection("scripts/data/pl_repository_doors.gd")
	assert_eq(first, second, "two graph selections disagreed")


func test_the_hub_allowlist_is_capped() -> void:
	var file := FileAccess.open(ProjectSettings.globalize_path(HUBS), FileAccess.READ)
	assert_not_null(file, "the hub allowlist is missing")
	var text := file.get_as_text()
	file.close()
	assert_true(text.contains("[hubs]"), "the hub allowlist lost its [hubs] table")
	assert_true(text.count('"test_') <= 21 * 15,
		"the hub allowlist pins more suites than the measured hubs allow")
