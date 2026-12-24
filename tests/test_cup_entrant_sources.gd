extends GdToolsTest


const CACHE_DIR := "cache_cup_entrant_sources"
const CUP := "CCX"

var db_dir := ""


func before_all() -> void:
	db_dir = TestScratch.dir(CACHE_DIR)
	PLDatabase.cache_dir = db_dir
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	PLDatabase.execute("CREATE TABLE IF NOT EXISTS season_archive (season_index INTEGER, "
		+ "competition_id TEXT, position INTEGER, club_id TEXT);")


func after_all() -> void:
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	TestScratch.clear(db_dir)


func _clubs(league_id: String) -> Array:
	return LeagueCupPoolRows.tier(league_id, -1)


func _rules(extra: Array = []) -> Dictionary:
	var spl := _clubs("SPL")
	var sources: Array = [
		{"round": "R2", "kind": "all_of_league", "competitions": ["SPL"]},
		{"round": "R1", "kind": "top_n_of_league", "competition": "SCH", "n": 4},
		{"round": "R1", "kind": "tier_range", "country": "Scotland", "from": 3, "to": 4},
		{"round": "R1", "kind": "explicit_clubs", "clubs": [spl[0], _clubs("PL")[0]]},
		{"round": "R1", "kind": "cup_winner", "competition": "SCUP",
			"fallback": {"competition": "SCH", "rank": 1}},
		{"round": "R1", "kind": "stub_pool", "nation": "AUT", "count": 3},
	]
	sources.append_array(extra)
	return {"kind": "cup", "entrant_sources": sources}


func test_shipped_cups_keep_their_built_in_pools() -> void:
	for row in PLRepository.shared().cups():
		assert_false(CupEntrantSources.owns(str(row.get("id", ""))),
			"%s grew entrant sources" % str(row.get("id", "")))
	assert_eq(LeagueCup.tier_of(str(_clubs("PL")[0])), 1, "a Premier League club left tier 1")
	assert_eq(LeagueCup.tier_of(str(_clubs("SL1")[0])), 3,
		"League One did not read its tier from the pyramid registry")


func test_sources_resolve_rounds_without_double_entry() -> void:
	var rows := CupEntrantSources.rows(CUP, -1, {}, _rules())
	var by_round := {"R1": [], "R2": []}
	var seen := {}
	for row in rows:
		var club := str((row as Dictionary)["club"])
		assert_false(seen.has(club), "%s entered twice" % club)
		seen[club] = true
		(by_round[str(row["role"])] as Array).append(club)
		assert_eq(str(row["comp"]), CUP, "a row left the cup")
	assert_eq((by_round["R2"] as Array).size(), 12, "the round of the top flight is not twelve")
	assert_eq((by_round["R1"] as Array).size(), 4 + 20 + 1 + 1 + 3,
		"round one lost a source or kept a double entry")
	var sch := _clubs("SCH")
	assert_true((by_round["R1"] as Array).has(str(sch[4])),
		"the cup-winner fallback did not walk past the clubs already entered")
	assert_false((by_round["R1"] as Array).has(str(_clubs("SPL")[0])),
		"an explicit club already in the top flight round was entered again")


func test_a_known_cup_winner_takes_the_slot() -> void:
	var champion := str(_clubs("SL2")[0])
	var outsider := str(_clubs("CH")[0])
	var rows := CupEntrantSources.rows(CUP, -1, {"SCUP": outsider}, _rules())
	var clubs: Array = rows.map(func(row): return str((row as Dictionary)["club"]))
	assert_true(clubs.has(outsider), "the cup winner was not entered")
	assert_false(clubs.has(str(_clubs("SCH")[4])), "the fallback ran despite a winner")
	rows = CupEntrantSources.rows(CUP, -1, {"SCUP": champion}, _rules())
	clubs = rows.map(func(row): return str((row as Dictionary)["club"]))
	assert_true(clubs.has(str(_clubs("SCH")[4])),
		"a winner already entered did not hand the slot to the fallback")


func test_a_sourced_cup_activates_from_its_leagues() -> void:
	var rules := _rules()
	assert_true(CupEntrantSources.active(["SCH"], CUP, rules), "a named league did not activate")
	assert_false(CupEntrantSources.active(["PL"], CUP, rules), "an unnamed league activated")
	var invited := {"entrant_sources": [{"round": "R1", "kind": "explicit_clubs",
		"clubs": ["x", "y"]}]}
	assert_true(CupEntrantSources.active([], CUP, invited), "an invitation cup stayed dark")
	assert_false(CupEntrantSources.active(["PL"], CUP, {"kind": "cup"}),
		"a cup without sources activated")
	assert_eq(CupEntrantSources.leagues_of({"kind": "tier_range", "country": "Scotland",
		"from": 2, "to": 3}), ["SCH", "SL1"], "the tier range read another slice")
	assert_eq(CupEntrantSources.label({"kind": "stub_pool"}), "STUB SLOT", "stub label drifted")
