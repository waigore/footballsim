extends GdToolsTest


const DESKTOP := Vector2(1600, 900)
const PHONE := Vector2(913, 411)
const VIEWPORTS := [DESKTOP, PHONE]

var sheet := LeaguePlayerInterestSheet.new()
var brief := LeaguePlayerBrief.new()


func before_all() -> void:
	add_child(sheet.strip)


func after_all() -> void:
	if is_instance_valid(sheet.strip):
		sheet.strip.queue_free()


func _player(id: String, name: String = "Marcus Rashford", pos: String = "ST",
		ovr: int = 82) -> Dictionary:
	return {"id": id, "name": name, "pos": pos, "ovr": ovr, "club_id": "ENG-MUN1",
		"club": "Manchester United", "next": "v MCI · 12/AUG", "status": "IN DEMAND · 3 BIDS"}


func _view(extra: Dictionary = {}) -> Dictionary:
	var view := {"query": "", "players": [_player("P-1")], "results": [], "page": 0,
		"pages": 1, "total": 1, "touch": false, "focus": ""}
	view.merge(extra, true)
	return view


func _open(vp: Vector2, view: Dictionary) -> Array:
	sheet.strip.size = vp
	var items: Array = sheet.layout(vp, view)
	sheet.settle(items, vp)
	return items


func _of_kind(items: Array, kind: String) -> Array:
	var out: Array = []
	for item in items:
		if str((item as Dictionary).get("kind", "")) == kind:
			out.append(item)
	return out


func test_the_sheet_lays_a_search_field_a_caption_and_the_player_row() -> void:
	for vp in VIEWPORTS:
		var items := _open(vp, _view())
		assert_eq(_of_kind(items, "field").size(), 1, "the sheet has no search field")
		assert_eq(str((_of_kind(items, "field")[0] as Dictionary)["id"]),
			"player_interest:search", "the field id drifted")
		assert_eq(_of_kind(items, "player").size(), 1, "the sheet has no player row")
		assert_eq(_of_kind(items, "caption").size(), 1, "the sheet has no caption")


func test_the_row_carries_the_player_door_and_a_remove_door_inside_it() -> void:
	var items := _open(DESKTOP, _view())
	var rows := _of_kind(items, "player")
	assert_eq(str((rows[0] as Dictionary)["id"]), "player:P-1", "the row lost its player door")
	var removes := _of_kind(items, "remove")
	assert_eq(removes.size(), 1, "the row has no remove door")
	var row_rect: Rect2 = (rows[0] as Dictionary)["rect"]
	var remove_rect: Rect2 = (removes[0] as Dictionary)["rect"]
	assert_true(row_rect.encloses(remove_rect), "the remove door escaped its row")


func test_an_empty_shortlist_shows_the_empty_note() -> void:
	for vp in VIEWPORTS:
		var touch: bool = vp == PHONE
		var items := _open(vp, _view({"players": [], "total": 0, "touch": touch}))
		var notes := _of_kind(items, "note")
		assert_eq(notes.size(), 1, "an empty shortlist has no note")
		assert_eq(str((notes[0] as Dictionary)["label"]),
			LeaguePlayerInterestSheet.empty_note(touch), "the note used the wrong copy")


func test_the_empty_note_offers_long_press_on_touch() -> void:
	assert_true("long-press" in LeaguePlayerInterestSheet.empty_note(true),
		"the phone note does not mention long-press")
	assert_true("hold" in LeaguePlayerInterestSheet.empty_note(false),
		"the desktop note does not mention hold")


func test_search_results_add_a_player() -> void:
	var items := _open(DESKTOP, _view({"query": "mar", "results": [_player("P-1")]}))
	var results := _of_kind(items, "player_result")
	assert_eq(results.size(), 1, "the search result did not lay out")
	assert_eq(str((results[0] as Dictionary)["id"]), "pint:add:P-1",
		"the result lost its add door")


func test_paging_appears_above_one_page_and_points_forward() -> void:
	var items := _open(DESKTOP, _view({"pages": 3, "page": 0}))
	var doors: Array = []
	for item in items:
		var id := str((item as Dictionary).get("id", ""))
		if id.begins_with("pint:page:"):
			doors.append(id)
	assert_true(doors.has("pint:page:next"), "page one offers no NEXT")
	assert_false(doors.has("pint:page:prev"), "page one offers a PREV door")


func test_a_single_page_hides_the_pager() -> void:
	var items := _open(DESKTOP, _view({"pages": 1}))
	for item in items:
		assert_false(str((item as Dictionary).get("id", "")).begins_with("pint:page:"),
			"a single page still shows pager doors")


func test_the_last_page_offers_no_next() -> void:
	var items := _open(DESKTOP, _view({"pages": 3, "page": 2}))
	var doors: Array = []
	for item in items:
		var id := str((item as Dictionary).get("id", ""))
		if id.begins_with("pint:page:"):
			doors.append(id)
	assert_true(doors.has("pint:page:prev"), "the last page offers no PREV")
	assert_false(doors.has("pint:page:next"), "the last page still offers NEXT")


func test_the_view_clamps_a_page_past_the_end() -> void:
	assert_eq(LeaguePlayerInterestView.page_of(9, 45), 2, "a page past the end clamped wrong")
	assert_eq(LeaguePlayerInterestView.page_of(0, 0), 0, "an empty shortlist has a stray page")
	assert_eq(LeaguePlayerInterestView.pages_of(0), 1, "an empty shortlist shows no page")
	assert_eq(LeaguePlayerInterestView.pages_of(21), 2, "twenty-one players did not page")


func test_the_brief_lists_retired_players_with_both_doors() -> void:
	var updates := [{"player_name": "Old Man", "age": 41, "last_club_name": "Manchester United"}]
	var items: Array = brief.layout(DESKTOP, {"updates": updates, "touch": false})
	var ids: Array = []
	for item in items:
		ids.append(str((item as Dictionary).get("id", "")))
	assert_true(ids.has("pbrief:continue"), "the brief has no CONTINUE door")
	assert_true(ids.has("pbrief:open"), "the brief has no PLAYERS OF INTEREST door")


func test_the_form_band_marks_green_neutral_and_red() -> void:
	assert_eq(WikiPlayer.form_band(8.0), "good", "a high rating is not green")
	assert_eq(WikiPlayer.form_band(6.5), "neutral", "a middling rating is not neutral")
	assert_eq(WikiPlayer.form_band(5.0), "poor", "a low rating is not red")


func _player_page(id: String) -> Dictionary:
	return {"page": WikiModel.PLAYER, "id": id}


func _team_page(id: String) -> Dictionary:
	return {"page": WikiModel.TEAM, "id": id}


func test_the_star_door_recognises_a_player_page() -> void:
	assert_true(WikiInterest.is_player(_player_page("P-1")), "a player page is not a player")
	assert_false(WikiInterest.is_player(_team_page("ENG-MUN1")), "a team page read as a player")


func test_the_player_door_labels_star_and_clears_the_slot() -> void:
	var back := Rect2(24.0, 10.0, 104.0, 34.0)
	var close := Rect2(600.0, 10.0, 44.0, 34.0)
	var r := WikiInterest.rect(Vector2(660.0, 400.0), back, close)
	assert_gte(r.position.x, back.end.x + 8.0, "the star door crowds BACK")
	assert_eq(r.size.y, back.size.y, "the star door is not on the header row")
	assert_eq(WikiInterest.rect(Vector2(260.0, 400.0), back, close).size.x, 0.0,
		"a narrow sheet still placed the star door")


func test_the_player_door_carries_a_player_address() -> void:
	var page := _player_page("P-1")
	var door := WikiInterest.door(page, null, Vector2(660.0, 400.0),
		Rect2(24.0, 10.0, 104.0, 34.0), Rect2(600.0, 10.0, 44.0, 34.0))
	assert_true(door.is_empty(), "a door appeared outside a season")
	assert_eq(WikiInterest.target(page, null), "", "a page outside a season carries a door")

