extends GdToolsTest


func test_an_exact_route_passes_an_empty_rest() -> void:
	var seen: Array = []
	var routes := {
		"open": func(_target: Object, rest: String) -> bool:
			seen.append(rest)
			return true,
	}
	assert_true(DoorRoutes.press(routes, self, "open"), "the exact route was not claimed")
	assert_eq(seen, [""], "the exact route did not receive an empty rest")


func test_a_prefix_route_receives_the_tail() -> void:
	var seen: Array = []
	var routes := {
		"club:": func(_target: Object, rest: String) -> bool:
			seen.append(rest)
			return true,
	}
	assert_true(DoorRoutes.press(routes, self, "club:ENG-ARS1"), "the prefix route was not claimed")
	assert_eq(seen, ["ENG-ARS1"], "the prefix route lost its tail")


func test_the_first_matching_prefix_in_table_order_wins() -> void:
	var seen: Array = []
	var routes := {
		"tab:": func(_target: Object, rest: String) -> bool:
			seen.append("short:" + rest)
			return true,
		"tab:league:": func(_target: Object, rest: String) -> bool:
			seen.append("long:" + rest)
			return true,
	}
	assert_true(DoorRoutes.press(routes, self, "tab:league:PL"), "the nested prefix was not claimed")
	assert_eq(seen, ["short:league:PL"], "the dispatch order changed from table order")


func test_a_colonless_key_is_exact_only() -> void:
	var routes := {
		"open": func(_target: Object, _rest: String) -> bool:
			return true,
	}
	assert_false(DoorRoutes.press(routes, self, "open:x"), "a colonless key claimed a longer id")


func test_an_unknown_id_is_refused() -> void:
	assert_false(DoorRoutes.press({}, self, "nothing"), "an empty table claimed an id")
	var routes := {
		"known:": func(_target: Object, _rest: String) -> bool:
			return true,
	}
	assert_false(DoorRoutes.press(routes, self, "other:x"), "a foreign id was claimed")


func test_a_handler_result_is_preserved_and_a_void_handler_claims() -> void:
	var routes := {
		"refuse": func(_target: Object, _rest: String) -> bool:
			return false,
		"void:": func(_target: Object, _rest: String) -> void:
			pass,
	}
	assert_false(DoorRoutes.press(routes, self, "refuse"), "a refusing handler still claimed")
	assert_true(DoorRoutes.press(routes, self, "void:x"), "a void handler did not claim")
