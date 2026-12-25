extends GdToolsTest


const EXAMPLE := "res://data/custom_club_example.json"
const SLOT := "ENG-ARS1"
const OTHER := "ENG-EVE1"
const DESKTOP := Vector2(1600, 900)
const PHONE := Vector2(400, 820)

var SAVE_DIR := TestScratch.dir("saves_league_place")
var CACHE_DIR := TestScratch.dir("cache_league_place")
var folder := ""
var empty_folder := ""
var comps_folder := ""
var club_a: Dictionary = {}
var club_b: Dictionary = {}
var screens: Array = []


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	TestScratch.clear(SAVE_DIR)
	folder = TestScratch.new_dir("league_place_clubs")
	empty_folder = TestScratch.new_dir("league_place_none")
	comps_folder = TestScratch.new_dir("league_place_comps")
	CustomClubStore.dir = folder
	CustomCompetitionStore.dir = comps_folder
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	club_a = CustomClubStore.write(JSON.parse_string(
		FileAccess.get_file_as_string(EXAMPLE)))["club"]
	club_b = CustomClubStore.write(CustomClubDefaults.build("Harbour Rovers", "modest"))["club"]


func after_all() -> void:
	for raw in screens:
		if not is_instance_valid(raw):
			continue
		var screen: Control = raw
		if screen.season != null:
			screen.season.close()
		screen.queue_free()
	screens.clear()
	LeagueSeason.active = null
	LeagueSaveBoot.close()
	CustomClubStore.dir = CustomClubStore.DEFAULT_DIR
	CustomCompetitionStore.dir = CustomCompetitionStore.DEFAULT_DIR
	TestScratch.release(folder)
	TestScratch.release(empty_folder)
	TestScratch.release(comps_folder)
	TestScratch.clear(SAVE_DIR)
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _wizard(name: String = "") -> Control:
	var screen := TestCustomClubFixture.league_screen(self)
	screens.append(screen)
	screen.pages.open_wizard()
	screen.state.wizard["floors"] = LeagueFloors.floors_from(["PL"])
	screen.state.wizard["competitions"] = ["PL"]
	screen.state.wizard["uefa"] = false
	screen.state.wizard["conmebol"] = false
	screen.state.wizard["cups_off"] = _cup_ids(screen)
	screen.state.wizard["name"] = name
	return screen


func _cup_ids(screen: Control) -> Array:
	var out: Array = []
	for raw in LeagueWizardActions.cup_countries(screen):
		out.append(str((raw as Dictionary)["id"]))
	return out


func _item(items: Array, id: String) -> Dictionary:
	for raw in items:
		if str((raw as Dictionary).get("id", "")) == id:
			return raw
	return {}


func _ids(items: Array) -> Array:
	var out: Array = []
	for raw in items:
		out.append(str((raw as Dictionary).get("id", "")))
	return out


func _labels(items: Array) -> String:
	var out := PackedStringArray()
	for raw in items:
		out.append(str((raw as Dictionary).get("label", "")))
	return " | ".join(out)


func _placed(screen: Control) -> Array:
	return screen.state.wizard.get("placements", [])


func _blank_finance() -> Dictionary:
	return CustomClubPlacement.blank_finance()


func test_create_opens_placement_when_custom_clubs_exist() -> void:
	var screen: Control = _wizard()
	screen.click(LeagueBusy.CREATE)
	LeagueBusy.run_to_end(screen)
	assert_eq(screen.mode, "place", "CREATE skipped the placement step")
	assert_eq(str(_item(screen.buttons, LeagueBusy.CREATE).get("label", "")), "CREATE SEASON")
	assert_false(_item(screen.buttons, "place:skip").is_empty(), "placement lost SKIP")
	var view: Dictionary = screen.current_view()
	assert_eq((view["customs"] as Array).size(), 2)
	assert_eq(str(view["league"]), "PL")
	assert_eq((view["picks"] as Array).size(), 20, "the PL slots were not listed")
	screen.click("back")
	LeagueBusy.run_to_end(screen)
	assert_eq(screen.mode, screen.MODE_WIZARD, "BACK did not return to league selection")


func test_no_custom_clubs_goes_straight_to_create() -> void:
	var screen: Control = _wizard()
	screen.state.wizard["placements"] = [{"slot_id": SLOT, "custom_club_id": "x"}]
	CustomClubStore.dir = empty_folder
	assert_false(LeaguePlaceDoors.divert(screen), "placement showed with no custom clubs")
	CustomClubStore.dir = folder
	assert_eq(_placed(screen), [], "stale placements survived with no custom clubs")
	screen.mode = "place"
	assert_false(LeaguePlaceDoors.divert(screen), "placement re-entered itself")
	screen.mode = screen.MODE_WIZARD
	screen.state.wizard["floors"] = {}
	screen.state.wizard["competitions"] = []
	assert_false(LeaguePlaceDoors.divert(screen), "placement opened with no leagues")


func test_one_tap_swap_and_undo() -> void:
	var screen: Control = _wizard()
	assert_true(LeaguePlaceDoors.divert(screen))
	var a := str(club_a["id"])
	var b := str(club_b["id"])
	screen.click("place:swap:" + SLOT)
	assert_eq(str(screen.current_view()["notice"]), LeaguePlaceDoors.NEED_PICK)
	assert_eq(_placed(screen), [], "a swap landed without a selected custom club")
	screen.click("place:pick:" + a)
	var view: Dictionary = screen.current_view()
	assert_true(str(((view["customs"] as Array)[1] as Dictionary)["abbr"]).begins_with("SELECTED")
		or str(((view["customs"] as Array)[0] as Dictionary)["abbr"]).begins_with("SELECTED"))
	screen.click("place:swap:" + SLOT)
	assert_eq(_placed(screen), [{"slot_id": SLOT, "custom_club_id": a,
		"finance_overrides": _blank_finance()}])
	view = screen.current_view()
	assert_true(str(((view["swaps"] as Array)[0] as Dictionary)["label"]).contains("REPLACES ARSENAL"),
		str(view["swaps"]))
	assert_true(_labels(screen.buttons).contains("CREATE SEASON (1)"))
	var row := {}
	for raw in view["picks"]:
		if str((raw as Dictionary)["slot_id"]) == SLOT:
			row = raw
	assert_eq(str(row["name"]), "Redwood Athletic", "the slot row kept the replaced name")
	assert_eq(str(row["abbr"]), "WAS ARSENAL")
	assert_false(_item(screen.buttons, "place:undo:" + SLOT).is_empty(), "the swapped row lost UNDO")
	screen.click("place:pick:" + a)
	screen.click("place:swap:" + OTHER)
	assert_eq(_placed(screen), [{"slot_id": OTHER, "custom_club_id": a,
		"finance_overrides": _blank_finance()}], "a re-placed club stayed twice")
	screen.click("place:pick:" + b)
	screen.click("place:swap:" + OTHER)
	assert_eq(_placed(screen), [{"slot_id": OTHER, "custom_club_id": b,
		"finance_overrides": _blank_finance()}], "a slot held two clubs")
	screen.click("place:pick:" + a)
	screen.click("place:pick:" + a)
	assert_eq(screen.sheets.place.picked, "", "a second tap did not clear the selection")
	screen.click("place:undo:" + OTHER)
	assert_eq(_placed(screen), [], "UNDO left the swap in place")


func test_tabs_leagues_search_and_typing() -> void:
	var screen: Control = _wizard()
	assert_true(LeaguePlaceDoors.divert(screen))
	screen.click("place:tab:league")
	assert_eq(screen.sheets.place.tab, "league")
	screen.click("place:tab:nowhere")
	assert_eq(screen.sheets.place.tab, "league", "an unknown tab was accepted")
	screen.click("place:league:CH")
	assert_eq(screen.sheets.place.league, "CH")
	assert_eq(str(screen.current_view()["league"]), "PL", "a missing league filter stuck")
	screen.click("place:search")
	assert_true(LeaguePlaceDoors.type(screen, 0, "c"))
	assert_true(LeaguePlaceDoors.type(screen, 0, "h"))
	var picks: Array = screen.current_view()["picks"]
	assert_false(picks.is_empty())
	for raw in picks:
		assert_true(str((raw as Dictionary)["name"]).to_lower().contains("ch"), str(raw))
	assert_true(LeaguePlaceDoors.type(screen, KEY_BACKSPACE, ""))
	assert_true(LeaguePlaceDoors.type(screen, KEY_BACKSPACE, ""))
	assert_false(LeaguePlaceDoors.type(screen, KEY_BACKSPACE, ""), "an empty backspace ate BACK")
	assert_false(LeaguePlaceDoors.type(screen, 0, "!"))
	assert_false(LeaguePlaceDoors.press(screen, "place:nothing"))
	assert_false(LeaguePlaceDoors.press(screen, "wizard:other"))
	LeagueDoors.key(screen, KEY_ESCAPE)
	LeagueBusy.run_to_end(screen)
	assert_eq(screen.mode, screen.MODE_WIZARD, "ESC did not leave placement")


func test_dropped_leagues_prune_with_a_notice() -> void:
	var screen: Control = _wizard()
	screen.state.wizard["placements"] = [
		{"slot_id": SLOT, "custom_club_id": str(club_a["id"])},
		{"slot_id": "ENG-BUR1", "custom_club_id": str(club_b["id"])},
		{"slot_id": OTHER, "custom_club_id": "gone"}]
	assert_true(LeaguePlaceDoors.divert(screen))
	assert_eq(_placed(screen), [{"slot_id": SLOT, "custom_club_id": str(club_a["id"])}])
	assert_true(str(screen.current_view()["notice"]).begins_with("Dropped 2 swap(s)"))
	assert_eq(LeaguePlaceDoors.placements_of(screen),
		[{"slot_id": SLOT, "custom_club_id": str(club_a["id"]),
			"finance_overrides": _blank_finance()}])


func test_placement_finance_overrides_expand_validate_reset_and_scope() -> void:
	var screen: Control = _wizard()
	assert_true(LeaguePlaceDoors.divert(screen))
	var a := str(club_a["id"])
	screen.click("place:pick:" + a)
	screen.click("place:swap:" + SLOT)
	var view: Dictionary = screen.current_view()
	var swap: Dictionary = (view["swaps"] as Array)[0]
	assert_eq(str(swap["status"]), "Default finances")
	assert_false(bool(swap["expanded"]), "a fresh swap started expanded")
	screen.click("place:fin:" + SLOT)
	view = screen.current_view()
	swap = (view["swaps"] as Array)[0]
	assert_true(bool(swap["expanded"]), "FINANCES did not expand")
	assert_true(_item(screen.buttons, "place:undo:" + SLOT).is_empty() == false,
		"the swap lost UNDO")
	assert_true(_item(screen.buttons, "place:ov:%s:cash" % SLOT).is_empty() == false,
		"the finance panel lost its cash field")
	assert_true(_item(screen.buttons, "place:ov:%s:revenue_base" % SLOT).is_empty() == false)
	assert_true(_item(screen.buttons, "place:ov:%s:wage_budget" % SLOT).is_empty() == false)
	assert_true(_item(screen.buttons, "place:ov:%s:reputation" % SLOT).is_empty() == false)
	assert_false(_item(screen.buttons, "place:reset:" + SLOT).is_empty())
	assert_false(_item(screen.buttons, "place:done:" + SLOT).is_empty())
	screen.click("place:ov:%s:reputation" % SLOT)
	assert_eq(screen.sheets.place.focus_override, "reputation")
	assert_true(LeaguePlaceDoors.type(screen, 0, "7"))
	assert_true(LeaguePlaceDoors.type(screen, 0, "0"))
	assert_eq(_placed(screen)[0]["finance_overrides"]["reputation"], 70)
	view = screen.current_view()
	assert_eq(str((view["swaps"] as Array)[0]["status"]), "Custom finances")
	screen.click("place:ov:%s:reputation" % SLOT)
	assert_true(LeaguePlaceDoors.type(screen, 0, "0"))
	assert_eq(_placed(screen)[0]["finance_overrides"]["reputation"], 700)
	view = screen.current_view()
	var errors: Array = (view["swaps"] as Array)[0]["errors"]
	assert_false(errors.is_empty(), "an out-of-range override was accepted")
	view = screen.current_view()
	assert_false(bool(view["valid"]), "invalid overrides left CREATE live")
	assert_true(bool(_item(screen.buttons, LeagueBusy.CREATE)["disabled"]),
		"CREATE was not disabled")
	screen.click(LeagueBusy.CREATE)
	assert_eq(screen.mode, "place", "CREATE ignored invalid finance overrides")
	LeagueDoors.key(screen, KEY_ESCAPE)
	assert_eq(screen.sheets.place.focus_override, "", "Esc did not blur the override first")
	assert_eq(screen.mode, "place", "Esc left the screen while the field was focused")
	screen.click("place:reset:" + SLOT)
	view = screen.current_view()
	assert_eq(str((view["swaps"] as Array)[0]["status"]), "Default finances")
	assert_true(bool(view["valid"]), "RESET TO DEFAULTS left the override invalid")
	screen.click("place:ov:%s:cash" % SLOT)
	LeaguePlaceDoors.type(screen, 0, "5")
	screen.click("place:pick:" + a)
	screen.click("place:swap:" + OTHER)
	var moved: Array = _placed(screen)
	assert_eq(moved.size(), 1)
	assert_eq(moved[0]["slot_id"], OTHER)
	assert_eq(moved[0]["finance_overrides"], _blank_finance(),
		"moving the club to another slot kept old overrides")
	screen.click("place:fin:" + OTHER)
	screen.click("place:ov:%s:cash" % OTHER)
	LeaguePlaceDoors.type(screen, 0, "9")
	assert_eq(_placed(screen)[0]["finance_overrides"]["cash"], 9)
	LeagueDoors.key(screen, KEY_ESCAPE)
	assert_eq(screen.sheets.place.focus_override, "", "Esc did not blur the override first")
	LeagueDoors.key(screen, KEY_ESCAPE)
	LeagueBusy.run_to_end(screen)
	assert_eq(screen.mode, screen.MODE_WIZARD, "the second Esc did not leave placement")


func test_custom_league_slot_defaults_use_its_participant_count() -> void:
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(
		"res://data/custom_competition_example.json"))
	assert_true(bool(CustomCompetitionStore.write(doc).get("ok", false)),
		"the custom competition did not write")
	var ref := CustomCompetitionSchema.ref_for(str(doc["id"]))
	var screen: Control = _wizard()
	screen.state.wizard["custom_selected"] = [str(doc["id"])]
	screen.state.wizard["competitions"] = LeagueWizardCustom.competitions_for(
		screen.state.wizard, screen.state.wizard["floors"])
	assert_true(LeaguePlaceDoors.divert(screen), "the custom league slots were not listed")
	var slot := "SCO-STE1"
	assert_true(_ids(screen.current_view()["leagues"]).has(ref), "the custom league chip is missing")
	var a := str(club_a["id"])
	screen.click("place:pick:" + a)
	screen.click("place:swap:" + slot)
	screen.click("place:fin:" + slot)
	var swap: Dictionary = (screen.current_view()["swaps"] as Array)[0]
	assert_eq(str(swap["competition_id"]), ref)
	assert_eq(int(swap["clubs"]), 6, "the custom league fell back to one club")
	var stature := str(club_a.get("stature", CustomClubStature.DEFAULT_STATURE))
	var stadium: Dictionary = club_a.get("stadium", {}) if club_a.get("stadium") is Dictionary \
		else {}
	var seats := int(stadium.get("capacity", CustomClubStature.capacity(stature)))
	var expected := CustomClubStature.computed(stature, seats, ref, 6)
	var defaults: Dictionary = swap["defaults"]
	assert_eq(str(defaults["reputation"]), str(int(expected["reputation"])))
	assert_eq(str(defaults["cash"]), LeaguePlaceView.money(int(expected["cash"])))
	assert_eq(str(defaults["revenue_base"]), LeaguePlaceView.money(int(expected["revenue_base"])))
	assert_eq(str(defaults["wage_budget"]), LeaguePlaceView.money(int(expected["wage_budget"])))
	var labels := _labels(screen.buttons)
	assert_true(labels.contains("FINANCES IN BDL (6 CLUBS)"), labels)
	assert_false(labels.contains("FINANCES IN custom:"), "the finance heading kept the raw id")
	for key in CustomClubSchema.FINANCE_KEYS:
		var label := "%s · Default: %s" % [str(LeaguePlaceSheet.FINANCE_LABELS[key]),
			str(defaults[key])]
		assert_true(labels.contains(label), "the persistent field label is missing: " + label)
	screen.click("place:ov:%s:reputation" % slot)
	screen.click("place:ov:%s:reputation" % slot)
	LeaguePlaceDoors.type(screen, 0, "9")
	labels = _labels(screen.buttons)
	assert_true(labels.contains("Reputation (1-99) · Default: %s" % str(defaults["reputation"])),
		"typing hid the field name and default: " + labels)


func test_phone_override_field_opens_and_closes_the_soft_keyboard() -> void:
	var screen: Control = _wizard()
	screen.touch = true
	assert_true(LeaguePlaceDoors.divert(screen))
	var a := str(club_a["id"])
	screen.click("place:pick:" + a)
	screen.click("place:swap:" + SLOT)
	screen.click("place:fin:" + SLOT)
	var shown: Array = []
	var hidden := {"n": 0}
	SoftKeyboard.on_show = func(text: String, frame: Rect2, max_length: int) -> void:
		shown.append([text, frame, max_length])
	SoftKeyboard.on_hide = func() -> void:
		hidden["n"] = int(hidden["n"]) + 1
	SoftKeyboard.on_shown = func() -> bool:
		return true
	screen.click("place:ov:%s:cash" % SLOT)
	assert_eq(shown.size(), 1, "tapping the override field did not open the soft keyboard")
	assert_eq(str((shown[0] as Array)[0]), "")
	assert_eq(int((shown[0] as Array)[2]), 13, "the override keyboard has the wrong limit")
	assert_gte(((shown[0] as Array)[1] as Rect2).size.y, 1.0,
		"the override keyboard frame is empty")
	LeaguePlaceDoors.type(screen, 0, "5")
	assert_eq(_placed(screen)[0]["finance_overrides"]["cash"], 5)
	screen.click("place:ov:%s:cash" % SLOT)
	assert_eq(shown.size(), 2, "re-tapping the field did not refresh the keyboard")
	assert_eq(str((shown[1] as Array)[0]), "5", "the reopened keyboard lost the value")
	LeagueDoors.key(screen, KEY_ENTER)
	assert_gte(int(hidden["n"]), 1, "committing the override did not hide the keyboard")
	screen.click("place:ov:%s:reputation" % SLOT)
	assert_eq(shown.size(), 3)
	screen.click("place:done:" + SLOT)
	assert_gte(int(hidden["n"]), 2, "closing the finance panel did not hide the keyboard")
	SoftKeyboard.on_show = Callable()
	SoftKeyboard.on_hide = Callable()
	SoftKeyboard.on_shown = Callable()


func test_layouts_split_wide_and_tab_on_phones() -> void:
	var screen: Control = _wizard()
	assert_true(LeaguePlaceDoors.divert(screen))
	screen.click("place:pick:" + str(club_a["id"]))
	screen.click("place:swap:" + SLOT)
	var sheet := LeaguePlaceSheet.new()
	var view: Dictionary = screen.current_view()
	var wide := _ids(sheet.layout(DESKTOP, view))
	assert_true(wide.has("place:search") and wide.has("place:pick:" + str(club_b["id"])),
		"the wide layout dropped a pane")
	assert_false(wide.has("place:tab:customs"), "the wide layout drew phone tabs")
	assert_true(wide.has("place:undo:" + SLOT))
	view["touch"] = true
	view["tab"] = "customs"
	var phone := sheet.layout(PHONE, view)
	assert_true(_ids(phone).has("place:tab:customs") and _ids(phone).has("place:tab:league"))
	assert_false(_ids(phone).has("place:search"), "the phone showed both panes")
	view["tab"] = "league"
	view["swaps"] = []
	view["notice"] = "note"
	var league := sheet.layout(PHONE, view)
	assert_true(_ids(league).has("place:search"))
	assert_true(_labels(league).contains("No swaps yet"))
	for raw in league:
		var rect: Rect2 = (raw as Dictionary)["rect"]
		if str((raw as Dictionary).get("kind", "")) in ["button", "chip", "field"]:
			assert_true(rect.size.y >= 44.0, "a phone door is under 44 px: %s" % str(raw))
		if str((raw as Dictionary).get("kind", "")) == "chip":
			assert_true(int((raw as Dictionary)["text_size"]) > 9, "a chip kept the 9 px label")
	assert_eq(LeaguePlaceSheet.create_label(0), "CREATE SEASON")
	assert_eq(str(_item(phone, LeagueBusy.CREATE)["label"]), "CREATE (1)")
	assert_eq(LeaguePlaceSheet.sub_label(1), "1 SWAP · OPTIONAL")
	assert_eq(LeaguePlaceSheet.sub_label(2), "2 SWAPS · OPTIONAL")
	assert_true(LeaguePlaceSheet.sub_label(0).begins_with("OPTIONAL"))
	assert_null(LeaguePlaceSheet.sheet_of(RefCounted.new()))
	assert_eq(LeaguePlaceView.slot_label({}), "?")
	assert_eq(LeaguePlaceView.identity({"identity": 3}, "name"), "")
	assert_eq(LeaguePlaceView.colour({"colours": {"primary": "zz"}}), LeaguePlaceView.colour({}))


func test_placed_save_blocks_and_drifts_on_load() -> void:
	var screen: Control = _wizard("Placed League")
	assert_true(LeaguePlaceDoors.divert(screen))
	screen.click("place:pick:" + str(club_a["id"]))
	screen.click("place:swap:" + SLOT)
	screen.click(LeagueBusy.CREATE)
	LeagueBusy.run_to_end(screen)
	assert_not_null(screen.season, str(screen.state.wizard.get("error", "")))
	assert_eq(screen.mode, "setup", "creation did not reach Teams of Interest")
	var slug := str(screen.season.save.slug)
	assert_eq(CustomClubLoadCheck.entries(screen.season.save).size(), 1)
	assert_eq(str(PLDatabase.row("SELECT name FROM club WHERE id = ?;", [SLOT])["name"]),
		"Redwood Athletic")
	LeagueSystemActions.unload(screen)
	screen.pages.open_load()
	CustomClubStore.delete(str(club_a["id"]))
	screen.click("open:" + slug)
	assert_eq(screen.mode, screen.MODE_LOAD, "a blocked load left Load League")
	var error := str(screen.state.load_error)
	assert_true(error.contains("\"Redwood Athletic\" is missing"), error)
	var lines: Array = screen.sheets.load_sheet.banner_lines(error)
	assert_true(str(lines[0]).begins_with("! Cannot open"), str(lines))
	assert_true(str(lines[1]).contains("Redwood Athletic"), str(lines))
	assert_eq(str(screen.current_view()["error"]), error)
	var board = screen.sheets.load_sheet.board
	assert_eq(str((board.extras[0] as Dictionary)["tone"]), "danger")
	assert_eq(screen.sheets.load_sheet.banner_lines(""), [])
	assert_eq(screen.sheets.load_sheet.banner_lines("plain"), ["! plain"])
	var edited := club_a.duplicate(true)
	(edited["identity"] as Dictionary)["nickname"] = "The Firs"
	CustomClubStore.write(edited)
	screen.click("open:" + slug)
	assert_eq(str(screen.state.load_error), "", "a clean load kept the banner")
	assert_not_null(screen.season)
	screen.mode = screen.MODE_HUB
	var notice := str(screen.current_view().get("drift_notice", ""))
	assert_true(notice.contains("\"Redwood Athletic\" was edited"), notice)
	var drift: Array = screen.sheets.hub.drift_items(notice, DESKTOP, 100.0, false)
	assert_eq(str((drift[1] as Dictionary)["label"]).strip_edges(), "This save keeps its copy.")
	assert_false(_item(screen.sheets.hub.hub_layout(DESKTOP, screen.current_view()),
		"drift:dismiss").is_empty(), "the hub lost the dismiss door")
	screen.click("drift:dismiss")
	assert_eq(str(screen.current_view().get("drift_notice", "")), "", "DISMISS kept the notice")
	assert_eq(screen.sheets.hub.drift_items("", DESKTOP, 0.0, false), [])
	assert_eq(screen.sheets.hub.drift_items("One line", PHONE, 0.0, true).size(), 2)
	CustomClubStore.write(club_a)
