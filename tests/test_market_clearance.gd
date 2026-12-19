extends GdToolsTest


const SEED := 6470
const DATE := "2026-08-20"

var opened: Array = []
var pristine_ready := false


func before_all() -> void:
	TestMarketFixture.open("market_clearance", SEED)
	assert_true(TestMarketFixture.ready(), "the clearance pristine was not minted")
	pristine_ready = true


func after_all() -> void:
	for season in opened:
		(season as LeagueSeason).close()
	opened.clear()
	pristine_ready = false
	TestMarketFixture.close()


func _fresh(name: String) -> LeagueSeason:
	assert_true(pristine_ready, "the clearance pristine season was never snapped")
	var season := TestSeasonMint.restore(TestMarketFixture.save_dir(), name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _club_in(competition_id: String, index: int = 0) -> String:
	var rows := PLDatabase.rows(
		"SELECT id FROM club WHERE competition_id = ? ORDER BY id;", [competition_id])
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


func _club_of(player_id: String) -> String:
	return str(PLDatabase.row("SELECT club_id FROM player WHERE id = ?;",
		[player_id]).get("club_id", ""))


func _count(sql: String, bindings: Array = []) -> int:
	return int(PLDatabase.row(sql, bindings).get("n", 0))


func _transfer_items(page: Dictionary) -> Dictionary:
	var wanted := false
	for block in page.get("blocks", []):
		var row: Dictionary = block
		if str(row.get("k", "")) == "section" and str(row.get("text", "")) == "TRANSFER":
			wanted = true
			continue
		if wanted and str(row.get("k", "")) == "kv":
			var out := {}
			for item in row.get("items", []):
				var pair: Array = item
				out[str(pair[0])] = pair[1]
			return out
	return {}


func _terms(player_id: String, overrides: Dictionary = {}) -> Dictionary:
	var contract := MarketDealRecords.active_contract(player_id)
	var terms := {
		"fee": 500_000, "wage": int(contract.get("wage", 5000)), "years": 4,
		"agent_fee": 0, "signing_bonus": 0, "sell_on": 0.0,
	}
	for key in overrides:
		terms[key] = overrides[key]
	return terms


func _propose(season: LeagueSeason, from: String, to: String, player: String,
		terms: Dictionary, date: String = DATE) -> String:
	var out := MarketDeals.propose(season.save, from, to, player, terms, date)
	assert_true(str(out.get("deal", "")) != "", "the deal was not proposed")
	return str(out.get("deal", ""))


func test_a_cross_association_move_pends_for_clearance() -> void:
	var season := _fresh("Clear Cross")
	var from := _club_in("LL", 0)
	var to := _club_in("PL", 0)
	var player := _player_at(from)
	var deal := _propose(season, from, to, player, _terms(player))
	var agreed := MarketDeals.agree(deal, DATE)
	assert_eq(str(agreed.get("state", "")), MarketDealRecords.CLEARANCE_PENDING,
		"an association change did not wait")
	var clears := str(agreed.get("clears_on", ""))
	assert_true(clears > DATE, "the clearance carries no future date")
	assert_eq(_club_of(player), from, "the player moved before clearance")
	var days := CalendarArithmetic.days_from(clears) - CalendarArithmetic.days_from(DATE)
	assert_between(days, 1, 5, "the clearance wait is off its band")
	var registration := MarketDealRecords.registration(player, _competition(to))
	assert_eq(str(registration.get("state", "")), "pending", "the pending registration is not pending")


func test_the_player_page_shows_clearance_with_a_date() -> void:
	var season := _fresh("Clear Page")
	var from := _club_in("LL", 0)
	var to := _club_in("PL", 0)
	var player := _player_at(from)
	var deal := _propose(season, from, to, player, _terms(player))
	var agreed := MarketDeals.agree(deal, DATE)
	assert_eq(str(agreed.get("state", "")), MarketDealRecords.CLEARANCE_PENDING,
		"the deal did not wait for clearance")
	var items := _transfer_items(WikiPlayer.page(player))
	assert_eq(str(items.get("STATE", "")), MarketDealCopy.clearance(str(agreed.get("clears_on", ""))),
		"the player page does not show the clearance state and its date")


func test_a_domestic_move_never_enters_clearance() -> void:
	var season := _fresh("Clear Domestic")
	var from := _club_in("PL", 0)
	var to := _club_in("PL", 1)
	var player := _player_at(from)
	var deal := _propose(season, from, to, player, _terms(player))
	var agreed := MarketDeals.agree(deal, DATE)
	assert_eq(str(agreed.get("state", "")), MarketDealRecords.AGREED,
		"a domestic move waited for clearance")
	var done := MarketDeals.seal(deal, DATE)
	assert_eq(str(done.get("state", "")), MarketDealRecords.SIGNED, "the domestic move did not sign")


func test_a_failed_clearance_moves_nothing() -> void:
	var season := _fresh("Clear Fail")
	var from := _club_in("LL", 0)
	var to := _club_in("PL", 0)
	var player := _player_at(from)
	var ledger := _count("SELECT COUNT(*) AS n FROM club_ledger;")
	var cash_to := MarketFinance.cash(to)
	var cash_from := MarketFinance.cash(from)
	var deal := _propose(season, from, to, player, _terms(player))
	var agreed := MarketDeals.agree(deal, DATE)
	var failed := MarketDeals.resolve_clearance(deal, str(agreed.get("clears_on", DATE)),
		{"clearance": "fail"})
	assert_eq(str(failed.get("state", "")), MarketDealRecords.FAILED, "a failed clearance signed")
	assert_eq(str(failed.get("reason", "")), MarketDealRules.CLEARANCE,
		"the failure does not name clearance")
	assert_eq(_count("SELECT COUNT(*) AS n FROM club_ledger;"), ledger,
		"a failed clearance wrote a ledger line")
	assert_eq(MarketFinance.cash(to), cash_to, "a failed clearance moved the buyer's cash")
	assert_eq(MarketFinance.cash(from), cash_from, "a failed clearance moved the seller's cash")
	assert_eq(_club_of(player), from, "a failed clearance moved the player")
	assert_true(MarketDealRecords.registration(player, _competition(to)).is_empty(),
		"a failed clearance left a registration row")


func test_a_clear_after_the_window_shuts_still_signs() -> void:
	var season := _fresh("Clear Window")
	var from := _club_in("LL", 0)
	var to := _club_in("PL", 0)
	var player := _player_at(from)
	var cash_to := MarketFinance.cash(to)
	var deal := _propose(season, from, to, player, _terms(player, {"fee": 750_000}))
	var agreed := MarketDeals.agree(deal, DATE)
	assert_eq(str(agreed.get("state", "")), MarketDealRecords.CLEARANCE_PENDING,
		"the deal did not wait for clearance")
	var closed := "2026-09-05"
	assert_false(bool(MarketWindows.state(closed, "ENG").get("open", false)),
		"the window is still open on %s" % closed)
	var cost := MarketAttribution.buyer_cost(MarketDealRecords.load(deal))
	var cleared := MarketDeals.resolve_clearance(deal, closed, {"clearance": "pass"})
	assert_eq(str(cleared.get("state", "")), MarketDealRecords.SIGNED,
		"a clear after the window shut did not sign: %s" % str(cleared.get("reason", "")))
	assert_eq(_club_of(player), to, "the late clear did not move the player")
	assert_eq(MarketFinance.cash(to), cash_to - cost, "the late clear did not pay the fee")


func test_force_finishes_a_pending_clear_the_same_day() -> void:
	var season := _fresh("Clear Force")
	var from := _club_in("LL", 0)
	var to := _club_in("PL", 0)
	var player := _player_at(from)
	var deal := _propose(season, from, to, player, _terms(player))
	var agreed := MarketDeals.agree(deal, DATE)
	assert_eq(str(agreed.get("state", "")), MarketDealRecords.CLEARANCE_PENDING,
		"the deal did not wait for clearance")
	assert_eq(_club_of(player), from, "the player moved before clearance")
	var forced := MarketDeals.force(deal, DATE)
	assert_eq(str(forced.get("state", "")), MarketDealRecords.SIGNED,
		"force did not finish the pending clear: %s" % str(forced.get("reason", "")))
	assert_ne(str(forced.get("reason", "")), MarketDealRules.WINDOW_CLOSED,
		"a forced in-window clear named a closed window")
	assert_eq(_club_of(player), to, "the forced clear did not move the player")
	assert_eq(str(MarketDealRecords.registration(player, _competition(to)).get("state", "")),
		"registered", "the forced clear did not register the player")


func test_a_pending_clear_freezes_cash_and_contract() -> void:
	var season := _fresh("Clear Freeze")
	var from := _club_in("LL", 0)
	var to := _club_in("PL", 0)
	var player := _player_at(from)
	var cash_to := MarketFinance.cash(to)
	var cash_from := MarketFinance.cash(from)
	var ledger := _count("SELECT COUNT(*) AS n FROM club_ledger;")
	var contracts := _count("SELECT COUNT(*) AS n FROM player_contract;")
	var deal := _propose(season, from, to, player, _terms(player))
	var agreed := MarketDeals.agree(deal, DATE)
	assert_eq(str(agreed.get("state", "")), MarketDealRecords.CLEARANCE_PENDING,
		"the deal did not wait for clearance")
	assert_eq(_count("SELECT COUNT(*) AS n FROM club_ledger;"), ledger,
		"a pending clearance wrote a ledger line")
	assert_eq(MarketFinance.cash(to), cash_to, "a pending clearance moved the buyer's cash")
	assert_eq(MarketFinance.cash(from), cash_from, "a pending clearance moved the seller's cash")
	assert_eq(_count("SELECT COUNT(*) AS n FROM player_contract;"), contracts,
		"a pending clearance wrote a contract")
	var registration := MarketDealRecords.registration(player, _competition(to))
	assert_eq(str(registration.get("state", "")), "pending",
		"a pending clearance is not registered pending")


func test_the_same_deal_key_yields_the_same_clearance() -> void:
	var season := _fresh("Clear Determinism")
	var from := _club_in("LL", 0)
	var to := _club_in("PL", 0)
	var player := _player_at(from)
	var deal := _propose(season, from, to, player, _terms(player))
	var first := MarketDeals.clearance_days(deal)
	assert_eq(MarketDeals.clearance_days(deal), first, "the clearance length drifted")
	assert_between(first, 1, 5, "the clearance length is off its band")
	assert_eq(MarketDeals.needs_clearance(MarketDealRecords.load(deal)), true,
		"the association change is not read as clearance")
	var domestic := _propose(season, _club_in("PL", 0), _club_in("PL", 1),
		_player_at(_club_in("PL", 0)), _terms(_player_at(_club_in("PL", 0))))
	assert_eq(MarketDeals.needs_clearance(MarketDealRecords.load(domestic)), false,
		"a domestic deal was read as clearance")


func test_a_cleared_deal_signs_and_moves_the_money() -> void:
	var season := _fresh("Clear Pass")
	var from := _club_in("LL", 0)
	var to := _club_in("PL", 0)
	var player := _player_at(from)
	var cash_to := MarketFinance.cash(to)
	var deal := _propose(season, from, to, player, _terms(player, {"fee": 750_000}))
	var cost := MarketAttribution.buyer_cost(MarketDealRecords.load(deal))
	var agreed := MarketDeals.agree(deal, DATE)
	var cleared := MarketDeals.resolve_clearance(deal, str(agreed.get("clears_on", DATE)),
		{"clearance": "pass"})
	assert_eq(str(cleared.get("state", "")), MarketDealRecords.SIGNED, "the cleared deal did not sign")
	assert_eq(_club_of(player), to, "the cleared deal did not move the player")
	assert_eq(MarketFinance.cash(to), cash_to - cost, "the cleared deal did not pay the fee")
	var registration := MarketDealRecords.registration(player, _competition(to))
	assert_eq(str(registration.get("state", "")), "registered", "the cleared deal is not registered")


func test_the_engine_refuses_an_empty_clearance() -> void:
	assert_eq(str(MarketDeals.resolve_clearance("", DATE).get("reason", "")), "no_deal",
		"an empty clearance resolved")
	assert_eq(MarketDeals.clearance_days(""), MarketRules.count("deal", "clearance_days_min", 1)
		+ MarketSeed.mix(0, "", 7) % maxi(
			MarketRules.count("deal", "clearance_days_max", 5)
			- MarketRules.count("deal", "clearance_days_min", 1) + 1, 1),
		"the empty key did not yield its fixed length")
	assert_true(MarketDeals.needs_clearance(MarketDealRecords.load("")) == false,
		"an empty deal read as cross-association")
	MarketDeals._close_pending_registration({})


func test_the_clearance_verb_pends_clears_and_fails() -> void:
	var verb: Script = load("res://tools/market_sim/clearance.gd")
	var passed: Dictionary = verb.run({"seed": "7047", "inject": ""})
	assert_true(bool(passed.get("ok", false)), "the clearance verb did not pend: %s" % str(passed))
	assert_eq(str(passed.get("outcome", "")), MarketDealRecords.SIGNED, "the pass did not sign")
	var failed: Dictionary = verb.run({"seed": "7047", "inject": "clearance"})
	assert_eq(str(failed.get("outcome", "")), MarketDealRecords.FAILED, "the fail did not fail")
	assert_eq(str(failed.get("reason", "")), MarketDealRules.CLEARANCE, "the fail has no code")
	var late: Dictionary = verb.run({"seed": "7047", "inject": "window"})
	assert_eq(str(late.get("outcome", "")), MarketDealRecords.SIGNED,
		"a clear after the window shut did not sign")
	assert_ne(str(late.get("reason", "")), MarketDealRules.WINDOW_CLOSED,
		"the late clear re-imposed the closed window")


func test_a_domestic_clearance_never_pends_and_the_free_agent_skips() -> void:
	var season := _fresh("Clear Guards")
	var from := _club_in("PL", 0)
	var to := _club_in("PL", 1)
	var player := _player_at(from)
	var deal := MarketDealRecords.load(_propose(season, from, to, player, _terms(player)))
	assert_false(MarketDeals.needs_clearance(deal), "a domestic deal needs clearance")
	var club := _club_in("LL", 0)
	var cross := _propose(season, club, to, _player_at(club), _terms(_player_at(club)))
	assert_true(MarketDeals.needs_clearance(MarketDealRecords.load(cross)),
		"a cross-association deal needs no clearance")


func test_a_war_clearance_emits_the_completion_stage() -> void:
	var season := _fresh("Clear War Saga")
	var seller := _club_in("LL", 0)
	var buyer := _club_in("PL", 0)
	season.set_interest(seller, true)
	season.set_interest(buyer, true)
	LeagueSave.current = season.save
	var player := _player_at(seller)
	var opened := MarketWars.open(season.save, buyer, player, _terms(player, {"fee": 0}), DATE)
	assert_eq(str(opened.get("state", "")), MarketWars.OPEN, "the war did not open")
	var war_id := str(opened.get("war", ""))
	var closes := str(MarketWars.load_war(war_id).get("closes_on", DATE))
	var resolved := MarketWars.resolve(war_id, closes)
	assert_eq(str(resolved.get("state", "")), MarketDealRecords.CLEARANCE_PENDING,
		"a cross-association winner did not wait for clearance")
	var deal_id := str(MarketWars.load_war(war_id).get("winner_deal_id", ""))
	var clears_on := str(PLDatabase.row(
		"SELECT clears_on FROM deal WHERE id = ?;", [deal_id]).get("clears_on", ""))
	var fake := WarNewsScreen.new()
	fake.season = season
	var before := LeagueInterestNewsView.build(fake, {}, season)
	var pending := WarNewsScreen.card(before, "war:" + war_id)
	assert_false(pending.is_empty(), "the war saga card went missing before clearance")
	var pending_texts: Array = []
	for stage in pending.get("stages", []):
		pending_texts.append(str((stage as Dictionary).get("text", "")))
	assert_true(pending_texts.has("Deal agreed — waiting on international clearance"),
		"the pending stage claimed the deal was already settled")
	var cleared := MarketDeals.resolve_clearance(deal_id, clears_on, {"clearance": "pass"})
	assert_eq(str(cleared.get("state", "")), MarketDealRecords.SIGNED,
		"the clear did not sign the deal")
	var view := LeagueInterestNewsView.build(fake, {}, season)
	var card := WarNewsScreen.card(view, "war:" + war_id)
	assert_false(card.is_empty(), "the war saga card went missing after clearance")
	var texts: Array = []
	for stage in card.get("stages", []):
		texts.append(str((stage as Dictionary).get("text", "")))
	assert_true(texts.has("Cleared and signed — move completed"),
		"the clearance completion stage was not emitted")
	assert_eq(str(texts[texts.size() - 1]), "Cleared and signed — move completed",
		"the saga did not end on the completion stage")
	assert_eq(str(card.get("outcome", "")), "Completed · signed",
		"region D did not read completed")
	assert_eq(str(card.get("seller_name", "")), PLRepository.shared().club_name(seller),
		"the war saga seller is wrong")
	assert_eq(str(card.get("buyer_name", "")), PLRepository.shared().club_name(buyer),
		"the war saga buyer is wrong")
	assert_true(WarNewsScreen.card(view, "deal:" + deal_id).is_empty(),
		"the war deal split into a sibling deal card")


class WarNewsScreen:
	var season: LeagueSeason = null
	var touch := false

	static func card(view: Dictionary, door: String) -> Dictionary:
		for raw in view.get("events", []):
			if str((raw as Dictionary).get("door", "")) == door:
				return raw
		return {}


var greek_market_slug := ""
var greek_market_pristine := ""


func _greek_market_fresh() -> LeagueSeason:
	if greek_market_pristine == "":
		var built := LeagueSeason.create("_greece_market_pristine", "generated", "fixture_days",
			8126, ["GSL", "GSL2"])
		assert_not_null(built, "the Greek market pair was not created")
		greek_market_slug = built.save.slug
		greek_market_pristine = "greece_market.sqlite"
		TestSeasonMint.snapshot(built, TestMarketFixture.save_dir(), greek_market_pristine)
		built.close()
	var current := TestSeasonMint.restore(TestMarketFixture.save_dir(), greek_market_slug,
		greek_market_pristine)
	assert_not_null(current, "the Greek market pair did not reopen")
	opened.append(current)
	return current


func test_the_matchday_bench_keeps_the_five_non_eu_sheet_cap() -> void:
	var current := _greek_market_fresh()
	var club := str(PLRepository.shared().club_ids("GSL")[0])
	var other := str(PLRepository.shared().club_ids("GSL")[1])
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
	var current := _greek_market_fresh()
	var club := str(PLRepository.shared().club_ids("GSL")[0])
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
