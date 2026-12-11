extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_jobs_ui_1015")
var CACHE_DIR := TestScratch.dir("cache_jobs_ui_1015")
const SEED := 1017
const PRISTINE := "jobs_ui_pristine.sqlite"
const DESK := Vector2(1600, 900)
const PHONE := Vector2(913, 411)

var opened: Array = []
var pristine_ready := false


class FakeSignal extends RefCounted:
	var fired: Array = []
	func emit(value: String) -> void:
		fired.append(value)


class FakeScreen extends RefCounted:
	const MODE_JOBS := LeagueScreen.MODE_JOBS
	const MODE_JOB := LeagueScreen.MODE_JOB
	const MODE_JOB_PICK := LeagueScreen.MODE_JOB_PICK
	const MODE_WIZARD := LeagueScreen.MODE_WIZARD
	const MODE_LOAD := LeagueScreen.MODE_LOAD
	const MODE_CUP_DRAW := LeagueScreen.MODE_CUP_DRAW
	const MODE_HUB := LeagueScreen.MODE_HUB
	const MODE_SYSTEM := LeagueScreen.MODE_SYSTEM
	const MODE_INTEREST := LeagueScreen.MODE_INTEREST
	const MODE_PLAYER_INTEREST := LeagueScreen.MODE_PLAYER_INTEREST
	const MODE_STATS := LeagueScreen.MODE_STATS
	const MODE_REPORT := LeagueScreen.MODE_REPORT
	var sheets := LeagueSheets.new()
	var season: LeagueSeason = null
	var mode := LeagueScreen.MODE_JOBS
	var touch := false
	var ui_scale := 1.0
	var job_id := ""
	var job_pick_club := ""
	var job_view := ""
	var state := LeagueUiState.new()
	var nav := LeagueNavStack.new()
	var panel := LeaguePanel.new()
	var body = null
	var focus := LeagueFieldFocus.new()
	var delete := LeagueDelete.new()
	var deal_id := ""
	var war_id := ""
	var market_view := ""
	var manager_requests := FakeSignal.new()
	var pages = null
	var refreshes := 0
	func _init(owner: LeagueSeason) -> void:
		season = owner
		pages = self
	func design_vp() -> Vector2:
		return Vector2(1600, 900)
	func current_view() -> Dictionary:
		return JobView.pick(self)
	func refresh() -> void:
		refreshes += 1
	func push_page() -> void:
		nav.push(LeagueNavStack.snapshot(self))
	func close() -> void:
		pass
	func show_report(_fixture_id: String) -> void:
		pass
	func show_roundup(_reports: Array) -> void:
		pass
	func open_season(_target: LeagueSeason, _show_podium: bool = false) -> void:
		pass
	func delete_confirm_open() -> bool:
		return false
	var manager_requested:
		get:
			return manager_requests


func before_all() -> void:
	JobsConstraints.assert_on_breach = false
	ConstraintOracles.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	var built := LeagueSeason.create("_jobs_ui_pristine", "generated", "fixture_days", SEED,
		["PL"], false)
	assert_not_null(built, "the jobs UI pristine season was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR, PRISTINE)
	built.close()
	pristine_ready = true


func after_all() -> void:
	ConstraintOracles.assert_on_breach = true
	for season in opened:
		(season as LeagueSeason).close()
	opened.clear()
	_clean()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _fresh(name: String) -> LeagueSeason:
	assert_true(pristine_ready, "the jobs UI pristine season was never snapped")
	var season := TestSeasonMint.restore(SAVE_DIR, name, PRISTINE)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _fake(season: LeagueSeason) -> FakeScreen:
	return FakeScreen.new(season)


func _club(season: LeagueSeason, index: int) -> String:
	return str(TeamData.team_ids(str(season.save.actives[0]))[index])


func _kinds(items: Array) -> Dictionary:
	var out := {}
	for item in items:
		out[str(item["kind"])] = true
	return out


func test_the_jobs_sheet_lays_every_band_at_both_widths() -> void:
	var season := _fresh("hub_layout")
	var fake := _fake(season)
	JobAppoint.sack(season.save, _club(season, 0), season.save.current_date(), "performance")
	var view := JobView.hub(fake)
	assert_false((view.get("vacancies", []) as Array).is_empty(), "the hub lost the vacancy")
	assert_false((view.get("shortlists", []) as Array).is_empty(), "the hub lost the shortlist")
	assert_false((view.get("unemployed", []) as Array).is_empty(), "the hub lost the pool")
	assert_false((view.get("contracts", []) as Array).is_empty(), "the hub lost the contracts")
	for vp in [DESK, PHONE]:
		var items: Array = LeagueJobsSheet.new().layout(vp, view)
		var kinds := _kinds(items)
		assert_true(kinds.has("market_row"), "the hub lost its rows at %s" % vp)
		assert_true(kinds.has("caption"), "the hub lost its captions at %s" % vp)
		assert_true(kinds.has("button"), "the hub lost its appoint door at %s" % vp)
		assert_true(kinds.has("note"), "the hub lost its empty-state notes at %s" % vp)


func test_the_hub_offers_a_vacancy_picker() -> void:
	var season := _fresh("hub_doors")
	var fake := _fake(season)
	var club_id := _club(season, 13)
	JobAppoint.sack(season.save, club_id, season.save.current_date(), "performance")
	var view := JobView.hub(fake)
	for vp in [DESK, PHONE]:
		var items: Array = LeagueJobsSheet.new().layout(vp, view)
		var picks := 0
		for item in items:
			if str(item["id"]) == "jpick:%s" % club_id:
				picks += 1
		assert_gte(picks, 1, "the vacancy offers no APPOINT… picker at %s" % vp)
	assert_true(LeagueJobDoors.press(fake, "jpick:%s" % club_id),
		"the APPOINT… door lost its press")
	assert_eq(fake.mode, LeagueScreen.MODE_JOB_PICK, "the picker did not open")
	assert_eq(fake.job_pick_club, club_id, "the picker opened another club")


func test_the_rumour_rows_offer_a_one_tap_appoint() -> void:
	var season := _fresh("rumour_appoint")
	var fake := _fake(season)
	var club_id := _club(season, 14)
	var sacked := str(JobSeat.row(club_id).get("manager_id", ""))
	JobAppoint.sack(season.save, club_id, season.save.current_date(), "performance")
	var view := JobView.hub(fake)
	var rumours: Array = view.get("rumours", [])
	assert_false(rumours.is_empty(), "the sack wrote no rumour")
	var items: Array = LeagueJobsSheet.new().layout(DESK, view)
	var found := false
	for item in items:
		if str(item["id"]) == "jappoint:%s:%s" % [club_id, sacked]:
			found = true
	assert_true(found, "the rumour row offers no one-tap APPOINT")
	assert_true(LeagueJobDoors.press(fake, "jappoint:%s:%s" % [club_id, sacked]),
		"the rumour APPOINT door lost its press")
	assert_eq(str(JobSeat.row(club_id).get("manager_id", "")), sacked,
		"the one-tap APPOINT did not seat the sacked man")


func test_the_picker_filter_takes_focus_and_text() -> void:
	var season := _fresh("picker_focus")
	var fake := _fake(season)
	var club_id := _club(season, 16)
	JobAppoint.sack(season.save, club_id, season.save.current_date(), "performance")
	fake.mode = LeagueScreen.MODE_JOB_PICK
	fake.job_pick_club = club_id
	var rect := LeagueFieldFocus.field_rect(fake, LeagueFieldFocus.JOB_FILTER)
	assert_gt(rect.size.y, 0.0, "the picker filter has no rect to take focus on")
	LeagueFieldFocus.press(fake, LeagueFieldFocus.JOB_FILTER)
	assert_eq(str(fake.focus.kind), LeagueFieldFocus.JOB_FILTER,
		"the filter did not take focus")
	assert_true(LeagueDoors.text_key(fake, 0, "A".unicode_at(0)),
		"the picker did not take a typed letter")
	assert_eq(fake.state.job_query, "a", "the typed letter did not reach the filter")
	assert_true(LeagueDoors.key(fake, KEY_BACKSPACE),
		"the picker did not take a backspace")
	assert_eq(fake.state.job_query, "", "the backspace did not reach the filter")
	fake.mode = LeagueScreen.MODE_JOBS
	assert_eq(LeagueFieldFocus.field_rect(fake, LeagueFieldFocus.JOB_FILTER), Rect2(),
		"the filter kept a rect outside the picker")


func test_the_picker_survives_a_nav_snapshot() -> void:
	var season := _fresh("picker_nav")
	var fake := _fake(season)
	var club_id := _club(season, 17)
	JobAppoint.sack(season.save, club_id, season.save.current_date(), "performance")
	fake.job_pick_club = club_id
	fake.state.job_query = "abc"
	var entry := LeagueNavStack.snapshot(fake)
	fake.job_pick_club = ""
	fake.state.job_query = ""
	LeagueNavStack.restore(fake, entry)
	assert_eq(fake.job_pick_club, club_id, "BACK forgot the picker's club")
	assert_eq(fake.state.job_query, "abc", "BACK forgot the picker's filter")


func test_the_picker_lists_pool_shortlist_and_employed_and_filters() -> void:
	var season := _fresh("picker")
	var fake := _fake(season)
	var club_id := _club(season, 15)
	JobAppoint.sack(season.save, club_id, season.save.current_date(), "performance")
	fake.job_pick_club = club_id
	var view := JobView.pick(fake)
	assert_eq(str(view.get("club_id", "")), club_id, "the picker lost its club")
	assert_false((view.get("unemployed", []) as Array).is_empty(),
		"the picker lost the unemployed pool")
	assert_false((view.get("shortlist", []) as Array).is_empty(), "the picker lost the shortlist")
	assert_false((view.get("employed", []) as Array).is_empty(),
		"the picker lost the employed set")
	for vp in [DESK, PHONE]:
		var items: Array = LeagueJobPickSheet.new().layout(vp, view)
		var kinds := _kinds(items)
		assert_true(kinds.has("field"), "the picker lost its filter at %s" % vp)
		assert_true(kinds.has("market_row"), "the picker lost its rows at %s" % vp)
		var appoints := 0
		for item in items:
			if str(item["id"]).begins_with("jappoint:"):
				appoints += 1
		assert_gte(appoints, 3, "the picker offers too few APPOINT doors at %s" % vp)
	var owner := ""
	for row in view.get("employed", []):
		owner = str((row as Dictionary).get("manager_id", ""))
		break
	assert_ne(owner, "", "no employed manager is listed")
	fake.state.job_query = str(JobView.manager_name(owner)).substr(0, 6).to_lower()
	var filtered := JobView.pick(fake)
	var kept := false
	for row in filtered.get("employed", []):
		if str((row as Dictionary).get("manager_id", "")) == owner:
			kept = true
	assert_true(kept, "the filter dropped the manager it typed")
	assert_true((filtered.get("employed", []) as Array).size()
		< (view.get("employed", []) as Array).size(), "the filter kept every employed man")


func test_the_jobs_sheet_names_empty_bands() -> void:
	var season := _fresh("hub_empty")
	var view := JobView.hub(_fake(season))
	view["vacancies"] = []
	view["shortlists"] = []
	view["contracts"] = []
	view["unemployed"] = []
	view["rumours"] = []
	view["moves"] = []
	view["feed"] = []
	var items: Array = LeagueJobsSheet.new().layout(DESK, view)
	var notes := 0
	for item in items:
		if str(item["kind"]) == "note":
			notes += 1
	assert_gte(notes, 6, "the empty hub did not name its empty bands")


func test_the_job_inspector_lays_terms_candidates_and_timeline() -> void:
	var season := _fresh("inspector")
	var club_id := _club(season, 1)
	JobAppoint.sack(season.save, club_id, season.save.current_date(), "performance")
	var fake := _fake(season)
	fake.job_id = JobView.episode_for(club_id)
	var view := JobView.episode(fake)
	assert_false(bool(view.get("empty", true)), "the inspector did not open")
	assert_true(bool(view.get("searching", false)), "the inspector is not searching")
	var items: Array = LeagueJobSheet.new().layout(DESK, view)
	var kinds := _kinds(items)
	for want in ["title", "note", "caption", "term", "button"]:
		assert_true(kinds.has(want), "the inspector lost its %s block" % want)
	var appoints := 0
	var blocks := 0
	for item in items:
		if str(item["id"]).begins_with("jappoint:"):
			appoints += 1
		if str(item["id"]).begins_with("jblock:"):
			blocks += 1
	assert_gte(appoints, 1, "the inspector offers no APPOINT door")
	assert_gte(blocks, 1, "the inspector offers no BLOCK door")
	var phone: Array = LeagueJobSheet.new().layout(PHONE, view)
	assert_true(_kinds(phone).has("button"), "the phone inspector lost its doors")


func test_the_inspector_of_a_seated_club_offers_a_sack_door() -> void:
	var season := _fresh("seated_inspector")
	var fake := _fake(season)
	var club_id := _club(season, 2)
	var date := season.save.current_date()
	JobAppoint.sack(season.save, club_id, date, "performance")
	var caretaker := str(JobSeat.row(club_id).get("caretaker_id", ""))
	JobAppoint.promote_caretaker(season.save, club_id, date)
	fake.job_id = JobView.episode_for(club_id)
	var view := JobView.episode(fake)
	assert_true(bool(view.get("seated", false)), "the inspector is not seated after promotion")
	assert_eq(str(view.get("club_id", "")), club_id, "the inspector opened another club")
	assert_ne(caretaker, "", "the vacancy minted no caretaker")
	var items: Array = LeagueJobSheet.new().layout(DESK, view)
	var sacked := false
	for item in items:
		if str(item["id"]).begins_with("jsack:"):
			sacked = true
	assert_true(sacked, "a seated inspector offers no SACK door")


func test_the_doors_sack_appoint_promote_and_block() -> void:
	var season := _fresh("doors")
	var fake := _fake(season)
	var club_id := _club(season, 3)
	JobAppoint.sack(season.save, club_id, season.save.current_date(), "performance")
	var caretaker := str(JobSeat.row(club_id).get("caretaker_id", ""))
	assert_true(LeagueJobDoors.press(fake, "jsack:%s" % club_id), "the SACK door lost its press")
	assert_true(LeagueJobDoors.press(fake, "jpromote:%s" % club_id), "the promote door lost its press")
	assert_eq(str(JobSeat.row(club_id).get("manager_id", "")), caretaker,
		"the promote door did not seat the caretaker")
	var pick := JobSearch.pick_top(_club(season, 4), season.save.current_date())
	JobAppoint.sack(season.save, _club(season, 4), season.save.current_date(), "performance")
	var target := str(pick.get("manager_id", ""))
	assert_ne(target, "", "the search drew no candidate")
	assert_true(LeagueJobDoors.press(fake, "jblock:%s:%s" % [_club(season, 4), target]),
		"the BLOCK door lost its press")
	assert_true(JobAppoint.blocked(_club(season, 4), target), "the BLOCK door wrote nothing")
	assert_true(LeagueJobDoors.press(fake, "junblock:%s:%s" % [_club(season, 4), target]),
		"the UNBLOCK door lost its press")
	assert_false(JobAppoint.blocked(_club(season, 4), target), "the UNBLOCK door left the block")
	assert_true(LeagueJobDoors.press(fake, "jappoint:%s:%s" % [_club(season, 4), target]),
		"the APPOINT door lost its press")
	assert_eq(str(JobSeat.row(_club(season, 4)).get("manager_id", "")), target,
		"the APPOINT door seated the wrong man")


func test_the_job_door_opens_the_inspector_and_the_news_door() -> void:
	var season := _fresh("open_doors")
	var fake := _fake(season)
	var club_id := _club(season, 5)
	JobAppoint.sack(season.save, club_id, season.save.current_date(), "performance")
	var episode := JobView.episode_for(club_id)
	assert_true(LeagueJobDoors.press(fake, "job:%s" % episode), "the job door did not press")
	assert_eq(fake.mode, LeagueScreen.MODE_JOB, "the job door did not open the inspector")
	assert_eq(fake.job_id, episode, "the job door opened another episode")
	var news := PLDatabase.row("SELECT id FROM job_news ORDER BY id LIMIT 1;")
	assert_true(LeagueJobDoors.press(fake, "jobnews:%s" % str(news.get("id", ""))),
		"the news door did not press")
	assert_eq(fake.job_id, "N" + str(news.get("id", "")), "the news door opened another item")
	var manager_id := str(JobSeat.row(club_id).get("caretaker_id", ""))
	assert_true(LeagueJobDoors.press(fake, "jobman:%s" % manager_id),
		"the manager door did not press")
	assert_eq((fake.manager_requests.fired as Array)[0], manager_id,
		"the manager door emitted another id")
	assert_false(LeagueJobDoors.press(fake, "unknown:door"), "an unknown door answered")


func test_the_season_rail_reaches_the_jobs_hub() -> void:
	var season := _fresh("rail")
	var fake := _fake(season)
	var found := false
	for item in LeaguePanel.ITEMS:
		if str(item["id"]) == "nav:jobs":
			found = true
	assert_true(found, "the left panel has no JOBS row")
	var screen := LeagueScreen.new()
	for mode in [LeagueScreen.MODE_JOBS, LeagueScreen.MODE_JOB]:
		assert_not_null(screen.poses.of(mode), "the %s mode has no sheet" % mode)
	screen.free()
	LeaguePanelDoors.nav(fake, "jobs")
	assert_eq(fake.mode, LeagueScreen.MODE_JOBS, "the panel did not open the hub")
	var club_id := _club(season, 6)
	JobAppoint.sack(season.save, club_id, season.save.current_date(), "performance")
	LeagueJobDoors.press(fake, "job:%s" % JobView.episode_for(club_id))
	assert_eq(fake.mode, LeagueScreen.MODE_JOB, "the hub did not open the inspector")
	LeagueDoors.back(fake)
	assert_eq(fake.mode, LeagueScreen.MODE_JOBS, "BACK did not return to the hub")


func test_the_manager_page_follows_the_person_and_shows_career_and_spells() -> void:
	var season := _fresh("manager_page")
	var club_id := _club(season, 7)
	var manager_id := str(JobSeat.row(club_id).get("manager_id", ""))
	var fx: Dictionary = season.record.fixtures.pending_upto(
		season.save.current_date())[0]
	var fixture_id := str(fx.get("id", ""))
	var home := str(fx.get("home_club_id", ""))
	var away := str(fx.get("away_club_id", ""))
	JobCareer.stamp(fixture_id, home, away)
	PLDatabase.execute("UPDATE league_fixture SET status = 'played' WHERE id = ?;", [fixture_id])
	JobCareer.accrue(fixture_id, home, away, 2, 1, "")
	assert_true(WikiModel.has_page(WikiModel.MANAGER, manager_id), "the manager has no page")
	var page := WikiManager.page(manager_id)
	assert_eq(str(page.get("page", "")), WikiModel.MANAGER, "the page is not a manager page")
	var sections: Array = []
	var tables := 0
	for block in page.get("blocks", []):
		if str(block.get("k", "")) == "section":
			sections.append(str(block.get("text", "")))
		if str(block.get("k", "")) == "table":
			tables += 1
	assert_true(sections.has("CAREER"), "the page has no career block")
	assert_true(sections.has("SPELLS"), "the page has no spells block")
	assert_eq(tables, 1, "the page has no spell table")
	assert_eq(WikiModel.label(WikiModel.MANAGER, manager_id),
		str(JobPeople.manager(manager_id).get("name", "")), "the page crumb names another manager")


func test_the_manager_page_follows_a_move_to_a_new_club() -> void:
	var season := _fresh("follow_move")
	var source := _club(season, 8)
	var target := _club(season, 9)
	var manager_id := str(JobSeat.row(source).get("manager_id", ""))
	JobAppoint.sack(season.save, target, season.save.current_date(), "performance")
	JobAppoint.appoint(season.save, target, manager_id, season.save.current_date(), {"god": true})
	assert_eq(JobSeat.club_of(manager_id), target, "the manager did not move")
	var page := WikiManager.page(manager_id)
	assert_eq(str(page.get("id", "")), manager_id, "the page keyed by a club, not the man")
	var eyebrow := str(page.get("eyebrow", ""))
	assert_true(eyebrow.contains(str(WikiModel.repo().club(target).get("abbr", ""))),
		"the page eyebrow still names the old club")


func test_the_retired_and_unemployed_pages_render_without_inventing_stats() -> void:
	var season := _fresh("unseated_pages")
	var club_id := _club(season, 10)
	var manager_id := str(JobSeat.row(club_id).get("manager_id", ""))
	JobAppoint.sack(season.save, club_id, season.save.current_date(), "performance")
	var page := WikiManager.page(manager_id)
	assert_eq(str(page.get("id", "")), manager_id, "the free manager lost the page")
	assert_true(str(page.get("eyebrow", "")).contains("UNEMPLOYED"),
		"the free manager eyebrow is not UNEMPLOYED")
	JobPeople.set_status(manager_id, "retired", season.save.current_date())
	var retired := WikiManager.page(manager_id)
	assert_true(str(retired.get("eyebrow", "")).contains("RETIRED"),
		"the retired manager eyebrow is not RETIRED")


func test_the_club_page_shows_the_seat_or_the_vacancy() -> void:
	var season := _fresh("club_page")
	var club_id := _club(season, 11)
	var seated := WikiTeam.page(club_id)
	var chip := _first_chip(seated)
	assert_eq(str((chip.get("target", {}) as Dictionary).get("id", "")),
		str(JobSeat.row(club_id).get("manager_id", "")), "the club chip names no manager id")
	JobAppoint.sack(season.save, club_id, season.save.current_date(), "performance")
	PLRepository.shared().invalidate()
	WikiModel.repo().invalidate()
	var vacant := WikiTeam.page(club_id)
	var caretaker_chip := _first_chip(vacant)
	assert_true(str(caretaker_chip.get("text", "")).contains("VACANT"),
		"the vacant club chip does not say VACANT")
	assert_eq(str((caretaker_chip.get("target", {}) as Dictionary).get("id", "")),
		str(JobSeat.row(club_id).get("caretaker_id", "")), "the vacancy chip names no caretaker")


func test_the_manager_page_falls_back_to_the_snapshot_profile() -> void:
	var season := _fresh("fallback_page")
	var club_id := _club(season, 12)
	PLDatabase.execute("DELETE FROM manager WHERE manager_id = ?;",
		[str(JobSeat.row(club_id).get("manager_id", ""))])
	PLRepository.shared().invalidate()
	WikiModel.repo().invalidate()
	var page := WikiManager.page(club_id)
	assert_eq(str(page.get("page", "")), WikiModel.MANAGER, "the fallback page is not a manager page")
	assert_eq(str(page.get("id", "")), club_id, "the fallback page lost the club key")
	var kinds := {}
	for block in page.get("blocks", []):
		kinds[str(block.get("k", ""))] = true
	assert_true(kinds.has("bars") or kinds.has("note"), "the fallback page lost its persona row")


func test_the_jobs_module_reports_its_own_speed() -> void:
	var season := _fresh("speed")
	var started := Time.get_ticks_msec()
	JobView.hub(_fake(season))
	var elapsed := Time.get_ticks_msec() - started
	assert_lte(elapsed, 2000, "the hub read took %d ms" % elapsed)


func _first_chip(page: Dictionary) -> Dictionary:
	for block in page.get("blocks", []):
		if str(block.get("k", "")) != "chips":
			continue
		for chip in block.get("items", []):
			var target: Dictionary = (chip as Dictionary).get("target", {})
			if str(target.get("page", "")) == WikiModel.MANAGER:
				return chip
	return {}


func test_every_job_mode_builds_through_the_mode_table() -> void:
	var fake := _fake(_fresh("jobs_builders"))
	for mode in [LeagueScreen.MODE_JOBS, LeagueScreen.MODE_JOB,
			LeagueScreen.MODE_JOB_PICK]:
		fake.mode = mode
		var view: Dictionary = LeagueView.build(fake)
		assert_false(view.is_empty(), "%s built no view" % mode)
		assert_eq(str(view.get("screen", "")), mode, "%s view named another mode" % mode)
