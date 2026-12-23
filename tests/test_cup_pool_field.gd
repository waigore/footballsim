extends GdToolsTest


func test_head_and_tail_take_the_ends() -> void:
	var clubs: Array = ["a", "b", "c", "d"]
	assert_eq(LeagueCupPoolRows.head(clubs, 2).keys(), ["a", "b"], "head did not take the front")
	assert_eq(LeagueCupPoolRows.tail(clubs, 2).keys(), ["c", "d"], "tail did not take the back")
	assert_eq(LeagueCupPoolRows.head(clubs, 0).keys(), [], "head did not empty on zero")
	assert_eq(LeagueCupPoolRows.tail(clubs, 9).keys(), clubs, "tail did not clamp to the field")


func test_filled_to_keeps_the_seed_and_never_passes_the_need() -> void:
	var clubs: Array = ["a", "b", "c", "d"]
	assert_eq(LeagueCupPoolRows.filled_to(["b"], clubs, 3).keys(), ["b", "a", "c"],
		"filled_to did not keep the seed first then fill from the field")
	assert_eq(LeagueCupPoolRows.filled_to(["a", "b"], clubs, 1).keys(), ["a", "b"],
		"filled_to trimmed a seed that already met the need")


func test_row_keeps_the_pool_contract() -> void:
	var row := LeagueCupPoolRows.row("FAC", "ENG-MUN1", "R1", "TIER")
	assert_eq(str(row.get("comp", "")), "FAC", "row lost the competition")
	assert_eq(str(row.get("club", "")), "ENG-MUN1", "row lost the club")
	assert_eq(str(row.get("role", "")), "R1", "row lost the round")
	assert_eq(str(row.get("source", "")), "TIER", "row lost the source")
