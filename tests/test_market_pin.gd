extends GdToolsTest


func _rows(ids: Array, key: String = "player_id") -> Array:
	var out: Array = []
	for i in range(ids.size()):
		out.append({key: str(ids[i]), "n": i})
	return out


func test_partition_puts_starred_first_and_keeps_peer_order() -> void:
	var rows := _rows(["A", "B", "C", "D"])
	var starred := {"C": true}
	var out := MarketPin.partition(rows, starred, "player_id")
	assert_eq(str(out[0]["player_id"]), "C", "a starred row did not lead")
	assert_eq([str((out[1] as Dictionary)["player_id"]), str((out[2] as Dictionary)["player_id"]),
		str((out[3] as Dictionary)["player_id"])], ["A", "B", "D"],
		"the non-starred peers lost their order")


func test_partition_is_stable_within_each_group() -> void:
	var rows := _rows(["A", "B", "C", "D", "E"])
	var starred := {"B": true, "D": true}
	var out := MarketPin.partition(rows, starred, "player_id")
	var order: Array = []
	for row in out:
		order.append(str((row as Dictionary)["player_id"]))
	assert_eq(order, ["B", "D", "A", "C", "E"],
		"the starred or non-starred peers drifted from their order")


func test_an_empty_starred_set_keeps_the_input() -> void:
	var rows := _rows(["A", "B", "C"])
	var out := MarketPin.partition(rows, {}, "player_id")
	assert_eq(out.size(), 3, "an empty star set dropped rows")
	assert_eq(str(out[0]["player_id"]), "A", "an empty star set reordered rows")


func test_an_empty_id_is_never_pinned() -> void:
	var rows := [{"player_id": "", "n": 0}, {"player_id": "A", "n": 1}]
	var out := MarketPin.partition(rows, {"A": true}, "player_id")
	assert_eq(str(out[0]["player_id"]), "A", "the starred row did not lead")
	assert_eq(str(out[1]["player_id"]), "", "the club-only row moved ahead of a starred row")


func test_paging_clamps_and_slices() -> void:
	var rows := _rows(["1", "2", "3", "4", "5"])
	var first := MarketPin.page(rows, 0, 2)
	assert_eq(int(first["total"]), 5, "the page lost the total")
	assert_eq(int(first["pages"]), 3, "five rows at two a page is not three pages")
	assert_eq((first["rows"] as Array).size(), 2, "page one is not full")
	var last := MarketPin.page(rows, 2, 2)
	assert_eq((last["rows"] as Array).size(), 1, "the last page is not short")
	var over := MarketPin.page(rows, 9, 2)
	assert_eq(int(over["page"]), 2, "a page past the end did not clamp")


func test_a_short_band_is_one_page() -> void:
	var page := MarketPin.page(_rows(["A"]), 0, 8)
	assert_eq(int(page["pages"]), 1, "a short band paged")
	assert_eq(int(page["total"]), 1, "a short band lost its total")


func test_an_empty_band_is_one_page() -> void:
	var page := MarketPin.page([], 3, 8)
	assert_eq(int(page["pages"]), 1, "an empty band showed no page")
	assert_eq(int(page["page"]), 0, "an empty band landed off page one")
	assert_eq((page["rows"] as Array).size(), 0, "an empty band carried rows")


func test_starred_set_keys_the_ids() -> void:
	var marks := MarketPin.starred_set(["A", "B"])
	assert_true(marks.has("A"), "the star set dropped A")
	assert_true(marks.has("B"), "the star set dropped B")
	assert_false(marks.has("C"), "the star set invented C")
