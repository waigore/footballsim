extends GdToolsTest


func _row(id: String, keys: Array) -> Dictionary:
	return {"cells": [id], "sort_keys": keys, "target": {"page": "player", "id": id}}


func _block(table_id: String, col_ids: Array, sortable: Array, rows: Array,
		sort_dirs: Dictionary = {}) -> Dictionary:
	return {
		"k": "table", "table_id": table_id, "cols": col_ids, "col_ids": col_ids,
		"sortable": sortable, "sort_dirs": sort_dirs, "rows": rows,
	}


func _ids(block: Dictionary) -> Array:
	var out: Array = []
	for raw in block.get("rows", []):
		out.append(str(((raw as Dictionary)["cells"] as Array)[0]))
	return out


func test_numeric_comparators_keep_signs_floats_and_zero() -> void:
	assert_eq(WikiTableSort.compare_keys(2, 10), -1, "int compare put 2 after 10")
	assert_eq(WikiTableSort.compare_keys(-5, -2), -1, "signed compare lost the sign order")
	assert_eq(WikiTableSort.compare_keys(0, 0), 0, "equal ints did not tie")
	assert_eq(WikiTableSort.compare_keys(1.5, 1.4), 1, "float compare was wrong")
	assert_eq(WikiTableSort.compare_keys(-2.5, 0.0), -1, "negative float compare was wrong")
	assert_false(WikiTableSort.is_empty(0), "zero was treated as empty")
	assert_false(WikiTableSort.is_empty(0.0), "zero float was treated as empty")


func test_date_and_text_comparators_sort_by_value() -> void:
	assert_eq(WikiTableSort.compare_keys("2026-08-02", "2026-09-01"), -1,
		"ISO dates did not compare chronologically")
	assert_eq(WikiTableSort.compare_keys("2026-09-01", "2026-09-01"), 0, "equal dates tied wrongly")
	assert_eq(WikiTableSort.compare_keys("alpha", "BETA"), -1,
		"text did not compare case-insensitively")
	assert_true(WikiTableSort.is_iso_date("2026-08-01"), "an ISO date was not recognised")
	assert_false(WikiTableSort.is_iso_date("19/JUL/2026"), "a formatted date read as ISO")
	assert_false(WikiTableSort.is_iso_date("GW 10"), "a gameweek read as ISO")


func test_position_ranks_follow_football_order() -> void:
	var gk: int = int(WikiTableSort.pos_rank("GK"))
	var cb: int = int(WikiTableSort.pos_rank("CB"))
	var cam: int = int(WikiTableSort.pos_rank("CAM"))
	var st: int = int(WikiTableSort.pos_rank("ST"))
	assert_true(gk < cb, "a keeper did not rank before a defender")
	assert_true(cb < cam, "a defender did not rank before a midfielder")
	assert_true(cam < st, "a midfielder did not rank before a striker")
	assert_eq(int(WikiTableSort.pos_rank("ATT")), int(WikiTableSort.pos_rank("FWD")),
		"ATT did not map to the FWD group")
	assert_null(WikiTableSort.pos_rank(""), "a blank role did not stay empty")


func test_empty_sentinels_cover_blank_dash_and_to_play() -> void:
	for value in [null, "", "   ", "—", "TO PLAY"]:
		assert_true(WikiTableSort.is_empty(value), "%s did not read as empty" % str(value))
	for value in [0, "0", "A", "FRESH", "2026-08-01"]:
		assert_false(WikiTableSort.is_empty(value), "%s wrongly read as empty" % str(value))


func test_natural_direction_uses_types_and_explicit_overrides() -> void:
	var rows: Array = [
		_row("a", [10, "2026-08-01", "alpha"]),
		_row("b", [2, "2026-09-01", "beta"]),
	]
	var block := _block("t.nat", ["num", "date", "text"], [true, true, true], rows,
		{"num": "asc"})
	assert_eq(WikiTableSort.natural_dir(block, "num", 0), "asc",
		"an explicit sort_dirs entry was ignored")
	assert_eq(WikiTableSort.natural_dir(block, "date", 1), "desc",
		"an ISO date did not default newest first")
	assert_eq(WikiTableSort.natural_dir(block, "text", 2), "asc",
		"text did not default A-Z")
	var plain := _block("t.plain", ["num", "date", "text"], [true, true, true], rows)
	assert_eq(WikiTableSort.natural_dir(plain, "num", 0), "desc",
		"a number did not default high-to-low")


func test_apply_blocks_sorts_numbers_dates_text_and_signed_values() -> void:
	var rows: Array = [
		_row("b", [2, "2026-08-05", "beta", -50]),
		_row("a", [10, "2026-09-01", "Alpha", 20]),
		_row("c", [0, "2026-07-01", "gamma", -2]),
	]
	var block := _block("t.sort", ["num", "date", "text", "amount"],
		[true, true, true, true], rows)
	WikiTableSort.apply_blocks([block], {"t.sort": {"col": "num", "dir": "desc"}})
	assert_eq(_ids(block), ["a", "b", "c"], "numeric descending order was wrong")
	assert_eq(str(block.get("sort_col", "")), "num", "the sort column was not recorded")
	assert_eq(str(block.get("sort_dir", "")), "desc", "the sort direction was not recorded")
	WikiTableSort.apply_blocks([block], {"t.sort": {"col": "date", "dir": "asc"}})
	assert_eq(_ids(block), ["c", "b", "a"], "date ascending order was wrong")
	WikiTableSort.apply_blocks([block], {"t.sort": {"col": "text", "dir": "asc"}})
	assert_eq(_ids(block), ["a", "b", "c"], "text A-Z order was wrong")
	WikiTableSort.apply_blocks([block], {"t.sort": {"col": "amount", "dir": "desc"}})
	assert_eq(_ids(block), ["a", "c", "b"], "signed amounts did not sort numerically")
	WikiTableSort.apply_blocks([block], {"t.sort": {"col": "amount", "dir": "asc"}})
	assert_eq(_ids(block), ["b", "c", "a"], "signed amounts did not sort ascending")


func test_apply_blocks_puts_empties_last_in_both_directions() -> void:
	var rows: Array = [
		_row("empty-dash", ["—"]),
		_row("three", [3]),
		_row("zero", [0]),
		_row("to-play", ["TO PLAY"]),
		_row("one", [1]),
		_row("null", [null]),
		_row("blank", ["  "]),
	]
	var block := _block("t.empty", ["n"], [true], rows)
	WikiTableSort.apply_blocks([block], {"t.empty": {"col": "n", "dir": "desc"}})
	assert_eq(_ids(block), ["three", "one", "zero", "empty-dash", "to-play", "null", "blank"],
		"descending order did not keep empties last in builder order")
	WikiTableSort.apply_blocks([block], {"t.empty": {"col": "n", "dir": "asc"}})
	assert_eq(_ids(block), ["zero", "one", "three", "empty-dash", "to-play", "null", "blank"],
		"ascending order did not keep empties last in builder order")


func test_equal_keys_keep_the_builder_order() -> void:
	var rows: Array = [
		_row("first", [5]),
		_row("second", [5]),
		_row("third", [5]),
	]
	var block := _block("t.tie", ["n"], [true], rows)
	WikiTableSort.apply_blocks([block], {"t.tie": {"col": "n", "dir": "desc"}})
	assert_eq(_ids(block), ["first", "second", "third"], "descending ties reordered rows")
	WikiTableSort.apply_blocks([block], {"t.tie": {"col": "n", "dir": "asc"}})
	assert_eq(_ids(block), ["first", "second", "third"], "ascending ties reordered rows")


func test_apply_blocks_ignores_unknown_tables_and_non_sortable_columns() -> void:
	var rows: Array = [_row("b", [2, "x"]), _row("a", [10, "y"])]
	var block := _block("t.guard", ["n", "action"], [true, false], rows)
	WikiTableSort.apply_blocks([block], {"other.table": {"col": "n", "dir": "desc"}})
	assert_eq(_ids(block), ["b", "a"], "an unknown table id reordered rows")
	assert_eq(str(block.get("sort_col", "x")), "", "an unknown table kept a sort column")
	WikiTableSort.apply_blocks([block], {"t.guard": {"col": "action", "dir": "asc"}})
	assert_eq(_ids(block), ["b", "a"], "a non-sortable column reordered rows")
	WikiTableSort.apply_blocks([block], {"t.guard": {"col": "missing", "dir": "asc"}})
	assert_eq(_ids(block), ["b", "a"], "a missing column reordered rows")
	WikiTableSort.apply_blocks([block], {"t.guard": {"col": "", "dir": "asc"}})
	assert_eq(_ids(block), ["b", "a"], "an empty column reordered rows")
	WikiTableSort.apply_blocks([block], {"t.guard": {"col": "n", "dir": "desc"}})
	assert_eq(_ids(block), ["a", "b"], "the valid sort did not apply")
	WikiTableSort.apply_blocks([block], {"t.guard": {"col": "action", "dir": "asc"}})
	assert_eq(_ids(block), ["b", "a"], "a hidden saved column did not restore builder order")
	assert_eq(str(block.get("sort_col", "x")), "",
		"a hidden saved column did not clear the recorded sort column")


func test_apply_blocks_reports_only_order_and_keeps_row_payloads() -> void:
	var rows: Array = [
		_row("b", [2]),
		_row("a", [10]),
	]
	var first: Dictionary = rows[0]
	var block := _block("t.keep", ["n"], [true], rows)
	var cells_before: Array = (first["cells"] as Array).duplicate()
	var target_before: Dictionary = (first["target"] as Dictionary).duplicate()
	var saved := {"t.keep": {"col": "n", "dir": "desc"}}
	WikiTableSort.apply_blocks([block], saved)
	assert_eq(block["rows"][1], first, "sorting replaced a row dictionary")
	assert_eq(first["cells"], cells_before, "sorting mutated a row's cells")
	assert_eq(first["target"], target_before, "sorting mutated a row's target")
	assert_eq(saved, {"t.keep": {"col": "n", "dir": "desc"}},
		"applying a sort modified the saved preference map")


func test_multi_block_tables_with_one_id_sort_together() -> void:
	var one := _block("team.lists", ["n"], [true], [_row("b", [2]), _row("a", [10])])
	var two := _block("team.lists", ["n"], [true], [_row("d", [4]), _row("c", [40])])
	WikiTableSort.apply_blocks([one, two], {"team.lists": {"col": "n", "dir": "desc"}})
	assert_eq(_ids(one), ["a", "b"], "the first shared-id block did not sort")
	assert_eq(_ids(two), ["c", "d"], "the second shared-id block did not sort")


func test_two_state_toggle_and_next_column_reset() -> void:
	var rows: Array = [_row("a", [10, "2026-08-01", "alpha"]), _row("b", [2, "2026-09-01", "beta"])]
	var block := _block("t.toggle", ["num", "date", "text"], [true, true, true], rows)
	var blocks := [block]
	var sorts := {}
	var first := WikiTableSort.next(sorts, blocks, "t.toggle", "num")
	assert_eq(first, {"col": "num", "dir": "desc"}, "the first press did not pick natural order")
	sorts["t.toggle"] = first
	var second := WikiTableSort.next(sorts, blocks, "t.toggle", "num")
	assert_eq(second, {"col": "num", "dir": "asc"}, "the second press did not flip direction")
	sorts["t.toggle"] = second
	var back := WikiTableSort.next(sorts, blocks, "t.toggle", "num")
	assert_eq(back, {"col": "num", "dir": "desc"}, "the third press did not flip back")
	var other := WikiTableSort.next(sorts, blocks, "t.toggle", "text")
	assert_eq(other, {"col": "text", "dir": "asc"},
		"a new column did not use its own natural direction")
	assert_true(WikiTableSort.next(sorts, blocks, "missing", "num").is_empty(),
		"an unknown table produced a sort")
	assert_true(WikiTableSort.next(sorts, blocks, "t.toggle", "missing").is_empty(),
		"a missing column produced a sort")
	assert_true(WikiTableSort.next(sorts, blocks, "t.toggle", "").is_empty(),
		"an empty column produced a sort")
