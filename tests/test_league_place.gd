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


func _wizard(name: String = "", floors: Array = ["PL"], selected: Array = []) -> Control:
	var screen := TestCustomClubFixture.league_screen(self)
	screens.append(screen)
	screen.pages.open_wizard()
	var map := LeagueFloors.floors_from(floors)
	screen.state.wizard["floors"] = map
	screen.state.wizard["custom_selected"] = selected
	screen.state.wizard["competitions"] = LeagueWizardCustom.competitions_for(
		screen.state.wizard, map)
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
			assert_true(UiTypography.size(StringName((raw as Dictionary)["text_size"])) > 9,
				"a chip kept the 9 px label")
	assert_eq(LeaguePlaceSheet.create_label(0), "CREATE SEASON")
	assert_eq(str(_item(phone, LeagueBusy.CREATE)["label"]), "CREATE (1)")
	assert_eq(LeaguePlaceSheet.sub_label(1), "1 SWAP · OPTIONAL")
	assert_eq(LeaguePlaceSheet.sub_label(2), "2 SWAPS · OPTIONAL")
	assert_true(LeaguePlaceSheet.sub_label(0).begins_with("OPTIONAL"))
	assert_null(LeaguePlaceSheet.sheet_of(RefCounted.new()))
	assert_eq(LeaguePlaceView.slot_label({}), "?")
	assert_eq(LeaguePlaceView.identity({"identity": 3}, "name"), "")
	assert_eq(LeaguePlaceView.colour({"colours": {"primary": "zz"}}), LeaguePlaceView.colour({}))


func _tap_h(base: float, touch: bool) -> float:
	return maxf(base, 44.0) if touch else base


func _next_below(items: Array, rect: Rect2) -> Rect2:
	var best := Rect2()
	for raw in items:
		var other: Rect2 = (raw as Dictionary)["rect"]
		if is_equal_approx(other.position.x, rect.position.x) \
				and is_equal_approx(other.position.y, rect.position.y) \
				and is_equal_approx(other.size.x, rect.size.x) \
				and is_equal_approx(other.size.y, rect.size.y):
			continue
		if other.position.x >= rect.end.x - 0.01 or other.end.x <= rect.position.x + 0.01:
			continue
		if other.position.y < rect.end.y - 0.01:
			continue
		if best == Rect2() or other.position.y < best.position.y:
			best = other
	return best


func _assert_bands(items: Array, tag: String) -> Vector2i:
	var counts := Vector2i.ZERO
	for raw in items:
		var item: Dictionary = raw
		var kind := str(item.get("kind", ""))
		if kind != "caption" and kind != "note":
			continue
		var rect: Rect2 = item["rect"]
		var caption := kind == "caption"
		var design := InterestBoard.CAPTION_H if caption else InterestBoard.NOTE_H
		var role := InterestBoard.CAPTION_SIZE if caption else InterestBoard.NOTE_SIZE
		var font: Font = UiTypography.font(role)
		var size: int = UiTypography.size(role)
		assert_almost_eq(rect.size.y, InterestBoard.band_h(design, font, size), 0.01,
			"a %s band did not use its helper at %s" % [kind, tag])
		var asc: float = font.get_ascent(size)
		var desc: float = font.get_descent(size)
		var glyph_top: float = rect.position.y + (rect.size.y - asc - desc) * 0.5
		var glyph_bottom: float = glyph_top + asc + desc
		assert_gte(glyph_top - rect.position.y, 4.0 - 0.01,
			"a %s band clipped its top at %s" % [kind, tag])
		assert_lte(glyph_bottom, rect.end.y - 4.0 + 0.01,
			"a %s band clipped its bottom at %s" % [kind, tag])
		var next := _next_below(items, rect)
		if next != Rect2():
			assert_gte(next.position.y - glyph_bottom, 8.0 - 0.01,
				"a %s band crowded the next control at %s" % [kind, tag])
		if caption:
			counts.x += 1
		else:
			counts.y += 1
	return counts


func test_the_place_caption_and_note_bands_grow_with_the_text() -> void:
	var screen: Control = _wizard()
	assert_true(LeaguePlaceDoors.divert(screen))
	screen.click("place:pick:" + str(club_a["id"]))
	screen.click("place:swap:" + SLOT)
	screen.click("place:fin:" + SLOT)
	var view: Dictionary = screen.current_view()
	var sheet := LeaguePlaceSheet.new()
	for vp in [DESKTOP, PHONE]:
		for touch in [false, true]:
			var tab_view: Dictionary = view.duplicate(true)
			tab_view["touch"] = touch
			tab_view["tab"] = "customs"
			var customs: Array = sheet.layout(vp, tab_view)
			var counts := _assert_bands(customs, "place customs %s touch=%s" % [vp, touch])
			assert_gte(counts.x, 3, "the customs tab lost a caption at %s touch=%s" % [vp, touch])
			assert_gte(counts.y, 2, "the customs tab lost a note at %s touch=%s" % [vp, touch])
			tab_view["tab"] = "league"
			var league: Array = sheet.layout(vp, tab_view)
			var league_counts := _assert_bands(league, "place league %s touch=%s" % [vp, touch])
			assert_gte(league_counts.x, 2, "the league tab lost a caption at %s touch=%s" % [vp, touch])


func test_place_club_rows_use_the_stack_pitch_and_reserve_their_controls() -> void:
	var screen: Control = _wizard()
	assert_true(LeaguePlaceDoors.divert(screen))
	screen.click("place:pick:" + str(club_a["id"]))
	screen.click("place:swap:" + SLOT)
	var sheet := LeaguePlaceSheet.new()
	for vp in [DESKTOP, PHONE]:
		var view: Dictionary = screen.current_view().duplicate(true)
		view["touch"] = vp == PHONE
		view["tab"] = "customs"
		var items: Array = sheet.layout(vp, view)
		var seen := 0
		for raw in items:
			var item: Dictionary = raw
			if str(item.get("kind", "")) != "club":
				continue
			seen += 1
			assert_eq(float(item.get("right_reserve", 0.0)), LeaguePlaceSheet.ROW_RESERVE,
				"a place club row dropped its right-hand reserve at %s" % vp)
			var min_h: float = 52.0 if bool(view["touch"]) else LeagueExtra.ROW_H + 10.0
			assert_almost_eq((item["rect"] as Rect2).size.y,
				_tap_h(InterestRows.club_height(min_h), bool(view["touch"])), 0.01,
				"a place club row left its two-line stack at %s" % vp)
		assert_gte(seen, 1, "the place layout drew no club row at %s" % vp)


func test_a_long_place_list_still_scrolls_clear_of_the_bottom_band() -> void:
	var screen: Control = _wizard()
	assert_true(LeaguePlaceDoors.divert(screen))
	var view: Dictionary = screen.current_view().duplicate(true)
	var vp := Vector2(400.0, 820.0)
	view["touch"] = true
	view["tab"] = "league"
	view["query"] = ""
	var items: Array = LeaguePlaceSheet.new().layout(vp, view)
	var body := LeagueBody.new()
	body.set_sheet(items, vp, true, 0.0)
	assert_gt(body.max_scroll(), 0.0, "a full league club list did not overflow a phone sheet")
	body.scroll_to(body.max_scroll())
	var bottom := 0.0
	for raw in body.content:
		bottom = maxf(bottom, ((raw as Dictionary)["rect"] as Rect2).end.y)
	var usable: float = vp.y - 56.0
	assert_lte(bottom - body.scroll, usable - 24.0 + 0.01,
		"the last place row scrolled into the reserved bottom band")
	assert_gte(bottom - body.scroll, usable - 24.0 - 0.01,
		"the place list kept less than the scroll end pad")
	body.free()


func test_place_two_pane_and_right_pane_grid_follow_the_responsive_grid() -> void:
	var screen: Control = _wizard()
	assert_true(LeaguePlaceDoors.divert(screen))
	var sheet := LeaguePlaceSheet.new()
	var view: Dictionary = screen.current_view().duplicate(true)
	view["touch"] = false
	var seen: Array = []
	for density in [1.0, 2.0]:
		TestUiGridProbe.sync(density)
		var row: Array = []
		for pair in [[Vector2(1600, 900), 2], [Vector2(1280, 720), 1],
				[Vector2(1024, 600), 1]]:
			var vp: Vector2 = pair[0]
			var want_cols: int = int(pair[1])
			var items: Array = sheet.layout(vp, view)
			var cells: Array = []
			for raw in items:
				var id := str((raw as Dictionary).get("id", ""))
				if id.begins_with("place:swap:") or id.begins_with("place:undo:"):
					cells.append((raw as Dictionary)["rect"] as Rect2)
			var usable := TestUiGridProbe.usable_width(vp)
			var left_w := clampf(usable * 0.4, 360.0, 540.0)
			var right_x := TestUiGridProbe.MARGIN + left_w + TestUiGridProbe.GUTTER
			var right_w := maxf(usable - left_w - TestUiGridProbe.GUTTER, 1.0)
			var cols := TestUiGridProbe.columns(right_w)
			var cell_w := TestUiGridProbe.cell_width(right_w, cols)
			assert_eq(cols, want_cols, "the right-pane grid chose the wrong columns at %s" % vp)
			assert_gte(cells.size(), 2, "the right pane drew too few club rows at %s" % vp)
			for i in range(cells.size()):
				assert_almost_eq(cells[i].size.x, cell_w, 0.01,
					"a right-pane club row width drifted at %s" % vp)
				assert_almost_eq(cells[i].position.x,
					TestUiGridProbe.cell_x(i % cols, cols, cell_w, TestUiGridProbe.GUTTER, right_x),
					0.01, "a right-pane club row left its column at %s" % vp)
				assert_lte(cells[i].end.x, vp.x - TestUiGridProbe.MARGIN + 0.01,
					"a right-pane club row ran off the sheet at %s" % vp)
			row.append([cols, cell_w, cells[0].position.x])
		seen.append(row)
	TestUiGridProbe.sync(1.0)
	assert_eq(seen[0], seen[1], "the plane grid columns moved with display density")


func test_place_two_pane_breakpoint_is_the_shared_grid_edge() -> void:
	var screen: Control = _wizard()
	assert_true(LeaguePlaceDoors.divert(screen))
	var sheet := LeaguePlaceSheet.new()
	var view: Dictionary = screen.current_view().duplicate(true)
	view["touch"] = false
	var below := _ids(sheet.layout(Vector2(979, 600), view))
	assert_true(below.has("place:tab:customs"), "the 979-wide placement lost its tabs")
	assert_false(below.has("place:search"), "the 979-wide placement opened both panes")
	var edge := _ids(sheet.layout(Vector2(980, 600), view))
	assert_false(edge.has("place:tab:customs"), "the 980-wide placement kept its tabs")
	assert_true(edge.has("place:search"), "the 980-wide placement lost its two-pane split")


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


func _labels_of(leagues: Array) -> Array:
	var out: Array = []
	for raw in leagues:
		out.append(str((raw as Dictionary).get("label", "")))
	return out


func _nation_names(view: Dictionary) -> Array:
	var out: Array = []
	for raw in view.get("nations", []):
		out.append(str((raw as Dictionary).get("nation", "")))
	return out


func _write_standalone_doc() -> String:
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(
		"res://data/custom_competition_example.json"))
	doc["id"] = CustomClubSchema.new_uuid()
	doc["identity"]["name"] = "My Sunday League"
	doc["identity"]["short"] = "My Sunday League"
	doc["identity"]["code"] = "MSL"
	doc["link"] = {"mode": "standalone"}
	doc["rules"]["promotion_places"] = 0
	doc["rules"]["relegation_places"] = 0
	var slots: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = 'NL' ORDER BY id LIMIT 6;"):
		slots.append({"kind": "existing_club", "club_id": str(row["id"]), "claim": false})
	doc["participants"] = slots
	var written := CustomCompetitionStore.write(doc)
	assert_true(bool(written.get("ok", false)),
		"the standalone file did not write: %s" % str(written.get("errors", [])))
	return str(doc["id"])


func _write_replace_doc() -> String:
	var rep: Dictionary = CustomCompetitionTemplates.from_competition("SB",
		{"mode": "replace_tier", "replaces": "SB"}, 900)
	rep["id"] = CustomClubSchema.new_uuid()
	rep["identity"]["name"] = "Serie B Custom"
	rep["identity"]["short"] = "Serie B Custom"
	rep["identity"]["code"] = "SBC"
	var written := CustomCompetitionStore.write(rep)
	assert_true(bool(written.get("ok", false)),
		"the replacement file did not write: %s" % str(written.get("errors", [])))
	return str(rep["id"])


func test_league_picker_groups_nations_tiers_and_custom_links() -> void:
	var docs := {
		"rep_z": {"id": "rep_z", "identity": {"name": "Zeta League", "short": "Zeta",
			"code": "ZTA"}, "link": {"mode": "replace_tier", "replaces": "LL"}},
		"rep_a": {"id": "rep_a", "identity": {"name": "Alpha League", "short": "Alpha",
			"code": "ALP"}, "link": {"mode": "replace_tier", "replaces": "LL"}},
		"att_a": {"id": "att_a", "identity": {"name": "Attached One", "short": "A1",
			"code": "A1"}, "link": {"mode": "attach_below", "parent": "NL"}},
		"att_b": {"id": "att_b", "identity": {"name": "Attached Two", "short": "A2",
			"code": "A2"}, "link": {"mode": "attach_below", "parent": "custom:att_a"}},
		"stand_b": {"id": "stand_b", "identity": {"name": "beta Sundays", "short": "Beta",
			"code": "BS"}, "link": {"mode": "standalone"}},
		"stand_a": {"id": "stand_a", "identity": {"name": "Alpha Sundays", "short": "Alpha",
			"code": "AS"}, "link": {"mode": "standalone"}},
		"bad_anchor": {"id": "bad_anchor", "identity": {"name": "Bad Anchor", "short": "Bad",
			"code": "BAD"}, "link": {"mode": "attach_below", "parent": "ZZ"}},
	}
	var groups := LeaguePicker.nations(["LL", "PL", "custom:rep_z", "custom:rep_a",
		"custom:att_b", "custom:att_a", "custom:stand_b", "custom:stand_a",
		"custom:bad_anchor", "custom:missing-id", "FAC"], docs)
	assert_eq(groups.size(), 3, "the picker drew the wrong nation count")
	var england: Dictionary = groups[0]
	assert_eq(str(england["nation"]), "England", "England left its authored lead")
	assert_eq(_labels_of(england["leagues"] as Array),
		["Premier League", "Attached One", "Attached Two"],
		"England's tier and custom order drifted")
	assert_true(england.get("flag") != null, "England lost its flag")
	var spain: Dictionary = groups[1]
	assert_eq(str(spain["nation"]), "Spain", "Spain left its authored place")
	assert_eq(_labels_of(spain["leagues"] as Array),
		["La Liga", "Alpha League", "Zeta League"], "replacements did not sit at La Liga")
	var other: Dictionary = groups[2]
	assert_eq(str(other["nation"]), "Other", "the loose leagues did not trail as Other")
	assert_null(other.get("flag", "kept"), "the Other heading carried a flag")
	assert_eq(_labels_of(other["leagues"] as Array),
		["Alpha Sundays", "Bad Anchor", "beta Sundays", "FA Cup", "missing-id"],
		"the Other group lost its label order or a league")
	var total := 0
	for raw in groups:
		total += ((raw as Dictionary)["leagues"] as Array).size()
	assert_eq(total, 11, "the picker silently dropped an eligible league")
	var fallback_docs := {
		"one": {"id": "one", "identity": {"name": "  ", "short": "  Short Name ", "code": "ONE"},
			"link": {"mode": "standalone"}},
		"two": {"id": "two", "identity": {"name": "", "short": " ", "code": "TWO"},
			"link": {"mode": "standalone"}},
		"three": {"id": "three", "identity": {"name": "", "short": "", "code": "  "},
			"link": {"mode": "standalone"}},
	}
	var fallback := LeaguePicker.flat(LeaguePicker.nations(
		["custom:one", "custom:two", "custom:three"], fallback_docs))
	assert_eq(_labels_of(fallback), ["Short Name", "three", "TWO"],
		"the custom league label fallbacks drifted")
	assert_eq(LeaguePicker.title_case("south korea"), "South Korea", "title case drifted")


func test_picker_row_replaces_the_chip_grid_and_respects_single_league() -> void:
	var screen := _wizard()
	assert_true(LeaguePlaceDoors.divert(screen))
	var sheet: LeaguePlaceSheet = screen.sheets.place
	var view: Dictionary = screen.current_view()
	var wide := sheet.layout(DESKTOP, view)
	var picker := _item(wide, "place:picker")
	assert_false(picker.is_empty(), "the wide placement lost its league picker")
	assert_eq(str(picker.get("label", "")), "England · Premier League (FULL)",
		"the closed picker named another league")
	assert_true(picker.get("flag", null) != null, "the closed picker lost England's flag")
	assert_true(bool(picker.get("disabled", false)), "a single-league placement left the picker live")
	assert_eq((picker["rect"] as Rect2).size.y, FloorSelect.HEIGHT,
		"the closed picker row grew on desktop")
	assert_true(_item(wide, "place:list").is_empty(), "the single-league picker opened a list")
	for raw in wide:
		assert_false(str((raw as Dictionary).get("id", "")).begins_with("place:league:"),
			"the old flat league chip grid returned")
	var search_rect: Rect2 = _item(wide, "place:search")["rect"]
	var picker_rect: Rect2 = picker["rect"]
	assert_gte(picker_rect.position.y, search_rect.end.y, "the picker sits above SEARCH CLUBS")
	var caption_rect := Rect2()
	for raw in wide:
		var item: Dictionary = raw
		if str(item.get("label", "")) == "FULL LEAGUE CLUBS":
			caption_rect = item["rect"]
	assert_gte(caption_rect.position.y, picker_rect.end.y,
		"FULL LEAGUE CLUBS sits above the picker row")
	screen.click("place:picker")
	assert_false(sheet.picker_open, "a single-league picker opened")
	view = screen.current_view()
	view["touch"] = true
	view["tab"] = "league"
	var phone := sheet.layout(PHONE, view)
	var touch_picker := _item(phone, "place:picker")
	assert_eq((touch_picker["rect"] as Rect2).size.y, 44.0,
		"the touch picker row fell under a finger")
	assert_false(_item(phone, "place:search").is_empty(), "the narrow league tab lost SEARCH CLUBS")
	assert_eq(str(view["league"]), "PL", "the single-league view drifted")


func test_picker_caps_entries_headings_and_touch_sizes() -> void:
	var screen := _wizard("", ["L1", "LL2", "BL", "SA"])
	assert_true(LeaguePlaceDoors.divert(screen))
	var sheet: LeaguePlaceSheet = screen.sheets.place
	var view: Dictionary = screen.current_view()
	assert_eq(_nation_names(view), ["England", "Spain", "Germany", "Italy"],
		"the picker nations left their authored order")
	var eng: Dictionary = (view["nations"] as Array)[0]
	assert_eq(_labels_of(eng["leagues"] as Array), ["Premier League", "Championship",
		"League One"], "England's active tiers landed out of order")
	assert_eq(str(view["league"]), "PL", "the picker did not default to the top tier")
	view["picker_open"] = true
	var desk := sheet.layout(DESKTOP, view)
	var desk_list := _item(desk, "place:list")
	assert_false(desk_list.is_empty(), "the open picker drew no list")
	assert_eq(int(desk_list.get("visible_cap", 0)), 10, "the desktop picker lost its cap")
	var entries: Array = desk_list["entries"]
	assert_true(bool((entries[0] as Dictionary).get("heading", false)),
		"the first picker row was not a nation heading")
	assert_eq(str((entries[0] as Dictionary)["label"]), "England",
		"the first heading named another nation")
	assert_true((entries[0] as Dictionary).get("flag", null) != null,
		"the nation heading lost its flag")
	assert_eq(float((entries[1] as Dictionary).get("indent", 0.0)), 14.0,
		"the league rows lost their indent")
	var touch_view: Dictionary = view.duplicate()
	touch_view["touch"] = true
	touch_view["tab"] = "league"
	var tall := sheet.layout(Vector2(1000, 1200), touch_view)
	assert_eq(int(_item(tall, "place:list").get("visible_cap", 0)), 7,
		"the touch picker lost its cap")
	var short := sheet.layout(PHONE, touch_view)
	var short_cap := int(_item(short, "place:list").get("visible_cap", 0))
	assert_true(short_cap >= 1 and short_cap <= 7,
		"the short touch picker ignored the room below its anchor")
	screen.click("place:picker")
	assert_true(sheet.picker_open, "the multi-league picker did not open")
	var list: FloorList = sheet.strip.pick_list()
	assert_not_null(list, "the open picker drew no floor list")
	var rows: Array = list.items()
	assert_true(bool(rows[0].get("heading", false)), "the list lost its nation heading")
	assert_eq(str(rows[0]["label"]), "England", "the list heading named another nation")
	assert_false(list.is_selectable(0), "a nation heading was selectable")
	assert_false(list.pick(0), "the list picked a nation heading")
	assert_true(list.max_scroll() > 0.0, "a long picker list did not overflow")
	var bar := list.get_node("ScrollBar") as ColorRect
	assert_true(bar.visible, "an overflowing picker hid its scroll indicator")
	var before: float = list.scroll
	screen.scroll_by(80.0)
	assert_gt(list.scroll, before, "scrolling the open picker did not move its list")
	screen.click("place:league:SA")
	screen.click("place:picker")
	list = sheet.strip.pick_list()
	assert_not_null(list, "the reopened picker drew no list")
	var labels: Array = []
	for raw in list.items():
		labels.append(str((raw as Dictionary)["label"]))
	assert_true(labels.has("Italy"), "opening did not scroll Italy into view")
	assert_true(labels.has("Serie A"), "opening did not scroll the selected league into view")


func test_picker_keyboard_pointer_and_dismissal() -> void:
	var screen := _wizard("", ["L1", "LL2", "BL", "SA"])
	assert_true(LeaguePlaceDoors.divert(screen))
	var sheet: LeaguePlaceSheet = screen.sheets.place
	screen.click("place:picker")
	assert_true(sheet.picker_open, "the picker did not open")
	var list: FloorList = sheet.strip.pick_list()
	assert_not_null(list, "the open picker drew no floor list")
	assert_eq(list.option_at(list.mark), "PL", "the picker did not start on the default league")
	screen.key(KEY_DOWN)
	list = sheet.strip.pick_list()
	assert_eq(list.option_at(list.mark), "CH", "Down did not step to the next league")
	assert_eq(str(screen.current_view()["league"]), "PL",
		"moving the highlight changed the selected league")
	screen.text_key(KEY_S, 115)
	list = sheet.strip.pick_list()
	assert_eq(list.option_at(list.mark), "L1", "S did not step down")
	assert_eq(sheet.query, "", "S typed into SEARCH CLUBS")
	screen.text_key(KEY_W, 119)
	list = sheet.strip.pick_list()
	assert_eq(list.option_at(list.mark), "CH", "W did not step up")
	screen.key(KEY_HOME)
	list = sheet.strip.pick_list()
	assert_eq(list.option_at(list.mark), "PL", "Home did not jump to the first league")
	screen.key(KEY_END)
	list = sheet.strip.pick_list()
	var last_id: String = list.option_at(list.mark)
	assert_eq(last_id, "SA", "End did not jump to the last league")
	screen.key(KEY_SPACE)
	assert_false(sheet.picker_open, "Space kept the picker open")
	assert_eq(str(screen.current_view()["league"]), last_id,
		"Space did not select the highlighted league")
	screen.click("place:picker")
	screen.key(KEY_HOME)
	screen.key(KEY_ENTER)
	assert_false(sheet.picker_open, "Enter kept the picker open")
	assert_eq(str(screen.current_view()["league"]), "PL",
		"Enter did not select the highlighted league")
	screen.click("place:picker")
	screen.refresh()
	list = sheet.strip.pick_list()
	var heading_rect: Rect2 = (list.items()[0] as Dictionary)["rect"]
	var heading_hit: String = screen.button_at(heading_rect.get_center())
	assert_eq(heading_hit, "", "a nation heading became a door")
	screen.click(heading_hit)
	assert_true(sheet.picker_open, "clicking a nation heading closed the picker")
	var row_rect := Rect2()
	for raw in list.items():
		var row: Dictionary = raw
		if str(list.option_at(int(row["index"]))) == "LL":
			row_rect = row["rect"]
			break
	assert_true(row_rect.size.x > 0.0, "the open list drew no La Liga row")
	var row_hit: String = screen.button_at(row_rect.get_center())
	assert_eq(row_hit, "place:league:LL", "the open row did not hit its league")
	screen.click(row_hit)
	assert_false(sheet.picker_open, "picking a league kept the picker open")
	var view: Dictionary = screen.current_view()
	assert_eq(str(view["league"]), "LL", "picking a league did not select it")
	assert_false((view["picks"] as Array).is_empty(), "picking a league drew no clubs")
	screen.click("place:picker")
	assert_true(sheet.picker_open, "the picker did not reopen")
	screen.click("place:picker")
	assert_false(sheet.picker_open, "tapping the picker row again kept it open")
	var a := str(club_a["id"])
	screen.click("place:pick:" + a)
	screen.click("place:swap:" + SLOT)
	assert_eq(_placed(screen).size(), 1, "the swap was not recorded")
	screen.click("place:picker")
	screen.key(KEY_ESCAPE)
	assert_false(sheet.picker_open, "Esc kept the picker open")
	assert_eq(screen.mode, "place", "the first Esc left Place custom clubs")
	assert_eq(_placed(screen).size(), 1, "the first Esc cleared swaps")
	screen.click("place:picker")
	screen.key(KEY_BACKSPACE)
	assert_false(sheet.picker_open, "Backspace kept the picker open")
	assert_eq(screen.mode, "place", "Backspace left Place custom clubs")
	screen.click("place:picker")
	screen.refresh()
	list = sheet.strip.pick_list()
	var outside := Vector2(list.position.x - 20.0, list.position.y + 10.0)
	assert_eq(screen.button_at(outside), "place:picker:close",
		"an outside press did not dismiss the picker")
	screen.click(screen.button_at(outside))
	assert_false(sheet.picker_open, "an outside press kept the picker open")
	assert_eq(str(screen.current_view()["league"]), "LL",
		"an outside press changed the selected league")
	screen.key(KEY_ESCAPE)
	LeagueBusy.run_to_end(screen)
	assert_eq(screen.mode, screen.MODE_WIZARD, "the second Esc did not leave placement")


func test_picker_search_finance_and_action_hooks_close_the_popover() -> void:
	var screen := _wizard("", ["L1", "LL2", "BL", "SA"])
	assert_true(LeaguePlaceDoors.divert(screen))
	var sheet: LeaguePlaceSheet = screen.sheets.place
	screen.click("place:picker")
	assert_true(sheet.picker_open, "the picker did not open")
	screen.text_key(0, 99)
	assert_false(sheet.picker_open, "typing kept the picker open")
	assert_eq(sheet.query, "c", "typing did not reach SEARCH CLUBS")
	var view: Dictionary = screen.current_view()
	var items: Array = sheet.layout(DESKTOP, view)
	assert_true(_item(items, "place:picker").is_empty(), "search kept the picker row")
	screen.key(KEY_BACKSPACE)
	assert_eq(sheet.query, "", "backspace did not clear the search")
	view = screen.current_view()
	items = sheet.layout(DESKTOP, view)
	var restored := _item(items, "place:picker")
	assert_false(restored.is_empty(), "clearing search did not restore the picker")
	assert_false(bool(restored.get("open", false)), "clearing search reopened the picker")
	assert_eq(str(view["league"]), "PL", "search changed the selected league")
	screen.text_key(0, 99)
	screen.click("place:picker")
	assert_false(sheet.picker_open, "the picker opened while searching")
	screen.key(KEY_BACKSPACE)
	var a := str(club_a["id"])
	screen.click("place:pick:" + a)
	screen.click("place:swap:" + SLOT)
	screen.click("place:fin:" + SLOT)
	screen.click("place:ov:%s:cash" % SLOT)
	assert_eq(sheet.focus_override, "cash", "the override field did not focus")
	var hidden := {"n": 0}
	SoftKeyboard.on_hide = func() -> void:
		hidden["n"] = int(hidden["n"]) + 1
	screen.click("place:picker")
	assert_true(sheet.picker_open, "the picker did not open over a finance panel")
	assert_eq(sheet.focus_override, "", "opening the picker kept the focused override")
	assert_gte(int(hidden["n"]), 1, "opening the picker did not hide the soft keyboard")
	assert_true(sheet.expanded == SLOT, "opening the picker collapsed the finance panel")
	SoftKeyboard.on_hide = Callable()
	screen.click("place:fin:" + SLOT)
	assert_false(sheet.picker_open, "expanding finance kept the picker open")
	assert_eq(sheet.expanded, "", "FINANCES did not collapse")
	screen.click("place:picker")
	screen.click("place:ov:%s:revenue_base" % SLOT)
	assert_false(sheet.picker_open, "focusing a finance field kept the picker open")
	assert_eq(sheet.focus_override, "revenue_base", "the override field did not focus")
	assert_true(sheet.expanded == SLOT, "focusing a finance field closed the panel")
	screen.click("place:picker")
	screen.click("place:reset:" + SLOT)
	assert_false(sheet.picker_open, "resetting finance kept the picker open")
	assert_eq(sheet.focus_override, "", "RESET kept the focused override")
	screen.click("place:picker")
	screen.click("place:done:" + SLOT)
	assert_false(sheet.picker_open, "finishing finance kept the picker open")
	assert_eq(sheet.expanded, "", "DONE kept the finance panel expanded")
	screen.click("place:picker")
	screen.click("place:tab:customs")
	assert_false(sheet.picker_open, "switching tabs kept the picker open")
	assert_eq(sheet.tab, "customs", "the tab did not switch")
	screen.click("place:tab:league")
	assert_eq(sheet.tab, "league", "the tab did not return to league")
	screen.click("place:picker")
	screen.click("place:pick:" + a)
	assert_false(sheet.picker_open, "picking a custom club kept the picker open")
	screen.click("place:picker")
	screen.click("place:swap:" + OTHER)
	assert_false(sheet.picker_open, "swapping kept the picker open")
	screen.click("place:picker")
	screen.click("place:undo:" + OTHER)
	assert_false(sheet.picker_open, "undoing kept the picker open")
	screen.click("place:picker")
	assert_true(sheet.picker_open, "the picker did not reopen before leaving")
	LeaguePlaceDoors.leave(screen)
	assert_false(sheet.picker_open, "leaving kept the picker open")
	sheet.picker_open = true
	assert_true(LeaguePlaceDoors.divert(screen), "placement did not reopen")
	assert_false(sheet.picker_open, "entering Place custom clubs started with the picker open")


func test_placement_custom_leagues_group_by_anchor_and_standalone_trails_other() -> void:
	var standalone_id := _write_standalone_doc()
	var replace_id := _write_replace_doc()
	var example: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(
		"res://data/custom_competition_example.json"))
	var written := CustomCompetitionStore.write(example)
	assert_true(bool(written.get("ok", false)),
		"the example competition did not write: %s" % str(written.get("errors", [])))
	var example_id := str(example["id"])
	var screen := _wizard("custom", ["PL"], [standalone_id, example_id, replace_id])
	assert_true(LeaguePlaceDoors.divert(screen), "placement did not list the custom leagues")
	var sheet: LeaguePlaceSheet = screen.sheets.place
	var view: Dictionary = screen.current_view()
	assert_eq(_nation_names(view), ["England", "Italy", "Other"],
		"custom leagues landed under the wrong nations")
	var nations: Array = view["nations"]
	var england: Dictionary = nations[0]
	assert_eq(_labels_of(england["leagues"] as Array), ["Premier League", "Championship",
		"League One", "League Two", "National League", "Border League"],
		"the attached league did not trail England's seeded tiers")
	assert_true(england.get("flag") != null, "England lost its flag")
	var italy: Dictionary = nations[1]
	assert_eq(_labels_of(italy["leagues"] as Array), ["Serie A", "Serie B Custom"],
		"the replacement league did not sit at its replaced tier")
	var other: Dictionary = nations[2]
	assert_eq(_labels_of(other["leagues"] as Array), ["My Sunday League"],
		"the standalone league did not trail as Other")
	assert_null(other.get("flag", "kept"), "the Other heading carried a flag")
	assert_eq(str(view["league"]), "PL", "the picker defaulted away from the first league")
	var closed: Array = sheet.layout(DESKTOP, view)
	assert_eq(str(_item(closed, "place:picker").get("label", "")),
		"England · Premier League (FULL)", "the closed picker lost its nation label")
	var standalone_ref := CustomCompetitionSchema.ref_for(standalone_id)
	screen.click("place:league:" + standalone_ref)
	view = screen.current_view()
	assert_eq(str(view["league"]), standalone_ref, "the standalone league was not selectable")
	assert_eq((view["picks"] as Array).size(), 6, "the standalone league listed the wrong clubs")
	var after: Array = sheet.layout(DESKTOP, view)
	assert_eq(str(_item(after, "place:picker").get("label", "")),
		"Other · My Sunday League (FULL)", "the Other closed label lost its nation")
	screen.click("place:picker")
	view = screen.current_view()
	assert_true(bool(view["picker_open"]), "the picker did not open for the Other group")
	var list: FloorList = sheet.strip.pick_list()
	assert_not_null(list, "the Other group opened no list")
	list.scroll_by(list.max_scroll())
	var seen: Array = []
	for raw in list.items():
		seen.append(str((raw as Dictionary)["label"]))
	assert_true(seen.has("Other"), "the tail did not paint the Other heading")
	assert_true(seen.has("My Sunday League"), "the Other group lost its standalone league")
