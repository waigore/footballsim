extends GdToolsTest


const EXAMPLE := "res://data/custom_club_example.json"
const SLOT := "ENG-ARS1"

var SAVE_DIR := TestScratch.dir("saves_custom_cue")
var CACHE_DIR := TestScratch.dir("cache_custom_cue")
var folder := ""
var empty_folder := ""
var club_a: Dictionary = {}
var club_b: Dictionary = {}
var screens: Array = []


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	TestScratch.clear(SAVE_DIR)
	folder = TestScratch.new_dir("custom_cue_clubs")
	empty_folder = TestScratch.new_dir("custom_cue_none")
	CustomClubStore.dir = folder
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
	CustomClubStore.dir = CustomClubStore.DEFAULT_DIR
	TestScratch.release(folder)
	TestScratch.release(empty_folder)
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


func _cue_of(items: Array) -> Dictionary:
	for raw in items:
		if str((raw as Dictionary).get("kind", "")) == "cue":
			return raw
	return {}


func test_new_league_surfaces_custom_clubs_above_competitions() -> void:
	var screen: Control = _wizard()
	var view: Dictionary = screen.current_view()
	assert_eq(int(view["custom_club_count"]), 2, "the wizard did not cache the valid saved clubs")
	assert_eq(int(view["placement_count"]), 0, "an untouched wizard has placements")
	var create := _item(screen.buttons, LeagueBusy.CREATE)
	assert_eq(str(create.get("label", "")), "NEXT: PLACE CLUBS", "the primary door still says CREATE SEASON")
	var cue := _item(screen.buttons, "wplace")
	assert_eq(str(cue.get("label", "")), "PLACE CLUBS", "the cue door is not labelled")
	var items: Array = screen.sheets.start.wizard_layout(Vector2(1600, 900), view)
	var panel := _cue_of(items)
	assert_eq(str(panel.get("label", "")),
		"CUSTOM CLUBS · 2 SAVED · Custom clubs can only be placed in Full leagues.",
		"the cue row does not count the saved clubs")
	var field := _item(items, "name")
	var comps := {}
	for raw in items:
		if str((raw as Dictionary).get("label", "")) == "FULL SIMULATION":
			comps = raw
	assert_gte((panel["rect"] as Rect2).position.y, (field["rect"] as Rect2).end.y,
		"the cue row sits on SAVE NAME")
	assert_lte((panel["rect"] as Rect2).end.y, (comps["rect"] as Rect2).position.y,
		"the cue row sits below COMPETITIONS")
	CustomClubStore.delete(str(club_b["id"]))
	screen.refresh()
	assert_eq(int(screen.current_view()["custom_club_count"]), 2,
		"a layout refresh read custom clubs from disk")
	CustomClubStore.write(club_b)
	assert_true(LeaguePlaceDoors.divert(screen), "placement did not open")
	CustomClubStore.delete(str(club_b["id"]))
	screen.click("back")
	LeagueBusy.run_to_end(screen)
	assert_eq(screen.mode, screen.MODE_WIZARD, "BACK did not return to New League")
	assert_eq(int(screen.current_view()["custom_club_count"]), 1,
		"returning from placement did not refresh the custom club count")
	CustomClubStore.write(club_b)


func test_only_valid_custom_clubs_show_the_cue() -> void:
	var broken := empty_folder.path_join("broken.json")
	var out := FileAccess.open(broken, FileAccess.WRITE)
	out.store_string("{not json")
	out.close()
	CustomClubStore.dir = empty_folder
	var screen: Control = _wizard()
	var view: Dictionary = screen.current_view()
	assert_eq(int(view["custom_club_count"]), 0, "a broken custom club file was counted")
	assert_eq(str(_item(screen.buttons, LeagueBusy.CREATE).get("label", "")), "CREATE SEASON",
		"a broken file relabelled the primary door")
	assert_true(_item(screen.buttons, "wplace").is_empty(), "a broken file raised a cue door")
	var items: Array = screen.sheets.start.wizard_layout(Vector2(1280, 720), view)
	assert_true(_cue_of(items).is_empty(), "a broken file raised a cue row")
	CustomClubStore.delete_file("broken.json")
	CustomClubStore.dir = folder


func test_the_cue_action_opens_placement_and_reflects_swaps() -> void:
	var screen: Control = _wizard()
	screen.click("wplace")
	assert_eq(screen.mode, "place", "the cue action did not open Place custom clubs")
	screen.click("place:pick:" + str(club_a["id"]))
	screen.click("place:swap:" + SLOT)
	screen.click("back")
	LeagueBusy.run_to_end(screen)
	var view: Dictionary = screen.current_view()
	assert_eq(int(view["placement_count"]), 1, "the wizard lost the placed count")
	assert_eq(str(_item(screen.buttons, "wplace").get("label", "")), "EDIT SWAPS",
		"the cue kept the PLACE CLUBS label after a swap")
	var panel := _cue_of(screen.sheets.start.wizard_layout(Vector2(1600, 900), view))
	assert_eq(str(panel.get("label", "")),
		"CUSTOM CLUBS · 2 SAVED · 1 PLACED · Custom clubs can only be placed in Full leagues.",
		"the cue row does not show the placed count")
	screen.state.wizard["floors"] = {}
	screen.state.wizard["competitions"] = []
	screen.refresh()
	assert_true(bool(_item(screen.buttons, LeagueBusy.CREATE).get("disabled", true)),
		"the primary door stayed live with no competitions")
	assert_true(bool(_item(screen.buttons, "wplace").get("disabled", false)),
		"the cue action stayed live with no competitions")
	assert_false(LeaguePlaceDoors.divert(screen), "placement opened with no competitions")
	assert_eq(screen.mode, screen.MODE_WIZARD, "an empty wizard left New League")
