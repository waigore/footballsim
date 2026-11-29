extends GdToolsTest


const DESKTOP := Vector2(1600, 900)
const PHONE := Vector2(913, 411)
const PORTRAIT := Vector2(411, 914)
const TABLET := Vector2(1024, 600)
const VIEWPORTS := [DESKTOP, PHONE, PORTRAIT, TABLET]

var sheet = null

func before_all() -> void:
	sheet = load("res://scripts/ui/team_select.gd").new()
	add_child(sheet)
	sheet.size = DESKTOP

func after_all() -> void:
	if is_instance_valid(sheet):
		sheet.queue_free()


func _open(vp: Vector2, touch: bool = false) -> void:
	sheet.ui_scale = 1.0
	sheet.size = vp
	sheet.touch = touch
	sheet.setup("ENG-MUN1", "ENG-MCI1")
	sheet.view.settle(vp)
	sheet.buttons = sheet.view.all_buttons()


func _ids() -> Array:
	var out: Array = []
	for b in sheet.buttons:
		out.append(str(b["id"]))
	return out


func test_the_picker_starts_on_a_home_and_away_pick() -> void:
	_open(DESKTOP)
	assert_eq(sheet.home_id(), "ENG-MUN1", "the home pick did not take")
	assert_eq(sheet.away_id(), "ENG-MCI1", "the away pick did not take")


func test_every_expected_door_is_present_on_every_viewport() -> void:
	for vp in VIEWPORTS:
		_open(vp, vp.y < 620.0)
		var ids := _ids()
		for want in ["confirm", "random", "back", "league", "team_home", "team_away",
				"home_prev", "home_next", "away_prev", "away_next", "win:draw", "win:extra"]:
			assert_true(ids.has(want), "%s is missing at %s" % [want, vp])


func test_every_door_is_hittable_by_its_own_rect() -> void:
	for vp in VIEWPORTS:
		_open(vp, vp.y < 620.0)
		for item in sheet.buttons:
			var r: Rect2 = item["rect"]
			assert_gt(r.size.x, 0.0, "%s has no width at %s" % [item["id"], vp])
			assert_eq(sheet.view.hit(r.get_center()), str(item["id"]),
				"%s did not hit its own centre at %s" % [item["id"], vp])


func test_the_chrome_doors_sit_inside_the_viewport() -> void:
	for vp in VIEWPORTS:
		_open(vp, vp.y < 620.0)
		for item in sheet.buttons:
			var id := str(item["id"])
			if not id in ["back", "league", "confirm", "random"]:
				continue
			var r: Rect2 = item["rect"]
			assert_gte(r.position.x, -0.01, "%s starts off the left at %s" % [id, vp])
			assert_lte(r.end.x, vp.x + 0.01, "%s runs off the right at %s" % [id, vp])
			assert_gte(r.position.y, -0.01, "%s starts off the top at %s" % [id, vp])
			assert_lte(r.end.y, vp.y + 0.01, "%s runs off the bottom at %s" % [id, vp])


func test_the_phone_chips_and_winner_segments_meet_the_tap_floor() -> void:
	_open(PHONE, true)
	for item in sheet.buttons:
		var id := str(item["id"])
		if id.begins_with("league:") or id.begins_with("win:"):
			assert_gte((item["rect"] as Rect2).size.y, UiChrome.TAP_H,
				"%s is under a finger on the phone" % id)


func test_the_home_arrow_cycles_the_home_club() -> void:
	_open(DESKTOP)
	var before: String = sheet.home_id()
	sheet.click("home_next")
	assert_ne(sheet.home_id(), before, "the home arrow did not move the club")
	sheet.click("home_prev")
	assert_eq(sheet.home_id(), before, "the home arrow did not come back")


func test_the_winner_segment_takes_the_choice() -> void:
	_open(DESKTOP)
	assert_eq(str(sheet.winner_mode), "draw", "a friendly did not default to a draw")
	sheet.click("win:extra")
	assert_eq(str(sheet.winner_mode), "extra", "the picker did not take extra time")
	sheet.click("win:draw")
	assert_eq(str(sheet.winner_mode), "draw", "the picker did not go back to a draw")


func test_the_league_chips_switch_the_filter() -> void:
	_open(DESKTOP)
	var chip_id := ""
	for id in _ids():
		if str(id).begins_with("league:") and str(id) != "league:":
			chip_id = str(id)
			break
	assert_gt(chip_id.length(), 0, "the picker drew no competition chip")
	sheet.click(chip_id)
	assert_eq(str(sheet.league_filter), chip_id.substr(7), "the chip did not set the filter")


func test_a_press_on_empty_space_answers_nothing() -> void:
	_open(DESKTOP)
	assert_eq(sheet.view.hit(Vector2(1.0, 1.0)), "", "the corner answered a hit")


func test_the_hover_lights_the_door_under_the_pointer() -> void:
	_open(DESKTOP)
	var door: Rect2 = sheet.back_rect(DESKTOP)
	var view = sheet.view
	view.set_mouse(door.get_center())
	assert_true((view._chrome["back"] as PickerDoor).hover, "the back door did not light")
	view.set_mouse(Vector2(-50, -50))
	assert_false((view._chrome["back"] as PickerDoor).hover, "the back door stayed lit off the doors")


func test_an_empty_filter_reports_no_card_doors() -> void:
	sheet.ui_scale = 1.0
	sheet.size = DESKTOP
	sheet.league_filter = "__none__"
	sheet.ids = []
	sheet.view.settle(DESKTOP)
	sheet.buttons = sheet.view.all_buttons()
	assert_true(sheet.view._empty.visible, "the empty filter drew no message")
	for b in sheet.buttons:
		assert_false(str(b["id"]) == "team_home", "an empty filter still offered a club card")
