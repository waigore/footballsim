extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_league_busy")
var CACHE_DIR := TestScratch.dir("cache_test_league_busy")
const SEED := 907

var season: LeagueSeason = null
var screen: LeagueScreen = null

func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	season = LeagueSeason.create("Busy Season", "generated", "", SEED)
	screen = LeagueScreen.new()
	add_child(screen)

func after_all() -> void:
	if screen != null:
		screen.queue_free()
		screen = null
	if season != null:
		season.close()
		season = null
	LeagueSeason.active = null
	_clean()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()

func _clean() -> void:
	for folder in [SAVE_DIR, CACHE_DIR]:
		TestScratch.clear(folder)

func _hub() -> void:
	var guard := 0
	while season.record.fixtures.unplayed() > 0 and season.plan().is_empty() and guard < 400:
		season.advance()
		guard += 1
	screen.season = season
	screen.mode = LeagueScreen.MODE_HUB
	screen.busy = false
	screen.busy_door = ""
	screen.busy_work = Callable()
	screen.visible = true
	screen.refresh()

func _settle() -> void:
	for i in range(4):
		await get_tree().process_frame
		if not screen.busy:
			return
	LeagueBusy.run_to_end(screen)
	await get_tree().process_frame

func _door(id: String) -> Dictionary:
	for item in screen.buttons:
		if str(item.get("id", "")) == id:
			return item
	return {}

func test_create_flips_its_door_and_blocks_the_hub() -> void:
	_hub()
	screen.season = null
	screen.pages.open_wizard()
	screen.click("create")
	assert_true(screen.busy, "Create did not take the busy door")
	assert_eq(screen.busy_door, "create", "Create took the wrong busy door")
	var door := _door("create")
	assert_eq(str(door.get("label", "")), "%s CREATING" % ChromeRhythm.PENDING, "Create did not flip its label")
	assert_true(bool(door.get("disabled", false)), "Create stayed live while it worked")
	screen.click("back")
	assert_eq(screen.mode, LeagueScreen.MODE_WIZARD, "BACK cut in front of a working Create")
	assert_eq(screen.busy_door, "create", "A second door took the busy gate")
	await _settle()
	assert_false(screen.busy, "Create never released the busy door")
	assert_eq(screen.mode, LeagueScreen.MODE_HUB, "Create did not land on the hub")
	assert_not_null(screen.season, "Create finished without a season")
	screen.click("back")
	assert_true(screen.visible, "the back door stayed shut after Create")

func test_continue_flips_and_holds_off_a_second_press() -> void:
	_hub()
	var before := str(season.state()["date"])
	screen.click("continue")
	assert_true(screen.busy, "Continue did not take the busy door")
	assert_eq(str(_door("continue").get("label", "")), "%s CONTINUING" % ChromeRhythm.PENDING,
		"Continue did not flip its label")
	var held := screen.mode
	screen.click("continue")
	assert_eq(screen.mode, held, "a second press moved the sheet during Continue")
	assert_eq(str(season.state()["date"]), before, "a second press moved the clock")
	await _settle()
	assert_false(screen.busy, "Continue never released the busy door")
	assert_eq(str(_door("continue").get("label", "")), "CONTINUE",
		"the Continue label did not come back")

func test_back_flips_its_door_then_walks_the_page_off() -> void:
	_hub()
	screen.click("table")
	assert_eq(screen.mode, LeagueScreen.MODE_TABLE, "the table door did not open")
	screen.click("back")
	assert_true(screen.busy, "BACK did not take the busy door")
	assert_eq(screen.busy_door, "back", "BACK took the wrong busy door")
	var door := _door("back")
	assert_eq(str(door.get("label", "")), "%s WAITING" % ChromeRhythm.PENDING, "BACK did not flip its label")
	assert_true(bool(door.get("disabled", false)), "BACK stayed live while it navigated")
	assert_eq(screen.mode, LeagueScreen.MODE_TABLE, "BACK navigated before its label painted")
	assert_eq(screen.button_at(screen.design_vp() * 0.5), "", "the screen stayed hit-hot during BACK")
	screen.click("back")
	assert_eq(screen.mode, LeagueScreen.MODE_TABLE, "a second BACK moved the page during the wait")
	assert_eq(screen.busy_door, "back", "a second BACK took the busy gate")
	screen._process(0.0)
	assert_true(screen.busy, "BACK released before its waiting label could paint")
	assert_eq(screen.mode, LeagueScreen.MODE_TABLE, "BACK left before its waiting label painted")
	LeagueBusy.tick(screen, 0.0)
	assert_false(screen.busy, "BACK left the busy door shut")
	assert_eq(screen.mode, LeagueScreen.MODE_HUB, "BACK did not walk the table off")
	var back: Rect2 = _door("back").get("rect", Rect2())
	assert_eq(screen.button_at(back.get_center()), "back",
		"the screen stayed locked after BACK")
	screen.click("back")
	await _settle()
	assert_false(screen.busy, "BACK at the root left the busy door shut")
	assert_eq(screen.mode, LeagueScreen.MODE_HUB, "BACK at the root moved the sheet")

func test_a_busy_screen_takes_no_door_key_or_scroll() -> void:
	_hub()
	assert_true(LeagueBusy.claim(screen, LeagueBusy.CONTINUE), "the gate refused a free claim")
	var scroll := screen.body.scroll
	screen.click("table")
	assert_eq(screen.mode, LeagueScreen.MODE_HUB, "a door opened under a busy screen")
	assert_eq(screen.button_at(screen.design_vp() * 0.5), "", "a door stayed hit-hot while busy")
	screen.scroll_by(120.0)
	assert_eq(screen.body.scroll, scroll, "a busy screen still scrolled")
	assert_true(screen.key(KEY_DOWN), "a busy screen dropped a key")
	assert_eq(screen.text_key(KEY_A, 97), true, "a busy screen still typed")
	assert_false(LeagueBusy.claim(screen, LeagueBusy.BACK), "the gate took a second claim")
	LeagueBusy.release(screen)
	screen.click("table")
	assert_eq(screen.mode, LeagueScreen.MODE_TABLE, "the doors did not come back")

func test_a_work_that_returns_early_still_releases_the_gate() -> void:
	_hub()
	var before := str(season.state()["date"])
	season.finishing = true
	screen.click("continue")
	assert_true(screen.busy, "Continue did not take the busy door while finishing")
	await _settle()
	assert_false(screen.busy, "an early return left the busy door shut")
	assert_eq(str(season.state()["date"]), before, "Continue moved the clock while finishing")
	season.finishing = false
	screen.click("table")
	assert_eq(screen.mode, LeagueScreen.MODE_TABLE, "the doors did not come back")

func test_a_repaint_keeps_the_flipped_door() -> void:
	_hub()
	screen.click("continue")
	screen.refresh()
	assert_eq(str(_door("continue").get("label", "")), "%s CONTINUING" % ChromeRhythm.PENDING,
		"a repaint lost the busy label")
	await _settle()
	assert_false(screen.busy, "Continue never released the busy door")


func test_a_chunked_day_pumps_across_frames_and_still_restores() -> void:
	_hub()
	var before := int(season.record.fixtures.played())
	screen.click("continue")
	assert_true(screen.busy, "Continue did not take the busy door")
	screen._process(0.0)
	assert_true(screen.busy, "Continue released before its label could paint")
	assert_true(screen.busy_job == null, "Continue began a day before its label painted")
	LeagueBusy.tick(screen, 0.0)
	assert_true(screen.busy, "a whole day finished on one tick")
	assert_true(screen.busy_job != null, "Continue did not publish its job")
	assert_true(screen.busy_done > 0, "the first tick played no fixture")
	assert_true(str(_door("continue").get("label", "")).begins_with("%s CONTINUING" % ChromeRhythm.PENDING),
		"the chunked Continue lost its busy label")
	var guard := 0
	while screen.busy and guard < 600:
		await get_tree().process_frame
		guard += 1
	assert_false(screen.busy, "the chunked day never released the busy door")
	assert_eq(screen.mode, LeagueScreen.MODE_REPORT, "the chunked day did not open its roundup")
	assert_eq(int(season.record.fixtures.played()), before + (screen.state.roundup as Array).size(),
		"the chunked day played another count")
	assert_eq(str(_door("continue").get("label", "")), "CONTINUE",
		"the Continue label did not come back after the chunked day")


func test_a_failed_job_restores_the_doors() -> void:
	_hub()
	var job := LeagueBusyJob.new()
	job.push(func() -> Dictionary: return {"ok": false, "error": "the day could not be played"})
	LeagueBusy.next(screen, LeagueBusy.CONTINUE, func() -> LeagueBusyJob: return job)
	LeagueBusy.run_to_end(screen)
	assert_false(screen.busy, "a failed job left the busy door shut")
	assert_eq(str(screen.busy_error), "the day could not be played", "the failure lost its reason")
	screen.click("table")
	assert_eq(screen.mode, LeagueScreen.MODE_TABLE, "the doors did not come back after a failure")
