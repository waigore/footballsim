extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_rules_split")
var CACHE_DIR := TestScratch.dir("cache_test_rules_split")
const SEED := 2416
const CID := "CSP"
const AFTER := 22
const FIXTURE_COLS := [
	"id", "competition_id", "matchday", "kickoff", "kickoff_time",
	"home_club_id", "away_club_id", "home_goals", "away_goals", "status",
	"watched", "suggested", "stage", "leg", "season_index",
]
const CUSTOM := {"kind": "league", "clubs": 12, "matchdays": 32, "split_after": AFTER,
	"split_size": 4, "split_points": "halved", "season_start": "2026-07-24"}
const SHIPPED := {
	"SPL": {"pre": 198, "bands": [6, 6], "legs": 1},
	"GSL": {"pre": 182, "bands": [4, 4, 6], "legs": 2},
	"CZ1": {"pre": 240, "bands": [6, 4, 6], "legs": 1},
	"ABL": {"pre": 132, "bands": [6, 6], "legs": 2},
	"KL1": {"pre": 198, "bands": [6, 6], "legs": 1},
}

var season = null
var clubs: Array = []
var pre_rows: Array = []


func before_all() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	season = TestAfcMint.create("Rules Split", SEED, ["ABL"], false)
	assert_not_null(season, "the split save was not created")
	_relabel()
	_seed_field()


func after_all() -> void:
	if season != null:
		season.close()
		season = null
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()


func _clean() -> void:
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		return
	for name in DirAccess.get_files_at(SAVE_DIR):
		if name.ends_with(".sqlite"):
			DirAccess.remove_absolute(SAVE_DIR.path_join(name))


func _relabel() -> void:
	PLDatabase.execute("INSERT OR REPLACE INTO competition (id, name, short_name, season_label, "
		+ "country, rules) VALUES (?, 'Custom Split', 'CSP', '2026-27', 'Atlantis', ?);",
		[CID, JSON.stringify(CUSTOM)])
	for table in ["club", "league_fixture"]:
		PLDatabase.execute("UPDATE %s SET competition_id = ? WHERE competition_id = 'ABL';" % table,
			[CID])
	PLDatabase.execute("UPDATE league_rules SET competition_id = ? WHERE competition_id = 'ABL';",
		[CID])
	PLDatabase.execute("UPDATE save_competition SET competition_id = ? "
		+ "WHERE competition_id = 'ABL';", [CID])
	PLDatabase.invalidate_caches()
	season.save.reload()
	for row in PLDatabase.rows("SELECT id FROM club WHERE competition_id = ? ORDER BY id;", [CID]):
		clubs.append(str(row["id"]))
	assert_eq(clubs.size(), 12, "the custom league is not 12 clubs")
	assert_true(season.save.actives.has(CID), "the custom league is not active")


func _seed_field() -> void:
	var rounds: Array = SplitLock.double(FixtureCalendar.pairings(clubs))
	for r in range(rounds.size()):
		for pair in (rounds[r] as Array):
			var home := str((pair as Array)[0])
			var away := str((pair as Array)[1])
			var home_wins := clubs.find(home) < clubs.find(away)
			pre_rows.append([
				"csp-md%02d-%s-%s" % [r + 1, home, away], CID, r + 1,
				FixtureCalendar.add_days("2026-07-24", r * 7), "15:00", home, away,
				1 if home_wins else 0, 0 if home_wins else 1, "played", 0, 0, "", 0,
				season.save.season_index(),
			])


func _prepare() -> void:
	RulesSplit.clear(season)
	PLDatabase.execute("DELETE FROM league_fixture WHERE competition_id = ?;", [CID])
	assert_true(PLDatabase.insert_many("league_fixture", FIXTURE_COLS, pre_rows, "REPLACE"),
		"the pre-split fixtures did not insert")
	season.record.standings.recompute()


func test_the_rules_describe_every_shipped_split() -> void:
	for cid in SHIPPED:
		var want: Dictionary = SHIPPED[cid]
		var rules := LeagueRulesStore.declared(str(cid))
		var sizes := RulesSplit.sizes(rules)
		assert_eq(sizes.values(), want["bands"], "%s bands drifted" % str(cid))
		assert_eq(RulesSplit.legs(rules, sizes), int(want["legs"]), "%s legs drifted" % str(cid))
		assert_eq(int(RulesSplit.spec(str(cid), rules)["pre"]), int(want["pre"]),
			"%s pre-split count drifted" % str(cid))
		assert_false(RulesSplit.handles(str(cid), rules), "%s left its shipped module" % str(cid))
		assert_eq(LeagueStandingsLocks.meta_of(str(cid)), LeagueStandingsLocks.SPLIT_META[cid],
			"%s lock key moved" % str(cid))


func test_custom_rules_shape_bands_and_meta() -> void:
	assert_true(RulesSplit.handles(CID, CUSTOM), "a custom split was not handled")
	assert_false(RulesSplit.handles(CID, {"clubs": 12}), "a league without a split was handled")
	assert_eq(RulesSplit.sizes(CUSTOM), {"band1": 4, "band2": 4, "band3": 4}, "size bands drifted")
	assert_eq(RulesSplit.sizes({"clubs": 10, "split_bands": [6, 4]}), {"band1": 6, "band2": 4},
		"declared bands drifted")
	assert_eq(RulesSplit.legs(CUSTOM, RulesSplit.sizes(CUSTOM)), 2, "the post-split legs drifted")
	assert_eq(LeagueStandingsLocks.meta_of(CID), "split_lock_csp", "the custom lock key drifted")
	assert_eq(RulesSplit.halved([{"club_id": "a", "points": 41}, {"club_id": "b", "points": 40}]),
		{"a": -20, "b": -20}, "halved points drifted")
	assert_eq(TffHeadToHead.bands({"band1": ["a"], "band2": ["b"], "band3": ["c"]}),
		[["a"], ["b"], ["c"]], "numbered bands were not read in order")


func test_the_pre_split_calendar_stops_at_split_after() -> void:
	var rules := CUSTOM.duplicate()
	rules["split_after"] = 33
	var rows := FixtureCalendar.generate(clubs, rules.merged({"fill_to_matchdays": true,
		"matchdays": 33}, true), SEED, CID)
	var capped := RulesSplit.pre_split("generated", rules, SEED, CID)
	assert_eq(capped.size(), 6 * 33, "the triple round-robin was not 198 fixtures")
	assert_eq(capped.size(), rows.size(), "the capped calendar drifted from the generator")
	rules["split_after"] = 15
	capped = RulesSplit.pre_split("generated", rules, SEED, CID)
	var deepest := 0
	for row in capped:
		deepest = maxi(deepest, int((row as Dictionary)["matchday"]))
	assert_eq(deepest, 15, "the calendar ran past split_after")
	assert_eq(capped.size(), 6 * 15, "the capped calendar lost fixtures")


func test_a_custom_split_locks_bands_and_halves_points() -> void:
	_prepare()
	var before: Array = season.record.standings.table(CID)
	assert_true(LeagueSplits.maybe_apply_for(season, CID), "the custom split did not install")
	assert_false(RulesSplit.apply(season, CID), "the custom split installed twice")
	var lock := LeagueStandingsLocks.lock_of(season.save, CID)
	assert_eq(str(lock.get("competition_id", "")), CID, "the lock lost its competition")
	var order: Array = []
	for band in ["band1", "band2", "band3"]:
		assert_eq((lock[band] as Array).size(), 4, "%s is not four clubs" % band)
		order.append_array(lock[band])
	var after: Array = season.record.standings.table(CID)
	for i in range(12):
		var was: Dictionary = before[i]
		assert_eq(str(order[i]), str(was["club_id"]), "place %d moved at the lock" % (i + 1))
		var now: Dictionary = after[i]
		assert_eq(int(now["points"]), int((int(was["points"]) + 1) / 2),
			"place %d was not halved" % (i + 1))
	var post := PLDatabase.rows("SELECT home_club_id, away_club_id FROM league_fixture "
		+ "WHERE competition_id = ? AND matchday > ?;", [CID, AFTER])
	assert_eq(post.size(), 36, "three double round-robins of four are not 36 fixtures")
	for fx in post:
		var home := order.find(str((fx as Dictionary)["home_club_id"]))
		var away := order.find(str((fx as Dictionary)["away_club_id"]))
		assert_eq(int(home / 4), int(away / 4), "a post-split fixture crossed the bands")
	assert_true(LeagueSplits.settle(season), "the split did not settle")
	assert_false(LeagueSplits.settle(season), "the split settled twice")
