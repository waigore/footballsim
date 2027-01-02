class_name FastDetailFixture
extends RefCounted


const SEED := 4421
const BASE := "_base.sqlite"
const WORLD := "_world_base.sqlite"
const WORLD_SEED := 4428
const TRUE_WORLD := "_true_world.sqlite"

var save_dir := ""
var cache_dir := ""
var world_dir := ""
var world_cache := ""
var world_ready := false
var true_world_dir := ""
var true_world_cache := ""
var true_world_ready := false
var opened: Array = []
var ok := false


func setup() -> void:
	_prepare()
	var base = TestWorldCache.open("Fast Detail Base", "generated", "", SEED, ["PL", "CH"])
	if base == null:
		ok = false
		return
	FriendliesWindows.clear_friendlies("")
	PLDatabase.execute("DELETE FROM player_condition;")
	PLDatabase.execute("DELETE FROM player_form;")
	PLRepository.shared().invalidate()
	mark_fast(base, ["CH"])
	TestSeasonMint.snapshot(base, save_dir, BASE)
	base.close()
	ok = true
	_build_world()


func setup_world() -> void:
	_prepare()
	ok = true


func _prepare() -> void:
	save_dir = TestScratch.dir("saves_fast_detail_2884")
	cache_dir = TestScratch.dir("cache_fast_detail_2884")
	world_dir = TestScratch.dir("saves_fast_world_2884")
	world_cache = TestScratch.dir("cache_fast_world_2884")
	true_world_dir = TestScratch.dir("saves_world_cups_2886")
	true_world_cache = TestScratch.dir("cache_world_cups_2886")
	SeasonAdvanceConstraints.assert_on_breach = false
	ConstraintOracles.assert_on_breach = false
	PLDatabase.cache_dir = cache_dir
	TestScratch.save_dir = save_dir
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func teardown() -> void:
	SeasonAdvanceConstraints.assert_on_breach = true
	ConstraintOracles.assert_on_breach = true
	LeagueSeasonSim.fast_budget_usec = LeagueBusyJob.BUDGET_USEC
	for season in opened:
		season.close()
	opened.clear()
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(save_dir)
	TestScratch.clear(cache_dir)
	TestScratch.clear(world_dir)
	TestScratch.clear(world_cache)
	TestScratch.clear(true_world_dir)
	TestScratch.clear(true_world_cache)


func _build_true_world() -> void:
	true_world_ready = false
	var constraints_on := SeasonAdvanceConstraints.assert_on_breach
	var oracles_on := ConstraintOracles.assert_on_breach
	SeasonAdvanceConstraints.assert_on_breach = true
	ConstraintOracles.assert_on_breach = true
	TestScratch.clear(true_world_dir)
	TestScratch.clear(true_world_cache)
	TestScratch.save_dir = true_world_dir
	PLDatabase.cache_dir = true_world_cache
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var made: Variant = TestWorldCache.open("World Cups", "generated", "", WORLD_SEED,
		["CH"], true, [], true, false, "europe", [], false, [], true)
	if made == null:
		SeasonAdvanceConstraints.assert_on_breach = constraints_on
		ConstraintOracles.assert_on_breach = oracles_on
		TestScratch.save_dir = save_dir
		PLDatabase.cache_dir = cache_dir
		PLDatabase.reset()
		PLDatabase.invalidate_caches()
		return
	var world = made
	FriendliesWindows.clear_friendlies("")
	PLDatabase.execute("DELETE FROM player_condition;")
	PLDatabase.execute("DELETE FROM player_form;")
	PLRepository.shared().invalidate()
	TestSeasonMint.snapshot(world, true_world_dir, TRUE_WORLD)
	world.close()
	true_world_ready = true
	SeasonAdvanceConstraints.assert_on_breach = constraints_on
	ConstraintOracles.assert_on_breach = oracles_on
	TestScratch.save_dir = save_dir
	PLDatabase.cache_dir = cache_dir
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func true_world(name: String):
	if not true_world_ready:
		_build_true_world()
	if not true_world_ready:
		return null
	TestScratch.save_dir = true_world_dir
	PLDatabase.cache_dir = true_world_cache
	var season = TestSeasonMint.restore(true_world_dir, name, TRUE_WORLD)
	if season != null:
		opened.append(season)
	return season


func cup_detail(save, competition_id: String) -> String:
	return LeagueCup.detail_of(save, competition_id)


func continental_detail(save, competition_id: String) -> String:
	return LeagueContinental.detail_of(save, competition_id)


func cup_active_ids(save) -> Array:
	return LeagueCup.active_ids(save)


func activation_ids(save) -> Dictionary:
	return _activation_of(save)


func settle_fast_day(season, fixtures: Array) -> void:
	LeagueSeasonSim.fast_day_settle_all(season, fixtures)


func _build_world() -> void:
	world_ready = false
	TestScratch.save_dir = world_dir
	PLDatabase.cache_dir = world_cache
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var base = TestWorldCache.open("Fast Rollover World", "generated", "", WORLD_SEED,
		["PL", "CH", "BSA"])
	if base == null:
		TestScratch.save_dir = save_dir
		PLDatabase.cache_dir = cache_dir
		return
	_strip_fast(base, ["CH", "BSA"])
	mark_fast(base, ["CH", "BSA"])
	TestSeasonMint.snapshot(base, world_dir, WORLD)
	base.close()
	world_ready = true
	TestScratch.save_dir = save_dir
	PLDatabase.cache_dir = cache_dir


func _strip_fast(season, ids: Array) -> void:
	var marks := ConstraintCommon.marks(ids.size())
	var binds: Array = []
	for raw in ids:
		binds.append(str(raw))
	var clubs: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE stub = 0 AND competition_id IN (" + marks + ");",
			binds):
		clubs.append(str(row["id"]))
	if clubs.is_empty():
		return
	var club_marks := ConstraintCommon.marks(clubs.size())
	PLDatabase.execute("DELETE FROM club_finance WHERE club_id IN (" + club_marks + ");",
		clubs)
	PLDatabase.execute("DELETE FROM club_academy WHERE club_id IN (" + club_marks + ");",
		clubs)
	PLDatabase.execute("DELETE FROM club_seat WHERE club_id IN (" + club_marks + ");", clubs)
	PLDatabase.execute("DELETE FROM player_registration WHERE club_id IN (" + club_marks
		+ ");", clubs)
	PLDatabase.execute(
		"DELETE FROM player_development_history WHERE player_id IN "
		+ "(SELECT id FROM player WHERE club_id IN (" + club_marks + "));", clubs)
	PLDatabase.execute(
		"DELETE FROM player_development WHERE player_id IN "
		+ "(SELECT id FROM player WHERE club_id IN (" + club_marks + "));", clubs)
	PLDatabase.execute("UPDATE player SET squad = '' WHERE club_id IN (" + club_marks + ");",
		clubs)
	PLDatabase.execute("UPDATE club SET formation = '' WHERE id IN (" + club_marks + ");",
		clubs)
	PLRepository.shared().invalidate()
	season.save.reload()


func world(name: String):
	if not world_ready:
		return null
	TestScratch.save_dir = world_dir
	PLDatabase.cache_dir = world_cache
	var season = TestSeasonMint.restore(world_dir, name, WORLD)
	if season != null:
		opened.append(season)
	return season


func close_world(season) -> void:
	if season == null:
		return
	opened.erase(season)
	season.close()


func restore(name: String):
	TestScratch.save_dir = save_dir
	PLDatabase.cache_dir = cache_dir
	var season = TestSeasonMint.restore(save_dir, name, BASE)
	if season != null:
		opened.append(season)
	return season


func mark_fast(season, ids: Array) -> void:
	for raw in ids:
		PLDatabase.execute(
			"UPDATE save_competition SET detail = 'fast' WHERE competition_id = ?;",
			[str(raw)])
	season.save.reload()
	season.rules_by = season.save.rules_by
	season.rules = season.save.rules
	PLDatabase.execute(
		"INSERT INTO save_meta (key, value) VALUES ('fast_roster_gen', '1') "
		+ "ON CONFLICT(key) DO UPDATE SET value = CAST(CAST(value AS INTEGER) + 1 AS TEXT);")


func next_date(season, cid: String, after: String = "") -> String:
	var best := ""
	for fx in season.record.fixtures.all():
		if str(fx.get("competition_id", "")) != cid:
			continue
		if str(fx.get("status", "")) == "played":
			continue
		var date := str(fx.get("kickoff", ""))
		if after != "" and date < after:
			continue
		if best == "" or date < best:
			best = date
	return best


func add_days(date: String, days: int) -> String:
	return FixtureCalendar.add_days(date, days)


func set_date(season, date: String) -> void:
	season.save.set_date(date)
	season.save.set_matchday(season.matchday_of(date))


func play_day(season, date: String, budget: int = -1) -> Dictionary:
	set_date(season, date)
	LeagueSeasonSim.fast_budget_usec = budget if budget >= 0 else -1
	var job: LeagueBusyJob = LeagueSeasonAdvance.begin(season)
	var result: Dictionary = job.run_to_end()
	LeagueSeasonSim.fast_budget_usec = LeagueBusyJob.BUDGET_USEC
	return result


func sync_advance(season, date: String) -> Dictionary:
	set_date(season, date)
	return season.advance()


func advance_to(season, target: String, budget: int = -1) -> Dictionary:
	LeagueSeasonSim.fast_budget_usec = budget if budget >= 0 else -1
	var job: LeagueBusyJob = LeagueSeasonAdvance.to_date(season, target)
	var result: Dictionary = job.run_to_end()
	LeagueSeasonSim.fast_budget_usec = LeagueBusyJob.BUDGET_USEC
	return result


func count(sql: String, binds: Array = []) -> int:
	return int(PLDatabase.row(sql, binds).get("n", 0))


func rows(sql: String, binds: Array = []) -> Array:
	return PLDatabase.rows(sql, binds)


func execute(sql: String, binds: Array = []) -> bool:
	return PLDatabase.execute(sql, binds)


func create_season(name: String, comps: Array, seed: int):
	TestScratch.save_dir = save_dir
	PLDatabase.cache_dir = cache_dir
	var made = TestWorldCache.open(name, "generated", "", seed, comps)
	if made != null:
		opened.append(made)
	return made


func set_market_assert(value: bool) -> void:
	MarketConstraints.assert_on_breach = value


func scan_world() -> Dictionary:
	return MarketConstraints.scan("world")


func schema_info(season) -> Dictionary:
	var save = season.save
	var detail := PLDatabase.row(
		"SELECT dflt_value FROM pragma_table_info('save_competition') WHERE name = 'detail';")
	var pending := PLDatabase.row(
		"SELECT dflt_value FROM pragma_table_info('save_competition') "
		+ "WHERE name = 'pending_detail';")
	return {
		"db_version": str(save.meta.get("db_version", "")),
		"detail_pl": save.detail_of("PL"), "detail_ch": save.detail_of("CH"),
		"pending_pl": save.pending_detail_of("PL"),
		"full_ids": save.full_competition_ids(), "fast_ids": save.fast_competition_ids(),
		"all_ids": save.competition_ids(),
		"is_full_pl": save.is_full("PL"), "is_fast_ch": save.is_fast("CH"),
		"detail_default": str(detail.get("dflt_value", "")),
		"pending_default": str(pending.get("dflt_value", "")),
		"columns": LeagueSaveSchema.columns("save_competition"),
	}


func set_pending(season, cid: String, value: String) -> String:
	PLDatabase.execute(
		"UPDATE save_competition SET pending_detail = ? WHERE competition_id = ?;",
		[value, cid])
	season.save.reload()
	return season.save.pending_detail_of(cid)


func migrate_v28(season):
	PLDatabase.execute("ALTER TABLE save_competition DROP COLUMN detail;")
	PLDatabase.execute("ALTER TABLE save_competition DROP COLUMN pending_detail;")
	season.save.put_meta("db_version", "28")
	var slug: String = str(season.save.slug)
	season.close()
	var reopened = LeagueSeason.open(slug)
	if reopened != null:
		opened.append(reopened)
	return reopened


func fixtures_on(season, cid: String, date: String) -> Array:
	var out: Array = []
	if season == null or date == "":
		return out
	for fx in season.record.fixtures.on(date):
		if cid == "" or str(fx.get("competition_id", "")) == cid:
			out.append(fx)
	return out


func fixture_row(season, fixture_id: String) -> Dictionary:
	return season.record.fixtures.one(fixture_id)


func effects(fixture_id: String) -> Dictionary:
	return {
		"events": count("SELECT COUNT(*) AS n FROM match_event WHERE fixture_id = ?;",
			[fixture_id]),
		"highlights": count(
			"SELECT COUNT(*) AS n FROM goal_highlight WHERE fixture_id = ?;", [fixture_id]),
		"forms": count("SELECT COUNT(*) AS n FROM player_form WHERE fixture_id = ?;",
			[fixture_id]),
	}


func condition_count() -> int:
	return count("SELECT COUNT(*) AS n FROM player_condition;")


func set_watch(season, fixture_id: String, watch: bool) -> bool:
	return season.set_watch(fixture_id, watch)


func watch_flag(season, fixture_id: String) -> int:
	return int(season.record.fixtures.one(fixture_id).get("watched", -1))


func set_interest(season, club_id: String, follow: bool) -> bool:
	return season.set_interest(club_id, follow)


func clear_club_watch(season, club_id: String) -> bool:
	return LeagueInterest.set_club_watch(season.save, club_id, false)


func table_mismatches(cid: String) -> Array:
	var out: Array = []
	var expected := {}
	for fx in PLDatabase.rows(
			"SELECT home_club_id, away_club_id, home_goals, away_goals FROM league_fixture "
			+ "WHERE competition_id = ? AND status = 'played' AND stage = '';", [cid]):
		var home := str(fx["home_club_id"])
		var away := str(fx["away_club_id"])
		var hg := int(fx["home_goals"])
		var ag := int(fx["away_goals"])
		_apply_result(expected, home, hg, ag)
		_apply_result(expected, away, ag, hg)
	for row in PLDatabase.rows(
			"SELECT club_id, played, won, drawn, lost, gf, ga, points FROM league_table "
			+ "WHERE competition_id = ?;", [cid]):
		var club := str(row["club_id"])
		var want: Dictionary = expected.get(club, {"played": 0, "won": 0, "drawn": 0,
			"lost": 0, "gf": 0, "ga": 0, "points": 0})
		for field in want.keys():
			if int(row.get(field, -1)) != int(want[field]):
				out.append("%s %s %s drifted from the played fixtures"
					% [cid, club, field])
	return out


func _apply_result(expected: Dictionary, club: String, gf: int, ga: int) -> void:
	if not expected.has(club):
		expected[club] = {"played": 0, "won": 0, "drawn": 0, "lost": 0, "gf": 0, "ga": 0,
			"points": 0}
	var line: Dictionary = expected[club]
	line["played"] = int(line["played"]) + 1
	line["gf"] = int(line["gf"]) + gf
	line["ga"] = int(line["ga"]) + ga
	if gf > ga:
		line["won"] = int(line["won"]) + 1
		line["points"] = int(line["points"]) + 3
	elif gf == ga:
		line["drawn"] = int(line["drawn"]) + 1
		line["points"] = int(line["points"]) + 1
	else:
		line["lost"] = int(line["lost"]) + 1


func stat_mismatches(cid: String) -> Array:
	var out: Array = []
	var goals := int(PLDatabase.row(
		"SELECT COALESCE(SUM(home_goals + away_goals), 0) AS n FROM league_fixture "
		+ "WHERE competition_id = ? AND status = 'played';", [cid]).get("n", 0))
	var stat := PLDatabase.row(
		"SELECT COALESCE(SUM(goals), 0) AS goals, COALESCE(SUM(summary_goals), 0) AS summary, "
		+ "COALESCE(SUM(yellow), 0) AS yellow, COALESCE(SUM(red), 0) AS red "
		+ "FROM league_player_stat WHERE competition_id = ?;", [cid])
	if int(stat.get("goals", 0)) != goals:
		out.append("%s player goals drifted" % cid)
	if int(stat.get("summary", 0)) != goals:
		out.append("%s summary goals drifted" % cid)
	if int(stat.get("yellow", 0)) != 0:
		out.append("%s fast stats wrote cards" % cid)
	if int(stat.get("red", 0)) != 0:
		out.append("%s fast stats wrote red cards" % cid)
	return out


func dump(season) -> Dictionary:
	season.save.ensure_open()
	return {
		"fixtures": JSON.stringify(PLDatabase.rows(
			"SELECT id, home_goals, away_goals, status, summary_only, pens_home, pens_away "
			+ "FROM league_fixture ORDER BY id;")),
		"tables": JSON.stringify(PLDatabase.rows(
			"SELECT club_id, competition_id, played, won, drawn, lost, gf, ga, points "
			+ "FROM league_table ORDER BY club_id, competition_id;")),
		"stats": JSON.stringify(PLDatabase.rows(
			"SELECT player_id, competition_id, club_id, apps, goals, assists, summary_goals "
			+ "FROM league_player_stat ORDER BY player_id, competition_id, club_id;")),
	}


func cache_lifecycle(season) -> Dictionary:
	var save = season.save
	var first = LeagueSeasonSim.fast_cache_acquire(save)
	var again = LeagueSeasonSim.fast_cache_acquire(save)
	var before := false
	if first != null:
		before = bool(first.loaded())
		first.step_load(save, -1)
	var loaded_after := bool(first.loaded()) if first != null else false
	var ready_again = LeagueSeasonSim.fast_cache_acquire(save)
	PLDatabase.execute(
		"INSERT INTO save_meta (key, value) VALUES ('fast_roster_gen', '1') "
		+ "ON CONFLICT(key) DO UPDATE SET value = CAST(CAST(value AS INTEGER) + 1 AS TEXT);")
	var changed = LeagueSeasonSim.fast_cache_acquire(save)
	LeagueSeasonSim.fast_cache_invalidate(save.path)
	LeagueSeasonSim.fast_cache_invalidate("missing_path")
	var fresh = LeagueSeasonSim.fast_cache_acquire(save)
	LeagueSeasonSim.fast_cache_invalidate("")
	var fresh2 = LeagueSeasonSim.fast_cache_acquire(save)
	LeagueSeasonSim.fast_cache_reset()
	var nothing = LeagueSeasonSim.fast_cache_acquire(null)
	return {"first": first != null, "same": first == again,
		"before_loaded": before, "loaded": loaded_after,
		"ready_again": ready_again == first, "changed": changed != null and changed != first,
		"fresh": fresh != null and fresh2 != null, "null": nothing == null}


func fast_guards(season) -> Dictionary:
	return {
		"null_begin": LeagueSeasonSim.fast_day_begin(null, []).is_empty(),
		"empty_begin": LeagueSeasonSim.fast_day_begin(season, []).is_empty(),
		"step_empty": bool(LeagueSeasonSim.fast_day_step({})),
		"settle_empty": LeagueSeasonSim.fast_day_settle_all(null, []).is_empty(),
		"needs_finals": bool(LeagueSeasonSim.fast_day_needs_split(season, "ALM")),
		"needs_split": bool(LeagueSeasonSim.fast_day_needs_split(season, "PL")),
	}


func stage_tie(season) -> Dictionary:
	mark_fast(season, ["PL"])
	var clubs: Array = PLDatabase.rows(
		"SELECT id FROM club WHERE competition_id = 'PL' AND stub = 0 ORDER BY id LIMIT 2;")
	var home := str((clubs[0] as Dictionary)["id"])
	var away := str((clubs[1] as Dictionary)["id"])
	var fid := "PL-FINALS_GF-00-1"
	var kickoff := str(season.save.current_date())
	var index := int(season.save.season_index())
	PLDatabase.execute(
		"INSERT OR REPLACE INTO cup_round (competition_id, round_id, position, status, "
		+ "season_index) VALUES ('PL', 'FINALS_GF', 900, 'open', ?);", [index])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO cup_tie (competition_id, round_id, tie_index, home_club_id, "
		+ "away_club_id, winner_club_id, home_goals, away_goals, pens_home, pens_away, "
		+ "extra_time, season_index) VALUES ('PL', 'FINALS_GF', 0, ?, ?, '', 0, 0, -1, -1, "
		+ "0, ?);", [home, away, index])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_fixture (id, competition_id, matchday, kickoff, "
		+ "kickoff_time, home_club_id, away_club_id, status, stage, leg, season_index) "
		+ "VALUES (?, 'PL', 900, ?, '15:00', ?, ?, 'pending', 'FINALS_GF', 1, ?);",
		[fid, kickoff, home, away, index])
	var fx := {"id": fid, "competition_id": "PL", "matchday": 900, "kickoff": kickoff,
		"kickoff_time": "15:00", "stage": "FINALS_GF", "leg": 1, "home_club_id": home,
		"away_club_id": away, "status": "pending"}
	var reports: Array = LeagueSeasonSim.fast_day_settle_all(season, [fx])
	var tie := PLDatabase.row(
		"SELECT * FROM cup_tie WHERE competition_id = 'PL' AND round_id = 'FINALS_GF' "
		+ "AND tie_index = 0;")
	var row := PLDatabase.row(
		"SELECT status, summary_only FROM league_fixture WHERE id = ?;", [fid])
	return {"reports": reports.size(), "winner": str(tie.get("winner_club_id", "")),
		"status": str(row.get("status", "")), "summary": int(row.get("summary_only", -1))}


func scoping(season) -> Dictionary:
	var save = season.save
	var job: Array = []
	for row in JobBootstrap.active_clubs(save):
		job.append(str(row.get("competition_id", "")))
	var lists: Array = []
	for entry in MarketListsSubmitAll.submit_all_state("2026-07-01")["rows"]:
		lists.append(str(entry[1]))
	var lineup: Array = []
	for club_id in LineupSelection.begin_state()["ids"]:
		lineup.append(PLRepository.competition_of(str(club_id)))
	var dev: Array = []
	for row in DevelopmentTick._players(save):
		var club_id := str(row.get("club_id", ""))
		if club_id != "":
			dev.append(PLRepository.competition_of(club_id))
	var openings: Array = []
	for raw in FriendliesWindows.opening_leagues(save):
		openings.append(str(raw))
	return {"job": job, "lists": lists, "lineup": lineup, "dev": dev,
		"openings": openings}


func activation(season) -> Dictionary:
	var save = season.save
	save.put_meta("cups", "on")
	save.put_meta("uefa", "on")
	save.put_meta("conmebol", "on")
	save.put_meta("afc", "on")
	save.reload()
	return _activation_of(save)


func synthetic_activation(ids: Array) -> Dictionary:
	var save := LeagueSave.new()
	save.actives = ids
	save.meta = {"cups": "on", "uefa": "on", "conmebol": "on", "afc": "on"}
	return _activation_of(save)


func _activation_of(save) -> Dictionary:
	return {
		"cups": LeagueCupActive.ids(save),
		"league_cups": LeagueCup.active_ids(save),
		"uefa": LeagueUefa.active_ids(save),
		"conmebol": LeagueConmebol.active_ids(save),
		"afc": LeagueAfc.active_ids(save),
	}


func setup_ctx(save, floors: Dictionary = {"England": "CH"}) -> Dictionary:
	var full: Array = []
	var details := {}
	for raw in save.actives:
		var cid := str(raw)
		var detail := CompetitionDetail.detail_of(save, cid)
		details[cid] = detail
		if detail == CompetitionDetail.DETAIL_FULL:
			full.append(cid)
	var cups := {}
	var customs: Array = []
	for raw in LeagueCup.active_ids(save):
		var cid := str(raw)
		cups[cid] = CompetitionDetail.detail_of(save, cid)
		if CustomCompetitionSchema.custom_id(cid) != "":
			customs.append(cid)
	var continental := {}
	for raw in LeagueContinental.active_ids(save):
		var cid := str(raw)
		continental[cid] = CompetitionDetail.detail_of(save, cid)
	var toggles := {}
	for raw in LeagueRegions.regions():
		var record: Dictionary = raw
		var continental_record: Dictionary = record.get("continental", {})
		var confederation := str(continental_record.get("id", ""))
		if confederation == "":
			continue
		var key := str(CompetitionDetail.TOGGLE.get(confederation, ""))
		toggles[str(record.get("id", ""))] = str(save.meta.get(key, "off")) == "on"
	var off: Array = []
	for part in str(save.meta.get("cups_off", "")).split(",", false):
		off.append(str(part))
	return {
		"world": save.is_world(), "floors": floors,
		"competitions": save.actives.duplicate(), "cups": [], "full": full,
		"details": details, "cup_details": cups, "custom_cups": customs,
		"cups_on": str(save.meta.get("cups", "off")) == "on", "cups_off": off,
		"continental_details": continental, "toggles": toggles,
	}


func club_ids_of(competition_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE stub = 0 AND competition_id = ? ORDER BY id;",
			[competition_id]):
		out.append(str(row["id"]))
	return out


func standings_ids(season, competition_id: String) -> Array:
	var out: Array = []
	for row in season.record.standings.table(competition_id):
		out.append(str((row as Dictionary)["club_id"]))
	return out


func rollover(season) -> Dictionary:
	var hemisphere := SeasonCycleState.finished_cycle(season)
	if hemisphere == "":
		return {"ok": false, "reason": "season_open"}
	var played := SeasonHemisphereRollover.index_of(season.save, hemisphere)
	var plan := {
		"hemisphere": hemisphere,
		"competitions": SeasonCycleState.competitions(season, hemisphere),
		"played_index": played, "index": played + 1,
		"played_label": SeasonHemisphereRollover.label_of(season.save, hemisphere),
		"from_date": str(season.save.current_date()),
	}
	return SeasonRolloverRun.new(season, plan).run()


func first_player_of(club_id: String) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? ORDER BY id LIMIT 1;",
		[club_id]).get("id", ""))


func club_competition(club_id: String) -> String:
	return str(PLDatabase.row("SELECT competition_id FROM club WHERE id = ?;",
		[club_id]).get("competition_id", ""))


func finance_row(club_id: String) -> Dictionary:
	return PLDatabase.row(
		"SELECT cash, revenue_base, wage_budget, updated_on FROM club_finance "
		+ "WHERE club_id = ?;", [club_id])


func academy_rows(club_id: String) -> int:
	return count("SELECT COUNT(*) AS n FROM club_academy WHERE club_id = ?;", [club_id])


func job_seats(club_id: String) -> int:
	return count("SELECT COUNT(*) AS n FROM club_seat WHERE club_id = ?;", [club_id])


func development_rows(club_id: String) -> int:
	return count(
		"SELECT COUNT(*) AS n FROM player_development d JOIN player p ON p.id = d.player_id "
		+ "WHERE p.club_id = ?;", [club_id])


func registration_rows(club_id: String, competition_id: String) -> int:
	return count(
		"SELECT COUNT(*) AS n FROM player_registration WHERE club_id = ? "
		+ "AND competition_id = ?;", [club_id, competition_id])


func club_formation(club_id: String) -> String:
	return str(PLDatabase.row("SELECT formation FROM club WHERE id = ?;",
		[club_id]).get("formation", ""))


func starters(club_id: String) -> int:
	return count(
		"SELECT COUNT(*) AS n FROM player WHERE club_id = ? AND squad = 'starters';",
		[club_id])


func senior_counts(club_id: String) -> Dictionary:
	return PLDatabase.row(
		"SELECT COUNT(*) AS total, "
		+ "COALESCE(SUM(CASE WHEN role = 'GK' THEN 1 ELSE 0 END), 0) AS gk "
		+ "FROM player WHERE club_id = ? AND roster = 'senior';", [club_id])


func thin_club(club_id: String, keep_senior: int, keep_gk: int) -> Array:
	var rows := PLDatabase.rows(
		"SELECT id, role FROM player WHERE club_id = ? AND roster = 'senior' ORDER BY id;",
		[club_id])
	var keep := {}
	var gk_kept := 0
	var outfield_kept := 0
	for raw in rows:
		var row: Dictionary = raw
		var id := str(row["id"])
		if str(row.get("role", "")) == "GK":
			if gk_kept < keep_gk:
				keep[id] = true
				gk_kept += 1
		elif outfield_kept < keep_senior - keep_gk:
			keep[id] = true
			outfield_kept += 1
	var gone: Array = []
	for raw in rows:
		var id := str((raw as Dictionary)["id"])
		if not keep.has(id):
			gone.append(id)
	if gone.is_empty():
		return gone
	var marks := ConstraintCommon.marks(gone.size())
	var binds: Array = []
	for id in gone:
		binds.append(str(id))
	for table in ["player", "player_contract", "player_development",
			"player_development_history", "player_registration", "player_form",
			"player_condition", "league_player_stat"]:
		var column := "player_id"
		if table == "player":
			column = "id"
		PLDatabase.execute("DELETE FROM %s WHERE %s IN (%s);" % [table, column, marks], binds)
	PLRepository.shared().invalidate()
	return gone


func finish_competition(season, competition_id: String) -> void:
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for row in PLDatabase.rows(
			"SELECT id, home_club_id, away_club_id FROM league_fixture "
			+ "WHERE status <> 'played' AND competition_id = ?;", [competition_id]):
		var home := str(row["home_club_id"])
		var away := str(row["away_club_id"])
		PLDatabase.execute(
			"UPDATE league_fixture SET status = 'played', home_goals = ?, away_goals = ? "
			+ "WHERE id = ?;", [3 if home < away else 1, 1 if home < away else 3,
				str(row["id"])])
	PLDatabase.transaction("COMMIT;")
	season.record.standings.recompute()


func new_players(club_id: String, season_index: int) -> Array:
	return PLDatabase.rows(
		"SELECT id, name, role, ovr, number, age, date_of_birth, subs, extras, height, "
		+ "nationality, squad, roster, homegrown_club_id FROM player "
		+ "WHERE club_id = ? AND id LIKE ? ORDER BY id;",
		[club_id, "R%d-%%" % season_index])


func active_contract(player_id: String) -> Dictionary:
	return PLDatabase.row(
		"SELECT * FROM player_contract WHERE player_id = ? AND status = 'active';",
		[player_id])


func rollover_fast(season, cycle: String) -> Dictionary:
	return SeasonFastRollover.run(season, cycle)


func apply_replenish(season, season_index: int, date: String, competitions: Array) -> Dictionary:
	return FastSquadReplenish.apply(season.save, season_index, date, competitions)


func apply_develop(season, played_index: int, date: String, competitions: Array,
		cycle: String = "", scoped: bool = false) -> Dictionary:
	return FastDevelopment.apply(season.save, played_index, date, competitions, cycle, scoped)


func seed_development_row(player_id: String, seed: int, ceiling_cap: String = "") -> Dictionary:
	var player := player_row(player_id)
	var subs := subs_of(player)
	var role := str(player.get("role", ""))
	var ovr := int(player.get("ovr", 1))
	var exact := {}
	var ceiling := {}
	var floor_map := {}
	for key in subs.keys():
		var value := float(subs[key])
		exact[str(key)] = value
		ceiling[str(key)] = value if str(key) == ceiling_cap \
			else clampf(value + 12.0, value, 99.0)
		floor_map[str(key)] = clampf(0.55 * value, 20.0, 55.0)
	var peak := DevelopmentSeed.peak_age(player_id, role, seed)
	var curve := DevelopmentSeed.curve_seed(player_id, seed)
	PLDatabase.execute(
		"INSERT OR REPLACE INTO player_development (player_id, potential, peak_age, "
		+ "curve_seed, dob_fallback, base_ovr, sub_exact, sub_ceiling, sub_floor, "
		+ "last_tick_month) VALUES (?, ?, ?, ?, '', ?, ?, ?, ?, '2026-05');",
		[player_id, ovr + 12, peak, curve, ovr, JSON.stringify(exact), JSON.stringify(ceiling),
			JSON.stringify(floor_map)])
	return {"exact": exact, "ceiling": ceiling, "floor": floor_map}


func dev_row(player_id: String) -> Dictionary:
	return PLDatabase.row("SELECT * FROM player_development WHERE player_id = ?;", [player_id])


func player_row(player_id: String) -> Dictionary:
	return PLDatabase.row("SELECT * FROM player WHERE id = ?;", [player_id])


func pick_player(club_id: String, min_age: int, max_age: int) -> String:
	return str(PLDatabase.row(
		"SELECT p.id FROM player p WHERE p.club_id = ? AND p.age >= ? AND p.age <= ? "
		+ "AND p.role <> 'GK'" + PlayerRoster.senior() + " ORDER BY p.age, p.id LIMIT 1;",
		[club_id, min_age, max_age]).get("id", ""))


func pick_veteran(club_id: String, seed: int) -> String:
	for raw in PLDatabase.rows(
			"SELECT p.id, p.role, p.age FROM player p WHERE p.club_id = ? AND p.age >= 30 "
			+ "AND p.age < 35" + PlayerRoster.senior() + " ORDER BY p.age DESC, p.id;",
			[club_id]):
		var row: Dictionary = raw
		var peak := DevelopmentSeed.peak_age(str(row["id"]), str(row["role"]), seed)
		if float(int(row["age"])) > peak + 3.0:
			return str(row["id"])
	return ""


func development_count(club_id: String) -> int:
	return count(
		"SELECT COUNT(*) AS n FROM player_development d JOIN player p ON p.id = d.player_id "
		+ "WHERE p.club_id = ?;", [club_id])


func squad_snapshot(club_id: String) -> String:
	return JSON.stringify(PLDatabase.rows(
		"SELECT id, ovr, pac, sho, pas, dri, def, phy, gk_div, gk_han, gk_kic, gk_ref, "
		+ "gk_spd, subs, extras FROM player WHERE club_id = ? ORDER BY id;", [club_id]))


func insert_free_agent(id: String, age: int, date: String) -> void:
	var born := "%04d-01-01" % (int(date.left(4)) - age)
	var subs: Dictionary = FCRatings.synthesize(70.0, "ST", 0)
	PLDatabase.execute(
		"INSERT INTO player (id, club_id, name, number, role, pos, ovr, pac, sho, pas, dri, "
		+ "def, phy, height, gk_div, gk_han, gk_kic, gk_ref, gk_spd, squad, ord, age, "
		+ "nationality, date_of_birth, subs, extras, roster) VALUES "
		+ "(?, '', 'Free Agent', 0, 'ST', 'ST', 70, 70, 70, 70, 70, 70, 70, 180, 0, 0, 0, 0, "
		+ "0, 'sub', 0, ?, 'England', ?, ?, '{}', 'senior');",
		[id, age, born, JSON.stringify(subs)])
	PLRepository.shared().invalidate()


func dev_guard(season, cycle: String) -> String:
	return str(season.save.meta.get("fast_dev_season_%s" % (cycle if cycle != "" \
		else "single"), ""))


func _int(value: Variant, fallback: int = 0) -> int:
	return fallback if value == null else int(value)


func card_matches(player: Dictionary) -> bool:
	var extras: Dictionary = JSON.parse_string(str(player.get("extras", "{}")))
	var intl := int(extras.get("international_reputation", 1))
	var subs: Dictionary = JSON.parse_string(str(player.get("subs", "{}")))
	var card := FCRatings.card(subs, str(player.get("role", "")), intl)
	var face: Dictionary = card["face"]
	var gk: Dictionary = card["gk"]
	return int(card["ovr"]) == _int(player.get("ovr", -1), -1) \
		and int(face.get("pace", -1)) == _int(player.get("pac", -2), -2) \
		and int(face.get("shooting", -1)) == _int(player.get("sho", -2), -2) \
		and int(face.get("passing", -1)) == _int(player.get("pas", -2), -2) \
		and int(face.get("dribbling", -1)) == _int(player.get("dri", -2), -2) \
		and int(face.get("defending", -1)) == _int(player.get("def", -2), -2) \
		and int(face.get("physic", -1)) == _int(player.get("phy", -2), -2) \
		and int(gk.get("div", -1)) == _int(player.get("gk_div", 0), 0) \
		and int(gk.get("han", -1)) == _int(player.get("gk_han", 0), 0) \
		and int(gk.get("kic", -1)) == _int(player.get("gk_kic", 0), 0) \
		and int(gk.get("ref", -1)) == _int(player.get("gk_ref", 0), 0) \
		and int(gk.get("spd", -1)) == _int(player.get("gk_spd", 0), 0)


func subs_of(player: Dictionary) -> Dictionary:
	var parsed: Variant = JSON.parse_string(str(player.get("subs", "{}")))
	return parsed if parsed is Dictionary else {}


func card_ovr(subs: Dictionary, role: String) -> int:
	return int(FCRatings.card(subs, role, 1)["ovr"])


func south_america_cycle() -> String:
	return SeasonHemisphere.SOUTH_AMERICA


func cycle_trace_key(_season, cycle: String) -> String:
	return SeasonHemisphere.trace_key(cycle)
