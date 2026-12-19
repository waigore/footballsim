extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_greece_market")
var CACHE_DIR := TestScratch.dir("cache_test_greece_market")
const SEED := 8126
const PRISTINE := "_pristine.sqlite"

var slug := ""


func before_all() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var built := LeagueSeason.create("Greek Market Probe", "generated", "fixture_days", SEED,
		["GSL", "GSL2"])
	assert_not_null(built, "the Greek market season was not created")
	slug = built.save.slug
	TestSeasonMint.snapshot(built, SAVE_DIR, PRISTINE)
	built.close()


func after_all() -> void:
	_clean()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		return
	for name in DirAccess.get_files_at(SAVE_DIR):
		if name.ends_with(".sqlite"):
			DirAccess.remove_absolute(SAVE_DIR.path_join(name))


func _fresh() -> LeagueSeason:
	var season := TestSeasonMint.restore(SAVE_DIR, slug, PRISTINE)
	assert_not_null(season, "the Greek market probe did not reopen")
	return season


func test_the_matchday_bench_keeps_the_five_non_eu_sheet_cap() -> void:
	var current := _fresh()
	var club := str(TeamData.team_ids("GSL")[0])
	var other := str(TeamData.team_ids("GSL")[1])
	PLDatabase.execute("UPDATE player SET nationality = 'GRE' WHERE club_id = ?;", [club])
	var team := PLRepository.shared().team(club)
	var starters: Array = team["starters"]
	var bench: Array = team["bench"]
	assert_gte(bench.size(), 6, "the club has too few bench players")
	var foreign := {}
	var strongest := ""
	var strongest_ovr := -1
	for i in range(2):
		var sid := str((starters[i] as Dictionary)["id"])
		PLDatabase.execute("UPDATE player SET nationality = 'BRA' WHERE id = ?;", [sid])
	for i in range(6):
		var bid := str((bench[i] as Dictionary)["id"])
		PLDatabase.execute("UPDATE player SET nationality = 'BRA' WHERE id = ?;", [bid])
		foreign[bid] = true
		var ovr := int((bench[i] as Dictionary).get("ovr", 0))
		if ovr > strongest_ovr:
			strongest_ovr = ovr
			strongest = bid
	PLRepository.shared().invalidate()
	var rules := MatchBenchRules.for_fixture("GSL", "", 1, true, {},
		{"id": "gre-bench", "home_club_id": club, "away_club_id": other})
	var out := TestMatchEnvelope.bench_facts(SEED, club, other, rules)
	var named: Array = out["named_bench"]
	var named_non_eu := 0
	var kept_strongest := false
	for id in named:
		if foreign.has(str(id)):
			named_non_eu += 1
			if str(id) == strongest:
				kept_strongest = true
	assert_lte(named_non_eu, 3,
		"the named bench carried more non-EU players than the five-player sheet allows")
	assert_true(kept_strongest, "the matchday cap dropped the strongest non-EU bench player")
	current.close()


func test_repair_sheds_excess_non_eu_and_admit_reads_the_birth_cutoff() -> void:
	var current := _fresh()
	var club := str(TeamData.team_ids("GSL")[0])
	PLDatabase.execute(
		"DELETE FROM player_registration WHERE club_id = ? AND competition_id = 'GSL';",
		[club])
	var team := PLRepository.shared().team(club)
	var pool: Array = []
	pool.append_array(team["starters"])
	pool.append_array(team["bench"])
	var outfield: Array = []
	for player in pool:
		if str((player as Dictionary).get("role", "")) != "GK":
			outfield.append(player)
	assert_gte(outfield.size(), 10, "the Greek club has too few outfield players")
	for i in range(9):
		var pid := str((outfield[i] as Dictionary)["id"])
		var dob := "1990-01-01" if i < 6 else "2008-01-01"
		var age := 36 if i < 6 else 18
		PLDatabase.execute(
			"UPDATE player SET nationality = 'BRA', date_of_birth = ?, age = ? WHERE id = ?;",
			[dob, age, pid])
		PLDatabase.execute(
			"INSERT OR REPLACE INTO player_registration (player_id, competition_id, club_id, "
			+ "kind, state, reason, deal_id, season_index, u21_exempt) "
			+ "VALUES (?, 'GSL', ?, 'permanent', 'registered', '', '', 0, 0);", [pid, club])
	PLRepository.shared().invalidate()
	var before := MarketRepair.counts(club, "GSL")
	assert_eq(int(before.get("non_eu", 0)), 9, "the probe list is not nine non-EU")
	assert_eq(int(before.get("senior_non_eu", 0)), 6, "the probe list is not six senior non-EU")
	assert_true(MarketRepair.over(club, "GSL"), "the over-cap list did not read over")
	assert_eq(MarketRegistration.state_of(club, "GSL"), MarketRegistration.PROVISIONAL,
		"an over-cap Greek list did not read provisional")
	var repaired := MarketRepair.repair(club, "GSL", "2026-08-20")
	assert_true(bool(repaired.get("ok", false)), "the repair refused: %s"
		% JSON.stringify(repaired))
	assert_gte(int(repaired.get("shed", 0)), 1, "the repair shed nobody")
	var after := MarketRepair.counts(club, "GSL")
	assert_lte(int(after.get("non_eu", 0)), 8, "the repair left nine non-EU players")
	assert_lte(int(after.get("senior_non_eu", 0)), 5, "the repair left six senior non-EU players")
	assert_false(MarketRepair.over(club, "GSL"), "the repaired Greek list still reads over")
	assert_true(MarketRegistration.state_of(club, "GSL") != MarketRegistration.PROVISIONAL,
		"the repaired Greek list stayed provisional")
	var incoming := str((outfield[9] as Dictionary)["id"])
	PLDatabase.execute(
		"UPDATE player SET nationality = 'BRA', date_of_birth = '1990-01-01', age = 22 "
		+ "WHERE id = ?;", [incoming])
	PLRepository.shared().invalidate()
	var verdict := MarketRegistrationGate.admit(incoming, club, "GSL", true)
	assert_false(bool(verdict.get("ok", true)),
		"a senior non-EU player was admitted over the senior cap")
	assert_in("senior_non_eu_cap", verdict.get("reasons", [verdict.get("code", "")]),
		"the admission did not name the senior cap from the birth cutoff")
	current.close()
