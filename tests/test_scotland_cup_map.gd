extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_scotland_cup_map")
var CACHE_DIR := TestScratch.dir("cache_test_scotland_cup_map")
const SEED := 9292
const SCOTTISH := ["SPL", "SCH"]

var season = null


func before_all() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	season = TestCupMint.create("Scottish Cup Map", "generated", "fixture_days", SEED,
		SCOTTISH, true, ["Scotland"])


func after_all() -> void:
	if season != null:
		season.close()
		season = null
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func _clean() -> void:
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		return
	for name in DirAccess.get_files_at(SAVE_DIR):
		if name.ends_with(".sqlite"):
			DirAccess.remove_absolute(SAVE_DIR.path_join(name))


func _rules(competition_id: String) -> Dictionary:
	var rules: Variant = PLRepository.shared().competition(competition_id).get("rules", {})
	return rules if rules is Dictionary else {}


func _rounds(competition_id: String) -> Array:
	var rounds: Variant = _rules(competition_id).get("rounds", [])
	return rounds if rounds is Array else []


func _round_rule(competition_id: String, round_id: String) -> Dictionary:
	for row in _rounds(competition_id):
		if str((row as Dictionary).get("id", "")) == round_id:
			return row
	return {}


func _entrants(competition_id: String, round_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT member_id FROM competition_member WHERE competition_id = ? "
			+ "AND member_kind = 'club' AND role = ? ORDER BY member_id;",
			[competition_id, round_id]):
		out.append(str(row["member_id"]))
	return out


func test_the_seed_ships_the_scottish_cups() -> void:
	for competition_id in ["SCUP", "SLC"]:
		var row := PLDatabase.row(
			"SELECT 1 AS n FROM competition WHERE id = ?;", [competition_id])
		assert_false(row.is_empty(), "the seed carries no %s" % competition_id)
	assert_eq(PLRepository.shared().competition_kind("SCUP"), "cup",
		"the Scottish Cup is not a cup")
	assert_eq(PLRepository.shared().competition_kind("SLC"), "cup",
		"the Scottish League Cup is not a cup")
	assert_eq(PLRepository.shared().competition_kind("SCO"), "supercup",
		"Portugal's Supertaça is not a supercup")


func test_the_scottish_cup_is_six_rounds() -> void:
	var rounds := _rounds("SCUP")
	assert_eq(rounds.size(), 6, "the Scottish Cup is not six rounds")
	var want := ["R1", "R32", "R16", "QF", "SF", "F"]
	for i in range(want.size()):
		assert_eq(str((rounds[i] as Dictionary)["id"]), str(want[i]),
			"the Scottish Cup round order moved")
	var entrants: Dictionary = _rules("SCUP").get("entrants", {})
	assert_eq(int(entrants.get("R1", 0)), 40, "the opening round is not forty")
	assert_eq(int(entrants.get("R32", 0)), 12, "the round of 32 pool is not twelve")


func test_the_scottish_cup_uses_open_draw_and_hampden() -> void:
	assert_eq(str(_round_rule("SCUP", "R1").get("host", "")), "draw",
		"the opening round is not an open draw")
	assert_eq(str(_round_rule("SCUP", "SF").get("host", "")), "neutral",
		"the semi-finals are not neutral")
	assert_eq(str(_round_rule("SCUP", "F").get("host", "")), "neutral",
		"the final is not neutral")
	assert_eq(str(_round_rule("SCUP", "F").get("venue", "")), "Hampden Park",
		"the final is not at Hampden")
	assert_eq(str(_round_rule("SCUP", "SF").get("venue", "")), "Hampden Park",
		"the semis are not at Hampden")


func test_the_league_cup_is_five_rounds_with_no_europe() -> void:
	var rounds := _rounds("SLC")
	assert_eq(rounds.size(), 5, "the League Cup is not five rounds")
	var want := ["R1", "R16", "QF", "SF", "F"]
	for i in range(want.size()):
		assert_eq(str((rounds[i] as Dictionary)["id"]), str(want[i]),
			"the League Cup round order moved")
	var entrants: Dictionary = _rules("SLC").get("entrants", {})
	assert_eq(int(entrants.get("R1", 0)), 22, "the opening round is not twenty-two")
	assert_eq(int(entrants.get("R16", 0)), 5, "the UEFA-bye round is not five")
	assert_true((_rules("SLC").get("europe", {}) as Dictionary).is_empty(),
		"the League Cup carries a European slot")
	assert_eq(str(_round_rule("SLC", "F").get("host", "")), "neutral",
		"the League Cup final is not neutral")


func test_the_cups_activate_for_a_scottish_save() -> void:
	for competition_id in ["SCUP", "SLC"]:
		var row := PLDatabase.row(
			"SELECT COUNT(*) AS n FROM cup_round WHERE competition_id = ?;", [competition_id])
		assert_true(int(row.get("n", 0)) > 0, "%s did not activate" % competition_id)
	assert_true(PLRepository.shared().cups().any(func(row):
		return str((row as Dictionary).get("country", "")) == "Scotland"),
		"Scotland is not a cup country")


func test_the_season_one_pool_matches_the_field() -> void:
	var scup_r1 := _entrants("SCUP", "R1")
	var scup_r32 := _entrants("SCUP", "R32")
	assert_eq(scup_r1.size(), 40, "the Scottish Cup's opening round is not forty")
	assert_eq(scup_r32.size(), 12, "the Scottish Cup's round of 32 is not twelve")
	var scup_seen := {}
	for club_id in scup_r1 + scup_r32:
		assert_false(scup_seen.has(str(club_id)), "%s enters the Scottish Cup twice" % club_id)
		scup_seen[str(club_id)] = true
	var slc_r1 := _entrants("SLC", "R1")
	var slc_r16 := _entrants("SLC", "R16")
	assert_eq(slc_r1.size(), 22, "the League Cup's opening round is not twenty-two")
	assert_eq(slc_r16.size(), 5, "the League Cup's UEFA byes are not five")
	var slc_seen := {}
	for club_id in slc_r1 + slc_r16:
		assert_false(slc_seen.has(str(club_id)), "%s enters the League Cup twice" % club_id)
		slc_seen[str(club_id)] = true
	for club_id in slc_r16:
		assert_true(scup_seen.has(str(club_id)), "a League Cup bye is not a seeded club")


func _open_season(name: String, calendar_mode: String, competitions: Array,
		cups: bool = false, countries: Array = []):
	var created = TestCupMint.create(name, calendar_mode, "fixture_days", SEED, competitions,
		cups, countries)
	assert_not_null(created, "the %s save was not created" % name)
	return created


func _restore_original() -> void:
	if season != null:
		season.save.ensure_open()
	PLRepository.shared().invalidate()
	PLDatabase.invalidate_caches()


func _all_members(competition_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT member_id FROM competition_member WHERE competition_id = ? "
			+ "AND member_kind = 'club' ORDER BY member_id;", [competition_id]):
		out.append(str(row["member_id"]))
	return out


func _tier_mix(competition_id: String, role: String) -> Dictionary:
	var out := {}
	for row in PLDatabase.rows(
			"SELECT cl.competition_id AS comp, COUNT(*) AS n FROM competition_member m "
			+ "JOIN club cl ON cl.id = m.member_id WHERE m.competition_id = ? AND m.role = ? "
			+ "AND m.member_kind = 'club' GROUP BY 1;", [competition_id, role]):
		out[str(row["comp"])] = int(row["n"])
	return out


func _assert_partial_cup_fields(label: String) -> void:
	var scup := _all_members("SCUP")
	var slc := _all_members("SLC")
	assert_eq(scup.size(), 52, "%s: the Scottish Cup is not 52 clubs" % label)
	assert_eq(slc.size(), 27, "%s: the League Cup is not 27 clubs" % label)
	var seen := {}
	for club_id in scup:
		assert_false(seen.has(club_id), "%s: %s enters the Scottish Cup twice" % [label, club_id])
		seen[club_id] = true
	seen = {}
	for club_id in slc:
		assert_false(seen.has(club_id), "%s: %s enters the League Cup twice" % [label, club_id])
		seen[club_id] = true
	assert_eq(_entrants("SCUP", "R1").size(), 40, "%s: the Scottish Cup R1 is not 40" % label)
	assert_eq(_entrants("SCUP", "R32").size(), 12, "%s: the Scottish Cup R32 is not 12" % label)
	assert_eq(_entrants("SLC", "R1").size(), 22, "%s: the League Cup R1 is not 22" % label)
	assert_eq(_entrants("SLC", "R16").size(), 5, "%s: the League Cup byes are not 5" % label)
	assert_eq(_tier_mix("SCUP", "R1"), {"SCH": 10, "SL1": 10, "SL2": 10, "SCUP": 10},
		"%s: the Scottish Cup R1 is not the four agreed tiers" % label)
	assert_eq(_tier_mix("SCUP", "R32"), {"SPL": 12},
		"%s: the Scottish Cup R32 is not the twelve Premiership clubs" % label)
	assert_eq(_tier_mix("SLC", "R1"), {"SCH": 10, "SL1": 5, "SPL": 7},
		"%s: the League Cup R1 is not the agreed real-club mix" % label)
	assert_eq(_tier_mix("SLC", "R16"), {"SPL": 5},
		"%s: the League Cup byes are not five Premiership clubs" % label)


func test_partial_saves_populate_both_scottish_cups_without_duplicates() -> void:
	for raw in [["SPL"], ["SPL", "SCH", "SL1"]]:
		var slice: Array = raw
		var label := "+".join(PackedStringArray(slice))
		var created = _open_season("Partial Cups %s" % label, "generated", slice, true,
			["Scotland"])
		_assert_partial_cup_fields(label)
		created.close()
	_restore_original()


func test_a_real_calendar_scottish_lower_save_installs_the_seeded_fixtures() -> void:
	var created = _open_season("Real Scottish Lower", "real", ["SL1", "SL2"])
	for cid in ["SL1", "SL2"]:
		var rows := PLDatabase.rows(
			"SELECT id, matchday FROM league_fixture WHERE competition_id = ?;", [cid])
		assert_eq(rows.size(), 180, "%s real save lost fixtures" % cid)
		var matchdays := {}
		for row in rows:
			assert_true(str(row["id"]).begins_with("real-" + str(cid).to_lower()),
				"%s real save fell back to generated fixtures" % cid)
			matchdays[int(row["matchday"])] = true
		assert_eq(matchdays.size(), 36, "%s real save is not 36 matchdays" % cid)
	created.close()
	_restore_original()
