extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_greece_pyramid")
var CACHE_DIR := TestScratch.dir("cache_test_greece_pyramid")
const SEED := 1889
const FIXTURE_COLS := [
	"id", "competition_id", "matchday", "kickoff", "kickoff_time",
	"home_club_id", "away_club_id", "home_goals", "away_goals", "status",
	"watched", "suggested", "stage", "leg", "season_index",
]

var season: LeagueSeason = null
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
	var save := LeagueSaveBoot.create("Greek Split", {}, SEED, ["SCH"])
	assert_not_null(save, "the Greek split save was not created")
	GreeceSplitHarness.bind_save(save)
	season = LeagueSeason.new()
	season.save = save
	season.record = LeagueRecord.new(save)
	season.rules_by = save.rules_by
	season.rules = save.rules
	season.rng.seed = SEED
	LeagueSeason.active = season
	_adopt_gsl()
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


func _adopt_gsl() -> void:
	PLDatabase.execute(
		"INSERT INTO competition (id, name, short_name, season_label, country, rules) "
		+ "VALUES ('GSL', 'Super League 1', 'SL1', '2026-27', 'Greece', ?);",
		['{"kind":"league"}'])
	var picked := PLDatabase.rows(
		"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id LIMIT 14;")
	clubs = []
	rank = {}
	for row in picked:
		var club_id := str(row["id"])
		clubs.append(club_id)
		rank[club_id] = clubs.size() - 1
		PLDatabase.execute(
			"UPDATE club SET competition_id = 'GSL' WHERE id = ?;", [club_id])
	assert_eq(clubs.size(), 14, "the synthetic Super League is not 14 clubs")
	PLDatabase.execute(
		"INSERT INTO save_competition (competition_id, active, position) "
		+ "VALUES ('GSL', 1, 1);")
	season.save.reload()
	season.rules_by = season.save.rules_by
	season.rules = season.save.rules
	GreeceSplitHarness.invalidate()
	assert_true(season.save.actives.has("GSL"), "GSL is not an active competition")


func _seed_field() -> void:
	GreekSplit.clear(season)
	PLDatabase.execute("DELETE FROM league_fixture WHERE competition_id = 'GSL';")
	var rounds := _double_rounds()
	var season_index := season.save.season_index()
	pre_rows = []
	var upset := false
	for r in range(rounds.size()):
		var date := FixtureCalendar.add_days("2026-08-01", r * 7)
		var pairs: Array = rounds[r]
		for k in range(pairs.size()):
			var pair: Array = pairs[k]
			var home := str(pair[0])
			var away := str(pair[1])
			var scored: Array = _result(home, away, upset)
			upset = bool(scored[2])
			pre_rows.append([
				"gsl-md%02d-%s-%s" % [r + 1, home, away], "GSL", r + 1, date, "15:00",
				home, away, int(scored[0]), int(scored[1]), "pending",
				0, 0, "", 0, season_index,
			])
	assert_eq(pre_rows.size(), 182, "the pre-split field is not 182 fixtures")
	assert_true(PLDatabase.insert_many("league_fixture", FIXTURE_COLS, pre_rows, "REPLACE"),
		"the pre-split fixtures did not insert")
	season.record.standings.recompute()


func _prepare(mode: String) -> void:
	GreekSplit.clear(season)
	PLDatabase.execute("DELETE FROM league_fixture WHERE competition_id = 'GSL';")
	assert_eq(pre_rows.size(), 182, "the pre-split field is not 182 fixtures")
	assert_true(PLDatabase.insert_many("league_fixture", FIXTURE_COLS, pre_rows, "REPLACE"),
		"the pre-split fixtures did not insert")
	var last_id := str((pre_rows[pre_rows.size() - 1] as Array)[0])
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for raw in pre_rows:
		var row: Array = raw
		var fx_id := str(row[0])
		var keep_pending := mode == "pending" or (mode == "hold" and fx_id == last_id)
		if keep_pending:
			PLDatabase.execute(
				"UPDATE league_fixture SET status = 'pending', home_goals = 0, away_goals = 0 "
				+ "WHERE id = ?;", [fx_id])
		else:
			PLDatabase.execute(
				"UPDATE league_fixture SET status = 'played', home_goals = ?, away_goals = ? "
				+ "WHERE id = ?;", [int(row[7]), int(row[8]), fx_id])
	PLDatabase.transaction("COMMIT;")
	season.record.standings.recompute()


func _double_rounds() -> Array:
	var single: Array = FixtureCalendar.pairings(clubs)
	var rounds: Array = []
	rounds.append_array(single)
	for round in single:
		var flipped: Array = []
		for pair in round:
			flipped.append([str((pair as Array)[1]), str((pair as Array)[0])])
		rounds.append(flipped)
	return rounds


func _result(home: String, away: String, upset: bool) -> Array:
	var ia := int(rank[home])
	var ib := int(rank[away])
	var flip := (not upset) and mini(ia, ib) == 4 and maxi(ia, ib) == 13
	var home_wins := (ia < ib) != flip
	return [1 if home_wins else 0, 0 if home_wins else 1, upset or flip]


func _points_of(club_id: String) -> int:
	for row in season.record.standings.table("GSL"):
		if str((row as Dictionary)["club_id"]) == club_id:
			return int((row as Dictionary)["points"])
	return -1


func _position_of(club_id: String) -> int:
	for row in season.record.standings.table("GSL"):
		if str((row as Dictionary)["club_id"]) == club_id:
			return int((row as Dictionary)["position"])
	return -1


func _post_count() -> int:
	return int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id = 'GSL' AND matchday > 26;"
	).get("n", 0))


func _assert_band(members: Array, rounds: int) -> void:
	var inside := {}
	for club_id in members:
		inside[str(club_id)] = true
	var pairs := {}
	var days := {}
	var count := 0
	for row in PLDatabase.rows(
			"SELECT home_club_id, away_club_id, matchday FROM league_fixture "
			+ "WHERE competition_id = 'GSL' AND matchday > 26;"):
		var home := str(row["home_club_id"])
		var away := str(row["away_club_id"])
		if not inside.has(home):
			continue
		assert_true(inside.has(away), "%s plays outside the band" % home)
		count += 1
		var day := int(row["matchday"])
		assert_true(day >= 27 and day <= 26 + rounds, "matchday %d leaves the band" % day)
		days[day] = true
		var key := home + "|" + away if home < away else away + "|" + home
		var cell: Dictionary = pairs.get(key, {"n": 0, "home": {}})
		cell["n"] = int(cell["n"]) + 1
		var homes: Dictionary = cell["home"]
		homes[home] = int(homes.get(home, 0)) + 1
		cell["home"] = homes
		pairs[key] = cell
	var expected := int(members.size() * (members.size() - 1) / 2)
	assert_eq(pairs.size(), expected, "the band pairs are wrong")
	assert_eq(count, expected * 2, "the band is not a double round robin")
	assert_eq(days.size(), rounds, "the band round count is wrong")
	for key in pairs.keys():
		var cell: Dictionary = pairs[key]
		assert_eq(int(cell["n"]), 2, "%s does not meet twice" % key)
		var homes: Dictionary = cell["home"]
		assert_eq(homes.size(), 2, "%s is not two clubs" % key)
		for side in homes.keys():
			assert_eq(int(homes[side]), 1, "%s is not one home each" % key)


func test_the_split_installs_three_bands() -> void:
	_prepare("played")
	assert_true(GreekSplit.pre_split_complete(season), "the pre-split field is not complete")
	assert_false(GreekSplit.post_installed(season), "the split was already installed")
	assert_true(GreekSplit.maybe_apply(season), "the split did not install")
	assert_false(GreekSplit.maybe_apply(season), "the split installed twice")
	var lock := GreekSplit.locked(season.save, "GSL")
	var before := season.record.standings.table("GSL")
	assert_eq((lock["championship"] as Array).size(), 4, "the championship band is not four")
	assert_eq((lock["europe"] as Array).size(), 4, "the Europe band is not four")
	assert_eq((lock["relegation"] as Array).size(), 6, "the relegation band is not six")
	assert_eq(_post_count(), 54, "the split is not 54 fixtures")
	for i in range(4):
		assert_eq(str((lock["championship"] as Array)[i]), str((before[i] as Dictionary)["club_id"]),
			"championship place %d moved" % (i + 1))
	for i in range(4):
		assert_eq(str((lock["europe"] as Array)[i]), str((before[i + 4] as Dictionary)["club_id"]),
			"Europe place %d moved" % (i + 5))
	for i in range(6):
		assert_eq(str((lock["relegation"] as Array)[i]), str((before[i + 8] as Dictionary)["club_id"]),
			"relegation place %d moved" % (i + 9))
	_assert_band(lock["championship"], 6)
	_assert_band(lock["europe"], 6)
	_assert_band(lock["relegation"], 10)


func test_europe_points_are_halved_and_rounded_up() -> void:
	_prepare("played")
	var before := season.record.standings.table("GSL")
	var odd := false
	var even := false
	for i in range(4, 8):
		var pts := int((before[i] as Dictionary)["points"])
		if pts % 2 == 0:
			even = true
		else:
			odd = true
	assert_true(odd, "no Europe club finished on an odd total")
	assert_true(even, "no Europe club finished on an even total")
	assert_true(GreekSplit.maybe_apply(season), "the split did not lock the points")
	var lock := GreekSplit.locked(season.save, "GSL")
	var deltas: Dictionary = lock["pts_delta"]
	for i in range(4, 8):
		var club_id := str((before[i] as Dictionary)["club_id"])
		var reg := int((before[i] as Dictionary)["points"])
		var start := int((reg + 1) / 2)
		assert_eq(int(deltas[club_id]), start - reg, "%s stored the wrong delta" % club_id)
		assert_true(int(deltas[club_id]) <= 0, "%s delta is not a deduction" % club_id)
		assert_eq(_points_of(club_id), start, "%s did not start on halved points" % club_id)
	var home := str((lock["europe"] as Array)[0])
	var home_start := _points_of(home)
	var fx := PLDatabase.row(
		"SELECT id, away_club_id FROM league_fixture WHERE competition_id = 'GSL' "
		+ "AND matchday > 26 AND home_club_id = ? LIMIT 1;", [home])
	var away := str(fx["away_club_id"])
	var away_start := _points_of(away)
	PLDatabase.execute(
		"UPDATE league_fixture SET status = 'played', home_goals = 1, away_goals = 0 "
		+ "WHERE id = ?;", [str(fx["id"])])
	season.record.standings.recompute()
	assert_eq(_points_of(home), home_start + 3, "a post-split win ignored the delta")
	assert_eq(_points_of(away), away_start, "a post-split loss changed the halved total")
	season.record.standings.recompute()
	assert_eq(_points_of(home), home_start + 3, "a second recompute applied the delta twice")


func test_bands_stay_in_order_when_points_cross() -> void:
	_prepare("played")
	assert_true(GreekSplit.maybe_apply(season), "the split did not lock")
	var lock := GreekSplit.locked(season.save, "GSL")
	var champ_last := str((lock["championship"] as Array)[3])
	var europe_first := str((lock["europe"] as Array)[0])
	var rel_first := str((lock["relegation"] as Array)[0])
	var champ_first := str((lock["championship"] as Array)[0])
	PLDatabase.execute(
		"UPDATE league_table SET points = 0 WHERE club_id = ? AND competition_id = 'GSL';",
		[champ_last])
	PLDatabase.execute(
		"UPDATE league_table SET points = 999 WHERE club_id = ? AND competition_id = 'GSL';",
		[europe_first])
	PLDatabase.execute(
		"UPDATE league_table SET points = 5000 WHERE club_id = ? AND competition_id = 'GSL';",
		[rel_first])
	assert_eq(_position_of(champ_first), 1, "the leader left the championship band")
	assert_eq(_position_of(champ_last), 4, "the fourth-placed club left the championship band")
	assert_eq(_position_of(europe_first), 5, "the fifth-placed club entered the championship band")
	assert_eq(_position_of(rel_first), 9, "the ninth-placed club climbed out of the relegation band")


func test_archive_clear_drops_the_split_lock() -> void:
	_prepare("played")
	assert_true(GreekSplit.maybe_apply(season), "the split did not lock")
	assert_false(GreekSplit.locked(season.save, "GSL").is_empty(), "the lock is missing")
	SeasonArchive.clear_live(season)
	assert_true(GreekSplit.locked(season.save, "GSL").is_empty(),
		"the archive kept the split lock")
	PLDatabase.execute("DELETE FROM league_fixture WHERE competition_id = 'GSL';")
	assert_false(GreekSplit.maybe_apply(season), "the split locked an empty field")


func test_reopen_installs_the_split_from_the_lock() -> void:
	_prepare("played")
	assert_true(GreekSplit.maybe_apply(season), "the split did not lock")
	var europe := str((GreekSplit.locked(season.save, "GSL")["europe"] as Array)[0])
	var halved := _points_of(europe)
	PLDatabase.execute(
		"DELETE FROM league_fixture WHERE competition_id = 'GSL' AND matchday > 26;")
	assert_false(GreekSplit.post_installed(season), "the post-split fixtures remained")
	GreekSplit.recover(season)
	assert_true(GreekSplit.post_installed(season), "reopen did not install the split")
	assert_eq(_post_count(), 54, "reopen did not restore 54 fixtures")
	assert_true(bool(GreekSplit.locked(season.save, "GSL").get("settled", false)),
		"reopen did not settle the lock")
	assert_eq(_points_of(europe), halved, "reopen changed the halved total")


func test_the_split_waits_until_matchday_26_is_complete() -> void:
	_prepare("pending")
	assert_false(GreekSplit.pre_split_complete(season), "a pending field counted as complete")
	assert_false(GreekSplit.maybe_apply(season), "the split locked before matchday 26")
	assert_true(GreekSplit.locked(season.save, "GSL").is_empty(), "a lock was written early")
	assert_eq(_post_count(), 0, "post-split fixtures appeared early")


func test_a_simulated_result_can_install_the_split() -> void:
	_prepare("hold")
	var pending := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id = 'GSL' AND status <> 'played' "
		+ "LIMIT 1;")
	assert_false(pending.is_empty(), "the pre-split field had no pending fixture")
	LeagueSeasonSim.fixture(season, pending)
	assert_true(GreekSplit.post_installed(season),
		"the last simulated fixture did not install the split")
	assert_eq(_post_count(), 54, "the simulated split is not 54 fixtures")
