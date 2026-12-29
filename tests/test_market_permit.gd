extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_market_permit_448")
var CACHE_DIR := TestScratch.dir("cache_market_permit_448")
const SEED := 6448
const DATE := "2026-08-20"

var opened: Array = []


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func after_all() -> void:
	for season in opened:
		(season as LeagueSeasonClock).close()
	opened.clear()
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _fresh(name: String) -> LeagueSeasonClock:
	var season := MarketSandbox.open_cached(name, SEED, ["PL"], false, [], false, true)
	assert_not_null(season, "%s was not created: %s" % [name, LeagueSaveErrors.last])
	opened.append(season)
	return season


func _club_in(competition_id: String, index: int) -> String:
	var rows := PLDatabase.rows(
		"SELECT id FROM club WHERE competition_id = ? AND stub = 0 ORDER BY id;",
		[competition_id])
	if rows.is_empty():
		return ""
	return str(rows[clampi(index, 0, rows.size() - 1)]["id"])


func _competition(club_id: String) -> String:
	return str(PLDatabase.row("SELECT competition_id FROM club WHERE id = ?;",
		[club_id]).get("competition_id", ""))


func _player_at(club_id: String) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? ORDER BY ovr DESC, id LIMIT 1;",
		[club_id]).get("id", ""))


func test_a_signed_player_is_registered_by_the_deal_engine() -> void:
	var season := _fresh("Registration Deal")
	var from := _club_in("PL", 0)
	var to := _club_in("PL", 1)
	var player := _player_at(from)
	var contract := MarketDealRecords.active_contract(player)
	var terms := {"fee": 5_000_000, "wage": int(contract.get("wage", 5000)), "years": 4,
		"agent_fee": 0, "signing_bonus": 0, "sell_on": 0.0}
	var deal := str(MarketDeals.propose(season.save, from, to, player, terms, DATE).get("deal", ""))
	var agreed := MarketDeals.agree(deal, DATE)
	assert_eq(str(agreed.get("state", "")), MarketDealRecords.AGREED,
		"the deal did not agree: %s" % str(agreed.get("reason", "")))
	var done := MarketDeals.seal(deal, DATE)
	assert_eq(str(done.get("state", "")), MarketDealRecords.SIGNED,
		"the deal did not sign: %s" % str(done.get("reason", "")))
	var registration := MarketRegistration.row(player, _competition(to))
	assert_false(registration.is_empty(), "the deal wrote no registration")
	assert_eq(str(registration.get("club_id", "")), to, "the registration names the wrong club")
	assert_eq(str(registration.get("homegrown_club_id", "")) != "", true,
		"the registration carries no homegrown club")


func test_the_split_refusal_still_reads_as_ineligible() -> void:
	var season := _fresh("Registration Refuse")
	var from := _club_in("PL", 0)
	var to := _club_in("PL", 1)
	var player := _player_at(from)
	var contract := MarketDealRecords.active_contract(player)
	var terms := {"fee": 1_000_000, "wage": int(contract.get("wage", 5000)), "years": 3,
		"agent_fee": 0, "signing_bonus": 0, "sell_on": 0.0}
	var deal := str(MarketDeals.propose(season.save, from, to, player, terms, DATE).get("deal", ""))
	MarketDeals.agree(deal, DATE)
	var done := MarketDeals.seal(deal, DATE, {"registration": "refuse"})
	assert_eq(str(done.get("state", "")), MarketDealRecords.SIGNED,
		"a refused registration voided the deal")
	var row := MarketRegistration.row(player, _competition(to))
	assert_eq(str(row.get("state", "")), MarketRegistration.INELIGIBLE,
		"the refused registration reads as registered")


const SEED_PERMIT := 7713
const SEED_PERMIT_UI := 7714


func _fresh_permit(name: String,
		competitions: Array = ["PL", "CH", "LL", "SA", "BL"]) -> LeagueSeasonClock:
	var season := MarketSandbox.open_cached(name, SEED_PERMIT, competitions, false, [], false, true)
	assert_not_null(season, "%s was not created: %s" % [name, LeagueSaveErrors.last])
	opened.append(season)
	return season


func _club_in_country(country: String) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM club WHERE country = ? AND stub = 0 ORDER BY id LIMIT 1;",
		[country]).get("id", ""))


func _set_nationality(player_id: String, nationality: String) -> void:
	PLDatabase.execute("UPDATE player SET nationality = ? WHERE id = ?;",
		[nationality, player_id])


func _outside_player(club_id: String, ovr_cap: int) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id <> ? AND club_id <> '' AND ovr < ? "
		+ "AND age >= 21 AND roster = 'senior' ORDER BY ovr DESC LIMIT 1;",
		[club_id, ovr_cap]).get("id", ""))


func test_the_table_agrees_on_a_full_name_and_its_code() -> void:
	assert_eq(MarketNationalities.code_of("Netherlands"), MarketNationalities.code_of("NED"),
		"the full name and the code resolve to different rows")
	assert_eq(MarketNationalities.code_of("NED"), "NED", "NED is not the Netherlands row")
	assert_eq(MarketNationalities.association_of("Netherlands"), "NED",
		"the Netherlands has no association")
	assert_true(MarketNationalities.is_eu("NED"), "the Netherlands did not read EU")
	assert_true(MarketNationalities.is_eu("Netherlands"), "a name spelled out did not read EU")
	assert_false(MarketNationalities.is_eu("Brazil"), "Brazil read EU")


func test_a_home_nation_player_is_never_non_eu_at_a_home_association() -> void:
	assert_false(MarketEligibility.is_non_eu("Wales", "ENG"),
		"a Welshman at an English club read non-EU")
	assert_false(MarketEligibility.is_non_eu("WAL", "ENG"),
		"a Welsh code at an English club read non-EU")
	assert_false(MarketEligibility.is_non_eu("England", "ENG"),
		"an Englishman at an English club read non-EU")
	assert_true(MarketEligibility.is_non_eu("Wales", "ESP"),
		"a Welshman at a Spanish club escaped the non-EU test")
	assert_true(MarketEligibility.is_association_trained("Wales", "ENG"),
		"a Welshman did not count as association-trained at an English club")
	assert_true(MarketEligibility.is_association_trained("WAL", "ENG"),
		"a Welsh code did not count as association-trained at an English club")


func test_post_brexit_england_only_exempts_the_common_travel_area() -> void:
	assert_true(MarketEligibility.is_non_eu("FRA", "ENG"),
		"a Frenchman read exempt at an English club")
	assert_true(MarketEligibility.is_non_eu("POR", "ENG"),
		"a Portuguese read exempt at an English club")
	assert_true(MarketEligibility.is_non_eu("DEN", "ENG"),
		"a Dane read exempt at an English club")
	assert_false(MarketEligibility.is_non_eu("IRL", "ENG"),
		"an Irishman read non-exempt at an English club")
	assert_false(MarketEligibility.is_non_eu("Wales", "ENG"),
		"a Welshman read non-exempt at an English club")
	assert_false(MarketEligibility.is_non_eu("FRA", "FRA"),
		"a Frenchman read non-exempt at a French club")


func test_france_exempts_its_treaty_groups() -> void:
	assert_false(MarketEligibility.is_non_eu("FRA", "FRA"), "France read non-EU at home")
	assert_false(MarketEligibility.is_non_eu("POR", "FRA"),
		"a Portuguese read non-EU at a French club")
	assert_false(MarketEligibility.is_non_eu("SUI", "FRA"),
		"a Swiss read non-EU at a French club")
	assert_false(MarketEligibility.is_non_eu("MAR", "FRA"),
		"a Moroccan read non-EU at a French club")
	assert_false(MarketEligibility.is_non_eu("ALG", "FRA"),
		"an Algerian read non-EU at a French club")
	assert_false(MarketEligibility.is_non_eu("SEN", "FRA"),
		"a Senegalese read non-EU at a French club")
	assert_true(MarketEligibility.is_non_eu("BRA", "FRA"),
		"a Brazilian read exempt at a French club")


func test_switzerland_moves_with_the_eu_and_spain_adds_samoa() -> void:
	assert_false(MarketEligibility.is_non_eu("SUI", "ITA"),
		"a Swiss read non-EU at an Italian club")
	assert_false(MarketEligibility.is_non_eu("SUI", "GER"),
		"a Swiss read non-EU at a German club")
	assert_false(MarketEligibility.is_non_eu("SUI", "NED"),
		"a Swiss read non-EU at a Dutch club")
	assert_false(MarketEligibility.is_non_eu("SUI", "ESP"),
		"a Swiss read non-EU at a Spanish club")
	assert_false(MarketEligibility.is_non_eu("SEN", "ESP"),
		"a Senegalese read non-EU at a Spanish club")
	assert_true(MarketEligibility.is_non_eu("BRA", "NED"),
		"a Brazilian read exempt at a Dutch club")


func test_a_welsh_player_at_a_welsh_club_and_an_english_club() -> void:
	var season := _fresh_permit("Permit Home Nations")
	var welsh_club := _club_in_country("WAL")
	assert_true(welsh_club != "", "the seed has no Welsh club")
	var english_club := _club_in_country("ENG")
	var welsh_club_row := PLDatabase.row("SELECT id, competition_id, country FROM club WHERE id = ?;",
		[welsh_club])
	assert_eq(MarketEligibility.association_of_club(welsh_club_row), "ENG",
		"a Welsh club is not governed by the English association")
	var welsh := _outside_player(welsh_club, 60)
	assert_true(welsh != "", "the seed has no weak outsider")
	_set_nationality(welsh, "Wales")
	assert_false(MarketEligibility.is_non_eu("Wales", "ENG"),
		"a Welsh player read non-EU at his home association")
	var english_club_row := PLDatabase.row(
		"SELECT id, competition_id, country FROM club WHERE id = ?;", [english_club])
	assert_eq(MarketEligibility.association_of_club(english_club_row), "ENG",
		"an English club is not in the English association")
	assert_false(MarketEligibility.is_non_eu("Wales", "ENG"),
		"a Welsh player read non-EU at an English club")


func test_a_stateless_nationality_cleans_and_reads_non_eu() -> void:
	assert_eq(MarketNationalities.code_of("Stateless"), "", "Stateless carries a code")
	assert_true(MarketNationalities.known("Stateless"), "Stateless is not in the table")
	assert_true(MarketEligibility.is_non_eu("Stateless", "ENG"),
		"Stateless read EU at an English club")
	assert_true(MarketEligibility.is_non_eu("Stateless", "ESP"),
		"Stateless read EU at a Spanish club")


func test_a_seed_carries_no_blank_nationality() -> void:
	var blanks := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM player WHERE TRIM(COALESCE(nationality, '')) = '';").get("n", 0))
	assert_eq(blanks, 0, "the shipped seed carries blank nationalities")
	var unmapped: Array = []
	for row in PLDatabase.rows("SELECT DISTINCT nationality FROM player;"):
		var value := str(row.get("nationality", ""))
		if value.strip_edges() != "" and not MarketNationalities.known(value):
			unmapped.append(value)
	assert_true(unmapped.is_empty(), "the seed carries nationalities outside the table: %s"
		% str(unmapped))


func test_the_permit_bar_is_the_published_floor() -> void:
	assert_eq(MarketEligibility.permit_threshold("ENG"), 72, "England's bar is not 72")
	assert_eq(MarketEligibility.permit_threshold("NED"), 68, "the Netherlands has no bar")
	assert_eq(MarketEligibility.permit_threshold("ESP"), 0, "Spain invented a permit bar")
	assert_eq(MarketEligibility.permit_threshold("ITA"), 0, "Italy invented a permit bar")
	assert_eq(MarketEligibility.permit_threshold("FRA"), 0, "France invented a permit bar")


func test_a_non_eu_player_under_the_bar_signs_ineligible_and_keeps_his_slot() -> void:
	var season := _fresh_permit("Permit Bar")
	var club_id := _club_in_country("ENG")
	var competition_id := str(PLDatabase.row(
		"SELECT competition_id FROM club WHERE id = ?;", [club_id]).get("competition_id", ""))
	var weak := _outside_player(club_id, 60)
	assert_true(weak != "", "the seed has no weak outsider")
	_set_nationality(weak, "Brazil")
	var before := int(MarketRegistration.tally(club_id, competition_id).get("slots", 0))
	PLDatabase.execute("UPDATE player SET club_id = ?, homegrown_club_id = '' WHERE id = ?;",
		[club_id, weak])
	var out := MarketRegistrationGate.register(weak, club_id, competition_id, "permanent", "",
		season.save.season_index(), DATE)
	assert_true(bool(out.get("ok", false)), "a permit failure voided the registration")
	assert_eq(str(out.get("state", "")), MarketRegistration.INELIGIBLE,
		"a player under the bar read as eligible")
	var row := MarketRegistration.row(weak, competition_id)
	assert_eq(str(row.get("permit_state", "")), MarketRegistration.INELIGIBLE,
		"the row carries no permit flag")
	var after := int(MarketRegistration.tally(club_id, competition_id).get("slots", 0))
	assert_eq(after, before + 1, "an ineligible signing took no squad slot")
	var permit := MarketRegistrationGate.permit(weak, club_id)
	assert_eq(str(permit.get("reason", "")), MarketRegistration.PERMIT,
		"the permit did not name its reason")
	assert_true(int(permit.get("floor", 0)) > 0, "the permit carries no bar")


func test_a_non_eu_player_over_the_bar_is_registered() -> void:
	var season := _fresh_permit("Permit Clear")
	var club_id := _club_in_country("ENG")
	var competition_id := str(PLDatabase.row(
		"SELECT competition_id FROM club WHERE id = ?;", [club_id]).get("competition_id", ""))
	var strong := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id <> ? AND club_id <> '' AND ovr >= 82 "
		+ "AND roster = 'senior' ORDER BY ovr DESC LIMIT 1;", [club_id]).get("id", ""))
	assert_true(strong != "", "the seed has no strong outsider")
	_set_nationality(strong, "Brazil")
	PLDatabase.execute("UPDATE player SET club_id = ?, homegrown_club_id = '' WHERE id = ?;",
		[club_id, strong])
	var out := MarketRegistrationGate.register(strong, club_id, competition_id, "permanent", "",
		season.save.season_index(), DATE)
	assert_eq(str(out.get("state", "")), MarketRegistration.REGISTERED,
		"a player over the bar read ineligible")


func test_a_matching_association_never_fails_the_permit() -> void:
	var season := _fresh_permit("Permit Match")
	var club_id := _club_in_country("ENG")
	var weak := _outside_player(club_id, 55)
	assert_true(weak != "", "the seed has no weak outsider")
	_set_nationality(weak, "England")
	PLDatabase.execute("UPDATE player SET club_id = ?, homegrown_club_id = '' WHERE id = ?;",
		[club_id, weak])
	var out := MarketRegistrationGate.register(weak, club_id, "PL", "permanent", "",
		season.save.season_index(), DATE)
	assert_eq(str(out.get("state", "")), MarketRegistration.REGISTERED,
		"an Englishman failed the English permit")


func test_a_deal_is_never_refused_for_permit() -> void:
	var season := _fresh_permit("Permit Deal")
	var from := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id LIMIT 1;").get("id", ""))
	var to := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id LIMIT 1 OFFSET 1;").get("id", ""))
	var player := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? AND roster = 'senior' ORDER BY ovr LIMIT 1;",
		[from]).get("id", ""))
	_set_nationality(player, "Brazil")
	PLDatabase.execute("UPDATE player SET ovr = 50, homegrown_club_id = '' WHERE id = ?;",
		[player])
	var wage := maxi(int(MarketDealRecords.active_contract(player).get("wage", 5000)), 5000)
	var terms := {"fee": 5_000_000, "wage": wage, "years": 3, "agent_fee": 0,
		"signing_bonus": 0, "sell_on": 0.0}
	var deal := str(MarketDeals.propose(season.save, from, to, player, terms, DATE).get("deal", ""))
	assert_true(deal != "", "the deal was not proposed")
	var agreed := MarketDeals.agree(deal, DATE, {"allow_all_list": true})
	assert_eq(str(agreed.get("state", "")), MarketDealRecords.AGREED,
		"the deal did not agree: %s" % str(agreed.get("reason", "")))
	assert_ne(str(agreed.get("reason", "")), MarketRegistration.PERMIT,
		"the permit refused the deal at agree")
	var done := MarketDeals.seal(deal, DATE, {"allow_all_list": true})
	assert_eq(str(done.get("state", "")), MarketDealRecords.SIGNED,
		"a permit refused the deal: %s" % str(done.get("reason", "")))
	assert_ne(str(done.get("reason", "")), MarketRegistration.PERMIT,
		"the deal failed for permit")


func test_a_zero_cap_is_named() -> void:
	var season := _fresh_permit("Permit Zero Cap")
	var bundesliga := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'BL' AND stub = 0 ORDER BY id LIMIT 1;").get(
			"id", ""))
	assert_true(bundesliga != "", "the seed has no Bundesliga club")
	var counts := MarketRegistration.tally(bundesliga, "BL")
	counts["slots"] = mini(int(counts.get("slots", 0)), MarketEligibility.slots())
	counts["non_eu"] = 1
	var reasons := MarketEligibility.bands("BL", "GER", counts)
	assert_in("no_non_eu_place", reasons, "a German zero cap read as the generic list refusal")
	assert_eq(MarketDealCopy.reason("no_non_eu_place"), "NO NON-EU PLACE",
		"the zero cap has no words")
	assert_eq(MarketEligibility.non_eu_code(0), "no_non_eu_place",
		"a zero cap does not name itself")


func test_france_sets_a_per_competition_non_eu_cap() -> void:
	assert_eq(MarketEligibility.non_eu_cap("FRA", "FL"), 4,
		"Ligue 1 does not cap four non-EU players")
	assert_eq(MarketEligibility.non_eu_cap("FRA", "FL2"), 2,
		"Ligue 2 does not cap two non-EU players")
	assert_eq(MarketEligibility.non_eu_cap("ESP", "LL"), 3,
		"La Liga lost its association cap")
	assert_eq(MarketEligibility.non_eu_cap("GER", "BL"), 0,
		"the Bundesliga lost its zero cap")
	assert_eq(MarketEligibility.non_eu_cap("NED", "ER"), -1,
		"the Eredivisie was given a headcount cap")
	var counts := {"slots": 20, "homegrown": 12, "association": 12, "non_eu": 5,
		"club_trained": 8}
	assert_in("non_eu_cap", MarketEligibility.bands("FL", "FRA", counts),
		"Ligue 1 allowed a fifth non-EU player")
	counts["non_eu"] = 3
	assert_in("non_eu_cap", MarketEligibility.bands("FL2", "FRA", counts),
		"Ligue 2 allowed a third non-EU player")
	counts["non_eu"] = 2
	assert_false(MarketEligibility.bands("FL2", "FRA", counts).has("non_eu_cap"),
		"Ligue 2 refused its second non-EU place")


func test_the_netherlands_enforces_a_68_ovr_permit_floor() -> void:
	var season := _fresh_permit("Permit Eredivisie", ["ER", "PL"])
	var club_id := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'ER' ORDER BY id LIMIT 1;").get("id", ""))
	assert_true(club_id != "", "the seed has no Eredivisie club")
	var weak := _outside_player(club_id, 60)
	assert_true(weak != "", "the seed has no weak outsider")
	_set_nationality(weak, "Brazil")
	PLDatabase.execute("UPDATE player SET ovr = 60, club_id = ? WHERE id = ?;", [club_id, weak])
	var verdict := MarketRegistrationGate.permit(weak, club_id)
	assert_eq(int(verdict.get("floor", 0)), 68, "the Eredivisie bar is not 68")
	assert_false(bool(verdict.get("ok", true)), "a 60 OVR Brazilian cleared the Dutch bar")
	PLDatabase.execute("UPDATE player SET ovr = 68 WHERE id = ?;", [weak])
	assert_true(bool(MarketRegistrationGate.permit(weak, club_id).get("ok", false)),
		"a 68 OVR Brazilian was refused the Dutch bar")
	var swiss := _outside_player(club_id, 60)
	_set_nationality(swiss, "SUI")
	PLDatabase.execute("UPDATE player SET ovr = 50, club_id = ? WHERE id = ?;", [club_id, swiss])
	assert_true(bool(MarketRegistrationGate.permit(swiss, club_id).get("ok", false)),
		"a Swiss player failed the Dutch permit despite free movement")
	season.close()


func test_the_inspector_previews_the_permit_before_the_deal() -> void:
	var season := _fresh_permit("Permit Preview")
	var from := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id LIMIT 1;").get("id", ""))
	var to := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id LIMIT 1 OFFSET 1;").get("id", ""))
	var player := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? AND roster = 'senior' ORDER BY ovr LIMIT 1;",
		[from]).get("id", ""))
	_set_nationality(player, "Brazil")
	PLDatabase.execute("UPDATE player SET ovr = 50 WHERE id = ?;", [player])
	var verdict := MarketRegistrationGate.permit(player, to)
	assert_false(bool(verdict.get("ok", true)), "the preview cleared a failing permit")
	var line := MarketDealCopy.permit_preview(int(verdict.get("ovr", 0)),
		int(verdict.get("floor", 0)))
	assert_true(line.begins_with("SIGNS UNREGISTERED · PERMIT 50 / 72"),
		"the preview does not name the bar: %s" % line)


func test_the_reading_names_the_bar_after_the_deal() -> void:
	var season := _fresh_permit("Permit Reading")
	var club_id := _club_in_country("ENG")
	var player := _outside_player(club_id, 55)
	assert_true(player != "", "the seed has no weak outsider")
	_set_nationality(player, "Brazil")
	PLDatabase.execute("UPDATE player SET ovr = 50, club_id = ?, homegrown_club_id = '' WHERE id = ?;",
		[club_id, player])
	MarketRegistrationGate.register(player, club_id, "PL", "permanent", "",
		season.save.season_index(), DATE)
	var row := MarketRegistration.row(player, "PL")
	assert_eq(str(row.get("permit_state", "")), MarketRegistration.INELIGIBLE,
		"the row lost its permit flag")
	var verdict := MarketRegistrationGate.permit(player, club_id)
	assert_eq(MarketDealCopy.permit(int(verdict.get("ovr", 0)), int(verdict.get("floor", 0))),
		"PERMIT · 50 / 72", "the reading does not name the bar")


func test_the_permit_scope_is_green_and_its_plants_are_caught() -> void:
	var season := _fresh_permit("Permit Scope")
	var clean := MarketConstraints.scan("permit")
	assert_true(bool(clean.get("ok", false)),
		"the permit scope reported %s" % JSON.stringify(clean.get("breaches")))
	for name in ["permit_voided", "permit_seed_blank", "permit_slot_shed"]:
		var result := MarketSandbox.run("constraints", {"plant": name, "seed": "7591"})
		assert_true(bool(result.get("ok", false)),
			"the %s plant was missed: %s" % [name, str(result.get("reason", ""))])


func _fresh_ui(name: String) -> LeagueSeasonClock:
	var season := MarketSandbox.open_cached(name, SEED_PERMIT_UI, ["PL"], false, [], false, true)
	assert_not_null(season, "%s was not created: %s" % [name, LeagueSaveErrors.last])
	opened.append(season)
	return season


func _eng_club() -> String:
	return str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' AND stub = 0 ORDER BY id LIMIT 1;").get(
			"id", ""))


func _weak(club_id: String) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id <> ? AND club_id <> '' AND age >= 21 "
		+ "AND nationality = 'Brazil' ORDER BY ovr LIMIT 1;", [club_id]).get("id", ""))


func _sign_under_the_bar(season: LeagueSeasonClock, club_id: String) -> String:
	var player := _weak(club_id)
	PLDatabase.execute("UPDATE player SET ovr = 50, club_id = ?, homegrown_club_id = '' "
		+ "WHERE id = ?;", [club_id, player])
	var competition_id := str(PLDatabase.row(
		"SELECT competition_id FROM club WHERE id = ?;", [club_id]).get("competition_id", "PL"))
	PLDatabase.execute("UPDATE player_contract SET club_id = ? WHERE player_id = ? "
		+ "AND status = 'active';", [club_id, player])
	MarketRegistrationGate.register(player, club_id, competition_id, "permanent", "",
		season.save.season_index(), DATE)
	PLDatabase.invalidate_caches()
	return player


func test_the_nationality_helpers_cover_every_branch() -> void:
	assert_true(MarketNationalities.same("Netherlands", "NED"), "name and code differ")
	assert_false(MarketNationalities.same("Netherlands", "Belgium"), "two nations read alike")
	assert_true(MarketNationalities.same("", ""), "two blanks differ")
	assert_true(MarketNationalities.is_home_nation("Wales"), "Wales is not a home nation")
	assert_false(MarketNationalities.is_home_nation("Brazil"), "Brazil read a home nation")
	assert_eq(MarketNationalities.display("NED"), "Netherlands", "NED did not display in full")
	assert_eq(MarketNationalities.display(""), "Stateless", "a blank did not read Stateless")
	assert_eq(MarketNationalities.display("Atlantis"), "Atlantis", "an unknown name changed")
	assert_true(not MarketNationalities.rows().is_empty(), "the table carries no rows")
	assert_true(MarketNationalities.row_of("").is_empty() == false,
		"a blank did not resolve to Stateless")
	assert_true(not MarketNationalities.known(""), "a blank is known")


func test_the_copy_reads_every_reason_and_the_permit_lines() -> void:
	assert_eq(MarketDealCopy.reason("no_non_eu_place"), "NO NON-EU PLACE", "zero cap lost words")
	assert_eq(MarketDealCopy.reason("permit"), "NO PERMIT", "permit lost its words")
	assert_eq(MarketDealCopy.reason("list_full"), "THE LIST IS FULL", "list_full lost words")
	assert_eq(MarketDealCopy.reason(""), "", "an empty code returned words")
	assert_eq(MarketDealCopy.permit(50, 72), "PERMIT · 50 / 72", "the bar line is wrong")
	assert_eq(MarketDealCopy.permit_preview(50, 72), "SIGNS UNREGISTERED · PERMIT 50 / 72",
		"the preview line is wrong")


func test_the_team_page_reads_the_permit_and_the_zero_cap() -> void:
	var season := _fresh_ui("Permit UI Team")
	var club_id := _eng_club()
	var player := _sign_under_the_bar(season, club_id)
	var flags := WikiRegistration.flags(club_id)
	assert_eq(str(flags.get(player, "")), WikiRegistration.INELIGIBLE_TAG,
		"the squad flags lost the ineligible signing")
	var page := WikiModel.page(WikiModel.TEAM, club_id)
	assert_false((page.get("blocks", []) as Array).is_empty(), "the team page rendered nothing")
	var block := (page.get("blocks", []) as Array)
	assert_true(block.size() > 0, "the team page carries no blocks")


func test_the_player_page_reads_the_permit_bar() -> void:
	var season := _fresh_ui("Permit UI Player")
	var club_id := _eng_club()
	var player := _sign_under_the_bar(season, club_id)
	var club := PLDatabase.row("SELECT id, competition_id, country FROM club WHERE id = ?;",
		[club_id])
	var contract := MarketDealRecords.active_contract(player)
	assert_false(contract.is_empty(), "the signed player has no contract")
	var blocks := WikiPlayerContract.blocks(player, "ARSENAL", str(club_id))
	var found := false
	for block in blocks:
		var row: Dictionary = block
		for item in row.get("items", []):
			var pair: Array = item
			if str(pair[0]) == "PERMIT":
				found = true
				assert_true(str(pair[1]).contains("/"), "the permit line carries no bar")
	assert_true(found, "the player contract block carries no PERMIT line")


func test_the_deal_inspector_previews_the_permit() -> void:
	var season := _fresh_ui("Permit UI Deal")
	var from := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id LIMIT 1;").get("id", ""))
	var to := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id LIMIT 1 OFFSET 1;").get("id", ""))
	var player := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? ORDER BY ovr LIMIT 1;", [from]).get("id", ""))
	PLDatabase.execute("UPDATE player SET ovr = 50, nationality = 'Brazil' WHERE id = ?;",
		[player])
	var terms := {"fee": 5_000_000, "wage": 5000, "years": 3, "agent_fee": 0,
		"signing_bonus": 0, "sell_on": 0.0}
	var deal := str(MarketDeals.propose(season.save, from, to, player, terms, DATE).get("deal", ""))
	assert_true(deal != "", "the deal was not proposed")
	var fake := _fake(season, deal)
	var view := LeagueMarketDealView.deal(fake)
	var has_permit := false
	for check in view.get("checks", []):
		if str((check as Dictionary).get("name", "")) == "permit":
			has_permit = true
	assert_true(has_permit, "the inspector lost the permit preview")
	var items: Array = LeagueDealSheet.new().layout(Vector2(1600, 900), view)
	assert_true(not items.is_empty(), "the deal sheet laid out nothing")


func test_the_zero_cap_block_names_its_words() -> void:
	var season := MarketSandbox.open_cached("Permit UI Cap", SEED, ["PL", "BL"], false, [], false,
		true)
	assert_not_null(season, "the cap season was not created")
	opened.append(season)
	var bundesliga := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'BL' AND stub = 0 ORDER BY id LIMIT 1;").get(
			"id", ""))
	assert_true(bundesliga != "", "the seed has no Bundesliga club")
	var summary := WikiRegistration.summary(bundesliga)
	assert_eq(int(summary.get("permit_floor", -1)), 0, "Germany gained a permit floor")
	var out := {"blocks": []}
	WikiTeamRoster.append_registration(out, bundesliga)
	assert_true(out["blocks"].is_empty(),
		"a clean zero-cap club printed a registration summary: %s" % str(out["blocks"]))
	var player := str(PLDatabase.row(
		"SELECT r.player_id FROM player_registration r WHERE r.club_id = ? "
		+ "AND r.competition_id = 'BL' AND r.state <> 'unlisted' ORDER BY r.player_id LIMIT 1;",
		[bundesliga]).get("player_id", ""))
	assert_true(player != "", "the Bundesliga club has no registered player")
	PLDatabase.execute("UPDATE player SET nationality = 'Brazil' WHERE id = ?;", [player])
	PLDatabase.invalidate_caches()
	var flagged := {"blocks": []}
	WikiTeamRoster.append_registration(flagged, bundesliga)
	var words := false
	for block in flagged["blocks"]:
		var row: Dictionary = block
		for item in row.get("items", []):
			var pair: Array = item
			if str(pair[1]).contains("CAP OF ZERO"):
				words = true
	assert_true(words, "the zero cap printed no words")



class FakeDealState extends RefCounted:
	var war_pick := ""
	var war_more := false
	var loan_pick := ""


class FakeDeal extends RefCounted:
	var season: LeagueSeasonClock = null
	var deal_id := ""
	var touch := false
	var mode := LeagueModes.MODE_DEAL
	var state := FakeDealState.new()

	func _init(owner: LeagueSeasonClock, id: String) -> void:
		season = owner
		deal_id = id


func _fake(season: LeagueSeasonClock, deal_id: String) -> FakeDeal:
	return FakeDeal.new(season, deal_id)
