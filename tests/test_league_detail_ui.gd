extends GdToolsTest


const SEED := 9901
const PRISTINE := "_pristine.sqlite"

var SAVE_DIR := TestScratch.dir("saves_league_detail_ui")
var CACHE_DIR := TestScratch.dir("cache_league_detail_ui")
var screens: Array = []


func before_all() -> void:
	TestScratch.save_dir = SAVE_DIR
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.clear(SAVE_DIR)
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	SeasonAdvanceConstraints.assert_on_breach = false
	ConstraintOracles.assert_on_breach = false
	var built = LeagueSeason.create("Detail UI", "generated", "", SEED, ["PL", "LL"])
	assert_not_null(built, "the detail UI save could not be created")
	PLDatabase.execute(
		"UPDATE save_competition SET detail = 'fast' WHERE competition_id = 'LL';")
	built.save.reload()
	TestSeasonMint.snapshot(built, SAVE_DIR, PRISTINE)
	built.close()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func after_all() -> void:
	for raw in screens:
		if not is_instance_valid(raw):
			continue
		var screen: Control = raw
		if screen.season != null:
			screen.season.close()
		screen.queue_free()
	screens.clear()
	LeagueSeasonCore.active = null
	LeagueSaveBoot.close()
	SeasonAdvanceConstraints.assert_on_breach = true
	ConstraintOracles.assert_on_breach = true
	TestScratch.clear(SAVE_DIR)
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _fresh(name: String) -> Array:
	var season = TestSeasonMint.restore(SAVE_DIR, name, PRISTINE)
	assert_not_null(season, "the detail UI save did not restore: %s" % name)
	var screen := LeagueScreen.new()
	add_child(screen)
	screens.append(screen)
	screen.ui_scale = 1.0
	screen.pages.open_season(season)
	return [screen, season]


func _nation(nations: Array, country: String) -> Dictionary:
	for raw in nations:
		if str((raw as Dictionary).get("country", "")) == country:
			return raw
	return {}


func _item(items: Array, id: String) -> Dictionary:
	for raw in items:
		if str((raw as Dictionary).get("id", "")) == id:
			return raw
	return {}


func test_simulation_detail_queues_cancels_locks_and_shows_locks() -> void:
	var pair := _fresh("detail_flow")
	var screen: Control = pair[0]
	var restored = pair[1]
	assert_true(LeagueDetailDoors.open(screen), "the detail screen did not open")
	assert_eq(screen.mode, LeagueScreen.MODE_DETAIL, "the detail screen did not open")
	var view: Dictionary = screen.current_view()
	assert_eq(int(view["pending_count"]), 0, "a fresh save had pending detail")
	var regions: Array = view["regions"]
	assert_eq(regions.size(), 1, "the Europe-only save drew another region")
	var europe: Dictionary = regions[0]
	assert_true(bool(europe["expanded"]), "a region with a Full nation started collapsed")
	var england := _nation(europe["nations"], "England")
	var spain := _nation(europe["nations"], "Spain")
	assert_eq(str(england["badge"]), "FULL", "the Full nation lost its badge")
	assert_eq(str(spain["badge"]), "FAST", "the Fast nation lost its badge")
	screen.click("detail:floor:Spain")
	view = screen.current_view()
	assert_eq(str(view["floor_open"]), "Spain", "the Spain floor list did not open")
	var lights: Array = []
	for item in screen.buttons:
		lights.append(str(item.get("id", "")))
	assert_true(lights.has("wpick:Spain:LL"), "the floor list did not offer La Liga")
	screen.click("wpick:Spain:LL")
	assert_eq(restored.save.pending_detail_of("LL"), "full", "the Spain pick did not queue")
	view = screen.current_view()
	assert_eq(int(view["pending_count"]), 1, "the queued pick is not counted")
	assert_true(str(view["pending_summary"]).contains("Queued: Spain"),
		"the queued line lost Spain")
	assert_true(str(view["pending_summary"]).contains("FULL"),
		"the queued line lost its target detail")
	assert_true(str(_nation(view["regions"][0]["nations"], "Spain")["badge"]).begins_with("→ FULL"),
		"the Spain badge lost its target")
	var items: Array = screen.sheets.detail.layout(screen.design_vp(), view)
	assert_false(_item(items, "detail:cancel:Spain").is_empty(),
		"the pending nation lost its CANCEL chip")
	screen.click("detail:cancel:Spain")
	assert_eq(restored.save.pending_detail_of("LL"), "", "CANCEL did not clear the queued pick")
	assert_eq(int(screen.current_view()["pending_count"]), 0, "CANCEL left a pending count")
	screen.click("detail:floor:England")
	screen.click("wpick:England:")
	view = screen.current_view()
	assert_eq(str(view["error"]), SimulationDetail.LAST_FULL_REASON,
		"dropping the last Full league gave no reason")
	assert_eq(restored.save.pending_detail_of("PL"), "",
		"a rejected downgrade wrote a pending switch")
	restored.save.put_meta(CustomClubLoadCheck.META_KEY,
		JSON.stringify([{"slot_id": "ENG-ARS1", "club_name": "Redbridge FC"}]))
	screen.refresh()
	view = screen.current_view()
	var locked := _nation(view["regions"][0]["nations"], "England")
	assert_eq(str(locked["badge"]), "LOCKED · FULL", "a custom-club nation lost its lock badge")
	assert_eq(str(locked["lock_reason"]), "Locked to Full: hosts custom club Redbridge FC",
		"the custom-club lock lost its reason")
	restored.save.put_meta(CustomClubLoadCheck.META_KEY, "[]")
	screen.refresh()
	screen.click("back")
	LeagueBusy.run_to_end(screen)
	assert_eq(screen.mode, LeagueScreen.MODE_HUB, "BACK did not return to the hub")


func test_system_row_shows_queued_count_and_cancel_all() -> void:
	var pair := _fresh("system_entry")
	var screen: Control = pair[0]
	var restored = pair[1]
	LeagueSystemActions.open(screen)
	var row := _item(screen.buttons, "sys:detail")
	assert_false(row.is_empty(), "SYSTEM lost the SIMULATION DETAIL row")
	assert_true(str(row.get("hint", "")).contains(
		"switch leagues between Full and Fast at next season boundary"),
		"the detail row lost its hint")
	var queued := SimulationDetail.queue_nation_floor(restored.save, "Spain", "LL")
	assert_true(bool(queued.get("ok", false)), "the API could not queue Spain")
	screen.refresh()
	row = _item(screen.buttons, "sys:detail")
	assert_true(str(row.get("hint", "")).contains("· 1 queued"),
		"the SYSTEM row lost its queued count")
	screen.click("sys:detail")
	assert_eq(screen.mode, LeagueScreen.MODE_DETAIL, "the SYSTEM row did not open detail")
	var items: Array = screen.sheets.detail.layout(screen.design_vp(), screen.current_view())
	var cancel_all := _item(items, "detail:cancelall")
	assert_false(bool(cancel_all.get("disabled", true)),
		"CANCEL ALL stayed disabled with a queued switch")
	screen.click("detail:cancelall")
	assert_eq(int(screen.current_view()["pending_count"]), 0,
		"CANCEL ALL did not clear the queue")
	screen.click("back")
	LeagueBusy.run_to_end(screen)
	assert_eq(screen.mode, LeagueScreen.MODE_SYSTEM, "BACK did not return to SYSTEM")


func test_detail_region_fold_and_floor_keyboard() -> void:
	var pair := _fresh("detail_keys")
	var screen: Control = pair[0]
	var restored = pair[1]
	LeagueDetailDoors.open(screen)
	screen.click("detail:fold:europe")
	assert_false(bool(screen.current_view()["regions"][0]["expanded"]),
		"fold did not collapse Europe")
	screen.click("detail:fold:europe")
	assert_true(bool(screen.current_view()["regions"][0]["expanded"]),
		"fold did not reopen Europe")
	screen.click("detail:floor:Spain")
	var list: FloorList = screen.pinned.list
	assert_not_null(list, "the floor list overlay did not mount")
	assert_true(list.visible, "the floor list stayed hidden")
	assert_true(screen.key(KEY_DOWN), "Down was not claimed by the open floor list")
	assert_true(screen.key(KEY_ENTER), "Enter was not claimed by the open floor list")
	assert_eq(restored.save.pending_detail_of("LL"), "full",
		"keyboard pick did not queue La Liga")
	screen.click("detail:floor:Spain")
	assert_true(screen.key(KEY_ESCAPE), "Esc was not claimed by the open floor list")
	assert_eq(str(screen.current_view()["floor_open"]), "",
		"Esc did not close the floor list")
