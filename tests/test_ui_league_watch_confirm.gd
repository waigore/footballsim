extends GdToolsTest


var sheet: LeagueWatchConfirm = null
var screen: FakeScreen = null


func before_all() -> void:
	sheet = LeagueWatchConfirm.new()
	add_child(sheet)


func before_each() -> void:
	screen = FakeScreen.new()
	add_child(screen)


func after_each() -> void:
	sheet.clear()
	if is_instance_valid(screen):
		screen.queue_free()
		screen = null


func after_all() -> void:
	if is_instance_valid(sheet):
		sheet.queue_free()


func _ask() -> void:
	_ask_sides([{"id": "A", "abbr": "A", "watch": true},
		{"id": "B", "abbr": "B", "watch": true}])


func _ask_sides(sides: Array) -> void:
	sheet.ask(screen, {"id": "gw01-A-B", "home_abbr": "A", "away_abbr": "B"}, sides)


func test_the_sheet_offers_match_only_and_both_followed_sides() -> void:
	_ask()
	assert_true(sheet.is_open(), "the sheet did not open")
	assert_eq(sheet._option_ids().size(), 3, "both followed sides lost a choice")
	assert_gt(sheet.rect_for("match").size.x, 0.0, "THIS MATCH ONLY has no hit zone")
	assert_gt(sheet.rect_for("club:A").size.x, 0.0, "the home side has no choice")
	assert_gt(sheet.rect_for("club:B").size.x, 0.0, "the away side has no choice")
	assert_gte(sheet.rect_for("confirm").size.y, 44.0, "CONFIRM is under a finger")
	assert_gte(sheet.rect_for("cancel").size.y, 44.0, "CANCEL is under a finger")
	for option in sheet._options:
		assert_false((option.get_node("Reason") as Label).visible,
			"an option subtitle overlaps its label")


func test_each_choice_answers_its_own_hit_zone() -> void:
	_ask()
	assert_eq(sheet.hit(sheet.rect_for("match").get_center()), "watch:match",
		"THIS MATCH ONLY did not hit")
	assert_eq(sheet.hit(sheet.rect_for("club:A").get_center()), "watch:club:A",
		"the home choice did not hit")
	assert_eq(sheet.hit(sheet.rect_for("club:B").get_center()), "watch:club:B",
		"the away choice did not hit")
	assert_eq(sheet.hit(sheet.rect_for("confirm").get_center()), "watch:confirm",
		"CONFIRM did not hit")
	assert_eq(sheet.hit(sheet.rect_for("cancel").get_center()), "watch:cancel",
		"CANCEL did not hit")
	assert_eq(sheet.hit(Vector2(-10.0, -10.0)), "", "empty space answered")


func test_both_club_choices_can_be_picked() -> void:
	_ask()
	sheet.press("watch:club:A")
	sheet.press("watch:club:B")
	assert_true((sheet._options[1] as TickButton).checked, "the home choice stayed off")
	assert_true((sheet._options[2] as TickButton).checked, "the away choice stayed off")
	assert_false((sheet._options[0] as TickButton).checked, "THIS MATCH ONLY stayed on")
	sheet.press("watch:club:A")
	assert_false((sheet._options[1] as TickButton).checked, "the home choice stayed on")
	assert_true((sheet._options[2] as TickButton).checked, "removing Home dropped Away")


func test_this_match_only_clears_the_club_choices() -> void:
	_ask()
	sheet.press("watch:club:A")
	sheet.press("watch:match")
	assert_true((sheet._options[0] as TickButton).checked, "THIS MATCH ONLY stayed off")
	assert_false((sheet._options[1] as TickButton).checked, "HOME stayed picked")
	sheet.press("watch:match")
	assert_true((sheet._options[0] as TickButton).checked, "THIS MATCH ONLY lost its tick")


func test_the_keyboard_walks_the_choices_and_cancels() -> void:
	_ask()
	assert_eq(sheet.focus, 0, "the sheet did not start on THIS MATCH ONLY")
	sheet.key(KEY_DOWN)
	assert_eq(sheet.focus, 1, "the focus did not reach the home choice")
	sheet.key(KEY_SPACE)
	assert_true((sheet._options[1] as TickButton).checked, "SPACE did not pick Home")
	sheet.key(KEY_TAB)
	assert_eq(sheet.focus, 2, "TAB did not reach the away choice")
	sheet.key(KEY_DOWN)
	assert_eq(sheet.focus, 3, "the focus did not reach CONFIRM")
	sheet.key(KEY_DOWN)
	assert_eq(sheet.focus, 4, "the focus did not reach CANCEL")
	sheet.key(KEY_ESCAPE)
	assert_false(sheet.is_open(), "ESC did not cancel")


func test_confirming_this_match_only_writes_one_fixture() -> void:
	_ask()
	sheet.press("watch:confirm")
	assert_false(sheet.is_open(), "CONFIRM left the sheet open")
	assert_eq(screen.season.writes, [["gw01-A-B", false]],
		"CONFIRM wrote another fixture or another value")
	assert_eq(screen.refreshes, 1, "CONFIRM did not refresh the screen")


func test_cancel_leaves_the_fixture_alone() -> void:
	_ask()
	sheet.press("watch:cancel")
	assert_false(sheet.is_open(), "CANCEL left the sheet open")
	assert_true(screen.season.writes.is_empty(), "CANCEL wrote a watch flag")
	assert_eq(screen.refreshes, 1, "CANCEL did not refresh the screen")


func test_the_sheet_shows_its_title_doors_and_option_labels() -> void:
	_ask()
	assert_eq(sheet._title_label.text, "STOP WATCHING?", "the title is missing")
	assert_eq(sheet._title_label.theme_type_variation, &"TypeTitle",
		"the title lost its type role")
	assert_eq(sheet._ok.text, "CONFIRM", "CONFIRM has no label")
	assert_eq(sheet._ok.role, DoorButton.DANGER, "CONFIRM is not the danger door")
	assert_eq(sheet._no.text, "CANCEL", "CANCEL has no label")
	assert_eq(sheet._no.role, DoorButton.PLAIN, "CANCEL is not the plain door")
	assert_null(sheet.find_child("Hint", true, false), "the sheet kept a hint line")
	assert_null(sheet.find_child("StatusBar", true, false), "the sheet grew a status bar")
	var expected := ["THIS MATCH ONLY", "ALL FOR A", "ALL FOR B"]
	for i in range(expected.size()):
		var option := sheet._options[i] as TickButton
		var text := option.get_node("Text") as Label
		assert_eq(option.label, expected[i], "option %d lost its label" % i)
		assert_eq(text.text, expected[i], "option %d paints no text" % i)
		assert_gt(text.size.x, 0.0, "option %d has no label width" % i)
		assert_gte(option.size.y, 44.0, "option %d is under the touch floor" % i)
		assert_gte(option.size.x, 200.0, "option %d is not full width" % i)
		assert_lte(text.position.x + text.size.x, option.size.x + 0.01,
			"option %d label runs past its row" % i)
		assert_false((option.get_node("Reason") as Label).visible,
			"option %d painted a subtitle" % i)
	for label in [sheet._title_label, sheet._body_label]:
		var variation := &"TypeTitle" if label == sheet._title_label else &"TypeBody"
		assert_eq(label.theme_type_variation, variation,
			"%s lost its type role" % str(label.name))
		assert_gte(label.get_theme_font_size("font_size"),
			maxi(UiTheme.font_size(variation), 10),
			"%s dropped under the reading floor" % str(label.name))
	assert_true(sheet._body_label.autowrap_mode != TextServer.AUTOWRAP_OFF,
		"the body cannot wrap")


func test_the_focused_choice_carries_a_gold_ring_that_hover_does_not() -> void:
	_ask()
	var first := sheet._options[0] as TickButton
	assert_true(first.focused, "the first choice was not focused")
	var ring := first.get_theme_stylebox("panel") as StyleBoxFlat
	assert_eq(ring.border_width_top, 2, "the focused choice drew no ring")
	assert_eq(ring.border_color, UiTheme.color(&"gold"), "the focus ring left the gold ink")
	sheet.set_mouse(sheet.rect_for("club:B").get_center())
	var hovered := sheet._options[2] as TickButton
	assert_true(hovered.hover, "the hovered choice did not light")
	assert_false(hovered.focused, "hovering moved the focus")
	var lit := hovered.get_theme_stylebox("panel") as StyleBoxFlat
	assert_lt(lit.border_width_top, 2, "a hovered choice drew the focus ring")
	assert_ne(lit.bg_color, ring.bg_color, "hover and focus look the same")


func test_option_labels_keep_their_width_after_a_container_resize() -> void:
	_ask()
	screen.vp = Vector2(411.0, 914.0)
	sheet.sync()
	for option in sheet._options:
		var text := (option as TickButton).get_node("Text") as Label
		assert_gt(text.size.x, 0.0,
			"%s collapsed after the sheet resized" % (option as TickButton).label)
		assert_gte((option as TickButton).size.y, 44.0,
			"%s fell under the touch floor after resize" % (option as TickButton).label)
	assert_lte(sheet._panel.custom_minimum_size.x, 411.0 - 48.0 + 0.01,
		"the sheet did not clamp to the phone width")


func test_the_body_warns_when_one_of_two_followed_sides_stays_on_watch() -> void:
	_ask()
	sheet.press("watch:club:A")
	assert_eq(sheet._body_label.text,
		"A v B — B still prefers Watch, so this match stays Watch.",
		"selecting only one followed side gave no watch-wins warning")
	sheet.press("watch:club:B")
	assert_eq(sheet._body_label.text, "A v B — choose how far this goes.",
		"picking both sides kept the watch-wins warning")
	sheet.press("watch:match")
	sheet.press("watch:club:B")
	assert_eq(sheet._body_label.text,
		"A v B — A still prefers Watch, so this match stays Watch.",
		"the warning did not name the other side")


func test_no_watch_wins_warning_when_the_other_side_prefers_auto() -> void:
	_ask_sides([{"id": "A", "abbr": "A", "watch": true},
		{"id": "B", "abbr": "B", "watch": false}])
	sheet.press("watch:club:A")
	assert_eq(sheet._body_label.text, "A v B — choose how far this goes.",
		"an Auto-preferring side still warned about Watch")


func test_a_narrow_phone_wraps_the_warning_and_grows_the_sheet() -> void:
	screen.vp = Vector2(300.0, 640.0)
	_ask()
	var body_h := sheet._body_label.custom_minimum_size.y
	var panel_h := sheet._panel.custom_minimum_size.y
	sheet.press("watch:club:A")
	assert_gt(sheet._body_label.custom_minimum_size.y, body_h,
		"the narrow phone did not grow the body for its wrapped warning")
	assert_gt(sheet._panel.custom_minimum_size.y, panel_h,
		"the sheet did not grow to fit the wrapped warning")
	assert_eq(sheet._panel.custom_minimum_size.x, 300.0 - 48.0,
		"the sheet did not clamp to the narrow phone width")
	assert_true(Rect2(Vector2.ZERO, screen.vp).encloses(sheet.rect_for("confirm")),
		"the grown sheet pushed CONFIRM off the phone")
	assert_true(Rect2(Vector2.ZERO, screen.vp).encloses(sheet.rect_for("cancel")),
		"the grown sheet pushed CANCEL off the phone")


func test_left_and_right_move_between_the_doors_only_on_the_door_row() -> void:
	_ask()
	sheet.key(KEY_RIGHT)
	assert_eq(sheet.focus, 0, "Right moved off a choice row")
	for i in range(3):
		sheet.key(KEY_DOWN)
	assert_eq(sheet.focus, 3, "the focus did not reach CONFIRM")
	sheet.key(KEY_RIGHT)
	assert_eq(sheet.focus, 4, "Right did not reach CANCEL")
	sheet.key(KEY_D)
	assert_eq(sheet.focus, 4, "Right ran past CANCEL")
	sheet.key(KEY_LEFT)
	assert_eq(sheet.focus, 3, "Left did not return to CONFIRM")
	sheet.key(KEY_A)
	assert_eq(sheet.focus, 3, "Left ran past CONFIRM")
	sheet.key(KEY_D)
	sheet.key(KEY_SPACE)
	assert_false(sheet.is_open(), "Space on CANCEL did not cancel")
	assert_true(screen.season.writes.is_empty(), "Space on CANCEL wrote a watch flag")


func test_desktop_hover_highlights_without_moving_focus_and_touch_stays_tap_only() -> void:
	_ask()
	sheet.set_mouse(sheet.rect_for("club:B").get_center())
	assert_eq(sheet.focus, 0, "hovering moved keyboard focus")
	assert_true((sheet._options[2] as TickButton).hover,
		"the hovered choice row did not light")
	sheet.set_mouse(sheet.rect_for("confirm").get_center())
	assert_true(sheet._ok.hover, "the hovered CONFIRM door did not light")
	assert_false(sheet._no.hover, "CANCEL lit with CONFIRM")
	assert_eq(sheet.focus, 0, "hovering a door moved keyboard focus")
	sheet.set_mouse(Vector2(-50.0, -50.0))
	assert_false(sheet._ok.hover, "CONFIRM stayed lit after the pointer left")
	assert_false((sheet._options[2] as TickButton).hover,
		"the choice row stayed lit after the pointer left")
	screen.touch = true
	sheet._paint()
	sheet.set_mouse(sheet.rect_for("club:A").get_center())
	assert_false((sheet._options[1] as TickButton).hover,
		"touch lit a hover highlight")


func test_pressing_the_scrim_does_nothing() -> void:
	_ask()
	sheet.press(sheet.hit(Vector2(2.0, 2.0)))
	assert_true(sheet.is_open(), "the scrim dismissed the sheet")
	assert_true(screen.season.writes.is_empty(), "the scrim wrote a watch flag")


class FakeSave:
	pass


class FakeSeason:
	var save: FakeSave = FakeSave.new()
	var writes: Array = []

	func set_watch(fixture_id: String, watch: bool) -> bool:
		writes.append([fixture_id, watch])
		return true


class FakeScreen extends Control:
	var season: FakeSeason = FakeSeason.new()
	var touch := false
	var refreshes := 0
	var vp := Vector2(913.0, 411.0)

	func design_vp() -> Vector2:
		return vp

	func refresh() -> void:
		refreshes += 1
