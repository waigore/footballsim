extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_long_press")
var CACHE_DIR := TestScratch.dir("cache_test_long_press")
const SEED := 2031
const PRISTINE := "_pristine.sqlite"
const LEAGUE := "league"
const TEAM := "team"
const PLAYER := "player"

var season = null
var slug := ""


class FakeInterest extends RefCounted:
	var marked := {}

	func is_interested(club_id: String) -> bool:
		return marked.has(club_id)

	func interests() -> Array:
		return marked.keys()

class FakeRecord extends RefCounted:
	var interest := FakeInterest.new()

class FakeSeason extends RefCounted:
	var record := FakeRecord.new()
	var writes: Array = []

	func set_interest(club_id: String, wanted: bool) -> void:
		writes.append([club_id, wanted])
		if wanted:
			record.interest.marked[club_id] = true
		else:
			record.interest.marked.erase(club_id)

func before_all() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


	season = LeagueSeasonInterest.create("Long Press", "generated", "fixture_days", SEED)
	assert_not_null(season, "the shared long-press season was not created")
	slug = season.save.slug
	_snapshot()

func after_each() -> void:
	if season != null:
		season.close()
		season = null
	LeagueSeasonInterest.active = null

func after_all() -> void:
	if season != null:
		season.close()
		season = null
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()

func _clean() -> void:
	for folder in [SAVE_DIR, CACHE_DIR]:
		TestScratch.clear(folder)


func _snapshot() -> void:
	if season == null or season.save == null:
		return
	season.save.ensure_open()
	PLDatabase.close()
	var bytes := FileAccess.get_file_as_bytes(season.save.path)
	var out := FileAccess.open(SAVE_DIR.path_join(PRISTINE), FileAccess.WRITE)
	if out != null and not bytes.is_empty():
		out.store_buffer(bytes)
		out.close()
	season.save.ensure_open()


func _fresh():
	season = TestSeasonMint.restore(SAVE_DIR, slug, PRISTINE, season)
	assert_not_null(season, "the pristine long-press save did not reopen")
	return season

func _down(p: Vector2) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = p
	return ev

func _up(p: Vector2) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = false
	ev.position = p
	return ev

func _motion(p: Vector2) -> InputEventMouseMotion:
	var ev := InputEventMouseMotion.new()
	ev.position = p
	return ev


func _hold(season_in) -> InterestHold:
	var hold := InterestHold.new()
	hold.vp = Vector2(1280, 800)
	hold.club_at = func(p: Vector2) -> String:
		return "ENG-MUN1" if p.x < 100.0 else ("ENG-MCI1" if p.x < 200.0 else "")
	hold.season_of = func(): return season_in
	return hold


func test_a_short_tap_is_still_a_click() -> void:
	var press := InterestPress.new()
	press.press(Vector2(10, 10), "ENG-MUN1")
	assert_true(press.armed(), "the press did not arm on a club name")
	assert_true(press.release_click(), "a short tap on a name stopped being a click")

func test_the_hold_fires_once_after_its_clock() -> void:
	var press := InterestPress.new()
	press.press(Vector2(10, 10), "ENG-MUN1")
	assert_false(press.tick(InterestPress.HOLD * 0.5), "the hold fired too early")
	assert_true(press.tick(InterestPress.HOLD * 0.5 + 0.01), "the hold never fired")
	assert_false(press.tick(0.5), "the hold fired twice for one press")
	assert_false(press.release_click(), "a fired hold still ran a click")

func test_a_drag_cancels_the_hold() -> void:
	var press := InterestPress.new()
	press.press(Vector2(10, 10), "ENG-MUN1")
	press.move(Vector2(10 + InterestPress.SLOP + 2.0, 10))
	assert_false(press.armed(), "travel past the slop left the hold armed")
	assert_false(press.tick(1.0), "a drag still opened the menu")
	assert_false(press.release_click(), "a drag's release ran a click")

func test_shaky_travel_below_the_slop_still_holds() -> void:
	var press := InterestPress.new()
	press.press(Vector2(10, 10), "ENG-MUN1")
	press.move(Vector2(12, 12))
	assert_true(press.armed(), "a shaky hand cancelled the hold")
	assert_true(press.tick(InterestPress.HOLD + 0.01), "the hold never fired")

func test_a_press_on_plain_chrome_never_holds() -> void:
	var press := InterestPress.new()
	press.press(Vector2(10, 10), "")
	assert_false(press.armed(), "an empty name armed the hold")
	assert_false(press.tick(2.0), "chrome opened the menu")
	assert_true(press.release_click(), "chrome's click was swallowed")


func test_an_empty_club_id_never_arms_the_hold() -> void:
	var fake := FakeSeason.new()
	var hold := _hold(fake)
	assert_false(hold.press_at(Vector2(300, 10)), "an empty club name armed a hold")
	assert_false(hold.press.watching, "an empty club name left the press watching")
	assert_false(hold.release_at(Vector2(300, 10)), "an empty club name swallowed its click")


func test_an_empty_entity_id_falls_back_to_the_club_name() -> void:
	var fake := FakeSeason.new()
	var hold := _hold(fake)
	hold.entity_at = func(_p: Vector2) -> Dictionary:
		return {"kind": InterestNames.PLAYER, "id": ""}
	assert_true(hold.press_at(Vector2(50, 10)), "an empty player id hid the club name under it")
	assert_eq(hold.press.club, "club:ENG-MUN1", "the empty player id hid the club address")
	assert_false(hold.press_at(Vector2(300, 10)), "an empty player id outside a club armed a hold")
	assert_false(hold.release_at(Vector2(300, 10)), "an empty hit test swallowed its click")


func test_the_menu_stays_inside_the_sheet() -> void:
	var menu := InterestMenu.new()
	menu.show("ENG-MUN1", "Manchester United", "MUN", false, Vector2(1270, 790))
	var vp := Vector2(1280, 800)
	var r := menu.rect(vp)
	assert_true(r.position.x >= InterestMenu.EDGE - 0.01, "the card hung off the left")
	assert_true(r.end.x <= vp.x - InterestMenu.EDGE + 0.01, "the card hung off the right")
	assert_true(r.end.y <= vp.y - InterestMenu.EDGE + 0.01, "the card hung off the bottom")
	assert_lt(r.size.y, 122.0, "the card kept its old hint-line height")

func test_the_door_says_what_a_press_does() -> void:
	var menu := InterestMenu.new()
	menu.show("ENG-MUN1", "Manchester United", "MUN", false, Vector2(400, 300))
	assert_true(menu.door_label().contains("FOLLOW MUN"), "an unfollowed club's door did not offer the follow")
	menu.show("ENG-MUN1", "Manchester United", "MUN", true, Vector2(400, 300))
	assert_true(menu.door_label().contains("STOP FOLLOWING"), "a followed club's door did not offer the release")

func test_every_press_is_answered_by_the_open_menu() -> void:
	var menu := InterestMenu.new()
	menu.show("ENG-MUN1", "Manchester United", "MUN", false, Vector2(400, 300))
	var vp := Vector2(1280, 800)
	assert_eq(menu.hit(menu.door_rect(vp).get_center(), vp), InterestMenu.TOGGLE, "the door was not a toggle")
	assert_eq(menu.hit(menu.close_rect(vp).get_center(), vp), InterestMenu.CLOSE, "the ✕ was not a close")
	assert_eq(menu.hit(Vector2(4, 4), vp), InterestMenu.DISMISS, "a press beside the card was not a dismiss")
	menu.close()
	assert_eq(menu.hit(menu.door_rect(vp).get_center(), vp), "", "a closed menu answered a press")


func test_the_close_door_is_always_offered_and_finger_sized() -> void:
	var menu := InterestMenu.new()
	menu.show("ENG-MUN1", "Manchester United", "MUN", false, Vector2(400, 300))
	var vp := Vector2(1280, 800)
	assert_true(menu.rect(vp).encloses(menu.close_rect(vp)),
		"the desktop close door left the card")
	menu.touch = true
	var finger := menu.close_rect(vp)
	assert_gte(finger.size.x, 44.0, "the touch close door is too narrow")
	assert_gte(finger.size.y, 44.0, "the touch close door is too short")
	assert_true(menu.rect(vp).encloses(finger), "the touch close door left the card")
	assert_eq(menu.hit(finger.get_center(), vp), InterestMenu.CLOSE,
		"the touch close door did not hit")
	assert_false(menu.has_method("close_hint"), "the card still offers a close hint")


func test_strips_name_the_club_under_a_point() -> void:
	var names := InterestNames.new()
	names.add(Rect2(10, 10, 40, 20), "ENG-MUN1")
	names.add(Rect2(60, 10, 40, 20), "ENG-MCI1")
	assert_eq(names.at(Vector2(20, 15)), "ENG-MUN1", "the home strip lost its club")
	assert_eq(names.at(Vector2(70, 15)), "ENG-MCI1", "the away strip lost its club")
	assert_eq(names.at(Vector2(200, 15)), "", "a bare point named a club")
	names.clear()
	assert_eq(names.at(Vector2(20, 15)), "", "a cleared registry still named a club")

func test_the_same_strip_is_registered_once() -> void:
	var names := InterestNames.new()
	names.add(Rect2(10, 10, 40, 20), "ENG-MUN1")
	names.add(Rect2(10, 10, 40, 20), "ENG-MUN1")
	assert_eq(names.zones.size(), 1, "a repaint that moved nothing grew the list")
	names.add(Rect2(10, 10, 40, 20), "")
	assert_eq(names.zones.size(), 1, "an empty club id was registered")

func test_the_strip_matches_the_caption_it_painted() -> void:
	var font: Font = UiChrome.fonts()["bold"]
	var strip: Rect2 = InterestNames.strip(font, "ENG-MUN1", 60.0, 100.0, 13)
	assert_almost_eq(strip.position.x, 60.0, 0.01)
	assert_true(strip.size.x >= 12.0, "a short abbreviation lost its tap target")
	assert_true(strip.has_point(Vector2(62.0, 98.0)), "the strip missed the glyphs it painted")


func test_a_hold_opens_the_menu_for_the_named_club() -> void:
	var fake := FakeSeason.new()
	var hold := _hold(fake)
	assert_true(hold.press_at(Vector2(50, 40)), "a press on a name was not watched")
	assert_true(hold.tick(InterestPress.HOLD + 0.01), "the hold never opened the menu")
	assert_true(hold.is_open(), "no menu after the hold")
	assert_eq(hold.menu.club_id, "ENG-MUN1", "the menu named the wrong club")
	assert_eq(hold.menu.abbr, "MUN", "the menu lost the club's abbreviation")

func test_the_release_that_opened_the_menu_does_not_dismiss_it() -> void:
	var fake := FakeSeason.new()
	var hold := _hold(fake)
	hold.press_at(Vector2(50, 40))
	hold.tick(InterestPress.HOLD + 0.01)
	assert_true(hold.release_at(Vector2(50, 40)), "the opening release was not consumed")
	assert_true(hold.is_open(), "the menu closed on the release that raised it")

func test_the_door_writes_the_shortlist() -> void:
	var fake := FakeSeason.new()
	var hold := _hold(fake)
	hold.press_at(Vector2(50, 40))
	hold.tick(InterestPress.HOLD + 0.01)
	assert_true(hold.click(InterestMenu.TOGGLE), "the door was not consumed")
	assert_eq(fake.writes.size(), 1, "the door did not write once")
	assert_eq(fake.writes[0], ["ENG-MUN1", true], "the door followed the wrong club")
	assert_false(hold.is_open(), "the menu stayed up after the write")

func test_a_press_beside_the_card_dismisses_without_a_write() -> void:
	var fake := FakeSeason.new()
	var hold := _hold(fake)
	hold.press_at(Vector2(50, 40))
	hold.tick(InterestPress.HOLD + 0.01)
	hold.release_at(Vector2(50, 40))

	assert_true(hold.press_at(Vector2(2, 2)), "a press beside the card was not taken")
	assert_true(hold.release_at(Vector2(2, 2)), "a press beside the card was not consumed")
	assert_false(hold.is_open(), "the menu stayed up")
	assert_true(fake.writes.is_empty(), "a dismiss wrote the shortlist")

func test_with_no_season_there_is_no_menu() -> void:
	var hold := _hold(null)
	assert_false(hold.press_at(Vector2(50, 40)), "a name was watched with no season open")
	assert_false(hold.tick(InterestPress.HOLD + 0.01), "a hold opened a menu with no season")
	assert_false(hold.is_open(), "a menu appeared with no season")


class PointerSheet extends RefCounted:
	var mouse := Vector2(-1000, -1000)
	var holding := false
	var touch := true
	var id := "fixture:1"
	var clicks: Array = []
	var scrolls: Array = []

	func button_at(_p: Vector2) -> String:
		return id

	func click(pressed: String) -> void:
		clicks.append(pressed)

	func scroll_by(dy: float, dx: float = 0.0) -> void:
		scrolls.append(Vector2(dx, dy))

class PickerScene extends RefCounted:
	var select_open := true
	var selector = null
	var view = null
	var prematch = null
	var wiki_host = null
	var menus = null
	var mouse := Vector2.ZERO
	var touch := true
	var chrome_scale := 1.0


class PickerRouteView extends RefCounted:
	func design(p: Vector2, scale := 1.0) -> Vector2:
		return p / maxf(scale, 0.001)

func test_a_hold_under_the_pointer_swallows_the_click() -> void:
	var fake := FakeSeason.new()
	var sheet := PointerSheet.new()
	var pointer := SheetPointer.new(sheet)
	pointer.hold = _hold(fake)
	pointer.handle(_down(Vector2(50, 40)), Vector2(50, 40))
	pointer.hold.tick(InterestPress.HOLD + 0.01)
	pointer.handle(_up(Vector2(50, 40)), Vector2(50, 40))
	assert_true(pointer.hold.is_open(), "the pointer's hold did not open the menu")
	assert_true(sheet.clicks.is_empty(), "a fired hold still clicked the row underneath")

func test_a_short_tap_under_the_pointer_still_clicks() -> void:
	var fake := FakeSeason.new()
	var sheet := PointerSheet.new()
	var pointer := SheetPointer.new(sheet)
	pointer.hold = _hold(fake)
	pointer.handle(_down(Vector2(50, 40)), Vector2(50, 40))
	pointer.handle(_up(Vector2(50, 40)), Vector2(50, 40))
	assert_false(pointer.hold.is_open(), "a short tap opened the menu")
	assert_eq(sheet.clicks, ["fixture:1"], "a short tap lost its click")

func test_a_drag_under_the_pointer_scrolls_instead_of_holding() -> void:
	var fake := FakeSeason.new()
	var sheet := PointerSheet.new()
	var pointer := SheetPointer.new(sheet)
	pointer.hold = _hold(fake)
	pointer.handle(_down(Vector2(50, 40)), Vector2(50, 40))
	pointer.handle(_motion(Vector2(50, 140)), Vector2(50, 140))
	pointer.hold.tick(InterestPress.HOLD + 0.01)
	pointer.handle(_up(Vector2(50, 140)), Vector2(50, 140))
	assert_false(pointer.hold.is_open(), "a drag opened the menu")
	assert_false(sheet.scrolls.is_empty(), "a drag did not scroll the sheet")


func _hint_hold() -> InterestHold:
	var hold := InterestHold.new()
	hold.hint_at = func(_p: Vector2) -> Dictionary:
		return {"rect": Rect2(0.0, 0.0, 80.0, 24.0), "text": "La Liga", "hold": true}
	return hold


func test_a_long_press_on_a_hint_reveals_it_without_filtering() -> void:
	var sheet := PointerSheet.new()
	sheet.id = "tbl:league:LL"
	var pointer := SheetPointer.new(sheet)
	pointer.hold = _hint_hold()
	pointer.handle(_down(Vector2(50, 10)), Vector2(50, 10))
	pointer.hold.tick(InterestPress.HOLD + 0.01)
	pointer.handle(_up(Vector2(50, 10)), Vector2(50, 10))
	assert_true(sheet.clicks.is_empty(), "a held hint also changed the filter")


func test_a_short_tap_on_a_hint_still_filters() -> void:
	var sheet := PointerSheet.new()
	sheet.id = "tbl:league:LL"
	var pointer := SheetPointer.new(sheet)
	pointer.hold = _hint_hold()
	pointer.handle(_down(Vector2(50, 10)), Vector2(50, 10))
	pointer.handle(_up(Vector2(50, 10)), Vector2(50, 10))
	assert_eq(sheet.clicks, ["tbl:league:LL"], "a short tap on a hint lost its filter")


func _open_hub() -> LeagueScreen:
	_fresh()
	var screen := LeagueScreen.new()
	add_child(screen)
	screen.ui_scale = 1.0
	screen.touch = true
	screen.size = Vector2(1280, 800)
	screen.pages.open_season(season)
	return screen


func test_the_screen_arms_a_table_hint_for_a_touch_hold() -> void:
	var screen := _open_hub()
	await get_tree().process_frame
	assert_true(screen.interest.hint_at.is_valid(), "the screen armed no hint hold")
	screen.hints.add_text(Rect2(10.0, 10.0, 60.0, 20.0), "La Liga", true)
	var found: Dictionary = screen.interest.hint_at.call(Vector2(20.0, 15.0))
	assert_eq(str(found.get("text", "")), "La Liga", "the hint hold lost the competition")
	screen.touch = false
	assert_true((screen.interest.hint_at.call(Vector2(20.0, 15.0)) as Dictionary).is_empty(),
		"a desktop hold consumed a hint")
	screen.pages.close()
	screen.queue_free()


func _open_wizard_screen() -> LeagueScreen:
	_fresh()
	var screen := LeagueScreen.new()
	add_child(screen)
	screen.ui_scale = 1.0
	screen.touch = true
	screen.size = Vector2(1280, 600)
	screen.pages.open_wizard()
	return screen


func _cup_hint(screen: LeagueScreen) -> Dictionary:
	for zone in screen.rows_hints.zones:
		if str(zone.get("text", "")) == "FA CUP · CARABAO CUP · COMMUNITY SHIELD":
			return zone
	return {}


func test_a_hold_on_a_scrolled_cup_tick_reveals_it_without_toggling() -> void:
	var screen := _open_wizard_screen()
	await get_tree().process_frame
	screen.refresh()
	var hint := _cup_hint(screen)
	assert_false(hint.is_empty(), "England's cups tick registered no cup list hint")
	var scroll := minf(60.0, screen.body.max_scroll())
	screen.body.scroll_to(scroll)
	var at: Vector2 = (hint["rect"] as Rect2).get_center() \
		- Vector2(screen.body.hscroll, scroll)
	var pointer := SheetPointer.new(screen)
	pointer.hold = screen.interest
	pointer.handle(_down(at), at)
	var found: Dictionary = screen.interest.hint_at.call(at)
	assert_eq(str(found.get("text", "")), str(hint.get("text", "")),
		"a scrolled cup tick was not armed for a touch hold")
	screen._process(InterestPress.HOLD + 0.01)
	assert_true(screen.holding, "a held cup tick did not keep the tooltip up")
	pointer.handle(_up(at), at)
	assert_eq(screen.state.wizard["cups_off"], [],
		"a held cup tick toggled when the finger lifted")
	screen.pages.close()
	screen.queue_free()


func test_a_short_tap_on_a_cup_tick_still_toggles() -> void:
	var screen := _open_wizard_screen()
	await get_tree().process_frame
	screen.refresh()
	var hint := _cup_hint(screen)
	assert_false(hint.is_empty(), "England's cups tick registered no cup list hint")
	var at: Vector2 = (hint["rect"] as Rect2).get_center()
	var pointer := SheetPointer.new(screen)
	pointer.hold = screen.interest
	pointer.handle(_down(at), at)
	pointer.handle(_up(at), at)
	assert_eq(screen.state.wizard["cups_off"], ["England"],
		"a short tap on a cup tick lost its toggle")
	screen.pages.close()
	screen.queue_free()


func test_a_drag_on_a_cup_tick_cancels_the_hold_and_toggle() -> void:
	var screen := _open_wizard_screen()
	await get_tree().process_frame
	screen.refresh()
	var hint := _cup_hint(screen)
	assert_false(hint.is_empty(), "England's cups tick registered no cup list hint")
	var at: Vector2 = (hint["rect"] as Rect2).get_center()
	var pointer := SheetPointer.new(screen)
	pointer.hold = screen.interest
	pointer.handle(_down(at), at)
	var moved: Vector2 = at + Vector2(0.0, -40.0)
	pointer.handle(_motion(moved), moved)
	screen._process(InterestPress.HOLD + 0.01)
	pointer.handle(_up(moved), moved)
	assert_eq(screen.state.wizard["cups_off"], [], "a drag on a cup tick toggled it")
	assert_gt(screen.body.scroll, 0.0, "a drag on a cup tick did not scroll the sheet")
	screen.pages.close()
	screen.queue_free()


func _first_name(screen: LeagueScreen) -> Dictionary:
	for zone in screen.rows_names.zones:
		return zone
	return {}

func test_the_hub_opens_the_menu_from_a_fixture_name() -> void:
	var screen := _open_hub()
	await get_tree().process_frame
	var zone := _first_name(screen)
	assert_false(zone.is_empty(), "the hub painted no club name")
	var club := str(zone["club_id"])
	var at: Vector2 = (zone["rect"] as Rect2).get_center()
	var pointer := SheetPointer.new(screen)
	pointer.hold = screen.interest
	pointer.handle(_down(at), at)
	screen._process(InterestPress.HOLD + 0.01)
	assert_true(screen.interest.is_open(), "the hub did not raise the menu")
	assert_eq(screen.interest.menu.club_id, club, "the menu named the wrong club")
	pointer.handle(_up(at), at)
	assert_true(screen.interest.is_open(), "the hub's opening release closed the menu")
	screen.pages.close()
	screen.queue_free()

func test_the_hub_menu_door_writes_the_season() -> void:
	var screen := _open_hub()
	await get_tree().process_frame
	var zone := _first_name(screen)
	assert_false(zone.is_empty(), "the hub painted no club name")
	var club := str(zone["club_id"])
	var at: Vector2 = (zone["rect"] as Rect2).get_center()
	screen.interest.press_at(at)
	screen.interest.tick(InterestPress.HOLD + 0.01)
	var vp := screen.design_vp()
	screen.click(screen.interest.menu.hit(screen.interest.menu.door_rect(vp).get_center(), vp))
	assert_true(season.record.interest.is_interested(club), "the door did not follow the club")
	assert_false(screen.interest.is_open(), "the menu stayed up after the write")
	assert_false(screen.rows_names.zones.is_empty(), "the sheet did not repaint after the write")
	screen.pages.close()
	screen.queue_free()

func test_escape_puts_the_menu_away_before_the_sheet() -> void:
	var screen := _open_hub()
	await get_tree().process_frame
	var zone := _first_name(screen)
	var at: Vector2 = (zone["rect"] as Rect2).get_center()
	screen.interest.press_at(at)
	screen.interest.tick(InterestPress.HOLD + 0.01)
	assert_true(screen.key(KEY_ESCAPE), "the key was not taken")
	assert_false(screen.interest.is_open(), "ESC left the menu up")
	assert_true(screen.is_open(), "ESC closed the season sheet as well")
	screen.pages.close()
	screen.queue_free()


func test_the_picker_holds_a_club_card() -> void:
	_fresh()
	var picker = load("res://scripts/ui/team_select.gd").new()
	add_child(picker)
	picker.ui_scale = 1.0
	picker.size = Vector2(1280, 800)
	picker.setup("ENG-MUN1", "ENG-MCI1")
	await get_tree().process_frame
	var card := Rect2()
	for b in picker.buttons:
		if str(b["id"]) == "team_home":
			card = b["rect"]
	assert_gt(card.size.x, 0.0, "the picker painted no home card")
	var at := card.get_center()
	assert_true(picker.interest.press_at(at), "a club card was not watched")
	picker.interest.tick(InterestPress.HOLD + 0.01)
	assert_true(picker.interest.is_open(), "the picker did not raise the menu")
	assert_eq(picker.interest.menu.club_id, "ENG-MUN1", "the picker named the wrong club")
	var vp: Vector2 = picker.design_vp()
	picker.click(picker.button_at(picker.interest.menu.door_rect(vp).get_center()))
	assert_true(season.record.interest.is_interested("ENG-MUN1"), "the picker's door did not follow the club")
	picker.queue_free()


func _match() -> Node2D:
	var game := Node2D.new()
	game.set_script(load("res://scripts/main.gd"))
	add_child(game)
	game._on_fixture_confirmed("ENG-MUN1", "ENG-MCI1")
	TestBriefing.kick(game)
	game.paused = true
	game.hud.queue_redraw()
	await get_tree().process_frame
	return game

func _hud_door(game: Node2D, id: String) -> Rect2:
	for b in game.hud.buttons:
		if str(b["id"]) == id:
			return b["rect"]
	return Rect2()

func _press_at(game: Node2D, r: Rect2, pressed: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressed
	ev.position = r.get_center() * game.hud_scale
	game._input(ev)

func test_the_hud_holds_a_club_name() -> void:
	_fresh()
	var game := await _match()
	var door := _hud_door(game, "team_0")
	assert_gt(door.size.x, 0.0, "the overlay painted no home club door")
	_press_at(game, door, true)
	var at: Vector2 = door.get_center()
	assert_true(game.hud.interest.is_open() or game.hud.interest.press.watching,
		"the overlay did not watch the club name it was pressed on")
	game.hud.interest.tick(InterestPress.HOLD + 0.01)
	assert_true(game.hud.interest.is_open(), "the overlay did not raise the menu")
	assert_eq(game.hud.interest.menu.club_id, "ENG-MUN1", "the overlay named the wrong club")
	_press_at(game, door, false)
	assert_true(game.hud.interest.is_open(), "the opening release closed the menu")
	var vp: Vector2 = game.hud.design_vp()
	assert_eq(game.hud.button_at(game.hud.interest.menu.door_rect(vp).get_center()),
		InterestMenu.TOGGLE, "the overlay did not hand the press to the menu")
	game.hud.interest.click(InterestMenu.TOGGLE)
	assert_true(season.record.interest.is_interested("ENG-MUN1"), "the overlay's door did not follow the club")


	assert_true(bool(game.hud.followed.get("ENG-MUN1", false)),
		"the overlay did not pick up the club it just followed")
	game.queue_free()

func test_the_overlay_follows_a_season_opening_and_closing() -> void:
	var game := await _match()
	assert_true(game.hud.followed.is_empty(), "no season, yet the overlay held a shortlist")
	_fresh()
	season.set_interest("ENG-MUN1", true)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(bool(game.hud.followed.get("ENG-MUN1", false)),
		"the overlay missed the season that opened under it")
	season.close()
	season = null
	LeagueSeasonInterest.active = null
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(game.hud.followed.is_empty(),
		"the overlay kept a shortlist after its season closed")
	game.queue_free()

func test_a_short_tap_on_a_club_name_still_opens_its_page() -> void:
	var game := await _match()
	var door := _hud_door(game, "team_0")
	_press_at(game, door, true)
	_press_at(game, door, false)
	assert_false(game.hud.interest.is_open(), "a short tap opened the menu")
	assert_true(game.wiki_host.is_open(), "a short tap on the club lost its page")
	game.wiki_host.close()
	game.queue_free()


func _picker() -> Control:
	var picker = load("res://scripts/ui/team_select.gd").new()
	add_child(picker)
	picker.ui_scale = 1.0
	picker.size = Vector2(1280, 800)
	picker.setup("ENG-MUN1", "ENG-MCI1")
	await get_tree().process_frame
	return picker


func _picker_button(picker, id: String) -> Rect2:
	for b in picker.buttons:
		if str(b["id"]) == id:
			return b["rect"]
	return Rect2()


func _mouse_button_at(game, screen: Vector2, pressed: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressed
	ev.position = screen
	game._input(ev)


func _click_at(game, screen: Vector2) -> void:
	_mouse_button_at(game, screen, true)
	_mouse_button_at(game, screen, false)


func _mouse_motion_at(game, screen: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = screen
	game._input(ev)


func _pitch_point(game) -> Vector2:
	var vp: Vector2 = game.hud.design_vp()
	var band: Rect2 = HudLayout.pitch_band(vp, game.hud.touch)
	for ix in range(1, 12):
		for iy in range(1, 12):
			var p: Vector2 = band.position + Vector2(band.size.x * float(ix) / 12.0,
				band.size.y * float(iy) / 12.0)
			if not game.hud.chrome_claims(p) and game.view.pick(p * game.hud_scale) < 0:
				return p
	return band.get_center()


func test_the_picker_non_club_doors_click_while_a_season_is_active() -> void:
	_fresh()
	var picker = await _picker()
	var home_card: Rect2 = _picker_button(picker, "team_home")
	assert_true(picker.interest.press_at(home_card.get_center()),
		"the picker lost its club hold while a season is active")
	picker.interest.clear()
	for b in picker.buttons:
		var id := str(b["id"])
		if id == "team_home" or id == "team_away":
			continue
		assert_false(picker.interest.press_at((b["rect"] as Rect2).get_center()),
			"a non-club picker door %s armed a hold while a season is active" % id)
	picker.interest.clear()
	var scene := PickerScene.new()
	scene.selector = picker
	scene.view = PickerRouteView.new()
	var router := MatchInput.new(scene)
	var home: int = picker.home_idx
	var next_rect: Rect2 = _picker_button(picker, "home_next")
	assert_gt(next_rect.size.x, 0.0, "the picker painted no next-home door")
	router.handle(_down(next_rect.get_center()))
	assert_ne(picker.home_idx, home, "a non-club picker door was swallowed by the hold")
	assert_true(router.held_by == null, "a non-club picker press armed the hold")
	router.handle(_up(next_rect.get_center()))
	var hits := []
	picker.confirmed.connect(func(_h: String, _a: String) -> void: hits.append("confirm"))
	var confirm_rect: Rect2 = _picker_button(picker, "confirm")
	router.handle(_down(confirm_rect.get_center()))
	router.handle(_up(confirm_rect.get_center()))
	assert_eq(hits, ["confirm"], "a KICK OFF press was swallowed by the hold")
	picker.queue_free()


func test_a_drag_off_a_picker_club_card_cancels_its_hold() -> void:
	_fresh()
	var picker = await _picker()
	var scene := PickerScene.new()
	scene.selector = picker
	scene.view = PickerRouteView.new()
	var router := MatchInput.new(scene)
	var hits := []
	picker.browse.connect(func(page: String, id: String) -> void: hits.append([page, id]))
	var at: Vector2 = _picker_button(picker, "team_home").get_center()
	router.handle(_down(at))
	assert_true(picker.interest.press.watching, "a press on the picker club card did not arm the hold")
	var away := at + Vector2(InterestPress.SLOP + 2.0, 0.0)
	router.handle(_motion(away))
	assert_false(picker.interest.press.armed(), "travel past the slop left the picker hold armed")
	picker.interest.tick(InterestPress.HOLD + 0.01)
	assert_false(picker.interest.is_open(), "a drag on the picker opened the club menu")
	router.handle(_up(away))
	assert_true(hits.is_empty(), "a drag on the picker opened a club page")
	picker.queue_free()


func test_a_league_watched_pitch_click_pins_and_unpins_a_player() -> void:
	_fresh()
	var game := await _match()
	game.paused = true
	game.camera.set_mode("full")
	game.camera.snap()
	await get_tree().process_frame
	var player = game.engine.players[2]
	var screen: Vector2 = game.get_viewport().get_canvas_transform() * player.pos
	_click_at(game, screen)
	assert_eq(game.focus_id, player.id,
		"clicking a player in a league-watched match did not pin them")
	assert_false(game.hud.interest.press.watching, "an empty pitch hit test armed the hold")
	assert_false(game.hud.interest.menu.is_open(), "a pitch click opened the interest menu")
	game.hud.queue_redraw()
	await get_tree().process_frame
	assert_not_null(game.hud.card.player(game.engine, game),
		"the focused player card did not open on the pinned player")
	_click_at(game, _pitch_point(game) * game.hud_scale)
	assert_eq(game.focus_id, -1, "clicking empty pitch did not clear the focus")
	_click_at(game, screen)
	assert_eq(game.focus_id, player.id, "the pitch click did not pin the player again")
	_click_at(game, screen)
	assert_eq(game.focus_id, -1, "clicking the pinned player again did not unpin them")
	game.queue_free()


func test_a_league_watched_pitch_drag_pans_when_zoomed() -> void:
	_fresh()
	var game := await _match()
	game.paused = true
	game.fast_mode = false
	game.skip_armed = false
	game.camera.set_mode("follow")
	game.camera.snap()
	game.hud.queue_redraw()
	await get_tree().process_frame
	var at: Vector2 = _pitch_point(game) * game.hud_scale
	var before: Vector2 = game.camera.aim
	_mouse_button_at(game, at, true)
	_mouse_motion_at(game, at + Vector2(6.0, 0.0) * game.hud_scale)
	assert_eq(game.camera.mode, "follow", "a 6-unit drag moved the camera in a league watch")
	assert_almost_eq(game.camera.aim.distance_to(before), 0.0, 0.001,
		"a 6-unit drag shifted the aim in a league watch")
	_mouse_motion_at(game, at + Vector2(10.0, 0.0) * game.hud_scale)
	assert_eq(game.camera.mode, "free", "a drag past 8 units did not enter free in a league watch")
	var moved: float = before.x - game.camera.aim.x
	assert_almost_eq(moved, 10.0 * game.hud_scale / game.camera.zoom, 0.05,
		"the pan did not apply the accumulated drag in pitch metres")
	var focus_before: int = game.focus_id
	_mouse_button_at(game, at + Vector2(10.0, 0.0) * game.hud_scale, false)
	assert_eq(game.focus_id, focus_before, "the drag changed the player focus in a league watch")
	game.camera.set_mode("full")
	game.queue_free()


func test_a_hidden_hud_leaves_no_ghost_player_card_hold_zone() -> void:
	_fresh()
	var game := await _match()
	var player = game.engine.players[2]
	game.focus_id = player.id
	game.actors.focus_id = player.id
	game.hud.queue_redraw()
	await get_tree().process_frame
	var card_box: Rect2 = game.hud.card.rect_for(game.hud.design_vp())
	assert_gt(card_box.size.x, 0.0, "the focused player card has no box")
	var at_design: Vector2 = card_box.get_center()
	assert_true(game.hud.interest.press_at(at_design),
		"the visible focused player card did not arm a hold")
	game.hud.interest.clear()
	game.hud.set_hud_visible(false, true)
	game.hud.queue_redraw()
	await get_tree().process_frame
	assert_true(game.hud.interest.entity_at.call(at_design).is_empty(),
		"the hidden HUD kept the player-card hold zone")
	assert_false(game.hud.interest.press_at(at_design),
		"the hidden HUD armed a hold where the player card sat")
	var at_screen: Vector2 = at_design * game.hud_scale
	_mouse_button_at(game, at_screen, true)
	assert_true(game.input.held_by == null, "a press on the hidden player card armed a hold")
	_mouse_button_at(game, at_screen, false)
	assert_false(game.hud.interest.is_open(), "the hidden player card opened an interest menu")
	game.queue_free()


func test_the_hud_holds_the_visible_focused_player_card() -> void:
	_fresh()
	var game := await _match()
	var player = game.engine.players[2]
	game.focus_id = player.id
	game.actors.focus_id = player.id
	game.hud.queue_redraw()
	await get_tree().process_frame
	var card_box: Rect2 = game.hud.card.rect_for(game.hud.design_vp())
	assert_gt(card_box.size.x, 0.0, "the focused player card has no box")
	_press_at(game, card_box, true)
	assert_true(game.hud.interest.press.watching, "the focused player card did not arm a hold")
	game.hud.interest.tick(InterestPress.HOLD + 0.01)
	assert_true(game.hud.interest.is_open(), "holding the focused player card did not open its menu")
	assert_eq(game.hud.interest.menu.kind, InterestNames.PLAYER,
		"the focused card opened the wrong menu")
	assert_eq(game.hud.interest.menu.club_id, str(player.key),
		"the focused card named the wrong player")
	_press_at(game, card_box, false)
	game.queue_free()


func test_a_short_click_on_a_focused_player_card_door_still_works() -> void:
	_fresh()
	var game := await _match()
	var player = game.engine.players[2]
	game.focus_id = player.id
	game.actors.focus_id = player.id
	game.hud.queue_redraw()
	await get_tree().process_frame
	var door: Rect2 = game.hud.card.stats_door(game.hud.design_vp())
	assert_gt(door.size.x, 0.0, "the focused player card has no stats door")
	var was_open: bool = game.hud.card.stats_open
	_press_at(game, door, true)
	_press_at(game, door, false)
	assert_ne(game.hud.card.stats_open, was_open,
		"a short click on the player card's STATS door was swallowed")
	game.queue_free()


func test_a_hud_hold_cancels_when_the_pointer_drags_off_the_club_name() -> void:
	_fresh()
	var game := await _match()
	var door := _hud_door(game, "team_0")
	assert_gt(door.size.x, 0.0, "the HUD painted no home club door")
	var at: Vector2 = door.get_center() * game.hud_scale
	_mouse_button_at(game, at, true)
	assert_true(game.hud.interest.press.watching,
		"a press on the scoreboard club did not arm a hold")
	assert_true(game.input.held_by != null, "the scoreboard club press did not route to its hold")
	var away: Vector2 = (door.get_center() + Vector2(InterestPress.SLOP + 2.0, 0.0)) * game.hud_scale
	_mouse_motion_at(game, away)
	assert_false(game.hud.interest.press.armed(), "travel past the slop left the HUD hold armed")
	game.hud.interest.tick(InterestPress.HOLD + 0.01)
	assert_false(game.hud.interest.is_open(), "a drag off the club name opened the interest menu")
	_mouse_button_at(game, away, false)
	assert_false(game.hud.interest.is_open(), "the drag's release opened the interest menu")
	game.queue_free()


func _wiki() -> Control:
	var screen: Control = Control.new()
	screen.set_script(load("res://scripts/ui/wiki_screen.gd"))
	add_child(screen)
	screen.ui_scale = 1.0
	screen.size = Vector2(1280, 800)
	return screen

func test_the_league_page_names_each_club_row() -> void:
	_fresh()
	var screen := _wiki()
	screen.open(LEAGUE, "")
	await get_tree().process_frame
	var zone := {}
	for z in screen.body.names.zones:
		zone = z
		break
	assert_false(zone.is_empty(), "the league page painted no club name")
	var at: Vector2 = (zone["rect"] as Rect2).get_center() + screen.body.position
	assert_eq(screen.body.club_at(at), str(zone["club_id"]), "the page named the wrong club")
	assert_true(screen.interest.press_at(at), "the page did not watch the club name")
	assert_true(screen.interest.tick(InterestPress.HOLD + 0.01), "the page never raised the menu")
	assert_eq(screen.interest.menu.club_id, str(zone["club_id"]), "the page's menu named another club")
	screen.queue_free()

func test_the_team_page_title_is_a_name_and_follows_gold() -> void:
	_fresh()
	var screen := _wiki()
	screen.open(TEAM, "ENG-MUN1")
	await get_tree().process_frame
	var zones: Array = screen.names.zones
	assert_false(zones.is_empty(), "the team page's title was not a name")
	assert_eq(str(zones[0]["club_id"]), "ENG-MUN1", "the title named the wrong club")
	season.set_interest("ENG-MUN1", true)
	screen.open(TEAM, "ENG-MUN1")
	await get_tree().process_frame
	assert_true(bool(screen.body.followed.get("ENG-MUN1", false)), "the followed club was not gold on the page")
	screen.queue_free()


func test_the_player_page_title_is_a_player_name_zone() -> void:
	_fresh()
	var screen := _wiki()
	var player_id := str(PLDatabase.row("SELECT id FROM player ORDER BY id LIMIT 1;").get("id", ""))
	screen.open(PLAYER, player_id)
	await get_tree().process_frame
	var title_kind := ""
	for zone in screen.names.zones:
		if str(zone.get("id", "")) == player_id:
			title_kind = str(zone.get("kind", ""))
	assert_eq(title_kind, InterestNames.PLAYER, "the player title was not a player name zone")
	screen.queue_free()


func test_a_player_menu_carries_the_star_copy() -> void:
	var menu := InterestMenu.new()
	menu.show_player("P-1", "Marcus Rashford", "ST · 82", false, Vector2(400, 300))
	assert_eq(menu.eyebrow(), "PLAYERS OF INTEREST", "the player card lost its eyebrow")
	assert_eq(menu.door_label(), "STAR PLAYER", "an unstarred player does not offer STAR PLAYER")
	assert_eq(menu.state_line(), "NOT STARRED · STAR TO PIN IN TRANSFERS",
		"the unstarred state line drifted")
	menu.show_player("P-1", "Marcus Rashford", "ST · 82", true, Vector2(400, 300))
	assert_eq(menu.door_label(), "REMOVE STAR", "a starred player does not offer REMOVE STAR")
	assert_eq(menu.state_line(), "STARRED · PINNED AT THE TOP OF TRANSFERS",
		"the starred state line drifted")


func test_a_club_menu_still_reads_the_follow_copy() -> void:
	var menu := InterestMenu.new()
	menu.show("ENG-MUN1", "Manchester United", "MUN", false, Vector2(400, 300))
	assert_eq(menu.eyebrow(), "TEAMS OF INTEREST", "the club card lost its eyebrow")
	assert_eq(menu.door_label(), "FOLLOW MUN", "the club door drifted")


func test_a_player_zone_reads_back_with_its_kind() -> void:
	var names := InterestNames.new()
	names.add_entity(Rect2(10, 10, 60, 14), "P-1", InterestNames.PLAYER)
	assert_eq(names.at(Vector2(20, 14)), "", "a player zone leaked into the club reader")
	var found := names.entity_at(Vector2(20, 14))
	assert_eq(str(found.get("kind", "")), InterestNames.PLAYER, "the zone lost its kind")
	assert_eq(str(found.get("id", "")), "P-1", "the zone lost its id")
	var club := InterestNames.new()
	club.add(Rect2(10, 10, 60, 14), "ENG-MUN1")
	assert_eq(club.at(Vector2(20, 14)), "ENG-MUN1", "a club zone stopped reading back")


func test_the_handle_opens_and_writes_a_player_menu() -> void:
	var current = _fresh()
	var player_id := str(PLDatabase.row("SELECT id FROM player ORDER BY id LIMIT 1;").get("id", ""))
	var hold := InterestHold.new()
	hold.season_of = func(): return current
	assert_true(hold.open(InterestNames.PLAYER, player_id, Vector2(400, 300)),
		"the player menu was refused")
	assert_eq(hold.menu.kind, InterestNames.PLAYER, "the menu lost its player kind")
	assert_eq(hold.menu.eyebrow(), "PLAYERS OF INTEREST", "the player menu lost its eyebrow")
	hold._toggle(InterestMenu.TOGGLE)
	assert_true(current.record.player_interest.is_starred(player_id),
		"the player menu did not star the player")
	hold.open(InterestNames.PLAYER, player_id, Vector2(400, 300))
	hold._toggle(InterestMenu.TOGGLE)
	assert_false(current.record.player_interest.is_starred(player_id),
		"the player menu did not unstar the player")
	assert_true(hold.open(InterestNames.CLUB, "ENG-MUN1", Vector2(400, 300)),
		"the club menu was refused")
	assert_false(hold.open(InterestNames.PLAYER, "", Vector2(400, 300)),
		"an empty player id opened a menu")
	hold.season_of = func(): return null
	assert_false(hold.open(InterestNames.PLAYER, player_id, Vector2(400, 300)),
		"a seasonless handle opened a menu")


func test_the_handle_urls_and_reads_a_player_target() -> void:
	var current = _fresh()
	var hold := InterestHold.new()
	hold.season_of = func(): return current
	hold.entity_at = func(_p: Vector2) -> Dictionary:
		return {"kind": InterestNames.PLAYER, "id": "P-1"}
	assert_eq(str(hold._target(Vector2.ZERO)["kind"]), InterestNames.PLAYER,
		"the player zone lost its kind")
	hold.entity_at = func(_p: Vector2) -> Dictionary: return {}
	hold.club_at = func(_p: Vector2) -> String: return "ENG-MUN1"
	assert_eq(str(hold._target(Vector2.ZERO)["id"]), "ENG-MUN1", "the club zone lost its id")
	hold.club_at = Callable()
	assert_true(hold._target(Vector2.ZERO).is_empty(), "a bare handle invented a target")
	hold.season_of = func(): return null
	assert_true(hold._target(Vector2.ZERO).is_empty(), "a seasonless handle invented a target")
	assert_eq(str(InterestHold._split("player:P-1")["kind"]), InterestNames.PLAYER,
		"a player address lost its kind")
	assert_eq(str(InterestHold._split("ENG-MUN1")["kind"]), InterestNames.CLUB,
		"a club address lost its kind")


func test_a_player_name_run_registers_a_player_zone() -> void:
	var canvas := _NameCanvas.new()
	canvas.size = Vector2(200, 50)
	add_child(canvas)
	canvas.queue_redraw()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(canvas.drew, "the player name never drew")
	var found := canvas.names.entity_at(Vector2(15, 8))
	assert_eq(str(found.get("kind", "")), InterestNames.PLAYER, "the run lost its kind")
	assert_eq(str(found.get("id", "")), "P-1", "the run lost its id")
	canvas.queue_free()


class _NameCanvas:
	extends Control
	var names := InterestNames.new()
	var drew := false

	func _draw() -> void:
		InterestNames.run_player(self, names, "P-1", "Marcus", Vector2(10, 12), 12,
			Color.WHITE, ThemeDB.fallback_font)
		drew = true
