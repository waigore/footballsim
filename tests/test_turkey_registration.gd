extends GdToolsTest


const SEED := 5353
const DATE := "2026-08-20"

var SAVE_DIR := TestScratch.dir("saves_test_turkey_registration")
var CACHE_DIR := TestScratch.dir("cache_test_turkey_registration")
var opened: Array = []
var season: LeagueSeason = null


func before_all() -> void:
	MarketConstraints.assert_on_breach = false
	LineupConstraints.assert_on_breach = false
	SubstitutionsConstraints.assert_on_breach = false
	MarketWindows.reset()
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func after_all() -> void:
	MarketConstraints.assert_on_breach = true
	LineupConstraints.assert_on_breach = true
	SubstitutionsConstraints.assert_on_breach = true
	for item in opened:
		(item as LeagueSeason).close()
	opened.clear()
	season = null
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	MarketWindows.reset()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _open() -> LeagueSeason:
	season = MarketSandbox.open_cached("Turkey Registration", SEED, ["TSL", "TL1"],
		false, [], false, true)
	assert_not_null(season, "the Turkish pair save was not created")
	opened.append(season)
	return season


func _club_of(competition_id: String) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = ? AND stub = 0 ORDER BY id LIMIT 1;",
		[competition_id]).get("id", ""))


func _make_list(club_id: String, competition_id: String, turks: int,
		senior_foreign: int, young_foreign: int) -> void:
	PLDatabase.execute(
		"DELETE FROM player_registration WHERE club_id = ? AND competition_id = ?;",
		[club_id, competition_id])
	var total := turks + senior_foreign + young_foreign
	var ids: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM player WHERE club_id <> '' AND id NOT IN "
			+ "(SELECT player_id FROM player_registration WHERE competition_id = ?) "
			+ "ORDER BY id LIMIT ?;", [competition_id, total]):
		ids.append(str(row["id"]))
	assert_eq(ids.size(), total, "the seed ran out of players for the Turkish list")
	var index := 0
	var rows: Array = []
	for i in range(turks):
		var pid := str(ids[index])
		index += 1
		var pos := "GK" if i < 2 else "CB"
		PLDatabase.execute(
			"UPDATE player SET nationality = 'Türkiye', age = 25, "
			+ "date_of_birth = '1995-01-01', pos = ? WHERE id = ?;", [pos, pid])
		rows.append([pid, competition_id, club_id, "permanent", "registered", "", "", 0, 0,
			club_id, "TUR", "ok", ""])
	for i in range(senior_foreign):
		var pid := str(ids[index])
		index += 1
		PLDatabase.execute(
			"UPDATE player SET nationality = 'Brazil', age = 26, "
			+ "date_of_birth = '1994-01-01', pos = 'CB' WHERE id = ?;", [pid])
		rows.append([pid, competition_id, club_id, "permanent", "registered", "", "", 0, 0,
			"", "TUR", "ok", ""])
	for i in range(young_foreign):
		var pid := str(ids[index])
		index += 1
		PLDatabase.execute(
			"UPDATE player SET nationality = 'Brazil', age = 19, "
			+ "date_of_birth = '2007-01-01', pos = 'ST' WHERE id = ?;", [pid])
		rows.append([pid, competition_id, club_id, "permanent", "registered", "", "", 0, 1,
			"", "TUR", "ok", ""])
	PLDatabase.insert_many("player_registration",
		["player_id", "competition_id", "club_id", "kind", "state", "reason", "deal_id",
		"season_index", "u21_exempt", "homegrown_club_id", "association", "permit_state",
		"permit_reason"], rows, "REPLACE")


func _outsider() -> String:
	return str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id <> '' AND id NOT IN "
		+ "(SELECT player_id FROM player_registration WHERE competition_id = 'TSL') "
		+ "ORDER BY id LIMIT 1;").get("id", ""))


func test_turkish_a_list_caps_read_the_market_rules() -> void:
	assert_eq(MarketEligibility.slots("TSL"), 28, "the Super Lig A-list ceiling is not 28")
	assert_eq(MarketEligibility.slots("TL1"), 28, "the 1. Lig A-list ceiling is not 28")
	assert_eq(MarketEligibility.slots("PL"), 25, "the Premier League ceiling moved")
	assert_eq(MarketTurkey.foreign_cap("TSL"), 14, "the Super Lig foreign cap is not 14")
	assert_eq(MarketTurkey.foreign_cap("TL1"), 8, "the 1. Lig foreign cap is not 8")
	assert_eq(MarketTurkey.senior_foreign_cap("TSL"), 10,
		"the Super Lig senior foreign cap is not 10")
	assert_eq(MarketTurkey.senior_foreign_cap("TL1"), 6,
		"the 1. Lig senior foreign cap is not 6")
	assert_eq(MarketTurkey.domestic_min("TSL"), 14, "the Super Lig Turkish floor is not 14")
	assert_eq(MarketTurkey.domestic_min("TL1"), 18, "the 1. Lig Turkish floor is not 18")
	assert_eq(MarketTurkey.foreign_cap("PL"), -1, "the Premier League gained a foreign cap")
	assert_eq(MarketTurkey.domestic_min("PL"), -1, "the Premier League gained a Turkish floor")


func test_turkish_foreign_counts_every_non_turk_and_turkish_counts_domestic() -> void:
	assert_false(MarketTurkey.is_foreign("Türkiye", "TUR"), "a Turkish player is foreign")
	assert_false(MarketTurkey.is_foreign("TUR", "TUR"), "the TUR code read foreign")
	assert_true(MarketTurkey.is_foreign("FRA", "TUR"), "a French player is exempt in Turkey")
	assert_true(MarketTurkey.is_foreign("Brazil", "TUR"), "a Brazilian is not foreign")
	assert_false(MarketTurkey.is_foreign("", "TUR"), "a blank nationality read foreign")
	assert_true(MarketTurkey.is_domestic_player("Türkiye", "TUR"),
		"a Turkish player did not count domestic")
	assert_false(MarketTurkey.is_domestic_player("Brazil", "TUR"),
		"a Brazilian counted as domestic")
	var players: Array = [
		{"nationality": "Türkiye", "age": 25, "date_of_birth": "2000-05-01"},
		{"nationality": "Türkiye", "age": 20, "date_of_birth": "2007-05-01"},
		{"nationality": "Brazil", "age": 27, "date_of_birth": "1995-01-01"},
		{"nationality": "Brazil", "age": 22, "date_of_birth": "2006-01-01"},
		{"nationality": "Brazil", "age": 20, "date_of_birth": "2010-02-01"},
	]
	var counts := MarketEligibility.tally(players, "TUR-GAL2", "TSL", "TUR")
	assert_eq(int(counts["slots"]), 3, "the under-21 players took a slot")
	assert_eq(int(counts["u21"]), 2, "the under-21 count is wrong")
	assert_eq(int(counts["foreign"]), 3, "a non-Turkish player did not count foreign")
	assert_eq(int(counts["senior_foreign"]), 1, "only the older foreigner is senior")
	assert_eq(int(counts["domestic"]), 2, "the Turkish players did not count domestic")
	assert_eq(int(counts["non_eu"]), 3, "the non-EU count changed shape")


func test_turkish_breaches_enforce_caps_and_domestic_floors() -> void:
	var base := {"slots": 25, "homegrown": 0, "association": 0, "club_trained": 0,
		"non_eu": 0, "senior_non_eu": 0, "foreign": 14, "senior_foreign": 10,
		"domestic": 14, "u21": 3, "keepers": 2}
	assert_eq(MarketEligibility.breaches("TSL", "TUR", base), [],
		"a legal Super Lig list breached")
	base["slots"] = 29
	assert_in("list_full", MarketEligibility.breaches("TSL", "TUR", base),
		"a 29-slot Super Lig list was legal")
	base["slots"] = 25
	base["foreign"] = 15
	assert_in("foreign_cap", MarketEligibility.breaches("TSL", "TUR", base),
		"a 15th foreigner was allowed in the Super Lig")
	base["foreign"] = 14
	base["senior_foreign"] = 11
	assert_in("senior_foreign_cap", MarketEligibility.breaches("TSL", "TUR", base),
		"an 11th senior foreigner was allowed in the Super Lig")
	base["senior_foreign"] = 10
	base["domestic"] = 13
	var short := MarketEligibility.breaches("TSL", "TUR", base)
	assert_in("domestic_min", short, "a 13-Turkish Super Lig list was legal")
	assert_false(short.has("homegrown_min"), "Turkey still required club-trained players")
	var tl1 := {"slots": 25, "homegrown": 0, "association": 0, "club_trained": 0,
		"non_eu": 0, "senior_non_eu": 0, "foreign": 8, "senior_foreign": 6,
		"domestic": 18, "u21": 3, "keepers": 2}
	assert_eq(MarketEligibility.breaches("TL1", "TUR", tl1), [], "a legal 1. Lig list breached")
	tl1["foreign"] = 9
	assert_in("foreign_cap", MarketEligibility.breaches("TL1", "TUR", tl1),
		"a ninth foreigner was allowed in 1. Lig")
	tl1["foreign"] = 8
	tl1["senior_foreign"] = 7
	assert_in("senior_foreign_cap", MarketEligibility.breaches("TL1", "TUR", tl1),
		"a seventh senior foreigner was allowed in 1. Lig")
	tl1["senior_foreign"] = 6
	tl1["domestic"] = 17
	assert_in("domestic_min", MarketEligibility.breaches("TL1", "TUR", tl1),
		"a 17-Turkish 1. Lig list was legal")


func test_turkish_admits_count_under_21_foreigners_and_the_domestic_floor() -> void:
	var legal := {"slots": 20, "homegrown": 0, "association": 0, "club_trained": 0,
		"non_eu": 0, "senior_non_eu": 0, "foreign": 14, "senior_foreign": 10,
		"domestic": 14, "u21": 4, "keepers": 2, "association_code": "TUR"}
	var senior := {"nationality": "Brazil", "age": 26, "date_of_birth": "1994-01-01",
		"club_id": "TUR-GAL2"}
	var over := MarketEligibility.admits("TSL", "TUR", legal, senior)
	assert_in("foreign_cap", over, "a 15th foreigner was admitted")
	assert_in("senior_foreign_cap", over, "an 11th senior foreigner was admitted")
	var young := {"nationality": "Brazil", "age": 20, "date_of_birth": "2006-01-01",
		"club_id": "TUR-GAL2"}
	var young_over := MarketEligibility.admits("TSL", "TUR", legal, young)
	assert_in("foreign_cap", young_over, "an under-21 foreigner skipped the foreign cap")
	assert_false(young_over.has("senior_foreign_cap"),
		"an under-21 foreigner counted as senior")
	legal["foreign"] = 13
	legal["senior_foreign"] = 9
	var young_ok := MarketEligibility.admits("TSL", "TUR", legal, young)
	assert_false(young_ok.has("list_full"), "an under-21 foreigner took a slot")
	assert_false(young_ok.has("foreign_cap"), "the 14th foreigner was refused")
	var short := {"slots": 20, "homegrown": 0, "association": 0, "club_trained": 0,
		"non_eu": 0, "senior_non_eu": 0, "foreign": 0, "senior_foreign": 0,
		"domestic": 17, "u21": 2, "keepers": 2, "association_code": "TUR"}
	var turk := {"nationality": "Türkiye", "age": 27, "date_of_birth": "1998-01-01",
		"club_id": "TUR-GAL2"}
	var foreign_in := {"nationality": "Brazil", "age": 27, "date_of_birth": "1998-01-01",
		"club_id": "TUR-GAL2"}
	assert_false(MarketEligibility.admits("TL1", "TUR", short, turk).has("domestic_min"),
		"a Turkish signing did not fix the 1. Lig floor")
	assert_in("domestic_min", MarketEligibility.admits("TL1", "TUR", short, foreign_in),
		"a foreign signing left the 1. Lig Turkish floor short")
	short["domestic"] = 18
	assert_false(MarketEligibility.admits("TL1", "TUR", short, turk).has("domestic_min"),
		"the 18-Turkish floor refused a legal signing")


func test_a_turkish_signing_is_admitted_below_the_domestic_floor() -> void:
	var short := {"slots": 10, "homegrown": 0, "association": 0, "club_trained": 0,
		"non_eu": 0, "senior_non_eu": 0, "foreign": 0, "senior_foreign": 0,
		"domestic": 10, "u21": 2, "keepers": 2, "association_code": "TUR"}
	var turk := {"nationality": "Türkiye", "age": 27, "date_of_birth": "1998-01-01",
		"club_id": "TUR-GAL2"}
	var foreign_in := {"nationality": "Brazil", "age": 27, "date_of_birth": "1998-01-01",
		"club_id": "TUR-GAL2"}
	assert_false(MarketEligibility.admits("TSL", "TUR", short, turk).has("domestic_min"),
		"a Turkish signing was refused below the Super Lig floor")
	assert_in("domestic_min", MarketEligibility.admits("TSL", "TUR", short, foreign_in),
		"a foreign signing was admitted below the Super Lig floor")
	var current := _open()
	var club := _club_of("TSL")
	_make_list(club, "TSL", 10, 0, 0)
	var outside := _outsider()
	assert_true(outside != "", "the season has no unregistered outsider")
	PLDatabase.execute(
		"UPDATE player SET nationality = 'Türkiye', age = 25, date_of_birth = '1995-01-01' "
		+ "WHERE id = ?;", [outside])
	var gate := MarketRegistrationGate.admit(outside, club, "TSL")
	assert_true(bool(gate.get("ok", false)),
		"the gate refused a Turkish signing below the domestic floor: %s"
		% str(gate.get("reasons", [])))
	current.close()


func test_a_legal_26_player_turkish_list_reads_under_the_ceiling() -> void:
	var current := _open()
	var club := _club_of("TSL")
	_make_list(club, "TSL", 16, 10, 0)
	var reading := MarketLists.list_reading(club, "TSL")
	assert_eq(int(reading["used"]), 26, "the probe list did not fill 26 slots")
	assert_eq(int(reading["slots"]), 28, "the reading kept the 25-slot ceiling")
	assert_eq(int(reading["headroom"]), 2, "the 26-player list lost its headroom")
	assert_false(MarketRepair.over(club, "TSL"),
		"a legal 26-player Turkish list read over the ceiling")
	var outsider := _outsider()
	PLDatabase.execute(
		"UPDATE player SET age = 25, date_of_birth = '1995-01-01' WHERE id = ?;", [outsider])
	var sig := MarketLists.registrable(outsider, club, "TSL")
	assert_true(bool(sig.get("ok", false)),
		"the 27th signing was refused by a 25-slot ceiling")
	assert_eq(str(sig.get("detail", "")), "27 of 28 slots",
		"the registrable detail used the default ceiling")
	var listed := str((MarketRegistration.rows_of(club, "TSL")[0] as Dictionary).get(
		"player_id", ""))
	for block in WikiPlayerContract.registration_blocks(listed, club):
		assert_false(str((block as Dictionary).get("text", "")).contains("OVER"),
			"the player repair prompt flagged a legal 26-player list as over the ceiling")
	var roster := {"blocks": []}
	WikiTeamRoster.append_squad_list(roster, club)
	var labels: Array = []
	var slots_label := ""
	for block in roster["blocks"]:
		var row: Dictionary = block
		if str(row.get("k", "")) != "kv":
			continue
		for item in row.get("items", []):
			var pair: Array = item
			labels.append(str(pair[0]))
			if str(pair[0]) == "SLOTS":
				slots_label = str(pair[1])
	assert_eq(slots_label, "26 / 28", "the squad list view read another ceiling")
	assert_false(labels.has("HOMEGROWN"), "the squad list view kept the homegrown row")
	_make_list(club, "TSL", 18, 10, 0)
	var full := MarketLists.registrable(outsider, club, "TSL")
	assert_eq(str(full.get("code", "")), "list_full", "a 28-player list admitted a 29th")
	assert_eq(str(full.get("detail", "")), "the list holds 28 of 28 slots",
		"the full-list detail used the default ceiling")
	current.close()


func test_a_turkish_foreign_cap_signing_lands_unregistered() -> void:
	var current := _open()
	var club := _club_of("TSL")
	_make_list(club, "TSL", 14, 13, 2)
	var counts := MarketRegistration.tally(club, "TSL")
	assert_eq(int(counts["foreign"]), 15, "the probe list is not over the foreign cap")
	assert_eq(int(counts["domestic"]), 14, "the probe list is not at the Turkish floor")
	assert_eq(int(counts["slots"]), 27, "the probe list has no room for the signing")
	assert_eq(MarketRegistration.state_of(club, "TSL"), MarketRegistration.PROVISIONAL,
		"an over-cap list did not read provisional")
	var outside := _outsider()
	assert_true(outside != "", "the season has no unregistered outsider")
	PLDatabase.execute(
		"UPDATE player SET nationality = 'Brazil', age = 26, date_of_birth = '1994-01-01' "
		+ "WHERE id = ?;", [outside])
	var gate := MarketRegistrationGate.admit(outside, club, "TSL")
	assert_false(bool(gate.get("ok", true)), "the over-cap signing was admitted")
	assert_in("foreign_cap", gate.get("reasons", []),
		"the gate did not name the foreign cap")
	var verdict := MarketDealRules.list_verdict({
		"to_club_id": club, "player_id": outside, "from_club_id": ""}, {})
	assert_false(bool(verdict.get("ok", true)), "the list cleared the over-cap signing")
	assert_true(bool(verdict.get("registration", false)),
		"the foreign cap refused the transfer instead of landing unregistered")
	assert_eq(str(verdict.get("code", "")), "foreign_cap",
		"the over-cap deck named another code")
	assert_true(MarketRegistration.row(outside, "TSL").is_empty(),
		"the over-cap signing wrote a registration anyway")
	current.close()


func test_repair_sheds_excess_senior_foreigners_and_keeps_the_turkish_floor() -> void:
	var current := _open()
	var club := _club_of("TSL")
	_make_list(club, "TSL", 16, 12, 0)
	var before := MarketRegistration.tally(club, "TSL")
	assert_eq(int(before["senior_foreign"]), 12, "the probe list is not over the senior cap")
	assert_eq(int(before["domestic"]), 16, "the probe list is not above the Turkish floor")
	assert_eq(MarketRegistration.state_of(club, "TSL"), MarketRegistration.PROVISIONAL,
		"an over-cap list did not read provisional")
	var repaired := MarketRepair.repair(club, "TSL", DATE)
	assert_true(bool(repaired.get("ok", false)), "the over-cap list could not be repaired")
	assert_eq(int(repaired.get("shed", 0)), 2, "repair did not shed the two excess seniors")
	var after := MarketRegistration.tally(club, "TSL")
	assert_eq(int(after["senior_foreign"]), 10, "the senior foreign cap did not settle")
	assert_eq(int(after["foreign"]), 10, "repair did not shed foreigners")
	assert_eq(int(after["domestic"]), 16, "repair shed a Turkish player")
	assert_eq(int(after["keepers"]), 2, "repair broke the two-keeper floor")
	assert_eq(MarketRegistration.state_of(club, "TSL"), MarketRegistration.REGISTERED,
		"the repaired list did not read registered")
	var unlisted := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM player_registration r JOIN player p ON p.id = r.player_id "
		+ "WHERE r.club_id = ? AND r.competition_id = 'TSL' AND r.state = 'unlisted' "
		+ "AND p.nationality = 'Türkiye';", [club]).get("n", 0))
	assert_eq(unlisted, 0, "repair left a Turkish player unlisted")
	var foreign_unlisted := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM player_registration r JOIN player p ON p.id = r.player_id "
		+ "WHERE r.club_id = ? AND r.competition_id = 'TSL' AND r.state = 'unlisted' "
		+ "AND p.nationality = 'Brazil';", [club]).get("n", 0))
	assert_eq(foreign_unlisted, 2, "the two shed players are not the foreign excess")


func test_the_one_lig_repair_settles_the_foreign_cap_and_guards_the_turkish_floor() -> void:
	var current := _open()
	var club := _club_of("TL1")
	_make_list(club, "TL1", 18, 7, 2)
	var before := MarketRegistration.tally(club, "TL1")
	assert_eq(int(before["foreign"]), 9, "the 1. Lig probe list is not over the foreign cap")
	assert_eq(int(before["domestic"]), 18, "the 1. Lig probe list is not at the Turkish floor")
	var repaired := MarketRepair.repair(club, "TL1", DATE)
	assert_true(bool(repaired.get("ok", false)), "the 1. Lig over-cap list was not repaired")
	assert_eq(int(repaired.get("shed", 0)), 1, "1. Lig repair did not shed the excess senior")
	var after := MarketRegistration.tally(club, "TL1")
	assert_eq(int(after["foreign"]), 8, "the 1. Lig foreign cap did not settle")
	assert_eq(int(after["senior_foreign"]), 6, "the 1. Lig senior cap did not settle")
	assert_eq(int(after["domestic"]), 18, "1. Lig repair shed a Turkish player")
	assert_eq(MarketRegistration.state_of(club, "TL1"), MarketRegistration.REGISTERED,
		"the repaired 1. Lig list did not read registered")
	current.close()


func test_the_turkey_quota_predicate_is_green_on_a_clean_pair() -> void:
	var current := _open()
	assert_in("C-ELIG-17", ConstraintListing.ids(),
		"the Turkey quota predicate is not in the oracle family")
	assert_eq(ConstraintListing._turkey_quotas().size(), 0,
		"the clean Turkish pair tripped C-ELIG-17")
	current.close()


func test_the_turkey_cup_honours_season_one_and_then_reads_the_tier_a_list() -> void:
	var current := _open()
	var club := _club_of("TSL")
	_make_list(club, "TSL", 14, 14, 1)
	var rows := MarketRegistration.rows_of(club, "TSL")
	assert_gte(rows.size(), 5, "the probe list is too short")
	var unlisted := str((rows[0] as Dictionary)["player_id"])
	var foreign := str((rows[1] as Dictionary)["player_id"])
	var senior := str((rows[2] as Dictionary)["player_id"])
	var pending := str((rows[3] as Dictionary)["player_id"])
	var floor_short := str((rows[4] as Dictionary)["player_id"])
	_set_row(unlisted, "unlisted", "unlisted")
	_set_row(foreign, "ineligible", "foreign_cap")
	_set_row(senior, "ineligible", "senior_foreign_cap")
	_set_row(pending, "pending", "")
	_set_row(floor_short, "ineligible", "domestic_min")
	assert_true(current.save.set_season(0, current.save.season_label()), "season one did not set")
	var one := LineupEligibility.ineligible(club, "TK", "")
	assert_false(one.has(unlisted), "a domestic-unlisted senior was barred in Season 1 TK")
	assert_false(one.has(foreign), "a foreign-cap signing was barred in Season 1 TK")
	assert_false(one.has(senior), "a senior-cap signing was barred in Season 1 TK")
	assert_true(one.has(pending), "a pending registration was allowed in Season 1 TK")
	assert_true(one.has(floor_short), "a non-foreign-cap ineligible was allowed in Season 1 TK")
	var team := TurkeyLineupLaw.team_of(club)
	assert_false(_breach_ids(LineupConstraints.evaluate(team, "TK", "R3", [])).has("C-LINEUP-12"),
		"the Season 1 cup boundary tripped C-LINEUP-12")
	assert_eq(TurkeyLineupLaw.cup_breaches(club, "R3", one).size(), 0,
		"the Season 1 cup oracle disagreed with the exemption boundary")
	var extra := one.duplicate()
	extra["BOGUS-PLAYER"] = true
	assert_eq(TurkeyLineupLaw.cup_breaches(club, "R3", extra).size(), 1,
		"the cup oracle did not flag an extra ineligible read")
	var short := one.duplicate()
	short.erase(pending)
	assert_eq(TurkeyLineupLaw.cup_breaches(club, "R3", short).size(), 1,
		"the cup oracle did not flag a barred player reading selectable")
	assert_true(current.save.set_season(1, "2027-28"), "season two did not set")
	var two := LineupEligibility.ineligible(club, "TK", "")
	assert_true(two.has(unlisted), "Season 2 TK ignored the domestic unlisted list")
	assert_true(two.has(foreign), "Season 2 TK ignored the domestic foreign cap")
	assert_true(two.has(senior), "Season 2 TK ignored the domestic senior cap")
	assert_true(two.has(pending), "Season 2 TK ignored a pending registration")
	assert_false(_breach_ids(LineupConstraints.evaluate(team, "TK", "R3", [])).has("C-LINEUP-12"),
		"the Season 2 cup boundary tripped C-LINEUP-12")
	assert_eq(TurkeyLineupLaw.cup_breaches(club, "R3", two).size(), 0,
		"the Season 2 cup oracle disagreed with the tier A-list")
	assert_in("C-LINEUP-12", LineupConstraints.checked_ids(),
		"the Turkey matchday predicate is not in the lineup oracle")
	current.close()


func _set_row(player_id: String, state: String, reason: String) -> void:
	PLDatabase.execute(
		"UPDATE player_registration SET state = ?, reason = ? "
		+ "WHERE player_id = ? AND competition_id = 'TSL';", [state, reason, player_id])


func _matchday_pool(home: int, foreign: int) -> Array:
	var out: Array = []
	for index in range(home):
		out.append({"id": "h%d" % index, "nationality": "Türkiye", "ovr": 50 + index})
	for index in range(foreign):
		out.append({"id": "f%d" % index, "nationality": "Brazil", "ovr": 70 + index})
	return out


func _count_foreign(pool: Array) -> int:
	var count := 0
	for raw in pool:
		if str((raw as Dictionary).get("nationality", "")) == "Brazil":
			count += 1
	return count


func test_the_super_lig_has_no_matchday_cap_and_one_lig_caps_six_foreigners() -> void:
	assert_eq(MarketTurkey.matchday_cap("TL1"), 6, "the 1. Lig matchday cap is not six")
	assert_eq(MarketTurkey.matchday_cap("TSL"), -1, "the Super Lig gained a matchday cap")
	var pool := _matchday_pool(4, 8)
	var tsl := LineupSheetCap.limited(pool, "TSL", "TUR")
	assert_eq(tsl.size(), 12, "the Super Lig trimmed the sheet")
	var tl1 := LineupSheetCap.limited(pool, "TL1", "TUR")
	assert_eq(tl1.size(), 10, "1. Lig did not keep four home and six foreign players")
	assert_eq(_count_foreign(tl1), 6, "1. Lig kept another number of foreigners")
	var best := false
	for raw in tl1:
		if str((raw as Dictionary).get("id", "")) == "f7":
			best = true
	assert_true(best, "the sheet dropped the strongest foreign player")


func test_the_one_lig_cap_relaxes_only_to_the_seven_player_floor() -> void:
	var bare := LineupSheetCap.limited(_matchday_pool(0, 8), "TL1", "TUR")
	assert_eq(bare.size(), MatchFloor.MIN_PLAYERS,
		"the cap did not relax exactly to the seven-player floor")
	assert_eq(_count_foreign(bare), 7, "the relaxation kept the wrong number of foreigners")
	var one_home := LineupSheetCap.limited(_matchday_pool(1, 8), "TL1", "TUR")
	assert_eq(one_home.size(), MatchFloor.MIN_PLAYERS,
		"one home player plus the cap is not seven")
	assert_eq(_count_foreign(one_home), 6,
		"a club with seven legal players under the cap relaxed anyway")


func test_the_season_one_turkey_cup_caps_one_lig_clubs_only() -> void:
	var current := _open()
	var tl1 := _club_of("TL1")
	var tsl := _club_of("TSL")
	var pool := _matchday_pool(4, 8)
	assert_true(current.save.set_season(0, current.save.season_label()), "season one did not set")
	var capped := LineupSheetCap.limited(pool, "TK", "TUR", tl1)
	assert_eq(_count_foreign(capped), 6, "Season 1 TK did not cap a 1. Lig club at six")
	var tsl_sheet := LineupSheetCap.limited(pool, "TK", "TUR", tsl)
	assert_eq(tsl_sheet.size(), 12, "Season 1 TK capped a Super Lig club")
	assert_true(current.save.set_season(1, "2027-28"), "season two did not set")
	var open_sheet := LineupSheetCap.limited(pool, "TK", "TUR", tl1)
	assert_eq(open_sheet.size(), 12, "Season 2 TK kept the Season 1 foreign cap")
	current.close()


func _breach_ids(found: Array) -> Array:
	var out: Array = []
	for item in found:
		out.append(str((item as Dictionary).get("id", "")))
	return out


func _sheet_xi(rows: Array, foreign_ids: Array, count: int) -> Array:
	var out: Array = []
	var home: Array = []
	for raw in rows:
		var row: Dictionary = raw
		if foreign_ids.has(str(row.get("id", ""))):
			if out.size() < count:
				out.append(row)
		else:
			home.append(row)
	for row in home:
		if out.size() >= 11:
			break
		out.append(row)
	return out


func test_the_turkey_matchday_law_caps_one_lig_subs_and_season_one_cup() -> void:
	var current := _open()
	var tl1 := _club_of("TL1")
	var tsl := _club_of("TSL")
	var tl1_away := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'TL1' AND stub = 0 "
		+ "ORDER BY id LIMIT 1 OFFSET 1;", []).get("id", ""))
	var tsl_away := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'TSL' AND stub = 0 "
		+ "ORDER BY id LIMIT 1 OFFSET 1;", []).get("id", ""))
	var team := TurkeyLineupLaw.team_of(tl1)
	var starters: Array = team["starters"]
	var bench: Array = team["bench"]
	assert_gte(bench.size(), 6, "the 1. Lig club has too few bench players")
	assert_eq(TurkeyLineupLaw.cap_for("TL1", tl1), 6, "the 1. Lig cap is not six")
	assert_eq(TurkeyLineupLaw.cap_for("TSL", tsl), -1, "the Super Lig gained a matchday cap")
	assert_true(current.save.set_season(0, current.save.season_label()), "season one did not set")
	assert_eq(TurkeyLineupLaw.cap_for("TK", tl1), 6, "Season 1 TK lost the 1. Lig cap")
	assert_eq(TurkeyLineupLaw.cap_for("TK", tsl), -1, "Season 1 TK capped a Super Lig club")
	assert_true(current.save.set_season(1, "2027-28"), "season two did not set")
	assert_eq(TurkeyLineupLaw.cap_for("TK", tl1), -1, "Season 2 TK kept the 1. Lig cap")
	assert_true(current.save.set_season(0, current.save.season_label()), "season one did not reset")
	PLDatabase.execute("UPDATE player SET nationality = 'Türkiye' WHERE club_id = ?;", [tl1])
	var foreign := {}
	for i in range(6):
		var sid := str((starters[i] as Dictionary).get("id", ""))
		PLDatabase.execute("UPDATE player SET nationality = 'Brazil' WHERE id = ?;", [sid])
		foreign[sid] = true
	var ineligible := LineupEligibility.ineligible(tl1, "TL1", "")
	var unavailable := SeasonAvailability.unavailable(tl1, "TL1")
	var foreign_bench: Array = []
	for raw in bench:
		var row: Dictionary = raw
		var bid := str(row.get("id", ""))
		if bid == "" or ineligible.has(bid) or unavailable.has(bid):
			continue
		if foreign_bench.size() < 3:
			PLDatabase.execute("UPDATE player SET nationality = 'Brazil' WHERE id = ?;", [bid])
			foreign[bid] = true
			foreign_bench.append(bid)
	assert_eq(foreign_bench.size(), 3, "the 1. Lig club has too few selectable bench players")
	TurkeyLineupLaw.refresh()
	var fixture := {"id": "tl1-cap", "home_club_id": tl1, "away_club_id": tl1_away}
	var rules := MatchBenchRules.for_fixture("TL1", "", 1, true, {}, fixture)
	var caps: Dictionary = rules.get("turkey_matchday_cap", {})
	assert_eq(int(caps.get(tl1, -1)), 6, "the 1. Lig fixture lost its six cap")
	assert_eq(int(caps.get(tl1_away, -1)), 6, "the 1. Lig away club lost its six cap")
	assert_false(MatchBenchRules.for_fixture("TSL", "", 1, true, {},
		{"id": "tsl-cap", "home_club_id": tsl, "away_club_id": tsl_away})
		.has("turkey_matchday_cap"), "a Super Lig fixture gained a Turkey matchday map")
	var facts := TestTurkeyGuard.on_pitch_facts(SEED, tl1, tl1_away, rules, foreign)
	var named: Array = facts["named_bench"]
	var named_foreign := 0
	for id in named:
		if foreign.has(str(id)):
			named_foreign += 1
	assert_eq(named_foreign, 3,
		"the named bench dropped a foreigner the on-pitch law leaves selectable")
	var capped: Array = facts["capped"]
	for id in capped:
		assert_false(foreign.has(str(id)),
			"a foreigner stayed selectable while six foreigners were on the pitch")
	var swapped: Array = facts["swapped"]
	var swapped_foreign := 0
	for id in swapped:
		if foreign.has(str(id)):
			swapped_foreign += 1
	assert_eq(swapped_foreign, 3,
		"a foreign-for-foreign substitution lost its foreign bench options while at the cap")
	var picked := str(facts["picked"])
	assert_false(picked != "" and foreign.has(picked),
		"the substitution pick named a foreigner while six were on the pitch")
	PLDatabase.execute("UPDATE player SET nationality = 'Brazil' WHERE club_id = ?;", [tl1])
	TurkeyLineupLaw.refresh()
	var all_team := TurkeyLineupLaw.team_of(tl1)
	var all_foreign := {}
	for raw in (all_team["starters"] as Array) + (all_team["bench"] as Array):
		all_foreign[str((raw as Dictionary).get("id", ""))] = true
	var relaxed_rules := MatchBenchRules.for_fixture("TL1", "", 1, true, {}, fixture)
	var relaxed := TestTurkeyGuard.on_pitch_facts(
		SEED, tl1, tl1_away, relaxed_rules, all_foreign, 4)
	assert_true(not (relaxed["swapped"] as Array).is_empty(),
		"the seven-player relaxation blocked a foreigner with nothing else selectable")
	assert_true((relaxed["blocked"] as Array).is_empty(),
		"an eighth foreigner stayed selectable once the relaxed cap was reached")
	var tk := MatchBenchRules.for_fixture("TK", "", 1, true, {},
		{"id": "tk-cap", "home_club_id": tl1, "away_club_id": tsl})
	var tk_caps: Dictionary = tk.get("turkey_matchday_cap", {})
	assert_eq(int(tk_caps.get(tl1, -1)), 6, "the Season 1 cup lost the 1. Lig six cap")
	assert_false(tk_caps.has(tsl), "the Season 1 cup capped a Super Lig club")
	assert_true(current.save.set_season(1, "2027-28"), "season two did not set")
	var later := MatchBenchRules.for_fixture("TK", "", 1, true, {},
		{"id": "tk-cap2", "home_club_id": tl1, "away_club_id": tsl})
	assert_false(later.has("turkey_matchday_cap"), "the Season 2 cup kept the Turkey cap")
	assert_false(later.has("turkey_matchday_foreign"), "the Season 2 cup kept the foreign map")
	current.close()


func test_the_turkey_sheet_oracle_flags_too_many_foreigners_and_relaxes_to_seven() -> void:
	var current := _open()
	var club := _club_of("TL1")
	PLDatabase.execute("UPDATE player SET nationality = 'Türkiye' WHERE club_id = ?;", [club])
	TurkeyLineupLaw.refresh()
	var team := TurkeyLineupLaw.team_of(club)
	var rows: Array = (team["starters"] as Array) + (team["bench"] as Array)
	assert_gte(rows.size(), 12, "the 1. Lig club squad is too small")
	var foreign_ids: Array = []
	for i in range(8):
		var pid := str((rows[i] as Dictionary).get("id", ""))
		PLDatabase.execute("UPDATE player SET nationality = 'Brazil' WHERE id = ?;", [pid])
		foreign_ids.append(pid)
	TurkeyLineupLaw.refresh()
	var settled := TurkeyLineupLaw.team_of(club)
	var over := _sheet_xi(rows, foreign_ids, 7)
	var clean := _sheet_xi(rows, foreign_ids, 6)
	assert_true(_breach_ids(LineupConstraints.evaluate(settled, "TL1", "", over))
		.has("C-LINEUP-12"), "a seven-foreigner 1. Lig sheet passed C-LINEUP-12")
	assert_false(_breach_ids(LineupConstraints.evaluate(settled, "TL1", "", clean))
		.has("C-LINEUP-12"), "a six-foreigner 1. Lig sheet tripped C-LINEUP-12")
	assert_false(_breach_ids(LineupConstraints.evaluate(settled, "TSL", "", over))
		.has("C-LINEUP-12"), "the Super Lig sheet tripped the 1. Lig cap")
	PLDatabase.execute("UPDATE player SET nationality = 'Brazil' WHERE club_id = ?;", [club])
	TurkeyLineupLaw.refresh()
	var all_foreign := TurkeyLineupLaw.team_of(club)
	var broad: Array = (all_foreign["starters"] as Array) + (all_foreign["bench"] as Array)
	var relaxed_ok := broad.slice(0, 7)
	var relaxed_over := broad.slice(0, 8)
	assert_false(_breach_ids(LineupConstraints.evaluate(all_foreign, "TL1", "", relaxed_ok))
		.has("C-LINEUP-12"), "the seven-player relaxation refused seven foreigners")
	assert_true(_breach_ids(LineupConstraints.evaluate(all_foreign, "TL1", "", relaxed_over))
		.has("C-LINEUP-12"), "an eight-foreigner sheet passed the seven-player relaxation")
	current.close()
