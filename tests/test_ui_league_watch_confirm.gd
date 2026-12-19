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
	sheet.ask(screen, {"id": "gw01-A-B", "home_abbr": "A", "away_abbr": "B"},
		[{"id": "A", "abbr": "A"}, {"id": "B", "abbr": "B"}])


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

	func design_vp() -> Vector2:
		return Vector2(913.0, 411.0)

	func refresh() -> void:
		refreshes += 1
