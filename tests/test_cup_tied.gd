extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_cup_tied_622")
var CACHE_DIR := TestScratch.dir("cache_cup_tied_622")
const SEED := 6622
const DATE := "2026-09-10"
const PRISTINE := "_pristine.sqlite"
const PRISTINE_UEFA := "_pristine_uefa.sqlite"
const CASES := 400

var opened: Array = []


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	_mint(PRISTINE, false, false)
	_mint(PRISTINE_UEFA, false, true)


func after_all() -> void:
	for season in opened:
		(season as LeagueSeason).close()
	opened.clear()
	_clean()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _mint(name: String, funded: bool, uefa: bool) -> void:
	var built := LeagueSeason.create("Cup Tied Mint", "generated", "fixture_days", SEED,
		["PL"], uefa, [], uefa)
	assert_not_null(built, "the %s pristine season was not created: %s"
		% [name, LeagueSave.last_error])
	if funded:
		TestMarketFixture.fund_wage_room(built)
	TestSeasonMint.snapshot(built, SAVE_DIR, name)
	built.close()


func _fresh(name: String, _competitions: Array = ["PL"], uefa: bool = false) -> LeagueSeason:
	var snapshot := PRISTINE_UEFA if uefa else PRISTINE
	var season := TestSeasonMint.restore(SAVE_DIR, name, snapshot)
	assert_not_null(season, "%s was not restored: %s" % [name, LeagueSave.last_error])
	PLDatabase.invalidate_caches()
	TestMarketFixture.fund_wage_room(season)
	opened.append(season)
	return season


func _club_in(competition_id: String, index: int = 0) -> String:
	var rows := PLDatabase.rows(
		"SELECT id FROM club WHERE competition_id = ? AND stub = 0 ORDER BY id;",
		[competition_id])
	if rows.is_empty():
		return ""
	return str(rows[clampi(index, 0, rows.size() - 1)]["id"])


func _player_at(club_id: String) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? ORDER BY ovr DESC, id LIMIT 1;",
		[club_id]).get("id", ""))


func _move_to(player_id: String, club_id: String) -> void:
	PLDatabase.execute("UPDATE player SET club_id = ?, homegrown_club_id = '' WHERE id = ?;",
		[club_id, player_id])
	PLDatabase.invalidate_caches()


func _plant(player_id: String, club_id: String, competition_id: String, stage: String,
		fixture_id: String) -> void:
	var opponent := _club_in("PL", 7)
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_fixture (id, competition_id, matchday, kickoff, "
		+ "kickoff_time, home_club_id, away_club_id, status, stage) "
		+ "VALUES (?, ?, 1, ?, '15:00', ?, ?, 'played', ?);",
		[fixture_id, competition_id, DATE, club_id, opponent, stage])
	PLDatabase.execute(
		"INSERT INTO match_event (fixture_id, minute, kind, player_id, club_id, detail) "
		+ "VALUES (?, 0, ?, ?, ?, '');",
		[fixture_id, CupTied.APPEARANCE, player_id, club_id])


func _drop_planted() -> void:
	PLDatabase.execute("DELETE FROM match_event WHERE kind = ?;", [CupTied.APPEARANCE])
	PLDatabase.execute("DELETE FROM league_fixture WHERE competition_id NOT IN "
		+ "(SELECT competition_id FROM save_competition WHERE active = 1);")


func test_a_league_fixture_never_cup_ties() -> void:
	var season := _fresh("Cup Tied League")
	var from := _club_in("PL", 0)
	var to := _club_in("PL", 1)
	var player := _player_at(from)
	_plant(player, from, "PL", "", "cup-tied-league-1")
	_move_to(player, to)
	assert_false(CupTied.barred(player, "PL", to), "a league fixture cup-tied a player")
	assert_true(MarketRegistration.selectable(player, "PL"), "a league mover was refused")


func test_one_domestic_cup_club_does_not_bar_the_second() -> void:
	var season := _fresh("Cup Tied Fa One")
	var from := _club_in("PL", 0)
	var to := _club_in("PL", 1)
	var player := _player_at(from)
	_plant(player, from, "FAC", "R3", "cup-tied-fa-1")
	_move_to(player, to)
	assert_false(CupTied.barred(player, "FAC", to), "one prior FA Cup club barred the second")
	assert_true(MarketRegistration.selectable(player, "FAC"), "a one-club mover was refused")
	assert_false(CupTied.barred(player, "EFLC", to), "the FA Cup barred the EFL Cup")


func test_a_third_domestic_cup_club_is_barred() -> void:
	var season := _fresh("Cup Tied Fa Third")
	var first := _club_in("PL", 0)
	var second := _club_in("PL", 1)
	var third := _club_in("PL", 2)
	var player := _player_at(first)
	_plant(player, first, "FAC", "R1", "cup-tied-fa-2")
	_plant(player, second, "FAC", "R2", "cup-tied-fa-3")
	_move_to(player, third)
	assert_true(CupTied.barred(player, "FAC", third), "a third FA Cup club was not barred")
	assert_false(MarketRegistration.selectable(player, "FAC"),
		"the selection filter admitted a third club")
	assert_false(CupTied.barred(player, "EFLC", third), "the FA Cup barred the EFL Cup")


func test_the_same_round_bars_even_inside_the_two_club_cap() -> void:
	var season := _fresh("Cup Tied Fa Round")
	var from := _club_in("PL", 0)
	var to := _club_in("PL", 1)
	var player := _player_at(from)
	_plant(player, from, "FAC", "R3", "cup-tied-fa-4")
	_move_to(player, to)
	assert_true(CupTied.barred(player, "FAC", to, "R3"), "the same round was not barred")
	assert_false(CupTied.barred(player, "FAC", to, "R4"), "a later round was barred")


func test_the_efl_semi_final_stage_bars_but_the_final_stays_open() -> void:
	var season := _fresh("Cup Tied Efl")
	var from := _club_in("PL", 0)
	var to := _club_in("PL", 1)
	var player := _player_at(from)
	_plant(player, from, "EFLC", "SF", "cup-tied-efl-1")
	_move_to(player, to)
	assert_true(CupTied.barred(player, "EFLC", to, "SF"), "the EFL semi-final was not barred")
	assert_false(CupTied.barred(player, "EFLC", to, "F"),
		"the EFL final was barred inside the two-club cap")


func test_the_uefa_pool_bars_a_second_club() -> void:
	var season := _fresh("Cup Tied Uefa", ["PL"], true)
	var from := _club_in("PL", 0)
	var to := _club_in("PL", 1)
	var player := _player_at(from)
	_plant(player, from, "UCL", "LP", "cup-tied-uefa-1")
	_move_to(player, to)
	assert_true(CupTied.barred(player, "UEL", to, "LP"), "the UEFA pool admitted a second club")
	assert_true(CupTied.barred(player, "UCL", to, "LP"), "the same UEFA competition admitted him")
	assert_false(MarketRegistration.selectable(player, "UEL"), "the filter admitted him for UEFA")


func test_qualifying_only_fielded_players_are_free_from_the_league_phase() -> void:
	var season := _fresh("Cup Tied Qual", ["PL"], true)
	var from := _club_in("PL", 0)
	var to := _club_in("PL", 1)
	var player := _player_at(from)
	_plant(player, from, "UCL", "Q1", "cup-tied-uefa-2")
	_move_to(player, to)
	assert_false(CupTied.barred(player, "UEL", to, "LP"),
		"a qualifying-only appearance barred the league phase")
	assert_true(CupTied.barred(player, "UEL", to, "Q2"),
		"a qualifying-only appearance left another qualifying round open")
	assert_true(CupTied.barred(player, "UEL", to, ""),
		"an unqualified selection admitted a qualifying-only mover")


func test_a_post_league_phase_list_a_signing_frees_the_knockout() -> void:
	var season := _fresh("Cup Tied List A", ["PL"], true)
	var from := _club_in("PL", 0)
	var to := _club_in("PL", 1)
	var player := _player_at(from)
	var opponent := _club_in("PL", 7)
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_fixture (id, competition_id, matchday, kickoff, "
		+ "kickoff_time, home_club_id, away_club_id, status, stage) "
		+ "VALUES ('cup-tied-list-a-phase', 'UCL', 1, '2026-12-01', '15:00', ?, ?, "
		+ "'played', 'LP');", [from, opponent])
	_plant(player, from, "UCL", "LP", "cup-tied-list-a-1")
	PLDatabase.execute(
		"INSERT OR REPLACE INTO deal (id, state, player_id, to_club_id, signed_on) "
		+ "VALUES ('cup-tied-list-a-deal', 'signed', ?, ?, '2027-01-10');", [player, to])
	_move_to(player, to)
	assert_true(CupTied.barred(player, "UCL", to, "R16"),
		"a mere post-phase signing freed the knockout without a subsequent list")
	SubsequentRegistration.record(to, "UCL", player, "2027-01-10")
	PLDatabase.execute(
		"INSERT OR REPLACE INTO player_registration (player_id, competition_id, club_id, kind, "
		+ "state, reason, deal_id, season_index, u21_exempt) VALUES (?, 'UCL', ?, 'permanent', "
		+ "'registered', '', '', ?, 0);",
		[player, to, LeagueSave.current.season_index()])
	assert_false(CupTied.barred(player, "UCL", to, "R16"),
		"a subsequent List A registration was barred from the knockout")
	assert_true(CupTied.barred(player, "UCL", to, "LP"),
		"the subsequent List A registration cleared the league phase too")


func test_a_new_season_clears_cup_ties() -> void:
	var season := _fresh("Cup Tied Season")
	var from := _club_in("PL", 0)
	var to := _club_in("PL", 1)
	var player := _player_at(from)
	_plant(player, from, "FAC", "R3", "cup-tied-season-1")
	_move_to(player, to)
	assert_true(CupTied.barred(player, "FAC", to, "R3"), "the plant did not bar")
	_drop_planted()
	assert_false(CupTied.barred(player, "FAC", to, "R3"), "a new season kept the cup-tie")


func test_an_unused_substitute_never_counts() -> void:
	var season := _fresh("Cup Tied Bench")
	var club := _club_in("PL", 0)
	var starter := _player_at(club)
	var bench := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? AND id <> ? ORDER BY ovr ASC LIMIT 1;",
		[club, starter]).get("id", ""))
	_plant(starter, club, "FAC", "R3", "cup-tied-bench-1")
	assert_true(CupTied.barred(bench, "FAC", club, "R3") == false,
		"an unused substitute counted as a cup-tied appearance")


func test_the_report_records_pitch_entry_and_hides_it_from_the_match_log() -> void:
	var season := _fresh("Cup Tied Report")
	var from := _club_in("PL", 0)
	var player := _player_at(from)
	var opponent := _club_in("PL", 7)
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_fixture (id, competition_id, matchday, kickoff, "
		+ "kickoff_time, home_club_id, away_club_id, status, stage) "
		+ "VALUES ('cup-tied-report-1', 'FAC', 1, ?, '15:00', ?, ?, 'played', 'R3');",
		[DATE, from, opponent])
	season.record.report.record_appearances("cup-tied-report-1", from, [player])
	var count := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM match_event WHERE fixture_id = 'cup-tied-report-1' AND kind = ?;",
		[CupTied.APPEARANCE]).get("n", 0))
	assert_eq(count, 1, "the report did not record the appearance")
	assert_eq(season.record.report.events("cup-tied-report-1").size(), 0,
		"the match log showed the appearance row")


func test_strongest_xi_skips_a_cup_tied_player() -> void:
	var season := _fresh("Cup Tied Xi")
	var from := _club_in("PL", 0)
	var to := _club_in("PL", 1)
	var player := _player_at(from)
	_plant(player, from, "FAC", "R3", "cup-tied-xi-1")
	_move_to(player, to)
	PLDatabase.invalidate_caches()
	var picked := false
	for p in LineupPick.pick(PLRepositoryPlayers.shared().team(to), "FAC", "R3"):
		if str(p.get("id", "")) == player:
			picked = true
	assert_false(picked, "the strongest XI picked a cup-tied player")
	for p in LineupPick.pick(PLRepositoryPlayers.shared().team(to), "FAC", "R4"):
		if str(p.get("id", "")) == player:
			picked = true
	assert_true(picked, "the strongest XI dropped him outside the clashing round")


func _cup_tied_oracle_ids() -> Array:
	var out: Array = []
	for item in ConstraintCupTied.check({}):
		var raw := str((item as Dictionary).get("id", ""))
		if not out.has(raw):
			out.append(raw)
	return out


func test_the_oracle_reports_a_tie_that_survived_an_earlier_season() -> void:
	var season := _fresh("Cup Tied Oracle Season")
	var first := _club_in("PL", 0)
	var second := _club_in("PL", 1)
	var third := _club_in("PL", 2)
	var player := _player_at(first)
	_plant(player, first, "FAC", "R1", "cup-tied-oracle-1")
	_plant(player, second, "FAC", "R2", "cup-tied-oracle-2")
	_move_to(player, third)
	PLDatabase.execute("UPDATE league_fixture SET kickoff = '2025-09-10' "
		+ "WHERE id IN ('cup-tied-oracle-1', 'cup-tied-oracle-2');")
	var carried := _cup_tied_oracle_ids()
	assert_true(carried.has("C-ELIG-09"),
		"a cup-tie dated before this season was not reported: %s" % str(carried))
	PLDatabase.execute("UPDATE league_fixture SET kickoff = ? "
		+ "WHERE id IN ('cup-tied-oracle-1', 'cup-tied-oracle-2');", [DATE])
	var cleared := _cup_tied_oracle_ids()
	assert_false(cleared.has("C-ELIG-09"), "a current-season cup-tie was reported as carried")
	assert_false(cleared.has("C-ELIG-07"), "the tie was misread as selectable")


func test_the_oracle_keeps_a_forced_tie_and_flags_a_refusal() -> void:
	var season := _fresh("Cup Tied Oracle Force")
	var first := _club_in("PL", 0)
	var second := _club_in("PL", 1)
	var third := _club_in("PL", 2)
	var player := _player_at(first)
	_plant(player, first, "FAC", "R3", "cup-tied-force-1")
	_plant(player, second, "FAC", "R4", "cup-tied-force-2")
	_move_to(player, third)
	PLDatabase.execute(
		"INSERT OR REPLACE INTO deal (id, state, player_id, to_club_id, god, signed_on) "
		+ "VALUES ('cup-tied-force-deal', 'signed', ?, ?, 'force', ?);",
		[player, third, DATE])
	var kept := _cup_tied_oracle_ids()
	assert_false(kept.has("C-ELIG-08"), "a forced cup-tie was reported as cleared: %s"
		% str(kept))
	var picked := false
	for p in LineupPick.pick(PLRepositoryPlayers.shared().team(third), "FAC"):
		if str(p.get("id", "")) == player:
			picked = true
	assert_false(picked, "the strongest XI fielded the forced cup-tied player")
	PLDatabase.execute("UPDATE deal SET state = 'failed', reason = ? "
		+ "WHERE id = 'cup-tied-force-deal';", [CupTied.REASON])
	var refused := _cup_tied_oracle_ids()
	assert_true(refused.has("C-ELIG-08"), "a cup-tied refusal was not reported")
	PLDatabase.execute("DELETE FROM deal WHERE id = 'cup-tied-force-deal';")

func test_the_cup_tied_verdict_is_deterministic_and_matches_the_reference() -> void:
	var families := ["FAC", "EFLC", "UCL", "UEL", "UECL"]
	var clubs := ["A", "B", "C", "D"]
	var domestic_stages := ["R1", "R2", "R3", "QF", "SF", "F"]
	var uefa_stages := ["Q1", "Q3", "PO", "LP", "R16", "SF", "F"]
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	for _i in range(CASES):
		var competition_id: String = families[rng.randi_range(0, families.size() - 1)]
		var family := CupTied.family_of(competition_id)
		var stages := uefa_stages if family == CupTied.POOL else domestic_stages
		var rows: Array = []
		var count := rng.randi_range(0, 6)
		for _j in range(count):
			var comp := competition_id
			if family == CupTied.POOL:
				comp = families[rng.randi_range(2, families.size() - 1)]
			rows.append({
				"player_id": "p",
				"club_id": clubs[rng.randi_range(0, clubs.size() - 1)],
				"competition_id": comp,
				"stage": stages[rng.randi_range(0, stages.size() - 1)],
			})
		var target: String = clubs[rng.randi_range(0, clubs.size() - 1)]
		var stage: String = stages[rng.randi_range(0, stages.size() - 1)]
		var first := CupTied.verdict(rows, competition_id, target, stage)
		var again := CupTied.verdict(rows, competition_id, target, stage)
		assert_eq(first, again, "the same seed produced two verdicts")
		assert_eq(first, _reference(family, rows, target, stage),
			"the verdict disagrees with the reference for %s" % competition_id)


func test_a_target_never_bars_when_it_is_the_only_club() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + 1
	for _i in range(CASES):
		var club: String = ["A", "B"][rng.randi_range(0, 1)]
		var row := {"player_id": "p", "club_id": club, "competition_id": "FAC",
			"stage": "R3"}
		assert_false(CupTied.verdict([row], "FAC", club, "R4"),
			"a one-club record was barred in a later round")


func _reference(family: String, rows: Array, target: String, stage: String) -> bool:
	if rows.is_empty() or target == "":
		return false
	var clubs := {}
	for raw in rows:
		clubs[str((raw as Dictionary).get("club_id", ""))] = true
	if family == CupTied.POOL:
		if clubs.has(target):
			return false
		var qualifying_only := true
		for raw in rows:
			var row_stage := str((raw as Dictionary).get("stage", ""))
			if not CupTied.QUALIFYING.has(row_stage):
				qualifying_only = false
				break
		if qualifying_only and stage != "" and not CupTied.QUALIFYING.has(stage):
			return false
		return true
	if stage != "":
		for raw in rows:
			var row := raw as Dictionary
			if str(row.get("club_id", "")) != target and str(row.get("stage", "")) == stage:
				return true
	return not clubs.has(target) and clubs.size() >= 2
