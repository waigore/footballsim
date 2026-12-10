extends GdToolsTest


class StubScreen extends Node:
	var state := LeagueUiState.new()
	var refreshed := 0

	func refresh() -> void:
		refreshed += 1


func _described() -> Dictionary:
	return {
		"title": "Premier League",
		"subtitle": "ENGLAND · TIER 1",
		"points": {"win": 3, "draw": 1},
		"tiebreakers": ["POINTS", "GOAL DIFFERENCE", "GOALS FOR", "CLUB NAME"],
		"structure": {"clubs": 20, "matchdays": 38, "groups": 1},
		"special": ["RELEGATION HANDS THE BOTTOM PLACES TO CH"],
		"banners": [],
		"continental": {"on": true, "effective": 1,
			"slots": ["UCL · LEAGUE PHASE ×4 (PLACE)", "UEL · LEAGUE PHASE ×1 (FA CUP)"],
			"notes": ["LIVE EPS · ENG / ESP"]},
		"conmebol": {},
	}


func _rows() -> Array:
	var rows: Array = []
	for index in range(20):
		rows.append({
			"club_id": "C%d" % index,
			"name": "Club %d" % index,
			"club_name": "Club %d" % index,
			"position": index + 1,
			"band": "relegation" if index >= 17 else "",
			"destination": "UCL · LEAGUE PHASE" if index < 4 else "MID-TABLE",
			"reason": "PL %d" % (index + 1),
			"provisional": index == 5,
		})
	return rows


func _view(touch: bool, cups: Dictionary = {}) -> Dictionary:
	return {
		"described": _described(),
		"projected": {"ok": true, "rows": _rows(),
			"notes": ["ENTRY ROUNDS COME FROM THE LIVE ACCESS BINDING"], "banners": []},
		"target": "PL", "focus": "C5", "rank": 6, "cups": cups, "playoff": "",
		"what_if": true, "touch": touch,
	}


func test_the_sheet_lays_out_every_club_on_desktop_and_phone() -> void:
	var sheet := LeagueRulesSheet.new()
	for vp in [Vector2(1280, 760), Vector2(360, 640)]:
		var items: Array = sheet.layout(vp, _view(vp.x < 500.0))
		var heads := 0
		var rows := 0
		var chips: Array = []
		var back := false
		for item in items:
			var entry: Dictionary = item
			var rect: Rect2 = entry["rect"]
			assert_lte(rect.end.x, vp.x + 0.5, "an item runs off the right at %s" % vp)
			match str(entry.get("kind", "")):
				"rules_head":
					heads += 1
					assert_true(bool(entry.get("sticky", false)), "the head is not sticky")
				"rules_row":
					rows += 1
					var row: Dictionary = entry["row"]
					assert_true(str(row.get("club_name", "")) != "", "a row lost its club")
				"chip":
					chips.append(str(entry.get("id", "")))
				"button":
					back = back or str(entry.get("id", "")) == "back"
		assert_eq(heads, 1, "the sheet lost its column band at %s" % vp)
		assert_eq(rows, 20, "the sheet lost a club row at %s" % vp)
		assert_true(back, "the sheet lost its BACK door at %s" % vp)
		assert_true(chips.has("rules:rank:down"), "the rank stepper is missing")
		assert_true(chips.has("rules:rank:up"), "the rank stepper is missing")
		assert_true(chips.has("rules:reset"), "the reset chip is missing")


func test_the_sheet_names_the_focused_club_and_its_cup_toggle() -> void:
	var sheet := LeagueRulesSheet.new()
	var items: Array = sheet.layout(Vector2(1280, 760), _view(false, {"FAC": "outside"}))
	var focused := 0
	var cup := ""
	for item in items:
		var entry: Dictionary = item
		if bool(entry.get("focused", false)):
			focused += 1
			assert_eq(str((entry["row"] as Dictionary).get("club_id", "")), "C5",
				"the focused row names another club")
		if str(entry.get("id", "")) == "rules:cup:FAC":
			cup = str(entry.get("label", ""))
			assert_true(bool(entry.get("selected", false)), "the chosen cup mode reads unset")
	assert_eq(focused, 1, "the sheet highlighted no club")
	assert_true(cup.find("OUTSIDE WINS") >= 0, "the cup chip does not name its mode: %s" % cup)


func test_the_board_paints_a_zone_for_every_club_name() -> void:
	var sheet := LeagueRulesSheet.new()
	var vp := Vector2(1280, 760)
	var items: Array = sheet.layout(vp, _view(false))
	sheet.settle(items, vp)
	var zones: Array = sheet.rules_layer().name_zones()
	assert_eq(zones.size(), 20, "the board lost a club name zone")
	for zone in zones:
		assert_true(str((zone as Dictionary).get("club_id", "")) != "", "a zone lost its club")


func test_the_column_band_paints_and_stays_while_the_rows_move() -> void:
	var sheet := LeagueRulesSheet.new()
	var vp := Vector2(1280, 760)
	sheet.layout(vp, _view(false))
	var board := sheet.rules_layer()
	var head: Rect2 = board.head_rect()
	assert_true(head.size.x > 0.0, "the column band painted nothing")
	print("HEAD LABELS: ", board.head_labels(), " rect ", board.head_rect())
	assert_has(board.head_labels(), "CLUB", "the column band lost its CLUB label")
	assert_has(board.head_labels(), "PROJECTED DESTINATION",
		"the column band lost its destination label")
	board.sync_sticky(140.0, 0.0)
	assert_almost_eq(board.head_rect().position.y, head.position.y + 140.0, 0.01,
		"the column band did not stick to the clip top")


func test_the_cup_chip_cycles_through_its_three_states() -> void:
	var screen := StubScreen.new()
	var cup := "rules:cup:FAC"
	assert_true(LeagueRulesDoors.press(screen, cup), "the cup chip did not answer")
	assert_eq(str((screen.state.rules["cups"] as Dictionary).get("FAC", "")), "cascade")
	LeagueRulesDoors.press(screen, cup)
	assert_eq(str((screen.state.rules["cups"] as Dictionary).get("FAC", "")), "focus")
	LeagueRulesDoors.press(screen, cup)
	assert_eq(str((screen.state.rules["cups"] as Dictionary).get("FAC", "")), "outside")
	LeagueRulesDoors.press(screen, cup)
	assert_false((screen.state.rules["cups"] as Dictionary).has("FAC"),
		"the fourth tap did not clear the cup")
	screen.free()


func test_the_playoff_chip_and_the_reset_clear_the_what_if() -> void:
	var screen := StubScreen.new()
	assert_true(LeagueRulesDoors.press(screen, "rules:playoff"), "the play-off chip did not answer")
	assert_eq(str(screen.state.rules["playoff"]), "focus")
	LeagueRulesDoors.press(screen, "rules:playoff")
	assert_eq(str(screen.state.rules["playoff"]), "other")
	LeagueRulesDoors.press(screen, "rules:playoff")
	assert_eq(str(screen.state.rules["playoff"]), "")
	screen.state.rules["cups"] = {"FAC": "outside"}
	assert_true(LeagueRulesDoors.press(screen, "rules:reset"), "the reset chip did not answer")
	assert_true((screen.state.rules["cups"] as Dictionary).is_empty(), "reset kept the cup mode")
	screen.free()


func test_an_unknown_door_is_left_to_the_other_owners() -> void:
	var screen := StubScreen.new()
	assert_false(LeagueRulesDoors.press(screen, "tbl:mode:full"),
		"the rules doors swallowed a table door")
	screen.free()
