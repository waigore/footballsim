extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_denmark_split")
var CACHE_DIR := TestScratch.dir("cache_test_denmark_split")
const SEED := 1912
const COMPONENTS := ["DSL", "DSL2"]
const FIXTURE_COLS := [
	"id", "competition_id", "matchday", "kickoff", "kickoff_time",
	"home_club_id", "away_club_id", "home_goals", "away_goals", "status",
	"watched", "suggested", "stage", "leg", "season_index",
]

var season = null
var pre_rows: Dictionary = {}


func before_all() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	GreeceSplitHarness.invalidate()
	season = TestDenmarkMint.create("Danish Split", SEED, COMPONENTS)
	assert_not_null(season, "the Danish split save was not created")
	GreeceSplitHarness.bind_save(season.save)
	_seed_fields()


func after_all() -> void:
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


func _seed_fields() -> void:
	for raw in COMPONENTS:
		var cid := str(raw)
		var rows: Array = []
		for row in PLDatabase.rows(
				"SELECT * FROM league_fixture WHERE competition_id = ? AND matchday <= 22 "
				+ "ORDER BY matchday, id;", [cid]):
			var home := str(row["home_club_id"])
			var away := str(row["away_club_id"])
			var home_wins := home < away
			rows.append([
				str(row["id"]), cid, int(row["matchday"]), str(row["kickoff"]),
				str(row["kickoff_time"]), home, away, 1 if home_wins else 0,
				0 if home_wins else 1, "pending", 0, 0, "", 0, int(row["season_index"]),
			])
		assert_eq(rows.size(), 132, "%s pre-split field is not 132 fixtures" % cid)
		pre_rows[cid] = rows


func _prepare(cid: String, mode: String) -> void:
	SplitLock.clear(season, str(DanishSplit.META[cid]))
	PLDatabase.execute("DELETE FROM league_fixture WHERE competition_id = ?;", [cid])
	assert_true(PLDatabase.insert_many("league_fixture", FIXTURE_COLS, pre_rows[cid], "REPLACE"),
		"the %s pre-split fixtures did not insert" % cid)
	var rows: Array = pre_rows[cid]
	var last_id := str((rows[rows.size() - 1] as Array)[0])
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for raw in rows:
		var row: Array = raw
		var keep := mode == "pending" or (mode == "hold" and str(row[0]) == last_id)
		if not keep:
			PLDatabase.execute(
				"UPDATE league_fixture SET status = 'played', home_goals = ?, away_goals = ? "
				+ "WHERE id = ?;", [int(row[7]), int(row[8]), str(row[0])])
	PLDatabase.transaction("COMMIT;")
	season.record.standings.recompute()


func _post_rows(cid: String) -> Array:
	return PLDatabase.rows(
		"SELECT id, home_club_id, away_club_id, matchday FROM league_fixture "
		+ "WHERE competition_id = ? AND matchday > 22;", [cid])


func _position_of(cid: String, club_id: String) -> int:
	for row in season.record.standings.table(cid):
		if str((row as Dictionary)["club_id"]) == club_id:
			return int((row as Dictionary)["position"])
	return -1


func _points_of(cid: String, club_id: String) -> int:
	for row in season.record.standings.table(cid):
		if str((row as Dictionary)["club_id"]) == club_id:
			return int((row as Dictionary)["points"])
	return -1


func test_both_danish_leagues_install_six_six_splits() -> void:
	for cid in COMPONENTS:
		_prepare(str(cid), "played")
		var before = season.record.standings.table(str(cid))
		var points := {}
		for row in before:
			points[str((row as Dictionary)["club_id"])] = int((row as Dictionary)["points"])
		assert_true(DanishSplit.maybe_apply(season, str(cid)), "%s split did not install" % cid)
		assert_false(DanishSplit.maybe_apply(season, str(cid)), "%s split installed twice" % cid)
		var lock := DanishSplit.locked(season.save, str(cid))
		var order: Array = (lock["top"] as Array) + (lock["bottom"] as Array)
		assert_eq(order.size(), 12, "%s bands do not hold twelve clubs" % cid)
		for i in range(12):
			assert_eq(str(order[i]), str((before[i] as Dictionary)["club_id"]),
				"%s place %d moved at the lock" % [cid, i + 1])
			assert_eq(_points_of(str(cid), str(order[i])), int(points[str(order[i])]),
				"%s place %d lost points at the lock" % [cid, i + 1])
		var post := _post_rows(str(cid))
		assert_eq(post.size(), 60, "%s split is not sixty fixtures" % cid)
		var days := {}
		var homes := {}
		for row in post:
			days[int(row["matchday"])] = true
			homes[str(row["home_club_id"])] = int(homes.get(str(row["home_club_id"]), 0)) + 1
		assert_eq(days.size(), 10, "%s split is not ten matchdays" % cid)
		for club_id in order:
			assert_eq(int(homes.get(str(club_id), 0)), 5, "%s %s does not host five" % [cid, club_id])
		assert_eq(GeometrySplitScopes.split_breaches().size(), 0,
			"%s breaches the band oracle" % cid)
		assert_eq(GeometryDanishScopes.breaches().size(), 0,
			"the Danish split owner breaches %s" % cid)


func test_every_pair_meets_home_and_away_after_the_split() -> void:
	_prepare("DSL", "played")
	assert_true(DanishSplit.maybe_apply(season, "DSL"), "the Superliga split did not install")
	var seen := {}
	for row in _post_rows("DSL"):
		var key := "%s>%s" % [str(row["home_club_id"]), str(row["away_club_id"])]
		assert_false(seen.has(key), "%s is hosted twice after the split" % key)
		seen[key] = true
	var lock := DanishSplit.locked(season.save, "DSL")
	for band in ["top", "bottom"]:
		var members: Array = lock[band]
		for a in members:
			for b in members:
				if a == b:
					continue
				assert_true(seen.has("%s>%s" % [str(a), str(b)]),
					"%s never hosts %s after the split" % [str(a), str(b)])


func test_bands_stay_in_order_when_points_cross() -> void:
	_prepare("DSL", "played")
	assert_true(DanishSplit.maybe_apply(season, "DSL"), "the Superliga split did not lock")
	var lock := DanishSplit.locked(season.save, "DSL")
	var sixth := str((lock["top"] as Array)[5])
	var seventh := str((lock["bottom"] as Array)[0])
	PLDatabase.execute(
		"UPDATE league_table SET points = 0 WHERE club_id = ? AND competition_id = 'DSL';",
		[sixth])
	PLDatabase.execute(
		"UPDATE league_table SET points = 999 WHERE club_id = ? AND competition_id = 'DSL';",
		[seventh])
	assert_eq(_position_of("DSL", sixth), 6, "a Championship Group club fell below 6th")
	assert_eq(_position_of("DSL", seventh), 7, "a Qualification Group club rose above 7th")


func test_danish_tiebreak_reads_total_away_goals_before_name() -> void:
	var rows: Array = [
		{"club_id": "X", "club_name": "Alpha", "points": 10, "gf": 5, "ga": 5, "away_gf": 2},
		{"club_id": "Y", "club_name": "Beta", "points": 10, "gf": 5, "ga": 5, "away_gf": 3},
	]
	var order := LadderTiebreak.sort_table("DSL", rows, season.save.rules_for("DSL")).map(
		func(row: Dictionary) -> String: return str(row["club_id"]))
	assert_eq(order, ["Y", "X"], "total away goals did not split the level clubs")


func test_the_split_waits_for_matchday_22() -> void:
	_prepare("DSL", "pending")
	assert_false(DanishSplit.maybe_apply(season, "DSL"), "the split locked before matchday 22")
	assert_true(DanishSplit.locked(season.save, "DSL").is_empty(), "a lock was written early")
	assert_eq(_post_rows("DSL").size(), 0, "post-split fixtures appeared early")


func test_maybe_apply_for_installs_the_split() -> void:
	_prepare("DSL", "played")
	assert_true(LeagueSplits.maybe_apply_for(season, "DSL"), "maybe_apply_for did not install")
	assert_eq(_post_rows("DSL").size(), 60, "maybe_apply_for did not install the split")


func test_reopen_reinstalls_from_the_lock() -> void:
	_prepare("DSL", "played")
	assert_true(DanishSplit.maybe_apply(season, "DSL"), "the Superliga split did not lock")
	PLDatabase.execute(
		"DELETE FROM league_fixture WHERE competition_id = 'DSL' AND matchday > 22;")
	assert_false(SplitLock.post_installed(season, "DSL", 22), "the post-split fixtures remained")
	LeagueSplits.recover(season)
	assert_eq(_post_rows("DSL").size(), 60, "reopen did not restore sixty fixtures")
	assert_true(bool(DanishSplit.locked(season.save, "DSL").get("settled", false)),
		"reopen did not settle the lock")


func test_archive_clear_drops_both_locks() -> void:
	_prepare("DSL", "played")
	assert_true(DanishSplit.maybe_apply(season, "DSL"), "the Superliga split did not lock")
	season.save.put_meta("split_lock_dsl2", "{}")
	season.save.put_meta("split_lock_dsl", "{\"settled\":true}")
	SeasonArchive.clear_live(season)
	assert_true(DanishSplit.locked(season.save, "DSL").is_empty(), "the archive kept the DSL lock")
	assert_true(DanishSplit.locked(season.save, "DSL2").is_empty(), "the archive kept the DSL2 lock")


func test_the_oracle_flags_a_missing_lock_and_a_cross_group_fixture() -> void:
	for cid in COMPONENTS:
		_prepare(str(cid), "played")
	DanishSplit.clear(season)
	assert_true(GeometrySplitScopes.split_breaches().size() > 0,
		"a complete field without a lock passed the oracle")
	assert_true(GeometryDanishScopes.breaches().size() > 0,
		"the Danish split owner passed a complete field without a lock")
	assert_true(DanishSplit.maybe_apply(season, "DSL"), "the Superliga split did not lock")
	assert_true(DanishSplit.maybe_apply(season, "DSL2"), "the Betinia Liga split did not lock")
	var lock := DanishSplit.locked(season.save, "DSL")
	var row: Dictionary = _post_rows("DSL")[0]
	var outsider := str((lock["bottom"] as Array)[0]) \
		if (lock["top"] as Array).has(str(row["home_club_id"])) else str((lock["top"] as Array)[0])
	PLDatabase.execute("UPDATE league_fixture SET away_club_id = ? WHERE id = ?;",
		[outsider, str(row["id"])])
	assert_true(GeometrySplitScopes.split_breaches().size() > 0,
		"a fixture across the groups passed the oracle")


func test_denmark_swaps_directly_and_keeps_its_closed_floor() -> void:
	assert_false(DanishSplit.maybe_apply(season, "PL"),
		"a non-Danish competition applied the Danish split")
	assert_true(LeagueDirectSwap.tiers().has(["DSL", "DSL2"]),
		"the direct swap does not pair the Danish tiers")
	var dsl2: Dictionary = season.save.rules_for("DSL2")
	assert_eq(int(dsl2.get("promotion_places", 0)), 2, "Betinia Liga no longer promotes two")
	assert_eq(int(dsl2.get("floor_places", 0)), 2, "the Betinia Liga closed floor moved")
	var dsl: Dictionary = season.save.rules_for("DSL")
	assert_eq(int(dsl.get("relegation_places", 0)), 2, "the Superliga bottom two moved")


func test_the_danish_tiers_keep_their_split_settings() -> void:
	var dsl: Dictionary = season.save.rules_for("DSL")
	var dsl2: Dictionary = season.save.rules_for("DSL2")
	assert_eq(int(dsl.get("split_after", 0)), 22, "the Superliga split moved off matchday 22")
	assert_eq(int(dsl2.get("split_after", 0)), 22, "the Betinia Liga split moved off matchday 22")
