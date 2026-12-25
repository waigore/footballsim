extends GdToolsTest


const EXAMPLE := "res://data/custom_club_example.json"
const COMP_EXAMPLE := "res://data/custom_competition_example.json"
const SLOT := "ENG-ARS1"
const OTHER := "ENG-EVE1"
const DESKTOP := Vector2(1600, 900)
const PHONE := Vector2(400, 820)
const UI_CUSTOM_SEED := 2420

var SAVE_DIR := TestScratch.dir("saves_ui_custom_competition_new_league")
var CACHE_DIR := TestScratch.dir("cache_ui_custom_competition_new_league")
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
	folder = TestScratch.new_dir("ui_custom_competition_new_league_clubs")
	empty_folder = TestScratch.new_dir("ui_custom_competition_new_league_none")
	comps_folder = TestScratch.new_dir("ui_custom_competition_new_league_comps")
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
	TestCustomClubFixture.close()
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


func _item(items: Array, id: String) -> Dictionary:
	for raw in items:
		if str((raw as Dictionary).get("id", "")) == id:
			return raw
	return {}


func _custom_write(doc: Dictionary) -> String:
	var out := CustomCompetitionStore.write(doc)
	assert_true(out["ok"], "%s: %s" % [str(doc.get("identity", {})), str(out.get("errors", []))])
	return str(doc["id"])


func _custom_screen() -> Control:
	var screen := TestCustomClubFixture.league_screen(self)
	screens.append(screen)
	screen.pages.open_wizard()
	return screen


func test_custom_new_league_floor_and_placement_hide_installed_club() -> void:
	TestScratch.clear(comps_folder)
	var example: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(COMP_EXAMPLE))
	_custom_write(example)
	var ref := CustomCompetitionSetup.ref_for(str(example["id"]))
	var screen := _custom_screen()
	var options: Array = (screen.current_view()["floor_options"] as Dictionary)["England"]
	assert_eq(str(_item(options, ref).get("label", "")), "BORDER LEAGUE · 6 LEAGUES",
		"the custom floor label drifted")
	assert_true(LeagueWizardActions.press(screen, "wfloor:England"), "the floor list did not open")
	assert_true(LeagueWizardActions.press(screen, "wpick:England:" + ref), "the custom floor was not picked")
	var comps := LeagueWizardActions.competitions_of(screen)
	assert_eq(comps.slice(0, 5), ["PL", "CH", "L1", "L2", "NL"])
	assert_true(comps.has(ref), "the custom league was not in the payload: %s" % str(comps))
	assert_true(LeaguePlaceDoors.divert(screen), "placement did not open with a free custom club")
	assert_eq(screen.mode, screen.MODE_PLACE)
	var place_view: Dictionary = screen.current_view()
	assert_eq(int(place_view.get("hidden", 0)), 1, "the installed custom club was not counted")
	assert_eq((place_view["customs"] as Array).size(), 1, "the installed custom club stayed selectable")
	assert_eq(str((place_view["customs"][0] as Dictionary)["id"]), str(club_b["id"]),
		"the wrong custom club remained in placement")
	LeaguePlaceDoors.show_league(screen, ref)
	var picks: Array = screen.current_view()["picks"]
	assert_true(not _item(picks, "SCO-STE1").is_empty(), "the claimed custom slot is missing")
	assert_eq(str(_item(picks, "SCO-STE1").get("abbr", "")), "BDL",
		"the custom league slot showed another competition")
	var layout := LeaguePlaceSheet.new().layout(PHONE, screen.current_view())
	var labels: Array = []
	for raw in layout:
		if str((raw as Dictionary).get("kind", "")) == "note":
			labels.append(str((raw as Dictionary).get("label", "")))
	assert_true(" ".join(PackedStringArray(labels)).contains("1 CLUB ALREADY IN A CUSTOM COMPETITION · HIDDEN"),
		str(labels))


func test_custom_replacement_and_section_ticks_fit_phone_viewports() -> void:
	TestScratch.clear(comps_folder)
	var example: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(COMP_EXAMPLE))
	_custom_write(example)
	var replacement := CustomCompetitionTemplates.from_competition("SB",
		{"mode": "replace_tier", "replaces": "SB"}, UI_CUSTOM_SEED)
	replacement["id"] = CustomClubSchema.new_uuid()
	replacement["identity"]["name"] = "Serie B Custom"
	replacement["identity"]["short"] = "Serie B Custom"
	replacement["identity"]["code"] = "SBC"
	var replacement_id := _custom_write(replacement)
	var standalone := CustomCompetitionDefaults.blank("league", UI_CUSTOM_SEED + 1, "England")
	standalone["identity"]["name"] = "Drift League"
	standalone["identity"]["short"] = "Drift League"
	standalone["identity"]["code"] = "DRF"
	var standalone_id := _custom_write(standalone)
	var screen := _custom_screen()
	screen.touch = true
	screen.size = PHONE
	screen.refresh()
	var view: Dictionary = screen.current_view()
	var entries: Array = view.get("custom_section", [])
	assert_true(not _item(entries, "wreplace:" + replacement_id).is_empty(),
		"the replacement toggle left the custom section: %s" % str(entries))
	assert_true(not _item(entries, "wcustom:" + standalone_id).is_empty(),
		"the standalone custom league left the custom section")
	var sheet := LeagueStartSheet.new()
	add_child(sheet.wizard_board)
	var items: Array = sheet.wizard_layout(PHONE, view)
	for raw in items:
		var item: Dictionary = raw
		var id := str(item.get("id", ""))
		if not (id.begins_with("wreplace:") or id.begins_with("wcustom:")):
			continue
		var rect: Rect2 = item["rect"]
		assert_gte(rect.size.y, 44.0, "%s is under the phone tap floor" % id)
		assert_gte(rect.position.x, 0.0, "%s runs off the left" % id)
		assert_lte(rect.end.x, PHONE.x, "%s runs off the right" % id)
	assert_true(LeagueWizardActions.press(screen, "wreplace:" + replacement_id),
		"replace route returned false")
	var ref := CustomCompetitionSetup.ref_for(replacement_id)
	assert_true((screen.state.wizard["replacements"] as Array).has(ref))
	assert_true(LeagueWizardActions.competitions_of(screen).has(ref))
	sheet.wizard_board.queue_free()


func test_custom_only_save_drifts_and_blocks_in_the_place_ui() -> void:
	TestScratch.clear(comps_folder)
	var standalone := CustomCompetitionDefaults.blank("league", UI_CUSTOM_SEED + 2, "England")
	standalone["identity"]["name"] = "Drift League"
	standalone["identity"]["short"] = "Drift League"
	standalone["identity"]["code"] = "DRF"
	var standalone_id := _custom_write(standalone)
	var ref := CustomCompetitionSetup.ref_for(standalone_id)
	var season = TestCustomCompetitionFixture._create("Custom Drift", [], false, [], [], [ref])
	assert_not_null(season, "the custom-only save was not created")
	if season == null:
		return
	var slug := str(season.save.slug)
	var screen := _custom_screen()
	screen.season = season
	LeagueSaveDoors.open_save(screen, slug)
	assert_not_null(screen.season, "the custom-only save did not reopen: %s" % str(screen.state.load_error))
	if screen.season == null:
		return
	var edited := standalone.duplicate(true)
	(edited["identity"] as Dictionary)["name"] = "Drift League Edited"
	_custom_write(edited)
	LeagueSaveDoors.open_save(screen, slug)
	assert_not_null(screen.season, "an edited custom competition blocked the load: %s" % str(
		screen.state.load_error))
	screen.mode = screen.MODE_HUB
	screen.refresh()
	var notice := str(screen.current_view().get("drift_notice", ""))
	assert_true(notice.contains("\"Drift League\" was edited"), "the Hub lost the drift notice: %s" % notice)
	assert_eq(str(PLDatabase.row("SELECT name FROM competition WHERE id = ?;", [ref]).get("name", "")),
		"Drift League", "the edited JSON rewrote the save's copy")
	screen.click("drift:dismiss")
	assert_eq(str(screen.current_view().get("drift_notice", "")), "",
		"the Hub dismiss door kept the notice")
	screen.pages.open_load()
	CustomCompetitionStore.delete(standalone_id)
	screen.click("open:" + slug)
	assert_eq(screen.mode, screen.MODE_LOAD, "a deleted custom competition left Load League")
	var error := str(screen.state.load_error)
	assert_true(error.contains("\"Drift League\" is missing"), error)
	assert_true(error.contains("custom competition"), error)
	var lines: Array = screen.sheets.load_sheet.banner_lines(error)
	assert_true(str(lines[0]).begins_with("! Cannot open"), str(lines))
	assert_true(" ".join(PackedStringArray(lines)).contains("Drift League"), str(lines))
	_custom_write(standalone)


func test_custom_cup_and_supercup_are_selectable_without_a_nation() -> void:
	TestScratch.clear(comps_folder)
	var cup := CustomCompetitionDefaults.blank("cup", UI_CUSTOM_SEED + 10, "England")
	cup["identity"]["name"] = "Sunday Cup"
	cup["identity"]["short"] = "Sunday Cup"
	cup["identity"]["code"] = "SCP"
	var cup_id := _custom_write(cup)
	var sup := CustomCompetitionDefaults.blank("supercup", UI_CUSTOM_SEED + 11, "England")
	sup["identity"]["name"] = "Sunday Super Cup"
	sup["identity"]["short"] = "Sunday Super Cup"
	sup["identity"]["code"] = "SSC"
	var sup_id := _custom_write(sup)
	var cup_ref := CustomCompetitionSetup.ref_for(cup_id)
	var sup_ref := CustomCompetitionSetup.ref_for(sup_id)
	var screen := _custom_screen()
	assert_true(LeagueWizardActions.press(screen, "wfloor:England"), "England floor did not open")
	assert_true(LeagueWizardActions.press(screen, "wpick:England:"), "England floor did not clear")
	assert_true(LeagueWizardActions.press(screen, "wcustom:" + cup_id), "the cup was not selected")
	assert_true(LeagueWizardActions.press(screen, "wcustom:" + sup_id), "the supercup was not selected")
	var comps := LeagueWizardActions.competitions_of(screen)
	assert_true(comps.has(cup_ref) and comps.has(sup_ref), "custom cups left the payload: %s" % str(comps))
	var checked := CustomCompetitionSetup.review(screen.state.wizard["floors"],
		screen.state.wizard["replacements"], screen.state.wizard["customs"])
	assert_true(bool(checked.get("ok", false)), str(checked.get("errors", [])))
