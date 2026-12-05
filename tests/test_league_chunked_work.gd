extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_league_chunked")
var CACHE_DIR := TestScratch.dir("cache_test_league_chunked")
const SEED := 875
const BASE_SNAP := "_chunked_base.sqlite"
const ADVANCE_SNAP := "_chunked_advance.sqlite"
const RESUME_SNAP := "_chunked_resume.sqlite"


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	var base := LeagueSeason.create("Chunked Base", "generated", "fixture_days", SEED + 1)
	assert_not_null(base, "the base season was not created")
	TestSeasonMint.snapshot(base, SAVE_DIR, BASE_SNAP)
	base.close()
	LeagueSeason.active = null

func after_all() -> void:
	_close()
	_clean()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()

func _close() -> void:
	if LeagueSeason.active != null:
		LeagueSeason.active.close()
	LeagueSeason.active = null
	LeagueSave.close()

func _clean() -> void:
	for folder in [SAVE_DIR, CACHE_DIR]:
		TestScratch.clear(folder)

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
	var sync := LeagueSeason.create("Stepped Create", "generated", "fixture_days", SEED,
		["PL", "LL"])
	assert_not_null(sync, "the synchronous season was not created")
	var wanted := _snapshot(sync)
	_close()
	var job := LeagueSeasonBoot.begin_create("Stepped Create", "generated", "fixture_days", SEED,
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
	var job := LeagueSeasonBoot.begin_create("Building Season", "generated", "fixture_days", SEED + 3)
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
	PLRepository.shared().invalidate()
	var date := season.save.current_date()
	LeagueClock.move(season, date, FixtureCalendar.add_days(date, 1))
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
