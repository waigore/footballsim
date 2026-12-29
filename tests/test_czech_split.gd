extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_czech_split")
var CACHE_DIR := TestScratch.dir("cache_test_czech_split")
const SEED := 1895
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
	season = TestPristineSeasons.create("Czech Split", "generated", "fixture_days", SEED, ["CZ1"])
	assert_not_null(season, "the Czech split save was not created")
	GreeceSplitHarness.bind_save(season.save)
	TestPristineSeasons.set_active(season)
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
	for row in PLDatabase.rows("SELECT id FROM club WHERE competition_id = 'CZ1' ORDER BY id;"):
		clubs.append(str(row["id"]))
		rank[str(row["id"])] = clubs.size() - 1
	assert_eq(clubs.size(), 16, "the seeded Chance Liga is not 16 clubs")


func _seed_field() -> void:
	var single: Array = FixtureCalendar.pairings(clubs)
	var rounds: Array = single.duplicate(true)
	for round in single:
		var flipped: Array = []
		for pair in round:
			flipped.append([str((pair as Array)[1]), str((pair as Array)[0])])
		rounds.append(flipped)
	var season_index = season.save.season_index()
	pre_rows = []
	for r in range(rounds.size()):
		var date := FixtureCalendar.add_days("2026-07-18", r * 7)
		for pair in (rounds[r] as Array):
			var home := str((pair as Array)[0])
			var away := str((pair as Array)[1])
			var home_wins := int(rank[home]) < int(rank[away])
			pre_rows.append([
				"cz1-md%02d-%s-%s" % [r + 1, home, away], "CZ1", r + 1, date, "15:00",
				home, away, 1 if home_wins else 0, 0 if home_wins else 1, "pending",
				0, 0, "", 0, season_index,
			])
	assert_eq(pre_rows.size(), 240, "the pre-split field is not 240 fixtures")


func _prepare(mode: String) -> void:
	CzechSplit.clear(season)
	PLDatabase.execute("DELETE FROM league_fixture WHERE competition_id = 'CZ1';")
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
		+ "WHERE competition_id = 'CZ1' AND matchday > 30;")


func _position_of(club_id: String) -> int:
	for row in season.record.standings.table("CZ1"):
		if str((row as Dictionary)["club_id"]) == club_id:
			return int((row as Dictionary)["position"])
	return -1


func test_the_split_installs_six_four_six() -> void:
	_prepare("played")
	var before = season.record.standings.table("CZ1")
	assert_true(CzechSplit.maybe_apply(season), "the split did not install")
	assert_false(CzechSplit.maybe_apply(season), "the split installed twice")
	var lock := CzechSplit.locked(season.save, "CZ1")
	var order: Array = (lock["championship"] as Array) + (lock["middle"] as Array) \
		+ (lock["relegation"] as Array)
	assert_eq(order.size(), 16, "the bands do not hold sixteen clubs")
	for i in range(16):
		assert_eq(str(order[i]), str((before[i] as Dictionary)["club_id"]),
			"place %d moved at the lock" % (i + 1))
	var post := _post_rows()
	assert_eq(post.size(), 30, "the split is not thirty fixtures")
	var middle: Array = lock["middle"]
	for row in post:
		assert_false(middle.has(str(row["home_club_id"])), "the locked middle plays on")
	assert_eq(GeometrySplitScopes.split_breaches().size(), 0,
		"the locked Chance Liga breaches the band oracle")
	assert_eq(GeometryCzechScopes.breaches().size(), 0,
		"the Czech split owner breaches the locked Chance Liga")


func test_top_three_seeds_host_three() -> void:
	_prepare("played")
	assert_true(CzechSplit.maybe_apply(season), "the split did not install")
	var lock := CzechSplit.locked(season.save, "CZ1")
	var homes := {}
	for row in _post_rows():
		homes[str(row["home_club_id"])] = int(homes.get(str(row["home_club_id"]), 0)) + 1
	for band in ["championship", "relegation"]:
		var members: Array = lock[band]
		for i in range(6):
			assert_eq(int(homes.get(str(members[i]), 0)), 3 if i < 3 else 2,
				"%s seed %d hosts the wrong count" % [band, i + 1])


func test_host_rule_is_a_tournament() -> void:
	var homes := {}
	for a in range(6):
		for b in range(a + 1, 6):
			var h := CzechSplit.host(a, b)
			assert_eq(h, CzechSplit.host(b, a), "the host flips with argument order")
			assert_true(h == a or h == b, "the host is neither club")
			homes[h] = int(homes.get(h, 0)) + 1
	for seed in range(6):
		assert_eq(int(homes.get(seed, 0)), 3 if seed < 3 else 2, "seed %d hosts wrong" % seed)


func test_bands_stay_in_order_when_points_cross() -> void:
	_prepare("played")
	assert_true(CzechSplit.maybe_apply(season), "the split did not lock")
	var lock := CzechSplit.locked(season.save, "CZ1")
	var sixth := str((lock["championship"] as Array)[5])
	var seventh := str((lock["middle"] as Array)[0])
	var eleventh := str((lock["relegation"] as Array)[0])
	PLDatabase.execute(
		"UPDATE league_table SET points = 0 WHERE club_id = ? AND competition_id = 'CZ1';",
		[sixth])
	PLDatabase.execute(
		"UPDATE league_table SET points = 999 WHERE club_id = ? AND competition_id = 'CZ1';",
		[seventh])
	PLDatabase.execute(
		"UPDATE league_table SET points = 5000 WHERE club_id = ? AND competition_id = 'CZ1';",
		[eleventh])
	assert_eq(_position_of(sixth), 6, "a championship club fell into the middle")
	assert_eq(_position_of(seventh), 7, "a middle club rose into the championship")
	assert_eq(_position_of(eleventh), 11, "a relegation club climbed out of its band")


func test_split_ties_use_whole_season_head_to_head() -> void:
	_prepare("played")
	assert_true(CzechSplit.maybe_apply(season), "the split did not lock")
	var lock := CzechSplit.locked(season.save, "CZ1")
	var a := str((lock["relegation"] as Array)[4])
	var b := str((lock["relegation"] as Array)[5])
	var meetings := PLDatabase.rows(
		"SELECT id, home_club_id FROM league_fixture WHERE competition_id = 'CZ1' "
		+ "AND ((home_club_id = ? AND away_club_id = ?) OR (home_club_id = ? AND away_club_id = ?));",
		[a, b, b, a])
	assert_eq(meetings.size(), 3, "the pair does not meet three times over the season")
	for fx in meetings:
		var b_home := str(fx["home_club_id"]) == b
		PLDatabase.execute(
			"UPDATE league_fixture SET status = 'played', home_goals = ?, away_goals = ? "
			+ "WHERE id = ?;", [1 if b_home else 0, 0 if b_home else 1, str(fx["id"])])
	season.record.standings.recompute()
	PLDatabase.execute(
		"UPDATE league_table SET points = 777 WHERE competition_id = 'CZ1' AND club_id IN (?, ?);",
		[a, b])
	PLDatabase.execute(
		"UPDATE league_table SET gf = gf + 50 WHERE competition_id = 'CZ1' AND club_id = ?;", [a])
	assert_true(_position_of(b) < _position_of(a), "a level tie ignored the head-to-head meetings")


func test_head_to_head_skips_the_turkish_forfeit_step() -> void:
	var rows := [
		{"club_id": "X", "club_name": "Alpha", "points": 10, "gf": 5, "ga": 5},
		{"club_id": "Y", "club_name": "Beta", "points": 10, "gf": 5, "ga": 5},
	]
	var out := TffHeadToHead.sort_table("CZ1", rows, {"h2h_tiebreak": true})
	assert_eq(str((out[0] as Dictionary)["club_id"]), "X", "a dead level tie left the name order")


func test_reopen_reinstalls_from_the_lock() -> void:
	_prepare("played")
	assert_true(CzechSplit.maybe_apply(season), "the split did not lock")
	PLDatabase.execute("DELETE FROM league_fixture WHERE competition_id = 'CZ1' AND matchday > 30;")
	assert_false(SplitLock.post_installed(season, "CZ1", 30), "the post-split fixtures remained")
	LeagueSplits.recover(season)
	assert_eq(_post_rows().size(), 30, "reopen did not restore thirty fixtures")
	assert_true(bool(CzechSplit.locked(season.save, "CZ1").get("settled", false)),
		"reopen did not settle the lock")


func test_archive_clear_drops_the_lock() -> void:
	_prepare("played")
	assert_true(CzechSplit.maybe_apply(season), "the split did not lock")
	SeasonArchive.clear_live(season)
	assert_true(CzechSplit.locked(season.save, "CZ1").is_empty(), "the archive kept the lock")


func test_the_split_waits_for_matchday_30() -> void:
	_prepare("pending")
	assert_false(CzechSplit.maybe_apply(season), "the split locked before matchday 30")
	assert_true(CzechSplit.locked(season.save, "CZ1").is_empty(), "a lock was written early")
	assert_eq(_post_rows().size(), 0, "post-split fixtures appeared early")


func test_a_simulated_result_installs_the_split() -> void:
	_prepare("hold")
	var pending := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id = 'CZ1' AND status <> 'played' LIMIT 1;")
	assert_false(pending.is_empty(), "no pending fixture was held back")
	LeagueSeasonSim.fixture(season, pending)
	assert_eq(_post_rows().size(), 30, "the last simulated fixture did not install the split")


func test_the_oracle_flags_a_missing_lock() -> void:
	_prepare("played")
	CzechSplit.clear(season)
	var found := GeometrySplitScopes.split_breaches()
	assert_true(found.size() > 0, "a complete field without a lock passed the oracle")
	assert_true(GeometryCzechScopes.breaches().size() > 0,
		"the Czech split owner passed a complete field without a lock")
