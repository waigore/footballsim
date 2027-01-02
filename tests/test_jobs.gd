extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_jobs_1015")
var CACHE_DIR := TestScratch.dir("cache_jobs_1015")
const SEED := 1015
const PRISTINE := "jobs_pristine.sqlite"

var opened: Array = []
var pristine_ready := false


class FakeScreen:
	var season: LeagueSeasonClock = null
	var touch := false
	var job_id := ""


func before_all() -> void:
	JobsConstraints.assert_on_breach = false
	ConstraintOracles.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var built := LeagueSeasonClock.create("_jobs_pristine", "generated", "fixture_days", SEED,
		["PL"], false)
	assert_not_null(built, "the jobs pristine season was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR, PRISTINE)
	built.close()
	pristine_ready = true


func after_all() -> void:
	JobsConstraints.assert_on_breach = false
	ConstraintOracles.assert_on_breach = true
	for season in opened:
		(season as LeagueSeasonClock).close()
	opened.clear()
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _fresh(name: String) -> LeagueSeasonClock:
	assert_true(pristine_ready, "the jobs pristine season was never snapped")
	var season := TestSeasonMint.restore(SAVE_DIR, name, PRISTINE)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _club(season: LeagueSeasonClock, index: int = 0) -> String:
	return str(season.save.actives[0]) if index < 0 else str(
		PLRepositoryCatalogue.shared().club_ids(str(season.save.actives[0]))[index])


func test_bootstrap_seats_every_active_club_and_freezes_the_persona() -> void:
	var season := _fresh("bootstrap")
	var clubs := JobBootstrap.active_clubs(season.save)
	assert_gte(clubs.size(), 20, "the bootstrap did not see the active clubs")
	for raw in clubs:
		var club: Dictionary = raw
		var club_id := str(club.get("id", ""))
		var seat := JobSeat.row(club_id)
		assert_false(seat.is_empty(), "%s has no seat" % club_id)
		assert_eq(str(seat.get("state", "")), JobSeat.SEATED, "%s did not start seated" % club_id)
		var manager := JobPeople.manager(str(seat.get("manager_id", "")))
		assert_eq(str(manager.get("status", "")), "employed", "%s manager is not employed" % club_id)
		assert_true(str(manager.get("manager_id", "")).begins_with("MGR-"),
			"%s manager id is not opaque" % club_id)
		assert_gte(JobPeople.active_contracts(str(manager.get("manager_id", ""))).size(), 1,
			"%s manager has no contract" % club_id)
		assert_false(JobPeople.live_spell(str(manager.get("manager_id", ""))).is_empty(),
			"%s manager has no spell" % club_id)
		var frozen := ManagerData.profile(club_id)
		var persona := JobPersona.profile(club_id)
		for key in ["reactive", "stubborn", "risk", "patience", "sub_style"]:
			assert_between(absf(float(persona[key]) - float(frozen[key])), 0.0, 0.0001,
				"%s persona drifted on %s" % [club_id, key])
		assert_eq(str(persona.get("preferred_formation", "")),
			str(frozen.get("preferred_formation", "")), "%s shape drifted" % club_id)
	assert_gte(JobPeople.count_unemployed(), 4, "the bootstrap seeded no unemployed pool")


func test_sack_opens_a_vacancy_with_a_caretaker_and_closes_the_old_spell() -> void:
	var season := _fresh("sack")
	var club_id := _club(season)
	var seat := JobSeat.row(club_id)
	var old := str(seat.get("manager_id", ""))
	var out := JobAppoint.sack(season.save, club_id, season.save.current_date(), "performance")
	assert_true(bool(out.get("ok", false)), "the sack was refused")
	var after := JobSeat.row(club_id)
	assert_eq(str(after.get("state", "")), JobSeat.VACANT, "the seat did not empty")
	assert_ne(str(after.get("caretaker_id", "")), "", "the vacancy has no caretaker")
	assert_eq(str(JobPeople.manager(str(after.get("caretaker_id", ""))).get("status", "")),
		"caretaker", "the caretaker carries the wrong status")
	assert_eq(str(JobPeople.manager(old).get("status", "")), "unemployed", "the old manager stayed employed")
	assert_true(JobPeople.live_spell(old).is_empty(), "the old spell stayed live")
	var search := JobSeat.search_row(club_id)
	assert_eq(str(search.get("state", "")), JobSeat.SEARCHING, "the search did not open")
	var ledger := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club_ledger WHERE kind = 'management' AND club_id = ?;",
		[club_id])
	assert_gte(int(ledger.get("n", 0)), 1, "the severance did not post")


func test_appoint_clears_the_vacancy_and_stops_the_search() -> void:
	var season := _fresh("appoint")
	var club_id := _club(season, 1)
	JobAppoint.sack(season.save, club_id, season.save.current_date(), "performance")
	var pick := JobSearch.pick_top(club_id, season.save.current_date())
	assert_false(pick.is_empty(), "the vacancy drew no shortlist")
	var manager_id := str(pick.get("manager_id", ""))
	var out := JobAppoint.appoint(season.save, club_id, manager_id,
		season.save.current_date(), {"god": true})
	assert_true(bool(out.get("ok", false)), "the appointment was refused: %s" % str(out))
	var seat := JobSeat.row(club_id)
	assert_eq(str(seat.get("state", "")), JobSeat.SEATED, "the seat stayed vacant")
	assert_eq(str(seat.get("manager_id", "")), manager_id, "the wrong man took the seat")
	assert_eq(str(seat.get("caretaker_id", "")), "", "the caretaker stayed")
	var search := JobSeat.search_row(club_id)
	assert_ne(str(search.get("state", "")), JobSeat.SEARCHING, "the search stayed open")
	assert_eq(JobPeople.active_contracts(manager_id).size(), 1, "the manager holds two contracts")
	assert_eq(str(JobPeople.manager(manager_id).get("status", "")), "employed",
		"the new manager is not employed")


func test_a_block_stops_appointment_until_it_is_cleared() -> void:
	var season := _fresh("block")
	var club_id := _club(season, 2)
	JobAppoint.sack(season.save, club_id, season.save.current_date(), "performance")
	var pick := JobSearch.pick_top(club_id, season.save.current_date())
	var manager_id := str(pick.get("manager_id", ""))
	assert_ne(manager_id, "", "the search drew no candidate")
	var date := season.save.current_date()
	JobAppoint.block(club_id, manager_id, date, true)
	var refused := JobAppoint.appoint(season.save, club_id, manager_id, date, {"god": true})
	assert_false(bool(refused.get("ok", true)), "a blocked manager was appointed")
	assert_eq(str(refused.get("reason", "")), "blocked", "the refusal named another reason")
	JobAppoint.block(club_id, manager_id, date, false)
	var allowed := JobAppoint.appoint(season.save, club_id, manager_id, date, {"god": true})
	assert_true(bool(allowed.get("ok", false)), "the cleared block still refused")


func test_a_poach_posts_compensation_and_vacates_the_old_club() -> void:
	var season := _fresh("poach")
	var target := _club(season, 3)
	var source := _club(season, 4)
	var date := season.save.current_date()
	JobAppoint.sack(season.save, target, date, "performance")
	var poached := str(JobSeat.row(source).get("manager_id", ""))
	var target_cash := MarketFinance.cash(target)
	var source_cash := MarketFinance.cash(source)
	var out := JobAppoint.appoint(season.save, target, poached, date, {})
	assert_true(bool(out.get("ok", false)), "the poach was refused: %s" % str(out))
	var compensation := int(out.get("compensation", 0))
	assert_gt(compensation, 0, "the poach carried no compensation")
	assert_eq(MarketFinance.cash(target), target_cash - compensation, "the buyer did not pay")
	assert_eq(MarketFinance.cash(source), source_cash + compensation, "the seller was not paid")
	var old := JobSeat.row(source)
	assert_eq(str(old.get("state", "")), JobSeat.VACANT, "the poached club kept its man")
	assert_ne(str(old.get("caretaker_id", "")), "", "the poached club has no caretaker")
	assert_eq(JobPeople.active_contracts(poached).size(), 1, "the poached manager kept two contracts")


func test_stats_accrue_once_to_the_stamped_manager() -> void:
	var season := _fresh("accrue")
	var fx: Dictionary = season.record.fixtures.pending_upto(
		season.save.current_date())[0]
	var fixture_id := str(fx.get("id", ""))
	var home := str(fx.get("home_club_id", ""))
	var away := str(fx.get("away_club_id", ""))
	JobCareer.stamp(fixture_id, home, away)
	PLDatabase.execute("UPDATE league_fixture SET status = 'played' WHERE id = ?;", [fixture_id])
	var home_manager := str(JobSeat.current_id(home))
	var before := int(JobPeople.career(home_manager).get("games", 0))
	JobCareer.accrue(fixture_id, home, away, 2, 1, "")
	JobCareer.accrue(fixture_id, home, away, 2, 1, "")
	assert_eq(int(JobPeople.career(home_manager).get("games", 0)), before + 1,
		"the fixture accrued twice")
	var stat := PLDatabase.row(
		"SELECT * FROM job_fixture_stat WHERE fixture_id = ? AND club_id = ?;",
		[fixture_id, home])
	assert_eq(str(stat.get("manager_id", "")), home_manager, "the stat named another manager")
	assert_eq(str(stat.get("result", "")), "W", "the win was not recorded")
	assert_eq(int(stat.get("points", 0)), 3, "the win did not pay three points")


func test_forfeits_accrue_and_double_voids_do_not() -> void:
	var season := _fresh("void")
	var fx: Dictionary = season.record.fixtures.pending_upto(
		season.save.current_date())[0]
	var fixture_id := str(fx.get("id", ""))
	var home := str(fx.get("home_club_id", ""))
	var away := str(fx.get("away_club_id", ""))
	JobCareer.stamp(fixture_id, home, away)
	PLDatabase.execute("UPDATE league_fixture SET status = 'played' WHERE id = ?;", [fixture_id])
	JobCareer.accrue(fixture_id, home, away, 0, 0, MatchFloor.REASON_BOTH)
	assert_true(PLDatabase.row(
		"SELECT fixture_id FROM job_fixture_stat WHERE fixture_id = ?;", [fixture_id]).is_empty(),
		"a double void accrued a stat")
	JobCareer.accrue(fixture_id, home, away, 3, 0, MatchFloor.REASON_SIDE)
	assert_eq(PLDatabase.rows(
		"SELECT fixture_id FROM job_fixture_stat WHERE fixture_id = ?;", [fixture_id]).size(), 2,
		"the forfeit did not accrue both sides")


func test_a_retirement_marks_the_manager_and_replaces_a_seated_man() -> void:
	var season := _fresh("retire")
	var club_id := _club(season, 5)
	var manager_id := str(JobSeat.row(club_id).get("manager_id", ""))
	JobPeople.update(manager_id, {"date_of_birth": "1940-01-01"})
	var retired := JobRetire.retire_age(season.save, season.save.current_date())
	assert_gte(retired, 1, "the oldest manager did not retire")
	assert_eq(str(JobPeople.manager(manager_id).get("status", "")), "retired",
		"the retired manager kept another status")
	var seat := JobSeat.row(club_id)
	assert_eq(str(seat.get("state", "")), JobSeat.VACANT, "the retired manager kept the seat")
	assert_ne(str(seat.get("caretaker_id", "")), "", "the vacant seat has no caretaker")


func test_the_daily_tick_eventually_appoints_a_search() -> void:
	var season := _fresh("tick")
	var club_id := _club(season, 7)
	var date := season.save.current_date()
	JobAppoint.sack(season.save, club_id, date, "performance")
	PLDatabase.execute(
		"UPDATE club_seat SET desperation = 200, cooldown_until = '' WHERE club_id = ?;",
		[club_id])
	var seated := false
	for i in range(60):
		var day := CalendarArithmetic.add_days(date, i + 1)
		JobTick.advance(season.save, CalendarArithmetic.add_days(date, i), day)
		if str(JobSeat.row(club_id).get("state", "")) == JobSeat.SEATED:
			seated = true
			break
	assert_true(seated, "sixty daily ticks never filled the vacancy")
	for row in PLDatabase.rows(
			"SELECT manager_id FROM manager_contract WHERE status = 'active' "
			+ "GROUP BY manager_id HAVING COUNT(DISTINCT club_id) > 1;"):
		assert_true(false, "%s ended the tick with two contracts" % str(row.get("manager_id", "")))


func test_the_hub_and_episode_views_build() -> void:
	var season := _fresh("views")
	var club_id := _club(season, 6)
	JobAppoint.sack(season.save, club_id, season.save.current_date(), "performance")
	var screen := FakeScreen.new()
	screen.season = season
	var hub := JobView.hub(screen)
	assert_gte((hub.get("vacancies", []) as Array).size(), 1, "the hub hid the vacancy")
	assert_false((hub.get("unemployed", []) as Array).is_empty(), "the hub hid the pool")
	var episode_id := str((hub.get("vacancies", []) as Array)[0].get("episode", ""))
	assert_ne(episode_id, "", "the vacancy has no episode")
	screen.job_id = episode_id
	var episode := JobView.episode(screen)
	assert_false(bool(episode.get("empty", true)), "the episode did not open")
	assert_false((episode.get("candidates", []) as Array).is_empty(),
		"the episode hid the shortlist")


func test_the_news_feed_caps_and_names_every_kind() -> void:
	var season := _fresh("news")
	var date := season.save.current_date()
	var club_id := _club(season, 0)
	var manager_id := str(JobSeat.row(club_id).get("manager_id", ""))
	for kind in [JobNews.SACK, JobNews.APPOINT, JobNews.POACH, JobNews.PROMOTE,
			JobNews.RETIRE, JobNews.EXPIRE, JobNews.BLOCK, JobNews.UNBLOCK,
			JobNews.RESIGN, JobNews.MUTUAL, JobNews.REVIEW, JobNews.TROPHY]:
		JobNews.write(kind, date, club_id, manager_id, _club(season, 1), "TITLE")
	assert_eq(JobNews.count(), 12, "the feed lost a kind")
	var rows := JobNews.feed(-1, 100)
	assert_eq(rows.size(), 12, "the feed did not read every row")
	for row in rows:
		assert_ne(str((row as Dictionary).get("headline", "")), "", "a headline was blank")
	assert_eq(JobNews.recent([JobNews.SACK, JobNews.BLOCK], 8).size(), 2,
		"the rumour filter lost a kind")
	assert_false(JobNews.write(JobNews.SACK, date, club_id, manager_id, _club(season, 1),
		"TITLE"), "a duplicate line was written twice")


func test_the_close_season_review_expires_and_retires() -> void:
	var season := _fresh("review")
	var date := season.save.current_date()
	var expiring := _club(season, 2)
	var old_manager := str(JobSeat.row(expiring).get("manager_id", ""))
	PLDatabase.execute(
		"UPDATE manager_contract SET expires_on = ? WHERE manager_id = ? AND status = 'active';",
		[date, old_manager])
	var retiring := _club(season, 3)
	var retiree := str(JobSeat.row(retiring).get("manager_id", ""))
	JobPeople.update(retiree, {"date_of_birth": "1938-01-01"})
	var out := JobRetire.review(season.save, season.save.season_index(), date)
	assert_true(bool(out.get("ok", false)), "the close-season review refused")
	assert_gte(int(out.get("expired", 0)), 1, "the expiring contract was not released")
	assert_false(JobNews.recent([JobNews.EXPIRE], 8).is_empty(),
		"the expiry wrote no line for the feed")
	assert_gte(int(out.get("retired", 0)), 1, "the oldest manager did not retire")
	assert_eq(str(JobPeople.manager(retiree).get("status", "")), "retired",
		"the retiring manager kept another status")
	for row in PLDatabase.rows(
			"SELECT manager_id FROM manager_contract WHERE status = 'active' "
			+ "GROUP BY manager_id HAVING COUNT(DISTINCT club_id) > 1;"):
		assert_true(false, "%s ended the review with two contracts" % str(row.get("manager_id", "")))


func test_trophies_follow_the_seated_man_and_land_once() -> void:
	var season := _fresh("trophy")
	var date := season.save.current_date()
	var competition := str(season.save.actives[0])
	var club_id := _club(season, 4)
	var manager_id := str(JobSeat.row(club_id).get("manager_id", ""))
	PLDatabase.execute(
		"INSERT OR REPLACE INTO season_archive (season_index, competition_id, club_id, position) "
		+ "VALUES (?, ?, ?, 1);", [season.save.season_index(), competition, club_id])
	var awarded := JobCareer.award_trophies(season.save, season.save.season_index(), date)
	assert_gte(awarded, 1, "the champion earned no trophy")
	var career := JobPeople.career(manager_id)
	assert_gte(int(career.get("trophies", 0)), 1, "the career lost the trophy")
	var marks: Dictionary = JSON.parse_string(str(career.get("trophy_json", "{}")))
	assert_eq(int(marks.get(competition, 0)), 1, "the trophy did not name the competition")
	assert_eq(JobCareer.award_trophies(season.save, season.save.season_index(), date), 0,
		"a repeated award doubled the trophy")


func test_a_pressured_board_part_ways_with_the_manager() -> void:
	var season := _fresh("pressure")
	var date := CalendarArithmetic.add_days(season.save.current_date(), 40)
	var club_id := _club(season, 5)
	var competition := str(season.save.actives[0])
	PLDatabase.execute(
		"UPDATE club_seat SET appointed_on = ? WHERE club_id = ?;",
		[CalendarArithmetic.add_days(date, -90), club_id])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_table (competition_id, club_id, played, won, drawn, lost, "
		+ "gf, ga, points) VALUES (?, ?, 20, 0, 0, 20, 4, 60, 0);", [competition, club_id])
	PLDatabase.execute("UPDATE club_seat SET board_patience = 0.0 WHERE club_id = ?;", [club_id])
	var fired := false
	for i in range(40):
		var day := CalendarArithmetic.add_days(date, i)
		var out := JobExitLaw.after_fixture(season.save, club_id, day)
		if not out.is_empty():
			fired = true
			break
	assert_true(fired, "a bottom club on no points kept its manager forty days")
	assert_true(JobExitLaw.pressure_of(club_id) > 0.0, "the pressure read zero")
	assert_eq(JobExitLaw.days_between("2026-01-01", "2026-01-31"), 30, "the day count slipped")


func test_the_close_season_fill_seats_every_vacancy_it_can() -> void:
	var season := _fresh("fill")
	var date := season.save.current_date()
	for index in [6, 7, 8]:
		JobAppoint.sack(season.save, _club(season, index), date, "performance")
	var out := JobSearch.fill_all(season.save, date)
	assert_true(bool(out.get("ok", false)), "the close-season fill refused")
	assert_gte(int(out.get("appointed", 0)) + int(out.get("promoted", 0)), 1,
		"the fill seated nobody")
	for row in PLDatabase.rows(
			"SELECT manager_id FROM manager_contract WHERE status = 'active' "
			+ "GROUP BY manager_id HAVING COUNT(DISTINCT club_id) > 1;"):
		assert_true(false, "%s holds two contracts after the fill" % str(row.get("manager_id", "")))


func test_the_world_scan_skips_fast_clubs_without_seats() -> void:
	var season := _fresh("fast_skip")
	var seat_club := _club(season, 0)
	PLDatabase.execute("DELETE FROM club_seat WHERE club_id = ?;", [seat_club])
	season.save.detail_by["PL"] = CompetitionDetail.DETAIL_FAST
	var report := JobsConstraints.scan("world", {})
	assert_true(bool(report.get("ok", false)),
		"a fast club without a seat reported %s" % JSON.stringify(report.get("breaches")))


func test_the_oracle_reads_clean_on_a_fresh_season() -> void:
	var season := _fresh("oracle")
	var report := JobsConstraints.scan("world", {})
	assert_true(bool(report.get("ok", false)),
		"a clean season reported %s" % JSON.stringify(report.get("breaches")))
	assert_eq(int(report.get("checked", 0)), 10, "the scan did not run every predicate")
	var unknown := JobsConstraints.scan("moon", {})
	assert_false(bool(unknown.get("ok", true)), "an unknown scope passed")

const PLANT_PATH := "res://data/jobs_plants.json"


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		if not out.has(str(item.get("id", ""))):
			out.append(str(item.get("id", "")))
	return out


func _apply(plant: Dictionary) -> void:
	for statement in plant.get("sql", []):
		PLDatabase.execute(str(statement))


func test_the_registry_reads_ten_predicates() -> void:
	var counts := JobsConstraints.registry_counts()
	assert_eq(int(counts["total"]), 10, "the registry should hold ten predicates")
	assert_eq(int(counts["checked"]), 10, "every predicate carries a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(JobsConstraints.checked_ids().size(), 10, "every tiered predicate needs a check")


func test_the_corpus_matches_the_registry() -> void:
	var registry: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/jobs_constraints.json"))
	var known: Array = []
	for entry in registry.get("predicates", []):
		known.append(str(entry.get("id", "")))
	var problems: Array = []
	var names: Array = []
	var controls := 0
	for spec in TestPlants.all(PLANT_PATH):
		var name := str(spec.get("name", ""))
		if name == "" or names.has(name):
			problems.append("bad or duplicate name %s" % name)
		names.append(name)
		if TestPlants.miss(spec):
			controls += 1
		for raw_id in TestPlants.expected(spec):
			if not known.has(str(raw_id)):
				problems.append("%s: %s is not in the registry" % [name, str(raw_id)])
		if not JobsConstraints.SCOPES.has(TestPlants.scope(spec)):
			problems.append("%s: unknown scope" % name)
	if controls == 0:
		problems.append("the corpus holds no must-miss control")
	assert_true(problems.is_empty(), "the corpus drifts: %s" % str(problems))


func test_the_clean_scan_reads_every_predicate() -> void:
	var season := _fresh("clean")
	var report := JobsConstraints.scan("world", {})
	assert_true(bool(report.get("ok", false)),
		"a clean season reported %s" % JSON.stringify(report.get("breaches")))
	assert_eq(int(report.get("checked", 0)), 10, "the clean scan did not run every predicate")
	assert_true(not season.save.meta.is_empty(), "the season did not open")


func test_an_unknown_scope_fails_closed() -> void:
	var report := JobsConstraints.scan("moon", {})
	assert_false(bool(report.get("ok", true)), "an unknown scope passed")
	assert_eq(str(report.get("reason", "")), "unknown_scope", "the scan named another reason")


func test_the_seat_plant_trips_the_seat_predicate() -> void:
	var season := _fresh("seat_plant")
	_apply(TestPlants.plant(PLANT_PATH, "seat_removed"))
	var report := JobsConstraints.scan("seated", {})
	assert_true(_ids(report).has("C-JOB-01"), "a missing seat was not reported")
	assert_true(not season.save.meta.is_empty(), "the season did not open")


func test_the_contract_plant_trips_the_employment_predicate() -> void:
	var season := _fresh("contract_plant")
	_apply(TestPlants.plant(PLANT_PATH, "double_contract"))
	var report := JobsConstraints.scan("appoint", {})
	assert_true(_ids(report).has("C-JOB-02"), "a double contract was not reported")
	assert_true(not season.save.meta.is_empty(), "the season did not open")


func test_the_stamp_plant_trips_the_accrual_predicate() -> void:
	var season := _fresh("stamp_plant")
	var fx: Dictionary = season.record.fixtures.pending_upto(
		season.save.current_date())[0]
	var fixture_id := str(fx.get("id", ""))
	var home := str(fx.get("home_club_id", ""))
	var away := str(fx.get("away_club_id", ""))
	JobCareer.stamp(fixture_id, home, away)
	PLDatabase.execute("UPDATE league_fixture SET status = 'played' WHERE id = ?;", [fixture_id])
	JobCareer.accrue(fixture_id, home, away, 1, 0, "")
	_apply(TestPlants.plant(PLANT_PATH, "stamp_mismatch"))
	var report := JobsConstraints.scan("accrue", {})
	assert_true(_ids(report).has("C-JOB-06"), "a mismatched stamp was not reported")


func test_the_control_plant_is_never_mistaken_for_a_catch() -> void:
	_fresh("control_plant")
	_apply(TestPlants.plant(PLANT_PATH, "control_noop"))
	var report := JobsConstraints.scan("seated", {})
	assert_true(bool(report.get("ok", false)),
		"the control plant tripped %s" % JSON.stringify(_ids(report)))


func test_a_scottish_manager_reads_the_scotland_pool() -> void:
	var pool: Dictionary = JobMint.names().get("Scotland", {})
	assert_false(pool.is_empty(), "the name table carries no Scotland pool")
	var made := JobMint.name_for("SCO", "scotland-manager")
	var matched := false
	for surname in (pool.get("last", []) as Array):
		if made.ends_with(str(surname)):
			matched = true
	assert_true(matched, "%s is not from the Scotland pool" % made)


func test_a_greek_manager_reads_the_greece_pool() -> void:
	var pool: Dictionary = JobMint.names().get("Greece", {})
	assert_false(pool.is_empty(), "the name table carries no Greece pool")
	var made := JobMint.name_for("GRE", "greece-manager")
	var matched := false
	for surname in (pool.get("last", []) as Array):
		if made.ends_with(str(surname)):
			matched = true
	assert_true(matched, "%s is not from the Greece pool" % made)


func test_a_japanese_manager_reads_the_japan_pool() -> void:
	var pool: Dictionary = JobMint.names().get("Japan", {})
	assert_false(pool.is_empty(), "the name table carries no Japan pool")
	var made := JobMint.name_for("JPN", "japan-manager")
	var matched := false
	for surname in (pool.get("last", []) as Array):
		if made.ends_with(str(surname)):
			matched = true
	assert_true(matched, "%s is not from the Japan pool" % made)


func test_a_korean_manager_reads_the_south_korea_pool() -> void:
	var pool: Dictionary = JobMint.names().get("South Korea", {})
	assert_false(pool.is_empty(), "the name table carries no South Korea pool")
	var made := JobMint.name_for("KOR", "korea-manager")
	var matched := false
	for surname in (pool.get("last", []) as Array):
		if made.ends_with(str(surname)):
			matched = true
	assert_true(matched, "%s is not from the South Korea pool" % made)


func _czech_name(key: String) -> String:
	var pool: Dictionary = JobMint.names().get("Czechia", {})
	var firsts: Array = pool.get("first", ["Alex"])
	var lasts: Array = pool.get("last", ["Novak"])
	var first := str(firsts[JobIds.mix(key + "|first", 11) % firsts.size()])
	var last := str(lasts[JobIds.mix(key + "|last", 12) % lasts.size()])
	return "%s. %s" % [first.substr(0, 1), last]


func test_a_generated_name_keeps_attempt_zero_when_it_is_free() -> void:
	var first_name := _czech_name("CZE-PLZ1")
	assert_eq(JobMint.name_for("CZE", "CZE-PLZ1"), first_name, "the first attempt changed")
	assert_eq(JobMint.name_for("CZE", "CZE-PLZ1", ["Z. Nobody"]), first_name,
		"an unrelated taken name moved the first attempt")


func test_a_generated_name_steps_past_a_clash() -> void:
	var first_name := _czech_name("CZE-PLZ1")
	var alt := _czech_name("CZE-PLZ1|alt1")
	assert_ne(alt, first_name, "the probe key needs two distinct attempts")
	assert_eq(JobMint.name_for("CZE", "CZE-PLZ1", [first_name]), alt,
		"the colliding name was kept")
	assert_eq(JobMint.name_for("CZE", "CZE-PLZ1", ["  %s " % first_name.to_upper()]), alt,
		"the clash was not trimmed and case-folded")
	assert_eq(JobMint.normalise_name("  J. POSPÍŠIL "), "j. pospíšil",
		"the comparison helper drifted")
	assert_false(JobMint.clashes("J. Pospisil", ["J. Pospíšil"]),
		"accents were folded away")
	var pool: Dictionary = JobMint.names().get("Czechia", {})
	var taken: Array = []
	for first in pool.get("first", []):
		for last in pool.get("last", []):
			taken.append("%s. %s" % [str(first).substr(0, 1), str(last)])
	assert_eq(JobMint.name_for("CZE", "CZE-PLZ1", taken), first_name,
		"an exhausted pool did not fall back to attempt zero")


func test_player_names_cover_both_rosters_and_active_loans_out() -> void:
	var season := _fresh("names_scope")
	var club_id := _club(season, 0)
	var other := _club(season, 1)
	var senior := PLDatabase.row(
		"SELECT id, name FROM player WHERE club_id = ? AND roster = 'senior' ORDER BY id LIMIT 1;",
		[club_id])
	var youth := PLDatabase.row(
		"SELECT id, name FROM player WHERE club_id = ? AND roster = 'academy' ORDER BY id LIMIT 1;",
		[club_id])
	assert_false(senior.is_empty(), "the probe club has no senior player")
	assert_false(youth.is_empty(), "the probe club has no academy player")
	var names := JobMint.player_names(club_id)
	assert_true(JobMint.clashes(str(senior.get("name", "")), names), "the senior name is missing")
	assert_true(JobMint.clashes(str(youth.get("name", "")), names), "the academy name is missing")
	var loaned := PLDatabase.row(
		"SELECT id, name FROM player WHERE club_id = ? AND roster = 'senior' ORDER BY id LIMIT 1;",
		[other])
	assert_false(loaned.is_empty(), "the loanee club has no player")
	var loaned_id := str(loaned.get("id", ""))
	PLDatabase.execute("UPDATE player SET club_id = ? WHERE id = ?;", [other, loaned_id])
	PLDatabase.execute(
		"INSERT INTO player_loan (id, player_id, parent_club_id, loanee_club_id, season_index, "
		+ "start_date, end_date, wage_parent, wage_loanee, fee, option_kind, buy_fee, "
		+ "trigger_kind, trigger_value, years, status, deal_id, returned_on, return_reason) "
		+ "VALUES ('L-TEST', ?, ?, ?, 0, '', '', 0, 0, 0, 'none', 0, '', '', 1, 'active', "
		+ "'', '', '');",
		[loaned_id, club_id, other])
	assert_true(JobMint.clashes(str(loaned.get("name", "")), JobMint.player_names(club_id)),
		"an active loanee out dropped off the parent roster")


func test_seed_twenty_two_czech_managers_avoid_player_names() -> void:
	var season := LeagueSeasonClock.create("_jobs_seed22", "generated", "fixture_days", 22,
		["CZ1"], false)
	assert_not_null(season, "the seed 22 Czech season was not created")
	var seat := JobSeat.row("CZE-PLZ1")
	var manager := JobPeople.manager(str(seat.get("manager_id", "")))
	assert_eq(str(manager.get("name", "")), "J. Pospíšil",
		"the colliding manager was not stepped")
	assert_eq(int(manager.get("generated", 0)), 1, "the placeholder manager is not generated")
	for raw in JobBootstrap.active_clubs(season.save):
		var club: Dictionary = raw
		var club_id := str(club.get("id", ""))
		var current := JobSeat.current(club_id)
		if int(current.get("generated", 0)) != 1:
			continue
		assert_false(JobMint.clashes(str(current.get("name", "")),
			JobMint.player_names(club_id)),
			"%s still shares a manager and player name" % club_id)
	var report := JobsConstraints.scan("world", {})
	assert_true(bool(report.get("ok", false)),
		"the seeded save breached %s" % JSON.stringify(report.get("breaches")))
	season.close()


func test_the_bootstrap_steps_phase_by_phase_with_a_zero_budget() -> void:
	var season := _fresh("bootstrap_steps")
	var state := JobBootstrapRun.begin(season.save)
	var phases: Array = []
	var guard := 0
	while not bool(state.get("done", false)) and guard < 4000:
		guard += 1
		var phase := str(state.get("phase", ""))
		if not phases.has(phase):
			phases.append(phase)
		JobBootstrapRun.step(state, 0)
	assert_true(bool(state.get("done", false)), "the zero-budget bootstrap did not finish")
	for phase in ["seats", "top_up", "repair", "clear", "done"]:
		assert_true(phases.has(phase), "the bootstrap skipped the %s phase" % phase)
	assert_true(bool((state["result"] as Dictionary).get("ok", false)),
		"the phased bootstrap failed: %s" % str(state["result"]))


func test_resume_repairs_a_generated_clash_and_leaves_shipped_managers() -> void:
	var season := _fresh("repair")
	var date := season.save.current_date()
	var vacant := _club(season, 0)
	JobAppoint.sack(season.save, vacant, date, "performance")
	var caretaker_id := str(JobSeat.row(vacant).get("caretaker_id", ""))
	assert_ne(caretaker_id, "", "the vacancy has no caretaker")
	var player := PLDatabase.row(
		"SELECT name FROM player WHERE club_id = ? AND roster = 'senior' ORDER BY id LIMIT 1;",
		[vacant])
	var player_name := str(player.get("name", ""))
	JobPeople.update(caretaker_id, {"name": player_name, "generated": 1})
	var shipped_club := _club(season, 1)
	var shipped_id := str(JobSeat.row(shipped_club).get("manager_id", ""))
	var shipped_player := PLDatabase.row(
		"SELECT name FROM player WHERE club_id = ? AND roster = 'senior' ORDER BY id LIMIT 1;",
		[shipped_club])
	var shipped_name := str(shipped_player.get("name", ""))
	JobPeople.update(shipped_id, {"name": shipped_name, "generated": 0})
	var out := JobBootstrap.ensure(season.save)
	assert_true(bool(out.get("ok", false)), "the resume failed")
	assert_gte(int(out.get("repaired", 0)), 1, "the repair did not run")
	var fixed := JobPeople.manager(caretaker_id)
	var taken := JobMint.player_names(vacant)
	var country := str(PLDatabase.row("SELECT country FROM club WHERE id = ?;",
		[vacant]).get("country", ""))
	assert_eq(str(fixed.get("name", "")),
		JobMint.name_for(country, "%s|repair" % vacant, taken),
		"the repair did not use the deterministic repair key")
	assert_false(JobMint.clashes(str(fixed.get("name", "")), taken),
		"the repaired name still clashes")
	assert_eq(str(JobPeople.manager(shipped_id).get("name", "")), shipped_name,
		"a shipped manager was renamed")


func test_generated_seating_refuses_a_player_name_clash() -> void:
	var season := _fresh("seat_clash")
	var club_id := _club(season, 2)
	var date := season.save.current_date()
	JobAppoint.sack(season.save, club_id, date, "performance")
	var rows := JobSearch.candidates(club_id, date)
	assert_false(rows.is_empty(), "the vacancy drew no candidates")
	var candidate := str((rows[0] as Dictionary).get("manager_id", ""))
	var player := PLDatabase.row(
		"SELECT name FROM player WHERE club_id = ? AND roster = 'senior' ORDER BY id LIMIT 1;",
		[club_id])
	var player_name := str(player.get("name", ""))
	JobPeople.update(candidate, {"name": player_name, "generated": 1})
	for row in JobSearch.candidates(club_id, date):
		assert_ne(str((row as Dictionary).get("manager_id", "")), candidate,
			"a generated name clash stayed on the shortlist")
	var refused := JobAppoint.appoint(season.save, club_id, candidate, date, {"god": true})
	assert_false(bool(refused.get("ok", true)), "a generated name clash was seated")
	assert_eq(str(refused.get("reason", "")), "name_clash", "the refusal named another reason")
	var free := ""
	for raw in JobPeople.unemployed(80):
		var row: Dictionary = raw
		if str(row.get("manager_id", "")) != candidate:
			free = str(row.get("manager_id", ""))
			break
	assert_ne(free, "", "the pool held no second manager")
	JobPeople.update(free, {"name": player_name, "generated": 0})
	var allowed := JobAppoint.appoint(season.save, club_id, free, date, {"god": true})
	assert_true(bool(allowed.get("ok", false)),
		"a non-generated manager was refused: %s" % str(allowed))


func test_youth_intake_keeps_the_manager_name_out_of_the_academy() -> void:
	var season := _fresh("youth_name_clash")
	var club_id := _club(season, 3)
	var club := PLDatabase.row("SELECT * FROM club WHERE id = ?;", [club_id])
	var nationality := YouthIntake._nationality(club)
	var seed := int(str(season.save.meta.get("seed", "0")))
	var candidate_id := "Y1-%s-01" % club_id
	var predicted := PlayerNameGen.generate(nationality, seed, candidate_id, 101 + 3)
	var clash_name := str(predicted["name"])
	var manager_id := str(JobSeat.row(club_id).get("manager_id", ""))
	JobPeople.update(manager_id, {"name": clash_name})
	var out := YouthIntake.apply(season.save, 1, season.save.current_date(), season.save.actives)
	assert_true(bool(out.get("ok", false)), "the intake refused")
	var select := "name, full_name" if LeagueSaveSchema.columns("player").has("full_name") \
		else "name"
	var youth := PLDatabase.row("SELECT %s FROM player WHERE id = ?;" % select, [candidate_id])
	assert_false(youth.is_empty(), "the first youth was not generated")
	assert_false(JobMint.clashes(str(youth.get("name", "")), [clash_name]),
		"the youth kept the manager's name")
	if youth.has("full_name"):
		assert_false(JobMint.clashes(str(youth.get("full_name", "")), [clash_name]),
			"the youth kept the manager's name in his full name")
		assert_true(PlayerNameGen.pair_valid_for_pool(str(youth["name"]),
			str(youth["full_name"]), nationality), "the youth pair left his nation pool")
	assert_eq(str(JobPeople.manager(manager_id).get("name", "")), clash_name,
		"the manager was renamed")


func test_the_name_plant_trips_the_generated_name_predicate() -> void:
	var season := _fresh("name_plant")
	_apply(TestPlants.plant(PLANT_PATH, "generated_name_clash"))
	var report := JobsConstraints.scan("seated", {})
	assert_true(_ids(report).has("C-JOB-10"), "a generated name clash was not reported")
	assert_true(not season.save.meta.is_empty(), "the season did not open")
