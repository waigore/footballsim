extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_rules_split")
var CACHE_DIR := TestScratch.dir("cache_test_rules_split")
const SEED := 2416
const ID := "C-GEOM-25"
const PLANT_PATH := "res://data/season_geometry_plants.json"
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
	"SSL": {"pre": 198, "bands": [6, 6], "legs": 1},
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


func _report() -> Array:
	return GeometryRulesSplitScopes.split_breaches()


func _ids(found: Array) -> Array:
	var out: Array = []
	for item in found:
		out.append(str((item as Dictionary).get("id", "")))
	return out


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
	assert_true(GeometryRulesSplitScopes.lock_breaches(CID, season.save.rules_for(CID), lock,
		post).is_empty(), "the installed split broke C-GEOM-25")
	assert_false(_ids(_report()).has(
		ID), "the clean split scan reported C-GEOM-25")
	assert_true(LeagueSplits.settle(season), "the split did not settle")
	assert_false(LeagueSplits.settle(season), "the split settled twice")


func test_the_halved_carry_math_is_checked() -> void:
	_prepare()
	assert_true(RulesSplit.apply(season, CID), "the custom split did not install")
	var regular := GeometryRulesSplitScopes.regular_points(CID, AFTER, CUSTOM)
	assert_eq(regular.size(), 12, "the pre-split field has no club points")
	var lock := LeagueStandingsLocks.lock_of(season.save, CID)
	var post := PLDatabase.rows("SELECT home_club_id, away_club_id FROM league_fixture "
		+ "WHERE competition_id = ? AND matchday > ?;", [CID, AFTER])
	assert_true(GeometryRulesSplitScopes.lock_breaches(CID, CUSTOM, lock, post, regular)
		.is_empty(), "the clean halved carry reported a breach")
	var first := str((lock["band1"] as Array)[0])
	var broken: Dictionary = lock.duplicate(true)
	var deltas: Dictionary = (broken["pts_delta"] as Dictionary).duplicate(true)
	deltas[first] = int(deltas[first]) + 1
	broken["pts_delta"] = deltas
	assert_false(GeometryRulesSplitScopes.lock_breaches(CID, CUSTOM, broken, post, regular)
		.is_empty(), "a wrong halved carry was not caught")
	var extra: Dictionary = lock.duplicate(true)
	extra["pts_delta"] = {"ghost": -4}
	assert_false(GeometryRulesSplitScopes.lock_breaches(CID, CUSTOM, extra, post, regular)
		.is_empty(), "a phantom carry was not caught")
	var full: Dictionary = CUSTOM.duplicate()
	full["split_points"] = "full"
	var clean_full: Dictionary = lock.duplicate(true)
	clean_full.erase("pts_delta")
	assert_true(GeometryRulesSplitScopes.lock_breaches(CID, full, clean_full, post, regular)
		.is_empty(), "a full-points split reported a carry breach")
	assert_false(GeometryRulesSplitScopes.lock_breaches(CID, full, lock, post, regular)
		.is_empty(), "a full-points split kept a halved carry")


func test_the_split_plant_trips_its_predicate() -> void:
	_prepare()
	assert_true(RulesSplit.apply(season, CID), "the custom split did not install")
	var corpus: Variant = JSON.parse_string(FileAccess.get_file_as_string(PLANT_PATH))
	var spec := {}
	for raw in (corpus as Dictionary).get("plants", []):
		if str((raw as Dictionary).get("name", "")) == "rules_split_cross_band":
			spec = raw
	assert_false(spec.is_empty(), "the corpus lost its rules split plant")
	for step in spec["sql"]:
		PLDatabase.execute(str((step as Dictionary)["sql"]))
	PLDatabase.invalidate_caches()
	assert_true(_ids(_report()).has(
		ID), "the planted cross-band fixture was not caught")
	_prepare()
	PLDatabase.execute("UPDATE save_meta SET value = '' WHERE key = ?;",
		[LeagueStandingsLocks.meta_of(CID)])
	season.save.reload()
	assert_true(_ids(_report()).has(
		ID), "a finished field without a lock was not caught")


func test_the_carry_plant_trips_its_predicate() -> void:
	_prepare()
	assert_true(RulesSplit.apply(season, CID), "the custom split did not install")
	assert_false(_ids(_report()).has(ID), "the clean split scan reported C-GEOM-25")
	var corpus: Variant = JSON.parse_string(FileAccess.get_file_as_string(PLANT_PATH))
	var spec := {}
	for raw in (corpus as Dictionary).get("plants", []):
		if str((raw as Dictionary).get("name", "")) == "rules_split_bad_carry":
			spec = raw
	assert_false(spec.is_empty(), "the corpus lost its carry plant")
	for step in spec["sql"]:
		PLDatabase.execute(str((step as Dictionary)["sql"]))
	PLDatabase.invalidate_caches()
	season.save.reload()
	assert_true(_ids(_report()).has(ID), "the planted wrong carry was not caught")


func test_seeded_fuzz_agrees_with_the_oracle() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	for i in range(80):
		var size: int = [2, 3, 4, 6][rng.randi_range(0, 3)]
		var count := rng.randi_range(2, 4)
		var halved := rng.randi_range(0, 1) == 1
		var rules := {"clubs": size * count, "split_after": 10, "split_size": size,
			"matchdays": 10 + rng.randi_range(1, 2 * size),
			"split_points": "halved" if halved else "full"}
		var ids: Array = []
		var regular := {}
		var deltas := {}
		for k in range(size * count):
			ids.append("c%02d" % k)
			regular["c%02d" % k] = rng.randi_range(0, 12)
		for club_id in regular:
			var reg := int(regular[club_id])
			deltas[club_id] = int((reg + 1) / 2) - reg if halved else 0
		var lock := {"pts_delta": deltas}
		var post: Array = []
		var legs := RulesSplit.legs(rules, RulesSplit.sizes(rules))
		for b in range(count):
			var members: Array = ids.slice(b * size, (b + 1) * size)
			lock["band%d" % (b + 1)] = members
			for round in FixtureCalendar.pairings(members):
				for pair in round:
					for leg in range(legs):
						post.append({"home_club_id": pair[leg], "away_club_id": pair[1 - leg]})
		var clean := GeometryRulesSplitScopes.lock_breaches("F%d" % i, rules, lock, post,
			regular)
		assert_true(clean.is_empty(), "fuzz %d: a clean split reported %s" % [i, str(clean)])
		var broken := post.duplicate()
		match rng.randi_range(0, 3):
			0:
				broken.append({"home_club_id": ids[0], "away_club_id": ids[ids.size() - 1]})
			1:
				broken.pop_back()
			2:
				(lock["band2"] as Array).append(ids[0])
			3:
				var wrong: Dictionary = deltas.duplicate(true)
				var pick := str(ids[rng.randi_range(0, ids.size() - 1)])
				wrong[pick] = int(wrong[pick]) + 1
				lock["pts_delta"] = wrong
		assert_false(GeometryRulesSplitScopes.lock_breaches("F%d" % i, rules, lock, broken,
			regular).is_empty(), "fuzz %d: a broken split read green" % i)
