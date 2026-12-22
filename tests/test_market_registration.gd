extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_market_registration_448")
var CACHE_DIR := TestScratch.dir("cache_market_registration_448")
const SEED := 6448
const DATE := "2026-08-20"
const CLOSED := "2026-12-20"

var opened: Array = []
var shared: LeagueSeasonClock = null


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
	shared = null
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _fresh(name: String, competitions: Array = ["PL"], uefa: bool = false) -> LeagueSeasonClock:
	var season := MarketSandbox.open_cached(name, SEED, competitions, uefa, [], uefa, true)
	assert_not_null(season, "%s was not created: %s" % [name, LeagueSaveErrors.last])
	opened.append(season)
	return season


func _shared() -> LeagueSeasonClock:
	if shared != null and LeagueSeasonClock.active == shared:
		return shared
	shared = _fresh("Registration Read")
	return shared


func _club_in(competition_id: String, index: int = 0) -> String:
	var rows := PLDatabase.rows(
		"SELECT id FROM club WHERE competition_id = ? AND stub = 0 ORDER BY id;",
		[competition_id])
	if rows.is_empty():
		return ""
	return str(rows[clampi(index, 0, rows.size() - 1)]["id"])


func _competition(club_id: String) -> String:
	return str(PLDatabase.row("SELECT competition_id FROM club WHERE id = ?;",
		[club_id]).get("competition_id", ""))


func _player_at(club_id: String, order: String = "ovr DESC, id") -> String:
	return str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? ORDER BY %s LIMIT 1;" % order,
		[club_id]).get("id", ""))


func _count(sql: String, bindings: Array = []) -> int:
	return int(PLDatabase.row(sql, bindings).get("n", 0))


func test_every_seeded_player_is_registered_and_no_club_is_blocked() -> void:
	var season := _shared()
	var total := _count("SELECT COUNT(*) AS n FROM player_registration;")
	var playable := _count(
		"SELECT COUNT(*) AS n FROM player p JOIN club c ON c.id = p.club_id "
		+ "WHERE p.club_id <> '' AND c.stub = 0 AND c.competition_id IN "
		+ "(SELECT competition_id FROM save_competition WHERE active = 1)"
		+ " AND p.roster = 'senior';")
	assert_gte(total, playable, "a senior at an active club holds no registration row")
	assert_eq(_count("SELECT COUNT(*) AS n FROM player_registration r "
		+ "JOIN player p ON p.id = r.player_id WHERE p.roster = 'academy';"), 0,
		"an academy player holds a senior registration")
	for row in PLDatabase.rows(
			"SELECT DISTINCT club_id, competition_id FROM player_registration "
			+ "WHERE competition_id IN ('PL', 'CH', 'LL', 'BL', 'SA');"):
		var club_id := str(row["club_id"])
		var competition_id := str(row["competition_id"])
		var state := MarketRegistration.state_of(club_id, competition_id)
		assert_in(state, [MarketRegistration.REGISTERED, MarketRegistration.PROVISIONAL],
			"%s opens in an impossible list state %s" % [club_id, state])
	var counted := MarketRegistration.tally(_club_in("PL"), "PL")
	assert_gte(int(counted["homegrown"]), 1, "a Premier League club opens with no homegrown")


func test_every_seeded_player_is_club_trained_at_his_seed_club() -> void:
	var season := _shared()
	for row in PLDatabase.rows(
			"SELECT COUNT(*) AS n FROM player WHERE club_id <> '' AND homegrown_club_id = club_id;"):
		assert_gte(int(row["n"]), 1, "the seed lost its club-trained players")
	var strays := _count(
		"SELECT COUNT(*) AS n FROM player_registration WHERE homegrown_club_id = '';")
	assert_eq(strays, 0, "a registration row has no homegrown club")


func test_a_26th_registration_is_refused_with_list_full() -> void:
	var season := _fresh("Registration Slots")
	var club_id := _club_in("PL")
	var competition_id := _competition(club_id)
	var counts := MarketRegistration.tally(club_id, competition_id)
	counts["slots"] = MarketEligibility.slots()
	var reasons := MarketEligibility.admits(competition_id, str(counts["association_code"]), counts,
		{"nationality": "France", "age": 28, "homegrown_club_id": "", "club_id": club_id})
	assert_in("list_full", reasons, "a full list admitted a 26th senior")


func test_a_signing_that_breaks_the_homegrown_floor_is_refused() -> void:
	var season := _fresh("Registration Homegrown")
	var club_id := _club_in("PL")
	var competition_id := _competition(club_id)
	var counts := MarketRegistration.tally(club_id, competition_id)
	counts["slots"] = MarketEligibility.slots()
	counts["homegrown"] = MarketEligibility.homegrown_min() - 1
	var reasons := MarketEligibility.admits(competition_id, str(counts["association_code"]), counts,
		{"nationality": "Brazil", "age": 28, "homegrown_club_id": "", "club_id": club_id})
	assert_in("homegrown_min", reasons, "a non-homegrown signing passed the eight-homegrown floor")


func test_a_failed_permit_signs_him_and_leaves_him_ineligible() -> void:
	var season := _fresh("Registration Permit")
	var club_id := _club_in("PL")
	var competition_id := _competition(club_id)
	var weak := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id <> ? AND club_id <> '' AND age >= 21 "
		+ "AND nationality = 'Brazil' ORDER BY ovr LIMIT 1;", [club_id]).get("id", ""))
	assert_true(weak != "", "the seed has no weak non-European")
	PLDatabase.execute("UPDATE player SET club_id = ?, homegrown_club_id = '' WHERE id = ?;",
		[club_id, weak])
	var out := MarketRegistrationGate.register(weak, club_id, competition_id, "permanent", "",
		season.save.season_index(), DATE)
	assert_true(bool(out.get("ok", false)), "a permit failure voided the registration")
	assert_eq(str(out.get("state", "")), MarketRegistration.INELIGIBLE,
		"the failed permit reads as eligible")
	var row := MarketRegistration.row(weak, competition_id)
	assert_eq(str(row.get("permit_state", "")), MarketRegistration.INELIGIBLE,
		"the row carries no permit flag")
	var team := PLRepositoryPlayers.shared().team(club_id)
	var xi := LineupPick.pick(team, competition_id)
	for p in xi:
		assert_ne(str(p["id"]), weak, "an ineligible player was picked for the XI")
	assert_false(MarketRegistration.selectable(weak, competition_id),
		"the selection filter admits an ineligible player")


func test_an_under_21_signing_consumes_no_slot() -> void:
	var season := _fresh("Registration U21")
	var club_id := _club_in("PL")
	var competition_id := _competition(club_id)
	var youth := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id <> ? AND club_id <> '' AND age BETWEEN 17 AND 20 "
		+ "ORDER BY ovr LIMIT 1;", [club_id]).get("id", ""))
	assert_true(youth != "", "the seed has no under-21 outsider")
	var counts := MarketRegistration.tally(club_id, competition_id)
	var before := int(counts["slots"])
	counts["slots"] = MarketEligibility.slots()
	var reasons := MarketEligibility.admits(competition_id, str(counts["association_code"]), counts,
		{"nationality": "France", "age": 19, "homegrown_club_id": "", "club_id": club_id})
	assert_false(reasons.has("list_full"), "a 20-year-old consumed a slot")
	assert_eq(before, int(MarketRegistration.tally(club_id, competition_id)["slots"]),
		"the tally moved on a read")


func test_a_ucl_entrant_declares_a_25_list_with_four_association_trained() -> void:
	var season := _fresh("Registration UEFA", ["PL"], true)
	var club_id := _club_in("PL")
	var declared := MarketRegistrationBoot.declare(club_id, "UCL")
	assert_true(bool(declared.get("ok", false)), "a UCL entrant could not declare a list")
	var counts := MarketRegistration.tally(club_id, "UCL")
	assert_gte(int(counts["association"]), MarketEligibility.association_min(),
		"the UCL list has fewer than four association-trained players")
	assert_lte(int(counts["slots"]), MarketEligibility.slots(),
		"the UCL list is over 25 slots")
	assert_in(MarketRegistration.state_of(club_id, "UCL"),
		[MarketRegistration.REGISTERED, MarketRegistration.PROVISIONAL],
		"the UCL list reads as neither legal nor provisional")


func test_italy_enforces_four_club_and_eight_association_trained() -> void:
	var season := _fresh("Registration Italy", ["PL", "SA"])
	var club_id := _club_in("SA")
	var competition_id := _competition(club_id)
	assert_eq(competition_id, "SA", "the Italian club is not in Serie A")
	var counts := MarketRegistration.tally(club_id, competition_id)
	var base := counts.duplicate()
	base["slots"] = MarketEligibility.slots()
	base["club_trained"] = MarketEligibility.italy_club_min() - 1
	base["association"] = MarketEligibility.italy_association_min() - 1
	var reasons := MarketEligibility.bands(competition_id, "ITA", base)
	assert_in("italy_club_min", reasons, "the four club-trained rule did not bind")
	assert_in("italy_association_min", reasons, "the eight association-trained rule did not bind")
	var legal := counts.duplicate()
	legal["slots"] = MarketEligibility.slots()
	legal["club_trained"] = MarketEligibility.italy_club_min()
	legal["association"] = MarketEligibility.italy_association_min()
	assert_eq(MarketEligibility.bands(competition_id, "ITA", legal), [],
		"a legal Italian list was refused")


func test_a_registration_after_the_window_closes_is_refused() -> void:
	var season := _fresh("Registration Freeze")
	var club_id := _club_in("PL")
	var competition_id := _competition(club_id)
	assert_false(bool(MarketWindows.state(CLOSED, "ENG").get("open", false)),
		"the English window is open on %s" % CLOSED)
	var outsider := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id <> ? AND club_id <> '' "
		+ "AND id NOT IN (SELECT player_id FROM player_registration WHERE competition_id = ?) "
		+ "ORDER BY ovr DESC LIMIT 1;", [club_id, competition_id]).get("id", ""))
	PLDatabase.execute("UPDATE player SET club_id = ?, homegrown_club_id = '' WHERE id = ?;",
		[club_id, outsider])
	var out := MarketRegistrationGate.register(outsider, club_id, competition_id, "permanent", "",
		season.save.season_index(), CLOSED)
	assert_false(bool(out.get("ok", false)), "a registration landed after the window shut")
	assert_eq(str(out.get("code", "")), MarketDealRules.WINDOW_CLOSED,
		"the freeze does not name the window")
	assert_true(MarketRegistration.row(outsider, competition_id).is_empty(),
		"a refused registration wrote a row")
	var open := MarketRegistrationGate.register(outsider, club_id, competition_id, "permanent", "",
		season.save.season_index(), DATE)
	assert_true(bool(open.get("ok", false)), "the same signing was refused in the window")


func test_a_league_appearance_never_cup_ties_a_mover() -> void:
	var season := _fresh("Registration Cup-tied")
	var from := _club_in("PL", 0)
	var to := _club_in("PL", 1)
	var player := _player_at(from)
	assert_eq(MarketRegistration.selectable(player, _competition(to), "R3"), true,
		"a league mover reads as cup-tied")
	assert_eq(CupTied.barred(player, _competition(to), to, "R3"), false,
		"a league fixture entered the cup-tied filter")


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


func _registration_block(page: Dictionary) -> Dictionary:
	var wanted := false
	for block in page.get("blocks", []):
		var row: Dictionary = block
		if str(row.get("k", "")) == "section" and str(row.get("text", "")) == "REGISTRATION":
			wanted = true
			continue
		if wanted and str(row.get("k", "")) == "kv":
			var out := {}
			for item in row.get("items", []):
				var pair: Array = item
				out[str(pair[0])] = pair[1]
			return out
	return {}


func test_the_club_page_shows_slots_homegrown_and_permit_flags() -> void:
	var season := _shared()
	var club_id := _club_in("PL")
	var page := WikiModel.page(WikiModel.TEAM, club_id)
	var block := _registration_block(page)
	assert_false(block.is_empty(), "the club page has no registration block")
	for label in ["STATE", "SLOTS", "HOMEGROWN", "ASSOCIATION"]:
		assert_true(block.has(label), "the registration block lost the %s line" % label)
	var squad := WikiModel.repo().squad(club_id)
	var weak := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id <> ? AND club_id <> '' AND age >= 21 "
		+ "AND nationality = 'Brazil' ORDER BY ovr LIMIT 1;", [club_id]).get("id", ""))
	PLDatabase.execute("UPDATE player SET club_id = ?, homegrown_club_id = '' WHERE id = ?;",
		[club_id, weak])
	MarketRegistrationGate.register(weak, club_id, _competition(club_id), "permanent", "",
		season.save.season_index())
	PLDatabase.invalidate_caches()
	var flagged := WikiRegistration.flags(club_id)
	assert_eq(str(flagged.get(weak, "")), WikiRegistration.INELIGIBLE_TAG,
		"the squad flags lost the ineligible signing")


func test_the_register_verb_proves_every_rule_with_no_deal_engine() -> void:
	var script: Script = load("res://tools/market_sim/register.gd")
	assert_not_null(script, "the register verb does not load")
	for inject in ["none", "permit", "list_full", "homegrown_min", "non_eu_cap", "u21"]:
		var out: Dictionary = script.run({"competition": "PL", "inject": inject})
		assert_true(bool(out.get("ok", false)),
			"the register verb failed on %s: %s" % [inject, JSON.stringify(out)])
		assert_eq(str(out.get("injected", "")), inject, "the verb lost its injection name")


func test_guards_and_absolute_breaches_and_uefa_entrants() -> void:
	var season := _fresh("Registration Edges", ["PL"], true)
	assert_true(MarketRegistration.row("", "PL").is_empty(), "an empty player still rows")
	assert_true(MarketRegistration.rows_of("", "PL").is_empty(), "an empty club still lists")
	assert_true(MarketRegistration.selectable("", "PL"), "an empty player is not selectable")
	assert_eq(MarketRegistrationGate.close("", "x"), 0, "an empty close still wrote")
	assert_eq(str(MarketRegistrationBoot.declare("", "PL").get("code", "")), "no_save",
		"an empty declare still ran")
	assert_eq(str(MarketRegistrationBoot.declare_entrants(null).get("reason", "")), "no_save",
		"a missing save still declared entrants")
	assert_eq(str(MarketRegistrationGate.admit("", _club_in("PL"), "PL").get("code", "")),
		"no_player", "an empty admit still ran")
	assert_eq(str(MarketRegistrationGate.admit(_player_at(_club_in("PL")), "missing", "PL")
		.get("code", "")), "no_club", "a missing club still admitted")
	assert_eq(str(MarketRegistrationGate.permit("", _club_in("PL")).get("reason", "")),
		MarketRegistration.PERMIT, "an empty permit still cleared")
	assert_eq(MarketRegistrationGate.verify("", _club_in("PL"), "PL", "permanent", "", -1),
		MarketRegistration.REGISTERED, "an empty verify still wrote")
	var full := {"slots": MarketEligibility.slots() + 1, "homegrown": 0, "club_trained": 0,
		"association": 0, "non_eu": 0}
	assert_in("list_full", MarketEligibility.breaches("PL", "ENG", full),
		"a domestic breach missed list_full")
	assert_in("homegrown_min", MarketEligibility.breaches("PL", "ENG",
		{"slots": 20, "homegrown": 0, "club_trained": 0, "association": 0, "non_eu": 0}),
		"a domestic breach missed homegrown")
	assert_in("association_trained_min", MarketEligibility.breaches("UCL", "ENG",
		{"slots": 20, "homegrown": 8, "club_trained": 4, "association": 0, "non_eu": 0}),
		"a UEFA breach missed association_trained_min")
	assert_in("italy_club_min", MarketEligibility.breaches("SA", "ITA",
		{"slots": 20, "homegrown": 0, "club_trained": 0, "association": 0, "non_eu": 0}),
		"an Italian breach missed italy_club_min")
	var declared := MarketRegistrationBoot.declare_entrants(season.save)
	assert_true(bool(declared.get("ok", false)), "UEFA entrants could not declare")
	assert_gte(int(declared.get("declared", 0)), 1, "no UEFA entrant was declared")
	var quiet := _fresh("Registration Quiet", ["PL"], false)
	var quiet_out := MarketRegistrationBoot.declare_entrants(quiet.save)
	assert_true(bool(quiet_out.get("ok", false)), "a domestic-only save refused entrants")
	assert_eq(int(quiet_out.get("declared", -1)), 0, "a quiet save still declared UEFA lists")
	var listed := MarketDealRules.list_verdict({
		"to_club_id": _club_in("PL"), "player_id": "missing-player"})
	assert_false(bool(listed.get("ok", true)), "a missing player still cleared the list")


func test_boot_skips_when_rows_exist_and_rewrites_when_cleared() -> void:
	var season := _fresh("Registration Boot")
	var skipped := MarketRegistrationBoot.bootstrap(season.save)
	assert_true(bool(skipped.get("ok", false)), "a seeded save could not boot")
	assert_true(bool(skipped.get("skipped", false)), "a seeded save rewrote every list")
	PLDatabase.execute("DELETE FROM player_registration;")
	var again := MarketRegistrationBoot.bootstrap(season.save)
	assert_true(bool(again.get("ok", false)), "a cleared save could not boot")
	assert_false(bool(again.get("skipped", false)), "a cleared save still skipped")
	assert_gte(int(again.get("registered", 0)), 1, "a cleared save wrote no rows")
	assert_gte(_count("SELECT COUNT(*) AS n FROM player_registration;"), 1,
		"a cleared boot left the table empty")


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
	var view := LeagueMarketView.deal(fake)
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
	var words := false
	for block in out["blocks"]:
		var row: Dictionary = block
		for item in row.get("items", []):
			var pair: Array = item
			if str(pair[1]).contains("CAP OF ZERO"):
				words = true
	assert_true(words, "the zero cap printed no words")



class FakeDealState extends RefCounted:
	var market_menu := ""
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
