extends GdToolsTest


func _vp() -> Vector2:
	return Vector2(1600, 900)


func test_the_board_sheets_share_one_back_door_and_meta() -> void:
	var base := LeagueBoardSheet.new()
	assert_eq(base._chrome_meta({"date": "2026-08-15"}), "2026-08-15",
		"the shared chrome lost the date it paints")
	assert_eq(LeagueNewsSheet.new()._chrome_meta({"count": 4}), "4 ITEMS",
		"the news chrome lost its item count")
	var titles: Array = [
		[LeagueDealSheet.new(), "DEAL"],
		[LeagueJobPickSheet.new(), "APPOINT"],
		[LeagueJobSheet.new(), "JOB"],
		[LeagueJobsSheet.new(), "JOBS"],
		[LeagueNewsSheet.new(), "MARKET NEWS"],
		[LeagueTransferSheet.new(), "TRANSFERS"],
		[LeagueWarSheet.new(), "WAR"],
	]
	for pair in titles:
		var sheet: LeagueBoardSheet = pair[0]
		assert_eq(sheet._chrome_title({}), pair[1], "a board sheet lost its chrome title")


func test_every_board_sheet_starts_on_its_back_door() -> void:
	var views: Array = [
		[LeagueDealSheet.new(), {"empty": true}],
		[LeagueJobSheet.new(), {"empty": true}],
		[LeagueJobsSheet.new(), {}],
		[LeagueJobPickSheet.new(), {"club_id": ""}],
		[LeagueNewsSheet.new(), {"feed": []}],
		[LeagueTransferSheet.new(), {"windows": [], "any_open": false}],
		[LeagueWarSheet.new(), {"empty": true}],
	]
	for pair in views:
		var sheet: LeagueBoardSheet = pair[0]
		var items: Array = sheet.layout(_vp(), pair[1])
		assert_eq(str(items[0]["id"]), "back", "a board sheet lost its back door")
		assert_true(items.size() > 1, "a board sheet laid out no body")


func test_a_deal_sheet_spells_out_its_refusal_and_free_agent_escape() -> void:
	var sheet := LeagueDealSheet.new()
	var view := {"touch": false, "empty": false, "deal": {"player_id": "P1"},
		"state": "refused", "reason": "wages", "date": "2026-08-15", "terms": [],
		"checks": [], "timeline": [], "can_act": true}
	assert_true(_has_note(sheet.layout(_vp(), view), "WAGES"),
		"a deal sheet lost its refusal line")
	view["can_act"] = false
	view["free_agent"] = true
	assert_true(_has_note(sheet.layout(_vp(), view), "A FREE AGENT"),
		"a deal sheet hid the free-agent escape")


func test_a_job_sheet_lays_out_an_open_book() -> void:
	var view := {"touch": false, "empty": false, "title": "A job", "state": "open",
		"date": "2026-08-15", "terms": [], "searching": false, "timeline": [],
		"seated": false, "club_id": "C1"}
	var items: Array = LeagueJobSheet.new().layout(_vp(), view)
	assert_true(items.size() > 1, "an open job sheet laid out no body")


func _has_note(items: Array, needle: String) -> bool:
	for item in items:
		var row: Dictionary = item
		if str(row.get("kind", "")) != "note":
			continue
		if str(row.get("label", "")).find(needle) >= 0:
			return true
	return false
