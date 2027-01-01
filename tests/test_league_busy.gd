extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_league_busy")
var CACHE_DIR := TestScratch.dir("cache_test_league_busy")
const SEED := 907
const CHUNK_SEED := 875
const BASE_SNAP := "_chunked_base.sqlite"
const ADVANCE_SNAP := "_chunked_advance.sqlite"
const RESUME_SNAP := "_chunked_resume.sqlite"

var season: LeagueSeason = null
var screen: LeagueScreen = null


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var base := TestWorldCache.open("Chunked Base", "generated", "fixture_days", CHUNK_SEED + 1)
	assert_not_null(base, "the chunked base season was not created")
	TestSeasonMint.snapshot(base, SAVE_DIR, BASE_SNAP)
	base.close()
	season = TestWorldCache.open("Busy Season", "generated", "", SEED)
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
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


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
	assert_eq(screen.mode, "setup", "Create did not open the setup step")
	assert_not_null(screen.season, "Create finished without a season")
	screen.click("setup:skip")
	assert_eq(screen.mode, LeagueScreen.MODE_HUB, "SKIP did not land on the hub")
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


func _close() -> void:
	if LeagueSeason.active != null:
		LeagueSeason.active.close()
	LeagueSeason.active = null
	LeagueSaveBoot.close()


func _restore(name: String, snap: String = BASE_SNAP) -> LeagueSeason:
	var season := TestSeasonMint.restore(SAVE_DIR, name, snap, LeagueSeason.active)
	assert_not_null(season, "%s was not restored" % name)
	season.save.put_meta("name", name)
	return season


func _snapshot(season: LeagueSeason) -> Dictionary:
	var fixtures: Array = []
	for fx in season.record.fixtures.all():
		fixtures.append([str(fx["id"]), str(fx["status"]), int(fx["home_goals"]),
			int(fx["away_goals"]), int(fx["watched"])])
	var state := season.state()
	return {"date": state.get("date"), "matchday": state.get("matchday"),
		"competitions": (season.save.competition_ids() as Array).duplicate(), "fixtures": fixtures}


func _step_through(job: LeagueBusyJob, budget: int = 4000) -> void:
	var guard := 0
	while not job.finished() and guard < 100000:
		job.step(budget)
		guard += 1


func test_a_stepped_create_matches_a_synchronous_one() -> void:
	var sync := LeagueSeason.create("Stepped Create", "generated", "fixture_days", CHUNK_SEED,
		["PL", "LL"])
	assert_not_null(sync, "the synchronous season was not created")
	var wanted := _snapshot(sync)
	_close()
	var job := LeagueSeasonBoot.begin_create("Stepped Create", "generated", "fixture_days", CHUNK_SEED,
		["PL", "LL"])
	assert_not_null(job, "the stepped create returned no job")
	job.step(1)
	assert_gt(job.total, 2, "the stepped create pushed no per-league steps; it cannot yield")
	assert_false(job.finished(), "a one-frame budget built the whole season")
	_step_through(job)
	assert_false(job.failed, "the stepped create failed: %s" % job.error)
	var stepped: LeagueSeason = job.result as LeagueSeason
	assert_not_null(stepped, "the stepped create returned no season")
	var got := _snapshot(stepped)
	assert_eq(str(got["date"]), str(wanted["date"]), "the stepped create landed on another day")
	assert_eq(int(got["matchday"]), int(wanted["matchday"]), "the stepped create set another matchday")
	assert_eq(got["competitions"], wanted["competitions"], "the stepped create built other leagues")
	assert_eq((got["fixtures"] as Array).size(), (wanted["fixtures"] as Array).size(),
		"the stepped create built another fixture count")
	for i in range((got["fixtures"] as Array).size()):
		assert_eq(got["fixtures"][i][0], wanted["fixtures"][i][0],
			"the stepped create built other fixtures")


func test_a_stepped_advance_matches_a_synchronous_one() -> void:
	var sync := _restore("Stepped Advance")
	assert_not_null(sync, "the synchronous season was not created")
	TestSeasonMint.snapshot(sync, SAVE_DIR, ADVANCE_SNAP)
	var result: Dictionary = sync.advance()
	assert_true((result.get("played", []) as Array).size() > 0, "the synchronous day played nothing")
	var wanted := _snapshot(sync)
	_close()
	var stepped := TestSeasonMint.restore(SAVE_DIR, "Stepped Advance Stepped", ADVANCE_SNAP)
	assert_not_null(stepped, "the stepped season was not restored")
	var job := LeagueSeasonAdvance.begin(stepped)
	assert_not_null(job, "the stepped advance returned no job")
	var guard := 0
	while job.total <= 2 and not job.finished() and guard < 10:
		job.step(1)
		guard += 1
	assert_gt(job.total, 2, "the stepped advance pushed no per-fixture steps; it cannot yield")
	assert_false(job.finished(), "a one-frame budget played the whole day")
	_step_through(job)
	assert_false(job.failed, "the stepped advance failed: %s" % job.error)
	var stepped_result: Dictionary = job.result
	assert_eq((stepped_result.get("played", []) as Array).size(),
		(result.get("played", []) as Array).size(), "the stepped day played another count")
	var got := _snapshot(stepped)
	assert_eq(str(got["date"]), str(wanted["date"]), "the stepped advance landed on another day")
	for i in range((got["fixtures"] as Array).size()):
		var a: Array = got["fixtures"][i]
		var b: Array = wanted["fixtures"][i]
		assert_eq(a[1], b[1], "the stepped advance left %s with another status" % str(a[0]))
		assert_eq(int(a[2]), int(b[2]), "the stepped advance gave %s another home score" % str(a[0]))
		assert_eq(int(a[3]), int(b[3]), "the stepped advance gave %s another away score" % str(a[0]))


func test_an_interrupted_advance_resumes_the_same_day() -> void:
	var whole := _restore("Resume Whole")
	assert_not_null(whole, "the whole season was not created")
	TestSeasonMint.snapshot(whole, SAVE_DIR, RESUME_SNAP)
	whole.advance()
	var wanted := _snapshot(whole)
	_close()
	var part := TestSeasonMint.restore(SAVE_DIR, "Resume Part", RESUME_SNAP)
	assert_not_null(part, "the part season was not restored")
	var slug := str(part.save.slug)
	var job := LeagueSeasonAdvance.begin(part)
	job.step(1)
	assert_false(job.finished(), "a one-frame budget finished the whole day")
	_close()
	var resumed := LeagueSeason.open(slug)
	assert_not_null(resumed, "the interrupted save did not reopen")
	resumed.advance()
	var got := _snapshot(resumed)
	assert_eq(str(got["date"]), str(wanted["date"]), "the resumed day stood on another date")
	for i in range((got["fixtures"] as Array).size()):
		var a: Array = got["fixtures"][i]
		var b: Array = wanted["fixtures"][i]
		assert_eq(a[1], b[1], "the resumed day left %s with another status" % str(a[0]))
		assert_eq(int(a[2]), int(b[2]), "the resumed day gave %s another home score" % str(a[0]))
		assert_eq(int(a[3]), int(b[3]), "the resumed day gave %s another away score" % str(a[0]))


func test_a_building_save_is_neither_listed_nor_offered() -> void:
	_close()
	var job := LeagueSeasonBoot.begin_create("Building Season", "generated", "fixture_days", CHUNK_SEED + 3)
	assert_not_null(job, "the stepped create returned no job")
	job.step(1)
	var slugs: Array = []
	for entry in LeagueSaveCatalog.list():
		slugs.append(str(entry["slug"]))
	assert_false(slugs.has("building-season"), "a building save was offered by the load list")
	_close()
	var done := _restore("Finished Season")
	assert_not_null(done, "the finished season was not created")
	var after: Array = []
	for entry in LeagueSaveCatalog.list():
		after.append(str(entry["slug"]))
	assert_true(after.has(str(done.save.slug)), "a completed save left the load list")


func test_a_clock_move_refreshes_the_league_mean_after_a_squad_change() -> void:
	var season := _restore("Mean Season")
	assert_not_null(season, "the mean season was not created")
	season.advance()
	var before := float((PoissonModel.league_means("PL") as Dictionary).get("attack", 0.0))
	var club := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY name LIMIT 1;").get("id", ""))
	assert_true(club != "", "the PL seed carries no club")
	PLDatabase.execute(
		"UPDATE player SET ovr = 99, pac = 99, sho = 99, pas = 99, dri = 99, def = 99, "
		+ "phy = 99 WHERE club_id = ?;", [club])
	PLDatabase.invalidate_caches()
	var date := season.save.current_date()
	LeagueClock.move(season, date, CalendarArithmetic.add_days(date, 1))
	var after := float((PoissonModel.league_means("PL") as Dictionary).get("attack", 0.0))
	assert_true(after > before,
		"the next day reused the league mean from before the squad change")
	season.close()
	LeagueSeason.active = null


func test_a_job_reports_its_progress_and_failure() -> void:
	var job := LeagueBusyJob.new()
	assert_eq(job.total, 0, "a fresh job carries steps")
	assert_true(job.finished(), "a fresh job is unfinished")
	assert_eq(job.run_to_end(), null, "a fresh job returned a result")
	var seen: Array = []
	job.push(func() -> Dictionary:
		seen.append(1)
		return {"ok": true, "result": "first"})
	job.push(func() -> Dictionary:
		seen.append(2)
		return {"ok": true, "result": "second"})
	assert_eq(job.total, 2, "push did not grow the job")
	assert_false(job.step(0), "a zero budget ran the whole job")
	assert_true(job.step(-1), "an unbounded budget did not finish the job")
	assert_true(job.finished(), "the job did not finish")
	assert_eq(str(job.result), "second", "the job kept another result")
	assert_eq(seen, [1, 2], "the job ran its steps out of order")

	var failing := LeagueBusyJob.new()
	failing.push(func() -> Dictionary: return {"ok": true})
	failing.push(func() -> Dictionary: return {"ok": false, "error": "boom"})
	var out: Variant = failing.run_to_end()
	assert_true(failing.failed, "a failed step left the job clean")
	assert_eq(failing.error, "boom", "the job lost its error")
	assert_eq(out, null, "a failed job returned a result")


func test_the_catch_up_label_reaches_the_wizard_busy_step() -> void:
	screen.state.open_wizard(true)
	screen.state.wizard["busy"] = ""
	screen.state.wizard["busy_step"] = ""
	screen.busy = true
	screen.busy_door = LeagueBusy.CREATE
	screen.busy_done = 4
	screen.busy_total = 8
	var job := LeagueBusyJob.new()
	job.label = "Catching up mid-season competitions..."
	screen.busy_job = job
	LeagueBusy.mark(screen, [])
	var view := LeagueViewBuilders.wizard(screen)
	assert_eq(str(view.get("busy_step", "")),
		"Catching up mid-season competitions...", "the job label did not reach the wizard")
	assert_eq(str(screen.state.wizard.get("busy_step", "")),
		"Catching up mid-season competitions...", "the job label did not reach the state")
	assert_eq(str(screen.state.wizard.get("busy", "")), LeagueBusy.CREATE,
		"the busy mark lost its door")
	job.label = ""
	LeagueBusy.mark(screen, [])
	view = LeagueViewBuilders.wizard(screen)
	assert_eq(str(view.get("busy_step", "")), "",
		"the finished catch-up label stayed on the wizard")
	screen.busy = false
	screen.busy_job = null
	screen.busy_door = ""
	LeagueBusy.clear_wizard(screen)


func test_the_catch_up_step_label_repaints_without_waiting_for_the_clock() -> void:
	_hub()
	screen.season = null
	screen.pages.open_wizard()
	var step := "Catching up mid-season competitions..."
	var job := LeagueBusyJob.new()
	job.push(func() -> Dictionary: return {"ok": true, "again": true})
	job.label = step
	LeagueBusy.next(screen, LeagueBusy.CREATE, func() -> LeagueBusyJob: return job)
	LeagueBusy.tick(screen, 0.0)
	assert_eq(str(screen.state.wizard.get("busy_step", "")), step,
		"the catch-up label waited for a done-count repaint")
	assert_eq(int(screen.busy_done), 0, "the catch-up tick advanced the step count")
	job.label = ""
	LeagueBusy.tick(screen, 0.0)
	assert_eq(str(screen.state.wizard.get("busy_step", "")), "",
		"the catch-up label lingered after its step finished")
	LeagueBusy.release(screen)
