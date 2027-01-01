extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_cups_455")
var CACHE_DIR := TestScratch.dir("cache_test_cups_455")
const SEED := 4242
const PRISTINE := "_pristine.sqlite"
const SNAP_BARE := "_bare_cups.sqlite"
const SNAP_WON := "_won_cups.sqlite"

var season = null
var seasons: Array = []
var shared_slug := ""

func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	TestScratch.clear(SAVE_DIR)
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	season = TestCupMint.create("Cup Season", "generated", "fixture_days", SEED, ["PL"], true)
	shared_slug = season.save.slug
	TestSeasonMint.snapshot(season, SAVE_DIR, PRISTINE)
	TestSeasonMint.snapshot(season, SAVE_DIR, SNAP_BARE)
	_settle_first_rounds()
	TestSeasonMint.snapshot(season, SAVE_DIR, SNAP_WON)

func after_all() -> void:
	for other in seasons:
		other.close()
	seasons.clear()
	if season != null:
		season.close()
	TestScratch.clear(SAVE_DIR)
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()

func _settle_first_rounds() -> void:
	var guard := 0
	while LeagueCupState.winner("CS") == "" and guard < 40:
		season.advance()
		guard += 1
	var rows := PLDatabase.rows(
		"SELECT * FROM league_fixture WHERE competition_id = 'FAC' AND stage = 'R1' "
		+ "AND status = 'pending' ORDER BY id;")
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for fx in rows:
		LeagueSeasonSim.fixture(season, fx)
	PLDatabase.transaction("COMMIT;")
	PLDatabase.invalidate_caches()

func _restore(snap: String, name: String):
	var other := TestSeasonMint.restore(SAVE_DIR, name, snap, season)
	assert_not_null(other, "%s was not restored" % name)
	seasons.append(other)
	season = other
	return other

func _back_to_pristine() -> void:
	PLDatabase.reset()
	season = TestSeasonMint.restore(SAVE_DIR, shared_slug, PRISTINE, season)
	assert_not_null(season, "the shared cup season did not return to pristine: %s %s"
		% [LeagueSaveErrors.last, PLDatabase.current_path()])

func test_the_cups_start_beside_the_league() -> void:
	assert_not_null(season, "the season was not created")
	assert_eq(LeagueCup.active_ids(season.save), ["FAC", "EFLC", "CS"],
		"a Premier League save does not run England's cups")
	for cid in ["FAC", "EFLC", "CS"]:
		assert_true(LeagueCup.has_round(str(cid), "R1" if cid == "FAC" else ("PR" if cid == "EFLC" else "F")),
			"%s did not draw its first round" % cid)
	var r1 := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM cup_tie WHERE competition_id = 'FAC' AND round_id = 'R1';")
	assert_eq(int(r1["n"]), 40, "the FA Cup first round is not forty ties")
	var fixtures := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id = 'FAC' AND stage = 'R1';")
	assert_eq(int(fixtures["n"]), 40, "the FA Cup first round did not install its fixtures")
	var shield := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM cup_tie WHERE competition_id = 'CS';")
	assert_eq(int(shield["n"]), 1, "the Community Shield is not one match")
	var names := LeagueCupState.bracket("CS")
	assert_eq(names.size(), 1, "the Shield bracket is not one round")
	var tie: Dictionary = (names[0]["ties"] as Array)[0]
	assert_true(str(tie["home"]) != "" and str(tie["away"]) != "", "the Shield has no pairing")

func test_a_regional_round_pairs_every_club() -> void:
	var row := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM cup_tie WHERE competition_id = 'EFLC' AND round_id = 'PR';")
	assert_eq(int(row["n"]), 2, "the regional preliminary round dropped a club")
	var clubs := PLDatabase.row(
		"SELECT COUNT(DISTINCT club_id) AS n FROM (SELECT home_club_id AS club_id "
		+ "FROM cup_tie WHERE competition_id = 'EFLC' AND round_id = 'PR' UNION "
		+ "SELECT away_club_id FROM cup_tie WHERE competition_id = 'EFLC' AND round_id = 'PR');")
	assert_eq(int(clubs["n"]), 4, "the regional sections did not pair four clubs")


func test_the_fa_cup_early_rounds_keep_draw_order_not_the_lower_tier() -> void:
	var rule := LeagueCup.round_rule("FAC", "R1")
	assert_eq(str(rule.get("host", "")), "draw", "the FA Cup first round is not first-drawn home")
	var ties := PLDatabase.rows(
		"SELECT * FROM cup_tie WHERE competition_id = 'FAC' AND round_id = 'R1' "
		+ "ORDER BY tie_index;")
	assert_gte(ties.size(), 1, "the FA Cup first round drew no ties")
	var checked := 0
	for tie in ties:
		var home := str(tie["home_club_id"])
		var away := str(tie["away_club_id"])
		if LeagueCup.tier_of(home) == LeagueCup.tier_of(away):
			continue
		checked += 1
		assert_eq(str(LeagueCup.host_order("FAC", "R1", home, away)[0]), home,
			"an FA Cup first-round tie swapped the lower tier to host")
	assert_gte(checked, 1, "no FA Cup first-round tie met clubs from different tiers")
	assert_eq(LeagueCup.host_order("CI", "R1", "ENG-MUN1", "ITA-CTA1"),
		["ITA-CTA1", "ENG-MUN1"],
		"the Coppa Italia first round stopped hosting the lower tier")


func test_a_neutral_round_names_its_venue_and_drops_the_home_edge() -> void:
	var rule := LeagueCup.round_rule("CS", "F")
	assert_eq(str(rule.get("venue", "")), "Wembley Stadium",
		"the Community Shield round lost its neutral venue")
	var fx := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id = 'CS' AND stage = 'F' LIMIT 1;")
	assert_false(fx.is_empty(), "the Community Shield fixture is missing")
	assert_eq(MatchVenue.name_of(fx, str(fx["home_club_id"])), "Wembley Stadium",
		"the fixture did not resolve its neutral venue from the round")
	assert_true(MatchVenue.neutral(fx), "the fixture did not read as neutral")
	var mods := LeagueCupTie.neutral_modifiers("CS", "F")
	var home_lambda := PoissonModel.HOME_XG * float(mods.get("home", 1.0))
	var away_lambda := PoissonModel.AWAY_XG * float(mods.get("away", 1.0))
	assert_almost_eq(home_lambda, away_lambda, 0.0001,
		"a neutral tie still tilted its expected goals to the home side")
	assert_eq(LeagueCupTie.neutral_modifiers("FAC", "R1"), {},
		"a first-drawn-home round picked up a neutral modifier")

func test_the_regional_sections_are_balanced_both_ways() -> void:
	var north: Array = ["n1"]
	var south: Array = ["s1", "s2"]
	LeagueCupDraw._balance(north, south)
	assert_eq(north.size(), 2, "an odd north section did not take a southern club")
	assert_eq(south.size(), 1, "the southern section kept its extra club")
	var north2: Array = ["n1", "n2"]
	var south2: Array = ["s1"]
	LeagueCupDraw._balance(north2, south2)
	assert_eq(south2.size(), 2, "an odd south section did not take a northern club")
	assert_eq(north2.size(), 1, "the northern section kept its extra club")

func test_the_shared_helpers_dedupe_and_install_a_round() -> void:
	assert_eq(LeagueCupDraw.unique(["a", "a", "", "b"]), ["a", "b"],
		"the shared draw pool kept blanks or duplicates")
	var rule := {"date": "2026-09-01", "second_leg": "2026-09-08", "legs": 2}
	LeagueTieStore.install_round("TST", "R1", 1, [{"home": "a", "away": "b"}], rule, "cup")
	var legs := PLDatabase.rows(
		"SELECT * FROM league_fixture WHERE competition_id = 'TST' ORDER BY leg;")
	assert_eq(legs.size(), 2, "a two-leg round did not install both legs")
	assert_eq(str(legs[0]["id"]), "cup-TST-R1-00-1", "the first-leg id drifted")
	assert_eq(str(legs[1]["id"]), "cup-TST-R1-00-2", "the second-leg id drifted")
	assert_eq(str(legs[1]["home_club_id"]), "b", "the second leg did not swap home")
	var tie := PLDatabase.row(
		"SELECT * FROM cup_tie WHERE competition_id = 'TST' AND round_id = 'R1';")
	assert_eq(str(tie["home_club_id"]), "a", "the round did not keep its first tie")
	LeagueTieStore.install_round("TST", "R2", 2, [{"home": "a", "away": "b"}],
		{"date": "2026-09-01", "legs": 2}, "cup")
	var fallback := PLDatabase.row(
		"SELECT kickoff FROM league_fixture WHERE competition_id = 'TST' AND stage = 'R2' "
		+ "AND leg = 2;")
	assert_eq(str(fallback.get("kickoff", "")), "2026-09-08",
		"a missing second-leg date did not fall back a week")
	PLDatabase.execute("DELETE FROM league_fixture WHERE competition_id = 'TST';")
	PLDatabase.execute("DELETE FROM cup_tie WHERE competition_id = 'TST';")
	PLDatabase.execute("DELETE FROM cup_round WHERE competition_id = 'TST';")

func test_the_knockout_sampler_helpers_keep_their_seeded_offsets() -> void:
	var conditions := {"weather": "snow", "home": 1.0, "away": 1.0}
	assert_eq(LeagueTie.extra_time_goals(77, "ENG-MUN1", "ENG-MCI1", conditions),
		PoissonModel.extra_time_goals(77 + 4177, "ENG-MUN1", "ENG-MCI1", conditions, "snow"),
		"the knockout extra-time helper drifted from its seeded offset")
	assert_eq(LeagueTie.extra_time_goals(77, "ENG-MUN1", "ENG-MCI1", {}),
		PoissonModel.extra_time_goals(77 + 4177, "ENG-MUN1", "ENG-MCI1", {}, "clear"),
		"the knockout extra-time helper lost its clear-weather fallback")
	assert_eq(LeagueTie.shootout(77, "ENG-MUN1", "ENG-MCI1"),
		LeagueShootout.settle(77 + 7717, "ENG-MUN1", "ENG-MCI1"),
		"the knockout shootout helper drifted from its seeded offset")


func test_the_first_round_pairs_all_seventy_after_the_preliminary() -> void:
	_restore(String(SNAP_BARE), "Carabao Preliminary")
	var pr := PLDatabase.rows(
		"SELECT * FROM league_fixture WHERE competition_id = 'EFLC' AND stage = 'PR' ORDER BY id;")
	assert_eq(pr.size(), 2, "the Carabao preliminary round is not two ties")
	for fx in pr:
		LeagueSeasonSim.fixture(season, fx)
	var row := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM cup_tie WHERE competition_id = 'EFLC' AND round_id = 'R1';")
	assert_eq(int(row["n"]), 35, "the first round does not hold thirty-five ties")
	var clubs := PLDatabase.row(
		"SELECT COUNT(DISTINCT club_id) AS n FROM (SELECT home_club_id AS club_id "
		+ "FROM cup_tie WHERE competition_id = 'EFLC' AND round_id = 'R1' UNION "
		+ "SELECT away_club_id FROM cup_tie WHERE competition_id = 'EFLC' AND round_id = 'R1');")
	assert_eq(int(clubs["n"]), 70, "the first round did not pair seventy clubs")

func test_the_fa_cup_early_rounds_keep_the_first_club_drawn_home() -> void:
	var top := _club_in("PL")
	var low := _club_in("NL")
	assert_true(top != "" and low != "", "the seed lost a club in a known tier")
	for rid in ["R1", "R2", "R3", "R4", "R5", "QF"]:
		assert_eq(str(LeagueCup.round_rule("FAC", rid).get("host", "")), "draw",
			"FA Cup %s does not hand the tie to the first club drawn" % rid)
		assert_eq(LeagueCup.host_order("FAC", rid, top, low), [top, low],
			"FA Cup %s swapped a drawn tie for the lower club" % rid)
		assert_eq(LeagueCup.host_order("FAC", rid, low, top), [low, top],
			"FA Cup %s moved the first club drawn away" % rid)
	assert_eq(LeagueCup.host_order("EFLC", "R3", top, low), [low, top],
		"the Carabao third round stopped handing the tie to the lower club")


func _club_in(competition_id: String) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = ? AND stub = 0 ORDER BY id LIMIT 1;",
		[competition_id]).get("id", ""))

func test_the_draw_is_deterministic() -> void:
	var first := _fa_pairs(season)
	var other := TestCupMint.create("Cup Season Other", "generated", "fixture_days", SEED, ["PL"], true)
	assert_not_null(other, "the second season was not created")
	var second := _fa_pairs(other)
	other.close()
	season = TestCupMint.open(shared_slug)
	assert_not_null(season, "the shared cup season did not reopen")
	PLDatabase.invalidate_caches()
	assert_eq(second.size(), first.size(), "the same seed drew a different number of ties")
	for i in range(first.size()):
		assert_eq(str(second[i]), str(first[i]), "the same seed drew a different first-round tie")

func test_a_serie_a_save_runs_italys_cups() -> void:
	var italian := TestCupMint.create("Italian Cups", "generated", "fixture_days", SEED, ["SA"], true)
	assert_not_null(italian, "the Serie A cup season was not created")
	assert_eq(LeagueCup.active_ids(italian.save), ["CI", "SCI"],
		"a Serie A save does not run Italy's cups")
	assert_true(LeagueCup.has_round("CI", "PR"), "the Coppa did not draw its preliminary round")
	var pr := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM cup_tie WHERE competition_id = 'CI' AND round_id = 'PR';")
	assert_eq(int(pr["n"]), 4, "the Coppa preliminary round is not four ties")
	var sci := PLDatabase.row("SELECT COUNT(*) AS n FROM cup_tie WHERE competition_id = 'SCI';")
	assert_eq(int(sci["n"]), 1, "the Supercoppa is not one match")
	var seeds := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM competition_member WHERE competition_id = 'CI' "
		+ "AND role = 'R16';")
	assert_eq(int(seeds["n"]), 8, "the Coppa round of sixteen is not eight seeded clubs")
	italian.close()
	season = TestCupMint.open(shared_slug)
	assert_not_null(season, "the shared cup season did not reopen")
	PLDatabase.invalidate_caches()

func test_the_shield_settles_on_its_day() -> void:
	_restore(String(SNAP_BARE), "Cup Season Shield")
	var shield := _fixture("CS", "F", 1)
	assert_false(shield.is_empty(), "the Shield fixture is missing")
	var date := str(shield["kickoff"])
	var guard := 0
	while LeagueCupState.winner("CS") == "" and guard < 40:
		season.advance()
		guard += 1
	assert_true(LeagueCupState.winner("CS") != "", "the Shield never settled")
	var tie := PLDatabase.row("SELECT * FROM cup_tie WHERE competition_id = 'CS';")
	assert_true(str(tie["winner_club_id"]) != "", "the Shield tie kept no winner")
	assert_true(int(tie["pens_home"]) >= 0 or int(tie["extra_time"]) == 1
		or int(tie["home_goals"]) != int(tie["away_goals"]),
		"a level Shield was left without penalties")
	assert_true(date <= str(season.save.current_date()), "the Shield settled after its date")

func test_round_one_winners_make_round_two() -> void:
	_restore(String(SNAP_BARE), "Cup Season Round One")
	var rows := PLDatabase.rows(
		"SELECT * FROM league_fixture WHERE competition_id = 'FAC' AND stage = 'R1' ORDER BY id;")
	assert_eq(rows.size(), 40, "round one lost a tie")
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for fx in rows:
		LeagueSeasonSim.fixture(season, fx)
	PLDatabase.transaction("COMMIT;")
	var done := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM cup_tie WHERE competition_id = 'FAC' AND round_id = 'R1' "
		+ "AND winner_club_id <> '';")
	assert_eq(int(done["n"]), 40, "round one left a tie without a winner")
	assert_true(LeagueCup.has_round("FAC", "R2"), "round two was not drawn")
	var r2 := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM cup_tie WHERE competition_id = 'FAC' AND round_id = 'R2';")
	assert_eq(int(r2["n"]), 20, "round two is not twenty ties")
	var r3 := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM cup_tie WHERE competition_id = 'FAC' AND round_id = 'R3';")
	assert_eq(int(r3["n"]), 0, "round three was drawn before its entrants settled")

func test_a_two_legged_tie_settles_on_aggregate() -> void:
	_restore(String(SNAP_BARE), "Cup Season Copa")
	var legs := PLDatabase.rows(
		"SELECT * FROM league_fixture WHERE competition_id = 'CDR' AND stage = 'PR' "
		+ "ORDER BY id LIMIT 2;")
	if legs.is_empty():
		var pr := LeagueCupState.draw_round(season, "CDR", "PR",
			LeagueCup.entrants("CDR", "PR"))
		assert_true(pr, "the Copa preliminary round was not drawn")
		legs = PLDatabase.rows(
			"SELECT * FROM league_fixture WHERE competition_id = 'CDR' AND stage = 'PR' "
			+ "ORDER BY id LIMIT 2;")
	assert_eq(legs.size(), 2, "the Copa preliminary round is not two legs")
	for fx in legs:
		LeagueSeasonSim.fixture(season, fx)
	var tie := PLDatabase.row(
		"SELECT * FROM cup_tie WHERE competition_id = 'CDR' AND round_id = 'PR' ORDER BY tie_index LIMIT 1;")
	assert_true(str(tie["winner_club_id"]) != "", "the two-legged tie kept no winner")
	assert_eq(int(tie["home_goals"]) + int(tie["away_goals"]),
		_sum_legs(legs), "the tie's aggregate does not add up the two legs")

func test_cup_state_survives_a_reopen() -> void:
	_restore(String(SNAP_WON), "Cup Season Reopen")
	var rounds := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM cup_round WHERE competition_id = 'FAC';")
	var before := int(rounds["n"])
	var slug = season.save.slug
	season.close()
	season = TestCupMint.open(slug)
	assert_not_null(season, "the cup save did not reopen")
	var after := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM cup_round WHERE competition_id = 'FAC';")
	assert_eq(int(after["n"]), before, "the reopen lost a drawn round")
	assert_true(LeagueCupState.winner("CS") != "", "the reopen lost the Shield result")

func test_a_cup_fixture_takes_a_watch_flag() -> void:
	_back_to_pristine()
	var fx := _pending_cup_fixture()
	assert_false(fx.is_empty(), "no cup fixture is pending")
	assert_true(season.set_watch(str(fx["id"]), true), "a cup fixture refused a watch flag")
	var row := PLDatabase.row("SELECT watched FROM league_fixture WHERE id = ?;", [str(fx["id"])])
	assert_eq(int(row.get("watched", 0)), 1, "a cup fixture dropped its watch flag")
	assert_true(season.set_watch(str(fx["id"]), false), "a cup watch could not be cleared")


func test_a_watched_cup_tie_settles_through_the_engine() -> void:
	_back_to_pristine()
	var run := TestSeasonMint.restore(SAVE_DIR, "Watched Cup", PRISTINE)
	assert_not_null(run, "the watched-cup season could not be restored")
	PLDatabase.invalidate_caches()
	var fx := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id = 'CS' AND stage = 'F' "
		+ "AND status = 'pending' LIMIT 1;")
	assert_false(fx.is_empty(), "the Shield fixture is missing")
	var fixture_id := str(fx["id"])
	var before := PLDatabase.row(
		"SELECT SUM(played) AS n FROM league_table WHERE competition_id = 'PL';")
	assert_true(run.set_watch(fixture_id, true), "the cup watch was refused")
	var watch := run.start_watch(fixture_id)
	assert_eq(str(watch.get("fixture_id", "")), fixture_id, "the cup watch did not open")
	TestMatchEnvelope.finish_shootout(run, SEED + 11, str(watch["home"]),
		str(watch["away"]), 4, 3, 0)
	var stored := run.report(fixture_id)
	assert_true(bool(stored.get("played", false)), "the watched cup tie stayed unplayed")
	var stored_fx: Dictionary = stored.get("fixture", {})
	assert_eq(int(stored_fx.get("pens_home", -1)), 4, "the watched shootout did not reach the report")
	assert_eq(int(stored_fx.get("pens_away", -1)), 3, "the watched shootout did not reach the report")
	assert_true(LeagueCupState.winner("CS") != "", "the watched Shield kept no winner")
	var after := PLDatabase.row(
		"SELECT SUM(played) AS n FROM league_table WHERE competition_id = 'PL';")
	assert_eq(int(after["n"]), int(before["n"]), "a watched cup tie moved the league table")
	assert_true(LeagueCupTie.record_auto(run, {}, 0, 0).is_empty(),
		"an unknown cup fixture claimed a result")
	var rows := PLDatabase.rows(
		"SELECT * FROM league_fixture WHERE competition_id = 'FAC' AND stage = 'R1' "
		+ "AND status = 'pending' ORDER BY id LIMIT 2;")
	assert_gte(rows.size(), 2, "FA Cup first round lost its pending ties")
	var fa: Dictionary = rows[0]
	var flipped := fa.duplicate()
	flipped["home_club_id"] = str(fa["away_club_id"])
	flipped["away_club_id"] = str(fa["home_club_id"])
	var away_side := LeagueCupTie.record_auto(run, flipped, 2, 0)
	assert_true(str(away_side.get("winner", "")) != "",
		"an away-legged watch did not crown a winner")
	var level := LeagueCupTie.record_auto(run, rows[1], 0, 0)
	assert_true(bool(level.get("extra_time", false)) or int((level.get("pens", Vector2i(-1, -1)) as Vector2i).x) >= 0,
		"a level FA Cup watch skipped extra time and penalties")
	assert_true(str(level.get("winner", "")) != "", "a level FA Cup watch crowned no winner")
	var league_fx := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE stage = '' AND status = 'pending' "
		+ "ORDER BY kickoff, id LIMIT 1;")
	assert_false(league_fx.is_empty(), "no league fixture is pending")
	assert_true(run.set_watch(str(league_fx["id"]), true), "a league watch was refused")
	var league_watch := run.start_watch(str(league_fx["id"]))
	TestMatchEnvelope.finish_recorded(run, SEED + 13, str(league_watch["home"]),
		str(league_watch["away"]), 1, 0)
	assert_true(bool(run.report(str(league_fx["id"])).get("played", false)),
		"a watched league fixture stayed unplayed")
	run.close()
	season = TestCupMint.open(shared_slug)
	assert_not_null(season, "the shared cup season did not reopen")

func test_a_cup_result_leaves_the_league_ledger_alone() -> void:
	_back_to_pristine()
	var fx := _fixture("CS", "F", 1)
	assert_false(fx.is_empty(), "no cup fixture is pending")
	var table_sql := "SELECT SUM(played) AS n FROM league_table WHERE competition_id = 'PL';"
	var apps_sql := "SELECT SUM(apps) AS n FROM league_player_stat WHERE competition_id = 'PL';"
	var before := _sum_played(table_sql)
	var apps := _sum_played(apps_sql)
	LeagueSeasonSim.fixture(season, fx)
	assert_eq(_sum_played(table_sql), before, "a cup tie moved the league table")
	assert_eq(_sum_played(apps_sql), apps, "a cup tie wrote league player stats")

func test_the_hub_counts_a_played_cup_tie_on_the_ledger() -> void:
	_back_to_pristine()
	var state = season.state()
	var league_only = season.record.fixtures.played("PL") + season.record.fixtures.unplayed("PL")
	assert_gt(int(state["total"]), league_only, "the hub total left the cups out")
	assert_eq(int(state["played"]), season.record.fixtures.played(),
		"the hub played count is not the whole ledger")
	var fx := _fixture("CS", "F", 1)
	assert_false(fx.is_empty(), "no cup fixture is pending")
	LeagueSeasonSim.fixture(season, fx)
	var after = season.state()
	assert_eq(int(after["played"]), int(state["played"]) + 1,
		"a played cup tie did not move the hub count")
	assert_eq(int(after["total"]), int(state["total"]),
		"playing a cup tie changed the season total")

func test_the_continental_facade_reads_the_cup_round_spine() -> void:
	for cid in ["FAC", "UCL"]:
		var competition_id := str(cid)
		var rounds := LeagueCup.rounds(competition_id)
		assert_eq(LeagueUefa.rounds(competition_id), rounds,
			"%s continental rounds left the cup spine" % competition_id)
		var ids: Array = []
		for row in rounds:
			ids.append(str((row as Dictionary).get("id", "")))
		assert_eq(LeagueUefa.round_ids(competition_id), ids,
			"%s continental round ids left the cup spine" % competition_id)
		if rounds.is_empty():
			continue
		var round_id := str((rounds[0] as Dictionary).get("id", ""))
		assert_eq(LeagueUefa.round_rule(competition_id, round_id),
			LeagueCup.round_rule(competition_id, round_id),
			"%s continental round rule left the cup spine" % competition_id)
		assert_eq(LeagueUefa.entrants(competition_id, round_id),
			LeagueCup.entrants(competition_id, round_id),
			"%s continental entrants left the cup spine" % competition_id)
		assert_eq(LeagueUefa.stage_complete(competition_id, round_id),
			LeagueCup.round_complete(competition_id, round_id),
			"%s continental completion left the cup spine" % competition_id)


func test_the_continental_stage_state_owner_covers_every_confederation() -> void:
	for cid in ["UCL", "LIB", "ACLE"]:
		var competition_id := str(cid)
		if CompetitionRules.rounds(competition_id).is_empty():
			continue
		var table_stage := _continental_table_stage(competition_id)
		for round in CompetitionRules.rounds(competition_id):
			var round_id := str((round as Dictionary).get("id", ""))
			assert_eq(_continental_has_stage(competition_id, round_id),
				LeagueContinental.has_stage(competition_id, round_id, table_stage),
				"%s %s stage presence left the shared owner" % [competition_id, round_id])
			assert_eq(_continental_stage_complete(competition_id, round_id),
				LeagueContinental.stage_complete(competition_id, round_id, table_stage),
				"%s %s completion left the shared owner" % [competition_id, round_id])
		assert_eq(LeagueContinental.first_round(competition_id),
			_continental_first_round(competition_id),
			"%s first round left the shared owner" % competition_id)
		if LeagueContinental.confederation_of(competition_id) != LeagueContinental.UEFA:
			assert_eq(_continental_stage_of(competition_id),
				LeagueContinental.stage_of(competition_id, table_stage),
				"%s stage_of left the shared owner" % competition_id)


func _continental_table_stage(competition_id: String) -> String:
	match LeagueContinental.confederation_of(competition_id):
		LeagueContinental.CONMEBOL:
			return LeagueConmebol.table_stage(competition_id)
		LeagueContinental.AFC:
			return LeagueAfc.table_stage(competition_id)
	return LeagueUefa.LEAGUE_STAGE


func _continental_has_stage(competition_id: String, round_id: String) -> bool:
	match LeagueContinental.confederation_of(competition_id):
		LeagueContinental.CONMEBOL:
			return LeagueConmebol.has_stage(competition_id, round_id)
		LeagueContinental.AFC:
			return LeagueAfc.has_stage(competition_id, round_id)
	return LeagueUefa.has_stage(competition_id, round_id)


func _continental_stage_complete(competition_id: String, round_id: String) -> bool:
	match LeagueContinental.confederation_of(competition_id):
		LeagueContinental.CONMEBOL:
			return LeagueConmebol.stage_complete(competition_id, round_id)
		LeagueContinental.AFC:
			return LeagueAfc.stage_complete(competition_id, round_id)
	return LeagueUefa.stage_complete(competition_id, round_id)


func _continental_stage_of(competition_id: String) -> String:
	if LeagueContinental.confederation_of(competition_id) == LeagueContinental.AFC:
		return LeagueAfc.stage_of(competition_id)
	return LeagueConmebol.stage_of(competition_id)


func _continental_first_round(competition_id: String) -> String:
	match LeagueContinental.confederation_of(competition_id):
		LeagueContinental.CONMEBOL:
			return LeagueConmebol.first_round(competition_id)
		LeagueContinental.AFC:
			return LeagueAfc.first_round(competition_id)
	return LeagueUefa.first_round(competition_id)


func test_every_competition_rule_reader_agrees_with_its_owner() -> void:
	for row in PLDatabase.rows("SELECT id FROM competition ORDER BY rowid;"):
		var cid := str((row as Dictionary).get("id", ""))
		assert_eq(LeagueCup.rules(cid), CompetitionRules.rules(cid), "%s rules drifted" % cid)
		assert_eq(LeagueCup.kind(cid), CompetitionRules.kind(cid), "%s kind drifted" % cid)
		assert_eq(LeagueCup.is_cup(cid), CompetitionRules.is_cup(cid),
			"%s cup flag drifted" % cid)
		assert_eq(LeagueCup.rounds(cid), CompetitionRules.rounds(cid),
			"%s rounds drifted" % cid)
		assert_eq(LeagueUefa.rounds(cid), CompetitionRules.rounds(cid),
			"%s continental rounds drifted" % cid)
		assert_eq(LeagueUefa.round_ids(cid), CompetitionRules.round_ids(cid),
			"%s round ids drifted" % cid)
		assert_eq(LeagueConmebol.round_ids(cid), CompetitionRules.round_ids(cid),
			"%s Conmebol round ids drifted" % cid)
		assert_eq(LeagueUefa.league_phase(cid), CompetitionRules.league_phase(cid),
			"%s league phase drifted" % cid)
		assert_eq(LeagueUefa.league_clubs(cid), CompetitionRules.league_clubs(cid),
			"%s league clubs drifted" % cid)
		assert_eq(LeagueUefa.league_matches(cid), CompetitionRules.league_matches(cid),
			"%s league matches drifted" % cid)
		assert_eq(LeagueUefa.pots(cid), CompetitionRules.pots(cid), "%s pots drifted" % cid)
		assert_eq(LeagueUefa.tier(cid), CompetitionRules.tier(cid), "%s tier drifted" % cid)
		for round in CompetitionRules.rounds(cid):
			var rid := str((round as Dictionary).get("id", ""))
			assert_eq(LeagueCup.round_rule(cid, rid), CompetitionRules.round_rule(cid, rid),
				"%s %s round rule drifted" % [cid, rid])
			assert_eq(LeagueCup.round_index(cid, rid),
				CompetitionRules.round_index(cid, rid), "%s %s index drifted" % [cid, rid])
			assert_eq(LeagueCup.next_round(cid, rid), CompetitionRules.next_round(cid, rid),
				"%s %s next round drifted" % [cid, rid])
			assert_eq(LeagueConmebol.badge(rid), CompetitionRules.badge(rid),
				"%s badge drifted" % rid)
	assert_eq(LeagueCup.countries(), CompetitionRules.countries(),
		"the cup country list drifted")


func _sum_played(sql: String) -> int:
	var total = PLDatabase.row(sql).get("n")
	return int(total) if total != null else 0

func _fa_pairs(owner) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT home_club_id, away_club_id FROM cup_tie WHERE competition_id = 'FAC' "
			+ "AND round_id = 'R1' ORDER BY tie_index;"):
		out.append("%s|%s" % [str(row["home_club_id"]), str(row["away_club_id"])])
	return out

func _pending_cup_fixture() -> Dictionary:
	return PLDatabase.row(
		"SELECT * FROM league_fixture WHERE stage <> '' AND status = 'pending' ORDER BY kickoff, id LIMIT 1;")

func _fixture(competition_id: String, stage: String, leg: int) -> Dictionary:
	return PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id = ? AND stage = ? AND leg = ? LIMIT 1;",
		[competition_id, stage, leg])

func _sum_legs(legs: Array) -> int:
	var total := 0
	for fx in legs:
		total += int(PLDatabase.row("SELECT home_goals + away_goals AS n FROM league_fixture WHERE id = ?;", [str(fx["id"])])["n"])
	return total


func _turkey_supercup(played_index: int, winners: Dictionary, runners: Dictionary) -> Array:
	return LeagueCupPoolRows.supercup_rows("TSK", "TSL", "TSL", "TK", "TK",
		played_index, winners, runners, true)


func test_turkey_cup_rows_fall_back_to_the_finish_order() -> void:
	assert_eq(_turkey_supercup(778, {}, {}).size(), 0,
		"an empty archive still fields a Super Kupa")
	PLDatabase.transaction("BEGIN TRANSACTION;")
	var pos := 0
	for row in PLDatabase.rows(
			"SELECT id, name FROM club WHERE competition_id = 'TSL' AND stub = 0 ORDER BY id LIMIT 3;"):
		pos += 1
		PLDatabase.execute(
			"INSERT OR REPLACE INTO season_archive (season_index, competition_id, club_id, "
			+ "club_name, position, points) VALUES (?, ?, ?, ?, ?, ?);",
			[778, "TSL", str(row["id"]), str(row["name"]), pos, 100 - pos])
	PLDatabase.transaction("COMMIT;")
	var semis: Array = []
	for row in _turkey_supercup(778, {}, {}):
		semis.append(str(row["source"]))
	assert_eq(semis, ["TSL 1ST", "TSL 2ND", "TK WINNER · TSL 3RD"],
		"missing cup places do not cascade down the Super Lig finish")
	var table: Array = []
	for row in SeasonArchive.table(778, "TSL"):
		table.append(str(row["club_id"]))
	var counts := {}
	for row in TurkeyCupRows.rows(778, {"TK": str(table[0])}, {"TK": str(table[1])}):
		var key := "%s:%s" % [str(row["comp"]), str(row["role"])]
		counts[key] = int(counts.get(key, 0)) + 1
	assert_eq(int(counts.get("TK:R1", 0)), 16, "the cup rows lost the stub round")
	assert_eq(int(counts.get("TK:R2", 0)), 20, "the cup rows lost the 1. Lig round")
	assert_eq(int(counts.get("TK:R32", 0)), 18, "the cup rows lost the Super Lig round")
	assert_eq(int(counts.get("TSK:SF", 0)), 3, "a three-club archive should fill three Super Kupa slots")
	assert_eq(LeagueCupPoolRows.for_country("Turkey", 778, {}, {}).size(),
		TurkeyCupRows.rows(778, {}, {}).size(), "the pool rows do not read Turkey")


func test_turkey_supercup_cascade_skips_clubs_holding_later_slots() -> void:
	PLDatabase.transaction("BEGIN TRANSACTION;")
	var pos := 0
	for row in PLDatabase.rows(
			"SELECT id, name FROM club WHERE competition_id = 'TSL' AND stub = 0 ORDER BY id LIMIT 4;"):
		pos += 1
		PLDatabase.execute(
			"INSERT OR REPLACE INTO season_archive (season_index, competition_id, club_id, "
			+ "club_name, position, points) VALUES (?, ?, ?, ?, ?, ?);",
			[779, "TSL", str(row["id"]), str(row["name"]), pos, 100 - pos])
	PLDatabase.transaction("COMMIT;")
	var table: Array = []
	for row in SeasonArchive.table(779, "TSL"):
		table.append(str(row["club_id"]))
	var rows := _turkey_supercup(779, {"TK": str(table[0])}, {"TK": str(table[2])})
	assert_eq(rows.size(), 4, "the cascaded Super Kupa field is not four clubs")
	assert_eq(str(rows[0]["club"]), str(table[0]), "slot 1 is not TSL 1st")
	assert_eq(str(rows[1]["club"]), str(table[1]), "slot 2 is not TSL 2nd")
	assert_eq(str(rows[2]["club"]), str(table[3]),
		"cascaded slot 3 did not skip 3rd (already in slot 4) and take 4th")
	assert_eq(str(rows[2]["source"]), "TK WINNER · TSL 4TH",
		"cascaded slot 3 source does not record TSL 4TH")
	assert_eq(str(rows[3]["club"]), str(table[2]),
		"slot 4 did not keep the TK runner-up")
	assert_eq(str(rows[3]["source"]), "TK RUNNER-UP",
		"slot 4 source did not stay TK RUNNER-UP")


func test_the_spanish_supercopa_cascade_labels_its_fallbacks() -> void:
	PLDatabase.transaction("BEGIN TRANSACTION;")
	PLDatabase.execute("DELETE FROM season_archive WHERE season_index = ?;", [780])
	var rows: Array = PLDatabase.rows(
		"SELECT id, name FROM club WHERE competition_id = 'LL' AND stub = 0 ORDER BY id LIMIT 3;")
	assert_eq(rows.size(), 3, "the seed has too few La Liga clubs")
	for i in range(rows.size()):
		var row: Dictionary = rows[i]
		PLDatabase.execute(
			"INSERT OR REPLACE INTO season_archive (season_index, competition_id, club_id, "
			+ "club_name, position, points) VALUES (?, ?, ?, ?, ?, ?);",
			[780, "LL", str(row["id"]), str(row["name"]), i + 1, 90 - i])
	PLDatabase.transaction("COMMIT;")
	var table: Array = []
	for row in SeasonArchive.table(780, "LL"):
		table.append(str(row["club_id"]))
	var open_rows := LeagueCupPoolRows.supercup_rows("SCE", "LL", "LALIGA", "CDR", "COPA",
		780, {}, {})
	assert_eq(open_rows.size(), 3, "an open cup slot did not fall back to the league table")
	assert_eq(str((open_rows[2] as Dictionary)["source"]), "COPA WINNER",
		"an empty cup slot gathered a league label")
	var overlap := LeagueCupPoolRows.supercup_rows("SCE", "LL", "LALIGA", "CDR", "COPA",
		780, {"CDR": str(table[0])}, {"CDR": str(table[1])})
	assert_eq(overlap.size(), 3, "a duplicated cup place did not cascade to third")
	assert_eq(str((overlap[2] as Dictionary)["source"]), "COPA WINNER · LALIGA 3RD",
		"a duplicated cup place did not record the league fallback")
	var mixed := LeagueCupPoolRows.supercup_rows("SCE", "LL", "LALIGA", "CDR", "COPA",
		780, {"CDR": str(table[0])}, {"CDR": str(table[2])})
	assert_eq(mixed.size(), 3, "a mixed overlap and runner-up pair lost a club")
	assert_eq(str((mixed[2] as Dictionary)["source"]), "COPA RUNNER-UP",
		"a later direct qualifier did not keep its slot")
	PLDatabase.execute("DELETE FROM season_archive WHERE season_index = ?;", [780])


func test_the_super_kupa_draw_falls_back_when_the_pins_do_not_apply() -> void:
	var pool: Array = []
	for row in PLDatabase.rows("SELECT id FROM club WHERE competition_id = 'TL1' AND stub = 0 ORDER BY id LIMIT 4;"):
		pool.append(str(row["id"]))
	var before := str(season.save.meta.get(LeagueCupPools.META, ""))
	assert_true(LeagueCupDraw._tsk_semis(season, "SF", pool).is_empty(),
		"an unpinned Super Kupa field with no live entries still used a fixed pairing")
	var entries := {}
	var labels: Array = ["TSL 1ST", "TSL 2ND", "TK WINNER", "TK RUNNER-UP"]
	for i in range(pool.size()):
		entries[str(pool[i])] = {"source": "%s · TSL %d" % [labels[i], i + 1]}
	season.save.put_meta(LeagueCupPools.META, JSON.stringify({"entries": {"TSK": entries}}))
	var pairs := LeagueCupDraw.settle(season, "TSK", "SF", pool)
	season.save.put_meta(LeagueCupPools.META, before)
	assert_eq(pairs.size(), 2, "the fallback draw is not two semi-finals")
	assert_true(_pair_has(pairs, str(pool[0]), str(pool[3])), "slot 1 does not meet slot 4")
	assert_true(_pair_has(pairs, str(pool[2]), str(pool[1])), "slot 3 does not meet slot 2")


func test_the_super_kupa_draw_prefers_the_live_field_over_the_season_one_pins() -> void:
	var pinned: Variant = LeagueCup.rules("TSK").get("semi_finals", [])
	assert_true(pinned is Array and (pinned as Array).size() == 2,
		"the Super Kupa lost its Season 1 pinned semi-finals")
	var first: Array = (pinned as Array)[0]
	var second: Array = (pinned as Array)[1]
	var order: Array = [str(first[0]), str(second[0]), str(first[1]), str(second[1])]
	var labels: Array = ["TSL 1ST", "TSL 2ND", "TK WINNER", "TK RUNNER-UP"]
	var entries := {}
	for i in range(order.size()):
		entries[str(order[i])] = {"source": labels[i]}
	var before := str(season.save.meta.get(LeagueCupPools.META, ""))
	season.save.put_meta(LeagueCupPools.META, JSON.stringify({"entries": {"TSK": entries}}))
	var pairs := LeagueCupDraw.settle(season, "TSK", "SF", order)
	season.save.put_meta(LeagueCupPools.META, before)
	assert_eq(pairs.size(), 2, "the live Super Kupa draw is not two semi-finals")
	assert_true(_pair_has(pairs, str(order[0]), str(order[3])),
		"the live slot 1 does not meet slot 4")
	assert_true(_pair_has(pairs, str(order[2]), str(order[1])),
		"the live slot 3 does not meet slot 2")
	assert_false(_pair_has(pairs, str(first[0]), str(first[1])),
		"the live Super Kupa draw replayed a Season 1 pinned semi-final")
	assert_false(_pair_has(pairs, str(second[0]), str(second[1])),
		"the live Super Kupa draw replayed a Season 1 pinned semi-final")


func test_cup_tiers_follow_the_pyramid_chain() -> void:
	var prem := PLDatabase.row("SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id LIMIT 1;")
	var champ := PLDatabase.row("SELECT id FROM club WHERE competition_id = 'CH' ORDER BY id LIMIT 1;")
	assert_eq(LeagueCup.tier_of(str(prem["id"])), 1, "the Premier League is not tier one")
	assert_eq(LeagueCup.tier_of(str(champ["id"])), 2, "the Championship is not tier two")
	var fixture := {"competition_id": "GFC", "stage": "R1", "home": "a", "away": "b"}
	assert_true(LeagueCup.is_cup_fixture(fixture), "a Greek Cup tie did not read as a cup fixture")


func test_a_sourced_custom_cup_joins_the_active_list() -> void:
	var rules := {"kind": "cup", "rounds": [{"id": "R1"}], "entrants": {"R1": 2},
		"entrant_sources": [{"round": "R1", "kind": "all_of_league", "competitions": ["PL"]}]}
	PLDatabase.execute("INSERT OR REPLACE INTO competition (id, name, short_name, "
		+ "season_label, country, rules) VALUES ('CLC', 'Custom League Cup', 'CLC', "
		+ "'2026-27', 'Atlantis', ?);", [JSON.stringify(rules)])
	PLDatabase.invalidate_caches()
	assert_true(LeagueCup.active_ids(season.save).has("CLC"),
		"a sourced custom cup stayed out of the active list")
	PLDatabase.execute("DELETE FROM competition WHERE id = 'CLC';")
	PLDatabase.invalidate_caches()


func test_the_greek_cup_semi_finals_seed_the_second_leg_to_the_higher_finish() -> void:
	var rows: Array = PLDatabase.rows(
		"SELECT id FROM club WHERE competition_id = 'GSL' AND stub = 0 ORDER BY id LIMIT 4;")
	assert_eq(rows.size(), 4, "the seed has no Super League clubs for the semi-final probe")
	var ids: Array = []
	for row in rows:
		ids.append(str((row as Dictionary)["id"]))
	var played: int = season.save.season_index() - 1
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for i in range(ids.size()):
		PLDatabase.execute(
			"INSERT OR REPLACE INTO season_archive (season_index, competition_id, club_id, "
			+ "club_name, position, points) VALUES (?, ?, ?, ?, ?, ?);",
			[played, "GSL", str(ids[i]), str(ids[i]), i + 1, 100 - i])
	PLDatabase.transaction("COMMIT;")
	PLDatabase.invalidate_caches()
	var pairs: Array = [
		{"home": str(ids[0]), "away": str(ids[1])},
		{"home": str(ids[2]), "away": str(ids[3])},
	]
	LeagueCupDraw._orient_greek_semis(season, pairs)
	assert_eq(str((pairs[0] as Dictionary)["home"]), str(ids[1]),
		"the first semi-final did not put the lower seed at home")
	assert_eq(str((pairs[0] as Dictionary)["away"]), str(ids[0]),
		"the first semi-final did not put the higher seed at home in the second leg")
	assert_eq(str((pairs[1] as Dictionary)["home"]), str(ids[3]),
		"the second semi-final did not put the lower seed at home")
	assert_eq(str((pairs[1] as Dictionary)["away"]), str(ids[2]),
		"the second semi-final did not put the higher seed at home in the second leg")
	var ordered := pairs.duplicate(true)
	LeagueCupDraw._orient_greek_semis(season, ordered)
	assert_eq(ordered, pairs, "the seeded semi-finals flipped an ordered tie")
	var drawn := LeagueCupDraw.settle(season, "GFC", "SF", ids)
	PLDatabase.execute(
		"DELETE FROM season_archive WHERE season_index = ? AND competition_id = 'GSL' "
		+ "AND club_id IN (?, ?, ?, ?);", [played, ids[0], ids[1], ids[2], ids[3]])
	PLDatabase.invalidate_caches()
	assert_eq(drawn.size(), 2, "the Greek semi-final draw is not two ties")
	var seen := {}
	for pair in drawn:
		var home := str((pair as Dictionary)["home"])
		var away := str((pair as Dictionary)["away"])
		seen[home] = true
		seen[away] = true
		assert_true(ids.find(away) < ids.find(home),
			"the higher seed did not host the second leg")
	assert_eq(seen.size(), 4, "the Greek semi-final draw dropped a club")
	var live_pairs: Array = [
		{"home": str(ids[0]), "away": str(ids[1])},
		{"home": str(ids[2]), "away": str(ids[3])},
	]
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for i in range(ids.size()):
		PLDatabase.execute(
			"INSERT OR REPLACE INTO league_table (club_id, competition_id, played, won, "
			+ "drawn, lost, gf, ga, points) VALUES (?, 'GSL', 1, 1, 0, 0, 2, 0, ?);",
			[str(ids[i]), 10 - i])
	PLDatabase.transaction("COMMIT;")
	PLDatabase.invalidate_caches()
	LeagueCupDraw._orient_greek_semis(season, live_pairs)
	PLDatabase.execute(
		"DELETE FROM league_table WHERE competition_id = 'GSL' "
		+ "AND club_id IN (?, ?, ?, ?);", [ids[0], ids[1], ids[2], ids[3]])
	PLDatabase.invalidate_caches()
	assert_eq(str((live_pairs[0] as Dictionary)["away"]), str(ids[0]),
		"the live table fallback did not seed the first semi-final second leg")
	assert_eq(str((live_pairs[1] as Dictionary)["away"]), str(ids[2]),
		"the live table fallback did not seed the second semi-final second leg")
	var empty: Array = []
	LeagueCupDraw._orient_greek_semis(null, empty)
	assert_true(empty.is_empty(), "a null season seeded an empty draw")


func test_the_greek_cup_seed_ranks_keep_super_league_above_super_league_2() -> void:
	var top: Array = PLDatabase.rows(
		"SELECT id FROM club WHERE competition_id = 'GSL' AND stub = 0 ORDER BY id LIMIT 2;")
	var lower: Array = PLDatabase.rows(
		"SELECT id FROM club WHERE competition_id = 'GSL2' AND stub = 0 ORDER BY id LIMIT 2;")
	assert_eq(top.size(), 2, "the seed has no Super League clubs for the cross-tier probe")
	assert_eq(lower.size(), 2, "the seed has no Super League 2 clubs for the cross-tier probe")
	var top_a := str((top[0] as Dictionary)["id"])
	var top_b := str((top[1] as Dictionary)["id"])
	var low_a := str((lower[0] as Dictionary)["id"])
	var low_b := str((lower[1] as Dictionary)["id"])
	var played: int = season.save.season_index() - 1
	var archive_rows: Array = [
		["GSL", top_a, 12, 60], ["GSL", top_b, 13, 55],
		["GSL2", low_a, 1, 90], ["GSL2", low_b, 2, 85],
		["GSL2", top_a, 14, 50], ["GSL2", "", 99, 0],
	]
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for raw in archive_rows:
		var row: Array = raw
		PLDatabase.execute(
			"INSERT OR REPLACE INTO season_archive (season_index, competition_id, club_id, "
			+ "club_name, position, points) VALUES (?, ?, ?, ?, ?, ?);",
			[played, str(row[0]), str(row[1]), str(row[1]), int(row[2]), int(row[3])])
	PLDatabase.transaction("COMMIT;")
	PLDatabase.invalidate_caches()
	var ranks := LeagueCupDraw._greek_seed_ranks(season, [top_a, top_b, low_a, low_b])
	var pairs: Array = [{"home": low_a, "away": top_a}]
	LeagueCupDraw._orient_greek_semis(season, pairs)
	PLDatabase.execute(
		"DELETE FROM season_archive WHERE season_index = ? AND club_id IN (?, ?, ?, ?, ?);",
		[played, top_a, top_b, low_a, low_b, ""])
	PLDatabase.invalidate_caches()
	assert_true(int(ranks[top_a]) < int(ranks[low_a]),
		"a promoted Super League 2 club out-seeded a Super League 1 club")
	assert_true(int(ranks[top_b]) < int(ranks[low_b]),
		"a promoted Super League 2 club out-seeded a relegated Super League 1 club")
	assert_eq(str((pairs[0] as Dictionary)["home"]), low_a,
		"the cross-tier semi-final did not put the lower seed at home")
	assert_eq(str((pairs[0] as Dictionary)["away"]), top_a,
		"the cross-tier semi-final did not put the Super League 1 club at home in the second leg")


func test_greece_cup_rows_exclude_reserve_b_teams() -> void:
	assert_eq(LeagueCupPoolGreece.super_cup_rows(779, {}, {}).size(), 0,
		"an empty archive still fields a Greek Super Cup")
	PLDatabase.transaction("BEGIN TRANSACTION;")
	var pos := 0
	for row in PLDatabase.rows(
			"SELECT id, name FROM club WHERE competition_id = 'GSL' AND stub = 0 ORDER BY id;"):
		pos += 1
		PLDatabase.execute(
			"INSERT OR REPLACE INTO season_archive (season_index, competition_id, club_id, "
			+ "club_name, position, points) VALUES (?, ?, ?, ?, ?, ?);",
			[779, "GSL", str(row["id"]), str(row["name"]), pos, 100 - pos])
	pos = 0
	for row in PLDatabase.rows(
			"SELECT id, name FROM club WHERE competition_id = 'GSL2' AND stub = 0 ORDER BY id;"):
		pos += 1
		PLDatabase.execute(
			"INSERT OR REPLACE INTO season_archive (season_index, competition_id, club_id, "
			+ "club_name, position, points) VALUES (?, ?, ?, ?, ?, ?);",
			[779, "GSL2", str(row["id"]), str(row["name"]), pos, 100 - pos])
	PLDatabase.transaction("COMMIT;")
	var table: Array = []
	for row in SeasonArchive.table(779, "GSL"):
		table.append(str(row["club_id"]))
	var filial := {}
	for club_id in LeagueCupPoolRows.tier("GSL2", 779):
		if ReserveBTeams.is_filial(str(club_id)):
			filial[str(club_id)] = true
	assert_true(filial.size() >= 1, "the archive has no Super League 2 B-teams to exclude")
	var stub_filial := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'GSL2' AND reserve_of <> '' AND stub = 0 ORDER BY id LIMIT 1;"
		).get("id", ""))
	assert_true(stub_filial != "", "the archive has no filial to place in the stub pool")
	PLDatabase.execute("UPDATE club SET competition_id = 'GFC', stub = 1 WHERE id = ?;", [stub_filial])
	var counts := {}
	for row in LeagueCupPoolGreece.rows(779, {"GFC": str(table[1])}, {"GFC": str(table[2])}):
		assert_false(filial.has(str(row["club"])), "a reserve B-team entered the Greek cup pool")
		var key := "%s:%s" % [str(row["comp"]), str(row["role"])]
		counts[key] = int(counts.get(key, 0)) + 1
	assert_eq(int(counts.get("GFC:R1", 0)), 36, "round one is not thirty-six clubs")
	assert_eq(int(counts.get("GFC:R32", 0)), 14, "the Super League round is not fourteen")
	assert_eq(int(counts.get("GSC:F", 0)), 2, "the Super Cup field is not two clubs")
	PLDatabase.execute("UPDATE club SET competition_id = 'GSL2', stub = 0 WHERE id = ?;", [stub_filial])
	assert_eq(LeagueCupPoolRows.for_country("Greece", 779, {}, {}).size(),
		LeagueCupPoolGreece.rows(779, {}, {}).size(), "the pool rows do not read Greece")


func test_the_super_kupa_semi_finals_name_both_neutral_venues() -> void:
	assert_eq(CupHosting.venue_for("TSK", "SF", 0), "Konya Büyükşehir Stadium",
		"the first Super Kupa semi-final lost its venue")
	assert_eq(CupHosting.venue_for("TSK", "SF", 1), "Gaziantep Stadium",
		"the second Super Kupa semi-final lost its venue")
	assert_eq(CupHosting.venue_for("TSK", "F", 0), "Atatürk Olympic Stadium",
		"the Super Kupa final lost its venue")
	assert_eq(CupHosting.venue_for("TK", "F", 0), "Atatürk Olympic Stadium",
		"the Turkiye Kupasi final lost its venue")
	assert_eq(CupHosting.venue_for("TK", "R1", 0), "",
		"a lower-tier hosted round gained a neutral venue")
	var home := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'TSL' AND stub = 0 ORDER BY id LIMIT 1;"
		).get("id", ""))
	assert_true(home != "", "the seed has no Super Lig club for the venue probe")
	var first := {"id": "cup-TSK-SF-00-1", "competition_id": "TSK", "stage": "SF",
		"home_club_id": home, "away_club_id": home}
	var second := {"id": "cup-TSK-SF-01-1", "competition_id": "TSK", "stage": "SF",
		"home_club_id": home, "away_club_id": home}
	assert_eq(MatchVenue.name_of(first, home), "Konya Büyükşehir Stadium",
		"the first Super Kupa semi-final fixture lost its venue")
	assert_eq(MatchVenue.name_of(second, home), "Gaziantep Stadium",
		"the second Super Kupa semi-final fixture lost its venue")
	assert_eq(str(MatchBenchRules.for_fixture("TSK", "SF", 1, true, {}, first)
		.get("venue", "")), "Konya Büyükşehir Stadium",
		"the first Super Kupa semi-final match rules lost their venue")
	assert_eq(str(MatchBenchRules.for_fixture("TSK", "SF", 1, true, {}, second)
		.get("venue", "")), "Gaziantep Stadium",
		"the second Super Kupa semi-final match rules lost their venue")


func test_every_country_cup_pool_reads_through_its_own_builder() -> void:
	var index := 790
	PLDatabase.transaction("BEGIN TRANSACTION;")
	PLDatabase.execute("DELETE FROM season_archive WHERE season_index = ?;", [index])
	var counts := {}
	for row in PLDatabase.rows(
			"SELECT id, competition_id, name FROM club WHERE stub = 0 "
			+ "ORDER BY competition_id, id;"):
		var cid := str(row["competition_id"])
		var pos := int(counts.get(cid, 0))
		if pos >= 4:
			continue
		counts[cid] = pos + 1
		PLDatabase.execute(
			"INSERT OR REPLACE INTO season_archive (season_index, competition_id, club_id, "
			+ "club_name, position, points) VALUES (?, ?, ?, ?, ?, ?);",
			[index, cid, str(row["id"]), str(row["name"]), pos + 1, 100 - pos])
	PLDatabase.transaction("COMMIT;")
	for country in ["England", "Spain", "Germany", "Italy", "Netherlands", "France",
			"Portugal", "Belgium", "Scotland", "Turkey", "Greece", "Denmark", "Switzerland",
			"Israel"]:
		var rows: Array = LeagueCupPoolRows.for_country(country, index, {}, {})
		assert_gte(rows.size(), 2, "%s drew no cup pool rows" % country)
	PLDatabase.execute("DELETE FROM season_archive WHERE season_index = ?;", [index])


func test_the_pool_reads_the_live_uefa_entrants_by_association() -> void:
	var eng := LeagueCupPoolRows.uefa_entrants("ENG")
	var seen := {}
	for club_id in eng:
		assert_false(seen.has(club_id), "%s enters the UEFA list twice" % str(club_id))
		seen[club_id] = true
		assert_eq(LeagueUefa.association_of(str(club_id)), "ENG",
			"%s is not an English UEFA entrant" % str(club_id))
	for cid in ["UCL", "UEL", "UECL"]:
		for row in PLDatabase.rows(
				"SELECT DISTINCT member_id FROM competition_member WHERE competition_id = ? "
				+ "AND member_kind = 'club' AND role NOT LIKE 'drop:%';", [cid]):
			var club_id := str(row["member_id"])
			if LeagueUefa.association_of(club_id) == "ENG":
				assert_true(seen.has(club_id), "%s is missing from the UEFA entrants" % club_id)


func _pair_has(pairs: Array, a: String, b: String) -> bool:
	for pair in pairs:
		var ends := [str(pair["home"]), str(pair["away"])]
		if ends.has(a) and ends.has(b):
			return true
	return false


func test_the_danish_cup_pool_reads_the_superliga() -> void:
	assert_eq(str(LeagueCupPools.TOP.get("Denmark", "")), "DSL",
		"the DBU Pokalen pool does not read the Superliga as its top tier")


func test_the_cup_wrappers_reuse_the_cached_club_identity() -> void:
	var row := PLDatabase.row(
		"SELECT id, abbr FROM club WHERE competition_id = 'PL' AND stub = 0 ORDER BY id LIMIT 1;")
	var club_id := str(row.get("id", ""))
	assert_true(club_id != "", "the seed has no Premier League club")
	var name := LeagueCup.name_of(club_id)
	assert_true(name != "", "the cup name wrapper read no name")
	var abbr := str(row.get("abbr", ""))
	assert_true(abbr != "", "the cup abbr wrapper read no abbr")
	assert_eq(LeagueCup.tier_of(club_id), 1, "the Premier League club is not tier one")
	LeagueCup.abbr_of(club_id)
	PLDatabase.query_count = 0
	assert_eq(LeagueCup.name_of(club_id), name, "LeagueCup read a different name")
	assert_eq(LeagueCup.abbr_of(club_id), abbr, "LeagueCup read a different abbr")
	assert_eq(LeagueCup.tier_of(club_id), 1, "the Premier League club lost its tier")
	assert_eq(PLDatabase.query_count, 0, "a warm club name, abbr or competition was re-queried")
	assert_eq(LeagueCup.name_of("NO_SUCH_CLUB"), "NO_SUCH_CLUB",
		"LeagueCup lost the id fallback")
	assert_eq(LeagueCup.abbr_of("NO_SUCH_CLUB"), "NO_SUCH_CLUB",
		"LeagueCup lost the abbr id fallback")
	assert_eq(LeagueCup.abbr_of(""), "", "LeagueCup invented an abbr for a blank id")
	assert_eq(LeagueCup.tier_of("NO_SUCH_CLUB"), 9, "an unknown club got a tier")
