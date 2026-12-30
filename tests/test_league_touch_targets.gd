extends GdToolsTest


const VP := Vector2(1280, 2800)


func _door(id: String, rect: Rect2) -> Dictionary:
	return {"id": id, "kind": "", "rect": rect}


func _find(items: Array, id: String) -> Dictionary:
	for item in items:
		if str((item as Dictionary).get("id", "")) == id:
			return item
	return {}


func test_a_loose_name_door_grows_to_the_touch_floor_around_the_name() -> void:
	var name_rect := Rect2(100, 200, 12, 16)
	var out := NameTapFit.fit([_door("club:A", name_rect)], [])
	assert_eq(out.size(), 1, "the name door was dropped")
	var rect: Rect2 = out[0]["rect"]
	assert_true(rect.size.y >= UiTokens.TAP_H, "the name door stayed short")
	assert_true(rect.size.x >= NameTapFit.TAP_W, "the name door stayed narrow")
	assert_true(rect.encloses(name_rect), "the grown door no longer covers the name")
	assert_eq(rect.get_center(), name_rect.get_center(), "the grown door drifted off the name")


func test_a_name_door_stays_inside_its_card() -> void:
	var card := Rect2(24, 100, 500, 48)
	var name_rect := Rect2(30, 102, 60, 16)
	var out := NameTapFit.fit([_door("club:A", name_rect)], [_door("match:1", card)])
	var rect: Rect2 = out[0]["rect"]
	assert_true(card.encloses(rect), "the grown door spilled out of its card")
	assert_true(rect.size.y >= UiTokens.TAP_H, "the name door stayed short inside the card")
	assert_true(rect.encloses(name_rect), "the clamped door no longer covers the name")


func test_a_name_inside_a_row_for_the_same_club_adds_no_door() -> void:
	var row := Rect2(24, 100, 900, 48)
	var out := NameTapFit.fit([_door("club:A", Rect2(80, 116, 40, 15))], [_door("club:A", row)])
	assert_true(out.is_empty(), "a redundant name door was kept over its own row")


func test_a_grown_name_door_slides_off_a_neighbouring_toggle() -> void:
	var name_rect := Rect2(400, 116, 12, 16)
	var toggle := Rect2(413, 100, 44, 44)
	var out := NameTapFit.fit([_door("club:A", name_rect)], [_door("toggle:x", toggle)])
	var rect: Rect2 = out[0]["rect"]
	assert_false(rect.intersects(toggle), "the grown door still covers the toggle")
	assert_true(rect.encloses(name_rect), "sliding the door uncovered the name")
	var left := Rect2(360, 100, 39, 44)
	out = NameTapFit.fit([_door("club:A", name_rect)], [_door("toggle:y", left)])
	rect = out[0]["rect"]
	assert_false(rect.intersects(left), "the grown door still covers the left toggle")
	assert_true(rect.encloses(name_rect), "sliding right uncovered the name")


func test_a_grown_name_door_slides_under_a_toggle_above() -> void:
	var card := Rect2(24, 90, 700, 108)
	var name_rect := Rect2(400, 150, 40, 16)
	var toggle := Rect2(360, 100, 74, 44)
	var out := NameTapFit.fit([_door("club:A", name_rect)],
		[_door("fixture:x", card), _door("toggle:x", toggle)])
	var rect: Rect2 = out[0]["rect"]
	assert_false(rect.intersects(toggle), "the grown door still covers the toggle above")
	assert_true(rect.encloses(name_rect), "moving the door down uncovered the name")
	assert_true(card.encloses(rect), "the moved door spilled out of its card")


func test_pinned_doors_never_host_or_push_a_name_door() -> void:
	var name_rect := Rect2(100, 200, 40, 16)
	var pinned := {"id": "back", "pinned": true, "rect": Rect2(0, 180, 300, 60)}
	var out := NameTapFit.fit([_door("club:A", name_rect)], [pinned, "noise"])
	var rect: Rect2 = out[0]["rect"]
	assert_eq(rect.get_center(), name_rect.get_center(), "a pinned door moved the name door")


func test_stats_rows_and_team_field_meet_the_touch_floor() -> void:
	var view := {"touch": true, "filters": {"stat": "goals"}, "competitions": [],
		"reports": [{"date": "2026-07-07", "matchday": 1, "played": 3, "leagues": []}],
		"leaders": [{"player_id": "p1", "club_id": "ENG-ARS1", "name": "A", "goals": 2}]}
	var items := LeagueStatsSheet.new().layout(VP, view)
	for id in ["statsteam", "statsday:2026-07-07", "player:p1", "club:ENG-ARS1"]:
		var item := _find(items, id)
		assert_false(item.is_empty(), "%s is missing" % id)
		assert_true((item["rect"] as Rect2).size.y >= UiTokens.TAP_H, "%s is under the touch floor" % id)
	view["touch"] = false
	items = LeagueStatsSheet.new().layout(VP, view)
	assert_eq((_find(items, "player:p1")["rect"] as Rect2).size.y,
		StatsBoardRows.LEADER_H,
		"desktop leader rows changed height")


func test_the_reveal_draw_chip_meets_the_touch_floor_inside_its_card() -> void:
	var view := {"touch": true, "cups": [{"id": "FAC", "pending_draw": true}]}
	var items := LeagueCupsSheet.new().cups_layout(VP, view)
	var chip: Rect2 = _find(items, "cupdraw:FAC")["rect"]
	var card: Rect2 = _find(items, "cup:FAC")["rect"]
	assert_true(chip.size.y >= UiTokens.TAP_H, "the reveal-draw chip is under the touch floor")
	assert_true(card.encloses(chip), "the reveal-draw chip spilled out of its card")


func test_interest_search_fields_meet_the_touch_floor() -> void:
	var items := InterestSheet.new().row_lane(VP, {"touch": true}, "interest:search", "SEARCH")
	assert_true((_find(items, "interest:search")["rect"] as Rect2).size.y >= UiTokens.TAP_H,
		"the interest search field is under the touch floor")
	assert_eq(InterestSheet.field_h(false), LeagueExtra.FIELD_H, "the desktop field height changed")
