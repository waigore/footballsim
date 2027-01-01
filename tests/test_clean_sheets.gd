extends GdToolsTest


class FakeEngine extends RefCounted:
	var appeared: Array = []
	var players: Array = []
	var teams: Array = []
	var score: Array = [0, 0]
	var abandoned := false
	var abandon_reason := ""


var SAVE_DIR := TestScratch.dir("saves_test_clean_sheets")
var CACHE_DIR := TestScratch.dir("cache_test_clean_sheets")
const SEED := 4091
const PRISTINE := "_pristine.sqlite"
const PRISTINE_SNAP := "_pristine.sqlite"

var season: LeagueSeasonCore = null
var slug := ""


func before_all() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	season = LeagueSeasonCore.create("Clean Sheet Season", "generated", "fixture_days", SEED)
	assert_not_null(season, "the clean sheet season was not created")
	slug = season.save.slug
	_snapshot()

func before_each() -> void:
	season = _fresh()

func after_each() -> void:
	if season != null:
		season.close()
	season = null

func after_all() -> void:
	if season != null:
		season.close()
		season = null
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	for folder in [SAVE_DIR, CACHE_DIR]:
		TestScratch.clear(folder)


func _snapshot() -> void:
	if season == null or season.save == null:
		return
	season.save.ensure_open()
	PLDatabase.close()
	var bytes := FileAccess.get_file_as_bytes(season.save.path)
	var out := FileAccess.open(SAVE_DIR.path_join(PRISTINE), FileAccess.WRITE)
	if out != null and not bytes.is_empty():
		out.store_buffer(bytes)
		out.close()
	season.save.ensure_open()


func _fresh() -> LeagueSeasonCore:
	season = TestSeasonMint.restore(SAVE_DIR, slug, PRISTINE_SNAP, season)
	assert_not_null(season, "the pristine clean sheet save did not reopen")
	return season


func _xi(club_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id, role, pos FROM player WHERE club_id = ? AND squad <> 'bench' "
			+ "ORDER BY CASE WHEN role = 'GK' THEN 0 ELSE 1 END, ord LIMIT 11;", [club_id]):
		out.append({"id": str(row.get("id", "")), "pos": str(row.get("pos", "")),
			"role": str(row.get("role", ""))})
	return out


func _keeper_of(xi: Array) -> String:
	for p in xi:
		if str(p.get("role", "")) == "GK":
			return str(p.get("id", ""))
	return ""


func _stat(player_id: String, competition_id: String, club_id: String) -> Dictionary:
	return PLDatabase.row(
		"SELECT apps, clean_sheets FROM league_player_stat WHERE player_id = ? AND "
		+ "competition_id = ? AND club_id = ?;", [player_id, competition_id, club_id])


func _add_friendly() -> void:
	PLDatabase.execute(
		"INSERT OR REPLACE INTO competition (id, name, short_name, season_label, country, "
		+ "rules) VALUES ('FRX', 'Friendly Cup', 'FRX', '2026', '', '{\"kind\":\"friendly\"}');")
	PLRepository.shared().invalidate()


func _mp(key: String, team: int, role: String, is_gk: bool) -> MatchPlayer:
	var p := MatchPlayer.new()
	p.key = key
	p.team = team
	p.role = role
	p.is_gk = is_gk
	return p


func test_auto_shutout_credits_only_the_starting_natural_keeper() -> void:
	var home_xi := _xi("ENG-MUN1")
	var away_xi := _xi("ENG-MCI1")
	var home_gk := _keeper_of(home_xi)
	var away_gk := _keeper_of(away_xi)
	var scorer := str(home_xi[1]["id"])
	var events := [{"kind": "goal", "player_id": scorer, "club_id": "ENG-MUN1"},
		{"kind": "goal", "player_id": scorer, "club_id": "ENG-MUN1"}]
	LeagueSettle.auto(season.record, "fx-cs-1", "ENG-MUN1", "ENG-MCI1", home_xi, away_xi,
		events, SEED, "2026-08-15", 1, "PL")
	assert_eq(int(_stat(home_gk, "PL", "ENG-MUN1").get("clean_sheets", -1)), 1,
		"the home keeper lost a shutout")
	assert_eq(int(_stat(away_gk, "PL", "ENG-MCI1").get("clean_sheets", -1)), 0,
		"the conceding keeper got a clean sheet")
	assert_eq(int(_stat(scorer, "PL", "ENG-MUN1").get("clean_sheets", -1)), 0,
		"an outfield player got a clean sheet")
	LeagueSettle.auto(season.record, "fx-cs-2", "ENG-MUN1", "ENG-MCI1", home_xi, away_xi,
		[], SEED, "2026-08-22", 2, "PL")
	assert_eq(int(_stat(home_gk, "PL", "ENG-MUN1").get("clean_sheets", -1)), 2,
		"a nil-nil did not credit the home keeper")
	assert_eq(int(_stat(away_gk, "PL", "ENG-MCI1").get("clean_sheets", -1)), 1,
		"a nil-nil did not credit the away keeper")
	var own := [{"kind": "goal", "own_goal": true, "player_id": str(away_xi[1]["id"]),
		"club_id": "ENG-MUN1"}]
	LeagueSettle.auto(season.record, "fx-cs-3", "ENG-MUN1", "ENG-MCI1", home_xi, away_xi,
		own, SEED, "2026-08-29", 3, "PL")
	assert_eq(int(_stat(home_gk, "PL", "ENG-MUN1").get("clean_sheets", -1)), 3,
		"an own-goal shutout did not credit the keeper")
	var own_line := PLDatabase.row(
		"SELECT goals FROM league_player_stat WHERE player_id = ? AND competition_id = 'PL' "
		+ "AND club_id = 'ENG-MCI1';", [str(away_xi[1]["id"])])
	assert_eq(int(own_line.get("goals", -1)), 0, "the own-goal scorer was credited a goal")


func test_auto_shutout_skips_red_card_keeper_and_friendlies() -> void:
	var home_xi := _xi("ENG-MUN1")
	var away_xi := _xi("ENG-MCI1")
	var home_gk := _keeper_of(home_xi)
	var scorer := str(home_xi[1]["id"])
	var events := [{"kind": "goal", "player_id": scorer, "club_id": "ENG-MUN1"},
		{"kind": "red", "player_id": home_gk, "club_id": "ENG-MUN1"}]
	LeagueSettle.auto(season.record, "fx-cs-red", "ENG-MUN1", "ENG-MCI1", home_xi, away_xi,
		events, SEED, "2026-08-15", 1, "PL")
	assert_eq(int(_stat(home_gk, "PL", "ENG-MUN1").get("clean_sheets", -1)), 0,
		"a sent-off keeper got a clean sheet")
	_add_friendly()
	LeagueSettle.auto(season.record, "fx-cs-fr", "ENG-MUN1", "ENG-MCI1", home_xi, away_xi,
		[{"kind": "goal", "player_id": scorer, "club_id": "ENG-MUN1"}], SEED, "2026-08-16",
		1, "FRX")
	assert_eq(int(_stat(home_gk, "FRX", "ENG-MUN1").get("clean_sheets", 0)), 0,
		"a friendly credited a competitive clean sheet")


func test_watched_shutout_uses_the_finishing_natural_keeper() -> void:
	var xi := _xi("ENG-MUN1")
	var away_xi := _xi("ENG-MCI1")
	var starter := _keeper_of(xi)
	var backup := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = 'ENG-MUN1' AND role = 'GK' AND id <> ? LIMIT 1;",
		[starter]).get("id", ""))
	var engine := FakeEngine.new()
	engine.teams = [{"id": "ENG-MUN1"}, {"id": "ENG-MCI1"}]
	engine.score = [1, 0]
	var starter_p := _mp(starter, 0, "GK", true)
	var backup_p := _mp(backup, 0, "GK", true)
	var away_gk := _mp(_keeper_of(away_xi), 1, "GK", true)
	engine.appeared = [starter_p, backup_p, away_gk]
	engine.players = [backup_p, away_gk]
	LeagueSettle.watch(season.record, engine, [], SEED, "2026-08-15", 1, "PL")
	assert_eq(int(_stat(backup, "PL", "ENG-MUN1").get("clean_sheets", -1)), 1,
		"the finishing keeper lost the shutout")
	assert_eq(int(_stat(starter, "PL", "ENG-MUN1").get("clean_sheets", -1)), 0,
		"the substituted keeper got the shutout")
	assert_eq(int(_stat(_keeper_of(away_xi), "PL", "ENG-MCI1").get("clean_sheets", -1)), 0,
		"the conceding keeper got a clean sheet")


func test_watched_shutout_skips_sent_off_stand_in_abandoned_and_friendly() -> void:
	var xi := _xi("ENG-MUN1")
	var away_xi := _xi("ENG-MCI1")
	var starter := _keeper_of(xi)
	var stand_in := str(xi[1]["id"])
	var away_gk := _keeper_of(away_xi)
	var engine := FakeEngine.new()
	engine.teams = [{"id": "ENG-MUN1"}, {"id": "ENG-MCI1"}]
	engine.score = [0, 0]
	var sent := _mp(starter, 0, "GK", true)
	sent.sent_off = true
	sent.red = true
	var stand := _mp(stand_in, 0, "ST", true)
	var away := _mp(away_gk, 1, "GK", true)
	engine.appeared = [sent, stand, away]
	engine.players = [sent, stand, away]
	LeagueSettle.watch(season.record, engine, [], SEED, "2026-08-15", 1, "PL")
	assert_eq(int(_stat(starter, "PL", "ENG-MUN1").get("clean_sheets", -1)), 0,
		"a sent-off keeper got a clean sheet")
	assert_eq(int(_stat(stand_in, "PL", "ENG-MUN1").get("clean_sheets", -1)), 0,
		"an outfield stand-in got a clean sheet")
	var abandoned := FakeEngine.new()
	abandoned.teams = [{"id": "ENG-MUN1"}, {"id": "ENG-MCI1"}]
	abandoned.score = [0, 0]
	abandoned.abandoned = true
	abandoned.abandon_reason = "forfeit"
	var keeper := _mp(starter, 0, "GK", true)
	var other := _mp(away_gk, 1, "GK", true)
	abandoned.appeared = [keeper, other]
	abandoned.players = [keeper, other]
	LeagueSettle.watch(season.record, abandoned, [], SEED, "2026-08-16", 1, "PL")
	assert_eq(int(_stat(starter, "PL", "ENG-MUN1").get("clean_sheets", -1)), 0,
		"an abandoned match credited a clean sheet")
	_add_friendly()
	var friendly := FakeEngine.new()
	friendly.teams = [{"id": "ENG-MUN1"}, {"id": "ENG-MCI1"}]
	friendly.score = [1, 0]
	var fr_keeper := _mp(starter, 0, "GK", true)
	var fr_other := _mp(away_gk, 1, "GK", true)
	friendly.appeared = [fr_keeper, fr_other]
	friendly.players = [fr_keeper, fr_other]
	LeagueSettle.watch(season.record, friendly, [], SEED, "2026-08-17", 1, "FRX")
	assert_eq(int(_stat(starter, "FRX", "ENG-MUN1").get("clean_sheets", 0)), 0,
		"a friendly credited a competitive clean sheet")


func test_fast_play_credits_the_cached_primary_keeper_on_a_shutout() -> void:
	var home := "ENG-MUN1"
	var away := "ENG-MCI1"
	var home_gk := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? AND role = 'GK' ORDER BY ord LIMIT 1;",
		[home]).get("id", ""))
	var away_gk := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? AND role = 'GK' ORDER BY ord LIMIT 1;",
		[away]).get("id", ""))
	var cache := SeasonMidseasonCache.new()
	cache.load_chunk([home, away])
	var home_data: Array = cache.attrs[home]
	assert_eq(str(home_data[15]), home_gk, "the cached primary keeper drifted")
	var flush := SeasonMidseasonFlush.new(season.save)
	var state := {
		"flush": flush, "cache": cache, "season_seed": SEED, "season": season,
		"kinds": {}, "seed_scores": {},
	}
	state["seed_scores"] = {
		"PL|%s|%s|2026-08-15" % [home, away]: [2, 0],
		"PL|%s|%s|2026-08-22" % [home, away]: [0, 0],
	}
	SeasonMidseasonPlay.simulate_league(state, "PL", "fx-fast-1", home, away, "2026-08-15")
	SeasonMidseasonPlay.simulate_league(state, "PL", "fx-fast-2", home, away, "2026-08-22")
	flush.flush_stats()
	assert_eq(int(_stat(home_gk, "PL", home).get("clean_sheets", -1)), 2,
		"the fast path lost the home shutouts")
	assert_eq(int(_stat(away_gk, "PL", away).get("clean_sheets", -1)), 1,
		"the fast path lost the away nil-nil shutout")
	var outfield := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? AND role <> 'GK' ORDER BY ord LIMIT 1;",
		[home]).get("id", ""))
	assert_eq(int(_stat(outfield, "PL", home).get("clean_sheets", -1)), 0,
		"the fast path credited an outfield player")


func test_midseason_writer_keeps_legacy_rows_without_clean_sheets() -> void:
	SeasonMidseasonWrite.stats([["cs-legacy-p", "PL", "ENG-MUN1", 0, 1, 0, 0, 0]])
	var row := PLDatabase.row(
		"SELECT clean_sheets FROM league_player_stat WHERE player_id = 'cs-legacy-p';")
	assert_eq(int(row.get("clean_sheets", -1)), 0, "the legacy row lost its default")


func test_legacy_save_migration_adds_zero_clean_sheets() -> void:
	var xi := _xi("ENG-MUN1")
	var home_gk := _keeper_of(xi)
	PLDatabase.execute(
		"INSERT INTO league_player_stat (player_id, competition_id, club_id, season_index, "
		+ "apps, goals, assists, yellow, red, summary_goals, clean_sheets) "
		+ "VALUES (?, 'PL', 'ENG-MUN1', 0, 5, 0, 0, 0, 0, 0, 3);", [home_gk])
	PLDatabase.execute(
		"INSERT INTO player_season_archive (season_index, player_id, player_name, "
		+ "competition_id, club_id, apps, goals, assists, yellow, red, clean_sheets) "
		+ "VALUES (0, ?, 'x', 'PL', 'ENG-MUN1', 5, 0, 0, 0, 0, 2);", [home_gk])
	PLDatabase.transaction("BEGIN TRANSACTION;")
	PLDatabase.execute("ALTER TABLE league_player_stat RENAME TO league_player_stat_old;")
	PLDatabase.execute(
		"CREATE TABLE league_player_stat (player_id TEXT NOT NULL, "
		+ "competition_id TEXT NOT NULL DEFAULT '', club_id TEXT NOT NULL, "
		+ "season_index INTEGER NOT NULL DEFAULT 0, apps INTEGER NOT NULL DEFAULT 0, "
		+ "goals INTEGER NOT NULL DEFAULT 0, assists INTEGER NOT NULL DEFAULT 0, "
		+ "yellow INTEGER NOT NULL DEFAULT 0, red INTEGER NOT NULL DEFAULT 0, "
		+ "summary_goals INTEGER NOT NULL DEFAULT 0, "
		+ "PRIMARY KEY (player_id, competition_id, club_id));")
	PLDatabase.execute(
		"INSERT INTO league_player_stat (player_id, competition_id, club_id, season_index, "
		+ "apps, goals, assists, yellow, red, summary_goals) SELECT player_id, competition_id, "
		+ "club_id, season_index, apps, goals, assists, yellow, red, summary_goals "
		+ "FROM league_player_stat_old;")
	PLDatabase.execute("DROP TABLE league_player_stat_old;")
	PLDatabase.execute("ALTER TABLE player_season_archive RENAME TO player_season_archive_old;")
	PLDatabase.execute(
		"CREATE TABLE player_season_archive (season_index INTEGER NOT NULL, "
		+ "player_id TEXT NOT NULL, player_name TEXT NOT NULL DEFAULT '', "
		+ "competition_id TEXT NOT NULL DEFAULT '', club_id TEXT NOT NULL, "
		+ "apps INTEGER NOT NULL DEFAULT 0, goals INTEGER NOT NULL DEFAULT 0, "
		+ "assists INTEGER NOT NULL DEFAULT 0, yellow INTEGER NOT NULL DEFAULT 0, "
		+ "red INTEGER NOT NULL DEFAULT 0, "
		+ "PRIMARY KEY (season_index, player_id, competition_id, club_id));")
	PLDatabase.execute(
		"INSERT INTO player_season_archive (season_index, player_id, player_name, "
		+ "competition_id, club_id, apps, goals, assists, yellow, red) SELECT season_index, "
		+ "player_id, player_name, competition_id, club_id, apps, goals, assists, yellow, red "
		+ "FROM player_season_archive_old;")
	PLDatabase.execute("DROP TABLE player_season_archive_old;")
	PLDatabase.execute("UPDATE save_meta SET value = '30' WHERE key = 'db_version';")
	PLDatabase.transaction("COMMIT;")
	season.close()
	PLDatabase.close()
	var reopened: LeagueSeasonCore = LeagueSeasonCore.open(slug)
	assert_not_null(reopened, "the legacy save did not reopen")
	season = reopened
	season.save.ensure_open()
	assert_true(LeagueSaveSchema.columns("league_player_stat").has("clean_sheets"),
		"the migration did not add clean_sheets to player stats")
	assert_true(LeagueSaveSchema.columns("player_season_archive").has("clean_sheets"),
		"the migration did not add clean_sheets to the player archive")
	var line := _stat(home_gk, "PL", "ENG-MUN1")
	assert_eq(int(line.get("clean_sheets", -1)), 0, "the legacy stat row did not default to zero")
	assert_eq(int(line.get("apps", -1)), 5, "the migration lost the legacy stat apps")
	var archived := PLDatabase.row(
		"SELECT apps, clean_sheets FROM player_season_archive WHERE player_id = ? AND "
		+ "club_id = 'ENG-MUN1';", [home_gk])
	assert_eq(int(archived.get("clean_sheets", -1)), 0,
		"the legacy archive row did not default to zero")
	assert_eq(int(archived.get("apps", -1)), 5, "the migration lost the legacy archive apps")
