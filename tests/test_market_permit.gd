extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_market_permit_713")
var CACHE_DIR := TestScratch.dir("cache_market_permit_713")
const SEED := 7713
const DATE := "2026-08-20"

var opened: Array = []


func before_all() -> void:
	MarketConstraints.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func after_all() -> void:
	MarketConstraints.assert_on_breach = true
	for season in opened:
		(season as LeagueSeason).close()
	opened.clear()
	_clean()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _fresh(name: String, competitions: Array = ["PL", "CH", "LL", "SA", "BL"]) -> LeagueSeason:
	var season := MarketSandbox.open_cached(name, SEED, competitions, false, [], false,
		"fixture_days", true)
	assert_not_null(season, "%s was not created: %s" % [name, LeagueSave.last_error])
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
		+ "AND age >= 21 ORDER BY ovr DESC LIMIT 1;", [club_id, ovr_cap]).get("id", ""))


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


func test_an_iso3_eu_nationality_is_not_non_eu() -> void:
	assert_false(MarketEligibility.is_non_eu("FRA", "ENG"), "FRA read non-EU at an English club")
	assert_false(MarketEligibility.is_non_eu("POR", "ENG"), "POR read non-EU at an English club")
	assert_false(MarketEligibility.is_non_eu("DEN", "ENG"), "DEN read non-EU at an English club")


func test_a_welsh_player_at_a_welsh_club_and_an_english_club() -> void:
	var season := _fresh("Permit Home Nations")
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
	assert_eq(MarketEligibility.permit_threshold("ESP"), 0, "Spain invented a permit bar")
	assert_eq(MarketEligibility.permit_threshold("ITA"), 0, "Italy invented a permit bar")


func test_a_non_eu_player_under_the_bar_signs_ineligible_and_keeps_his_slot() -> void:
	var season := _fresh("Permit Bar")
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
	var season := _fresh("Permit Clear")
	var club_id := _club_in_country("ENG")
	var competition_id := str(PLDatabase.row(
		"SELECT competition_id FROM club WHERE id = ?;", [club_id]).get("competition_id", ""))
	var strong := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id <> ? AND club_id <> '' AND ovr >= 82 "
		+ "ORDER BY ovr DESC LIMIT 1;", [club_id]).get("id", ""))
	assert_true(strong != "", "the seed has no strong outsider")
	_set_nationality(strong, "Brazil")
	PLDatabase.execute("UPDATE player SET club_id = ?, homegrown_club_id = '' WHERE id = ?;",
		[club_id, strong])
	var out := MarketRegistrationGate.register(strong, club_id, competition_id, "permanent", "",
		season.save.season_index(), DATE)
	assert_eq(str(out.get("state", "")), MarketRegistration.REGISTERED,
		"a player over the bar read ineligible")


func test_a_matching_association_never_fails_the_permit() -> void:
	var season := _fresh("Permit Match")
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
	var season := _fresh("Permit Deal")
	var from := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id LIMIT 1;").get("id", ""))
	var to := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id LIMIT 1 OFFSET 1;").get("id", ""))
	var player := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? ORDER BY ovr LIMIT 1;", [from]).get("id", ""))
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
	var season := _fresh("Permit Zero Cap")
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


func test_the_inspector_previews_the_permit_before_the_deal() -> void:
	var season := _fresh("Permit Preview")
	var from := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id LIMIT 1;").get("id", ""))
	var to := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id LIMIT 1 OFFSET 1;").get("id", ""))
	var player := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? ORDER BY ovr LIMIT 1;", [from]).get("id", ""))
	_set_nationality(player, "Brazil")
	PLDatabase.execute("UPDATE player SET ovr = 50 WHERE id = ?;", [player])
	var verdict := MarketRegistrationGate.permit(player, to)
	assert_false(bool(verdict.get("ok", true)), "the preview cleared a failing permit")
	var line := MarketDealCopy.permit_preview(int(verdict.get("ovr", 0)),
		int(verdict.get("floor", 0)))
	assert_true(line.begins_with("SIGNS UNREGISTERED · PERMIT 50 / 72"),
		"the preview does not name the bar: %s" % line)


func test_the_reading_names_the_bar_after_the_deal() -> void:
	var season := _fresh("Permit Reading")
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
	var season := _fresh("Permit Scope")
	var clean := MarketConstraints.scan("permit")
	assert_true(bool(clean.get("ok", false)),
		"the permit scope reported %s" % JSON.stringify(clean.get("breaches")))
	for name in ["permit_voided", "permit_seed_blank", "permit_slot_shed"]:
		var result := MarketSandbox.run("constraints", {"plant": name, "seed": "7591"})
		assert_true(bool(result.get("ok", false)),
			"the %s plant was missed: %s" % [name, str(result.get("reason", ""))])


func test_the_nationality_table_covers_its_edge_reads() -> void:
	var listed: Array = MarketNationalities.rows()
	assert_gte(listed.size(), 10, "the published table is empty")
	assert_eq(MarketNationalities.display("NED"), "Netherlands",
		"a code did not expand to its full name")
	assert_eq(MarketNationalities.display(""), "Stateless",
		"a blank nationality did not read Stateless")
	assert_eq(MarketNationalities.display("NotARealNation"), "NotARealNation",
		"an unknown nationality was rewritten")
	assert_true(MarketNationalities.same("Netherlands", "NED"),
		"a name and its code did not match")
	assert_true(MarketNationalities.same("Ghostland", "Ghostland"),
		"two unknown equal strings did not match")
	assert_false(MarketNationalities.same("Ghostland", "Otherland"),
		"two unknown unequal strings matched")
	assert_false(MarketNationalities.known(""), "a blank nationality read as known")
	assert_true(MarketNationalities.row_of("").get("name", "") == "Stateless"
		or MarketNationalities.row_of("").is_empty() == false,
		"a blank nationality did not resolve to Stateless")
	assert_true(MarketNationalities.row_of("DefinitelyMissing").is_empty(),
		"an unknown nationality invented a row")
	assert_true(MarketNationalities.is_home_nation("Wales"),
		"Wales is not a home nation")
	assert_false(MarketNationalities.is_home_nation("Brazil"),
		"Brazil read as a home nation")
	assert_false(MarketEligibility.is_association_trained("Wales", ""),
		"an empty association still trained a player")


func test_the_encyclopedia_names_a_failing_permit() -> void:
	var season := _fresh("Permit Wiki")
	var club_id := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' AND stub = 0 ORDER BY id LIMIT 1;").get(
			"id", ""))
	assert_true(club_id != "", "the seed has no Premier League club")
	var player := _outside_player(club_id, 55)
	assert_true(player != "", "the seed has no weak outsider")
	_set_nationality(player, "Brazil")
	PLDatabase.execute("UPDATE player SET ovr = 50, club_id = ?, homegrown_club_id = '' WHERE id = ?;",
		[club_id, player])
	var out := MarketRegistrationGate.register(player, club_id, "PL", "permanent", "",
		season.save.season_index(), DATE)
	assert_eq(str(out.get("state", "")), MarketRegistration.INELIGIBLE,
		"the wiki fixture lost its ineligible permit: %s" % str(out))
	PLDatabase.execute(
		"INSERT OR REPLACE INTO player_contract (player_id, club_id, season_index, start_date, "
		+ "end_date, wage, signing_bonus, agent_fee, release_clause, option_years, status, "
		+ "deal_id, declined) VALUES (?, ?, ?, ?, ?, ?, 0, 0, 0, 0, 'active', '', 0);",
		[player, club_id, season.save.season_index(), DATE, "2029-06-30", 5000])
	var line := WikiPlayerContract._permit_line(player, club_id, {
		"permit_state": MarketRegistration.INELIGIBLE,
		"permit_reason": MarketRegistration.PERMIT,
	})
	assert_eq(line, "50 / 72", "the permit line lost its bar: %s" % line)
	var club_name := str(PLDatabase.row("SELECT name FROM club WHERE id = ?;", [club_id]).get(
		"name", ""))
	assert_false(MarketContracts.of_player(player).is_empty(), "the wiki fixture has no contract")
	assert_eq(str(MarketDealRecords.registration(player, "PL").get("permit_state", "")),
		MarketRegistration.INELIGIBLE, "the registration lost its permit flag")
	var blocks: Array = WikiPlayerContract.blocks(player, club_name, "registered")
	var permit_seen := false
	for block in blocks:
		if str(block.get("k", "")) != "kv":
			continue
		for item in block.get("items", []):
			if str(item[0]) == "PERMIT":
				permit_seen = true
	assert_true(permit_seen, "the player page lost its PERMIT row: %s" % JSON.stringify(blocks))
	assert_eq(WikiTeamRoster._permit_label(club_id, player), "PERMIT · 50 / 72",
		"the squad list flag lost its bar")
	var page := {"blocks": []}
	WikiTeamRoster.append_registration(page, club_id)
	WikiTeamRoster.append_squad_list(page, club_id)
	assert_gte((page["blocks"] as Array).size(), 2, "the club page lost its registration blocks")
	var preview := LeagueMarketView._permit_preview({
		"player_id": player, "to_club_id": club_id,
	})
	assert_eq(str(preview.get("name", "")), "permit", "the deal inspector lost the permit preview")
	assert_true(str(preview.get("detail", "")).contains("PERMIT"),
		"the permit preview has no words: %s" % str(preview.get("detail", "")))
	assert_true(LeagueMarketView._permit_preview({"player_id": "", "to_club_id": club_id}).is_empty(),
		"an empty player still previewed a permit")
	var bundesliga := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'BL' AND stub = 0 ORDER BY id LIMIT 1;").get(
			"id", ""))
	var zero := {"blocks": []}
	WikiTeamRoster.append_registration(zero, bundesliga)
	var zero_named := false
	for block in zero["blocks"]:
		if str(block.get("k", "")) != "kv":
			continue
		for item in block.get("items", []):
			if str(item[1]).contains("NO NON-EU PLACE"):
				zero_named = true
	assert_true(zero_named, "a German zero cap lost its words on the club page")
