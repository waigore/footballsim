extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_austria_split")
var CACHE_DIR := TestScratch.dir("cache_test_austria_split")
const SEED := 1900
const FIXTURE_COLS := [
	"id", "competition_id", "matchday", "kickoff", "kickoff_time",
	"home_club_id", "away_club_id", "home_goals", "away_goals", "status",
	"watched", "suggested", "stage", "leg", "season_index",
]

var season = null
var clubs: Array = []
var rank: Dictionary = {}
var pre_rows: Array = []


func before_all() -> void:
	SeasonGeometryConstraints.assert_on_breach = false
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	GreeceSplitHarness.invalidate()
	season = LeagueSeasonCore.create("Austrian Split", "generated", "fixture_days", SEED,
		["ABL"])
	assert_not_null(season, "the Austrian split save was not created")
	GreeceSplitHarness.bind_save(season.save)
	LeagueSeasonCore.active = season
	_bind_clubs()
	_seed_field()


func after_all() -> void:
	SeasonGeometryConstraints.assert_on_breach = true
	if season != null:
		season.close()
		season = null
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	GreeceSplitHarness.invalidate()


func _clean() -> void:
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		return
	for name in DirAccess.get_files_at(SAVE_DIR):
		if name.ends_with(".sqlite"):
			DirAccess.remove_absolute(SAVE_DIR.path_join(name))


func _bind_clubs() -> void:
	clubs = []
	rank = {}
	for row in PLDatabase.rows("SELECT id FROM club WHERE competition_id = 'ABL' ORDER BY id;"):
		clubs.append(str(row["id"]))
		rank[str(row["id"])] = clubs.size() - 1
	assert_eq(clubs.size(), 12, "the seeded Bundesliga is not 12 clubs")


func _seed_field() -> void:
	var rounds: Array = SplitLock.double(FixtureCalendar.pairings(clubs))
	var season_index = season.save.season_index()
	pre_rows = []
	for r in range(rounds.size()):
		var date := FixtureCalendar.add_days("2026-07-24", r * 7)
		for pair in (rounds[r] as Array):
			var home := str((pair as Array)[0])
			var away := str((pair as Array)[1])
			var home_wins := int(rank[home]) < int(rank[away])
			pre_rows.append([
				"abl-md%02d-%s-%s" % [r + 1, home, away], "ABL", r + 1, date, "15:00",
				home, away, 1 if home_wins else 0, 0 if home_wins else 1, "pending",
				0, 0, "", 0, season_index,
			])
	assert_eq(pre_rows.size(), 132, "the pre-split field is not 132 fixtures")


func _prepare(mode: String) -> void:
	AustrianSplit.clear(season)
	PLDatabase.execute("DELETE FROM league_fixture WHERE competition_id = 'ABL';")
	assert_true(PLDatabase.insert_many("league_fixture", FIXTURE_COLS, pre_rows, "REPLACE"),
		"the pre-split fixtures did not insert")
	var last_id := str((pre_rows[pre_rows.size() - 1] as Array)[0])
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for raw in pre_rows:
		var row: Array = raw
		var keep := mode == "pending" or (mode == "hold" and str(row[0]) == last_id)
		if not keep:
			PLDatabase.execute(
				"UPDATE league_fixture SET status = 'played', home_goals = ?, away_goals = ? "
				+ "WHERE id = ?;", [int(row[7]), int(row[8]), str(row[0])])
	PLDatabase.transaction("COMMIT;")
	season.record.standings.recompute()


func _post_rows() -> Array:
	return PLDatabase.rows(
		"SELECT id, home_club_id, away_club_id, matchday FROM league_fixture "
		+ "WHERE competition_id = 'ABL' AND matchday > 22;")


func _position_of(club_id: String) -> int:
	for row in season.record.standings.table("ABL"):
		if str((row as Dictionary)["club_id"]) == club_id:
			return int((row as Dictionary)["position"])
	return -1


func _points_of(club_id: String) -> int:
	for row in season.record.standings.table("ABL"):
		if str((row as Dictionary)["club_id"]) == club_id:
			return int((row as Dictionary)["points"])
	return -1


func test_the_split_installs_two_double_round_robin_groups() -> void:
	_prepare("played")
	var before = season.record.standings.table("ABL")
	var points := {}
	for row in before:
		points[str((row as Dictionary)["club_id"])] = int((row as Dictionary)["points"])
	assert_true(AustrianSplit.maybe_apply(season), "the split did not install")
	assert_false(AustrianSplit.maybe_apply(season), "the split installed twice")
	var lock := AustrianSplit.locked(season.save, "ABL")
	var order: Array = (lock["top"] as Array) + (lock["bottom"] as Array)
	assert_eq(order.size(), 12, "the groups do not hold twelve clubs")
	for i in range(12):
		assert_eq(str(order[i]), str((before[i] as Dictionary)["club_id"]),
			"place %d moved at the lock" % (i + 1))
		assert_eq(_points_of(str(order[i])), int(points[str(order[i])]),
			"place %d lost points at the lock" % (i + 1))
	var post := _post_rows()
	assert_eq(post.size(), 60, "the split is not sixty fixtures")
	var days := {}
	var homes := {}
	for row in post:
		days[int(row["matchday"])] = true
		homes[str(row["home_club_id"])] = int(homes.get(str(row["home_club_id"]), 0)) + 1
	assert_eq(days.size(), 10, "the split is not ten matchdays")
	for club_id in order:
		assert_eq(int(homes.get(str(club_id), 0)), 5, "%s does not host five" % club_id)
	assert_eq(GeometrySplitScopes.split_breaches().size(), 0,
		"the locked Bundesliga breaches the band oracle")
	assert_eq(GeometryAustriaScopes.breaches().size(), 0,
		"the Austrian split owner breaches the locked Bundesliga")


func test_every_pair_meets_home_and_away_after_the_split() -> void:
	_prepare("played")
	assert_true(AustrianSplit.maybe_apply(season), "the split did not install")
	var seen := {}
	for row in _post_rows():
		var key := "%s>%s" % [str(row["home_club_id"]), str(row["away_club_id"])]
		assert_false(seen.has(key), "%s is hosted twice after the split" % key)
		seen[key] = true
	var lock := AustrianSplit.locked(season.save, "ABL")
	for band in ["top", "bottom"]:
		var members: Array = lock[band]
		for a in members:
			for b in members:
				if a == b:
					continue
				assert_true(seen.has("%s>%s" % [str(a), str(b)]),
					"%s never hosts %s after the split" % [str(a), str(b)])


func test_groups_stay_in_order_when_points_cross() -> void:
	_prepare("played")
	assert_true(AustrianSplit.maybe_apply(season), "the split did not lock")
	var lock := AustrianSplit.locked(season.save, "ABL")
	var sixth := str((lock["top"] as Array)[5])
	var seventh := str((lock["bottom"] as Array)[0])
	PLDatabase.execute(
		"UPDATE league_table SET points = 0 WHERE club_id = ? AND competition_id = 'ABL';",
		[sixth])
	PLDatabase.execute(
		"UPDATE league_table SET points = 999 WHERE club_id = ? AND competition_id = 'ABL';",
		[seventh])
	assert_eq(_position_of(sixth), 6, "a Championship Group club fell below 6th")
	assert_eq(_position_of(seventh), 7, "a Qualification Group club rose above 7th")


func test_split_ties_use_whole_season_head_to_head() -> void:
	_prepare("played")
	assert_true(AustrianSplit.maybe_apply(season), "the split did not lock")
	var lock := AustrianSplit.locked(season.save, "ABL")
	var a := str((lock["bottom"] as Array)[4])
	var b := str((lock["bottom"] as Array)[5])
	var meetings := PLDatabase.rows(
		"SELECT id, home_club_id FROM league_fixture WHERE competition_id = 'ABL' "
		+ "AND ((home_club_id = ? AND away_club_id = ?) OR (home_club_id = ? AND away_club_id = ?));",
		[a, b, b, a])
	assert_eq(meetings.size(), 4, "the pair does not meet four times over the season")
	for fx in meetings:
		var b_home := str(fx["home_club_id"]) == b
		PLDatabase.execute(
			"UPDATE league_fixture SET status = 'played', home_goals = ?, away_goals = ? "
			+ "WHERE id = ?;", [1 if b_home else 0, 0 if b_home else 1, str(fx["id"])])
	season.record.standings.recompute()
	PLDatabase.execute(
		"UPDATE league_table SET points = 777 WHERE competition_id = 'ABL' AND club_id IN (?, ?);",
		[a, b])
	PLDatabase.execute(
		"UPDATE league_table SET gf = gf + 50 WHERE competition_id = 'ABL' AND club_id = ?;", [a])
	assert_true(_position_of(b) < _position_of(a), "a level tie ignored the head-to-head meetings")


func test_the_austrian_tail_reads_wins_then_away_wins_then_away_goals() -> void:
	var rows := [
		{"club_id": "X", "club_name": "Alpha", "points": 10, "gf": 5, "ga": 5, "won": 2},
		{"club_id": "Y", "club_name": "Beta", "points": 10, "gf": 5, "ga": 5, "won": 3},
	]
	var out := TffHeadToHead.sort_table("ABL", rows, {"h2h_tiebreak": true})
	assert_eq(str((out[0] as Dictionary)["club_id"]), "Y", "more wins did not rank first")
	var away := {"X": {"wins": 2, "gf": 3}, "Y": {"wins": 1, "gf": 9}}
	var x := {"club_id": "X", "club_name": "Alpha", "won": 3}
	var y := {"club_id": "Y", "club_name": "Beta", "won": 3}
	assert_true(TffHeadToHead._away_before(x, y, away), "more away wins did not rank first")
	away = {"X": {"wins": 1, "gf": 3}, "Y": {"wins": 1, "gf": 9}}
	assert_false(TffHeadToHead._away_before(x, y, away), "more away goals did not rank first")
	away = {"X": {"wins": 1, "gf": 3}, "Y": {"wins": 1, "gf": 3}}
	assert_true(TffHeadToHead._away_before(x, y, away), "a dead level tie left the name order")


func test_reopen_reinstalls_from_the_lock() -> void:
	_prepare("played")
	assert_true(AustrianSplit.maybe_apply(season), "the split did not lock")
	PLDatabase.execute("DELETE FROM league_fixture WHERE competition_id = 'ABL' AND matchday > 22;")
	assert_false(SplitLock.post_installed(season, "ABL", 22), "the post-split fixtures remained")
	LeagueSplits.recover(season)
	assert_eq(_post_rows().size(), 60, "reopen did not restore sixty fixtures")
	assert_true(bool(AustrianSplit.locked(season.save, "ABL").get("settled", false)),
		"reopen did not settle the lock")


func test_archive_clear_drops_the_lock() -> void:
	_prepare("played")
	assert_true(AustrianSplit.maybe_apply(season), "the split did not lock")
	SeasonArchive.clear_live(season)
	assert_true(AustrianSplit.locked(season.save, "ABL").is_empty(), "the archive kept the lock")


func test_the_split_waits_for_matchday_22() -> void:
	_prepare("pending")
	assert_false(AustrianSplit.maybe_apply(season), "the split locked before matchday 22")
	assert_true(AustrianSplit.locked(season.save, "ABL").is_empty(), "a lock was written early")
	assert_eq(_post_rows().size(), 0, "post-split fixtures appeared early")


func test_a_simulated_result_installs_the_split() -> void:
	_prepare("hold")
	var pending := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id = 'ABL' AND status <> 'played' LIMIT 1;")
	assert_false(pending.is_empty(), "no pending fixture was held back")
	LeagueSeasonSim.fixture(season, pending)
	assert_eq(_post_rows().size(), 60, "the last simulated fixture did not install the split")


func test_the_oracle_flags_a_missing_lock_and_a_cross_group_fixture() -> void:
	_prepare("played")
	AustrianSplit.clear(season)
	assert_true(GeometrySplitScopes.split_breaches().size() > 0,
		"a complete field without a lock passed the oracle")
	assert_true(GeometryAustriaScopes.breaches().size() > 0,
		"the Austrian split owner passed a complete field without a lock")
	assert_true(AustrianSplit.maybe_apply(season), "the split did not lock")
	var lock := AustrianSplit.locked(season.save, "ABL")
	var row: Dictionary = _post_rows()[0]
	var outsider := str((lock["bottom"] as Array)[0]) \
		if (lock["top"] as Array).has(str(row["home_club_id"])) else str((lock["top"] as Array)[0])
	PLDatabase.execute("UPDATE league_fixture SET away_club_id = ? WHERE id = ?;",
		[outsider, str(row["id"])])
	assert_true(GeometrySplitScopes.split_breaches().size() > 0,
		"a fixture across the groups passed the oracle")


func test_the_rules_sheet_reads_the_austrian_chain() -> void:
	var order := CompetitionProjectionTiebreakers.pick("ABL", {})
	assert_eq(order, CompetitionProjectionTiebreakers.AUSTRIA,
		"the RULES sheet does not read the Austrian chain")
	assert_true(order.find("AWAY WINS") > order.find("WINS"), "away wins came before wins")
	assert_eq(CompetitionProjectionTiebreakers.pick("AL2", {}).size(), order.size(),
		"the 2. Liga lost the Austrian chain")
