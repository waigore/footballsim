extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_market_ffp_449")
var CACHE_DIR := TestScratch.dir("cache_market_ffp_449")
const SEED := 6449
const DATE := "2026-08-20"

var opened: Array = []
var shared: LeagueSeason = null
var open_ready := false


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	var built := LeagueSeason.create("_ffp_pristine", "generated", "fixture_days", SEED, ["PL"], false)
	assert_not_null(built, "the FFP pristine was not created")
	TestMarketFixture.fund_wage_room(built)
	TestSeasonMint.snapshot(built, SAVE_DIR)
	built.close()
	open_ready = true


func after_all() -> void:
	for season in opened:
		(season as LeagueSeason).close()
	opened.clear()
	shared = null
	open_ready = false
	_clean()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _fresh(name: String) -> LeagueSeason:
	assert_true(open_ready, "the FFP pristine was never minted")
	var season := TestSeasonMint.restore(SAVE_DIR, name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	shared = null
	return season


func _shared() -> LeagueSeason:
	if shared != null and LeagueSeason.active == shared:
		return shared
	shared = _fresh("FFP Read")
	return shared


func _club() -> String:
	return str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id LIMIT 1;").get("id", ""))


func _competition(club_id: String) -> String:
	return str(PLDatabase.row("SELECT competition_id FROM club WHERE id = ?;",
		[club_id]).get("competition_id", ""))


func _breach(club_id: String, season: int) -> void:
	PLDatabase.execute("DELETE FROM club_ledger WHERE club_id = ?;", [club_id])
	PLDatabase.execute(
		"INSERT INTO club_ledger (season_index, date, club_id, kind, amount, counterparty) "
		+ "VALUES (?, ?, ?, ?, ?, ?);",
		[season, DATE, club_id, MarketFinance.KIND_AMORTISATION, 200_000_000, "breach"])


func _ledger(club_id: String, season: int, revenue: int, wages: int, amortisation: int,
		agent: int) -> void:
	PLDatabase.execute("DELETE FROM club_ledger WHERE club_id = ?;", [club_id])
	var rows := [[MarketFinance.KIND_COMMERCIAL, revenue], [MarketFinance.KIND_WAGE, -wages],
		[MarketFinance.KIND_AMORTISATION, amortisation], [MarketFinance.KIND_AGENT, -agent]]
	for row in rows:
		if int(row[1]) == 0:
			continue
		PLDatabase.execute(
			"INSERT INTO club_ledger (season_index, date, club_id, kind, amount, counterparty) "
			+ "VALUES (?, ?, ?, ?, ?, ?);",
			[season, DATE, club_id, str(row[0]), int(row[1]), "check"])


func test_each_term_is_measured_on_its_own() -> void:
	var season := _fresh("FFP Terms")
	var club_id := _club()
	var index := MarketFFPMeasure.season_index()
	PLDatabase.execute("DELETE FROM club_ledger WHERE club_id = ?;", [club_id])
	MarketFinance.post(club_id, DATE, MarketFinance.KIND_COMMERCIAL, 50_000_000, "commercial")
	MarketFinance.post(club_id, DATE, MarketFinance.KIND_GATE, 20_000_000, "gate")
	MarketFinance.post(club_id, DATE, MarketFinance.KIND_PRIZE, 10_000_000, "prize")
	MarketFinance.post(club_id, DATE, MarketFinance.KIND_WAGE, -30_000_000, "squad")
	MarketFinance.post(club_id, DATE, MarketFinance.KIND_AGENT, -5_000_000, "agent")
	var am := MarketFinance.post_amortisation(club_id, DATE, 40_000_000, 4, "")
	var measured := MarketFFPMeasure.earnings(club_id, index, index)
	assert_eq(int(measured["revenue"]), 80_000_000, "revenue is not gate + commercial + prize")
	assert_eq(int(measured["wages"]), 30_000_000, "wages are not the season's wage sum")
	assert_eq(int(measured["amortisation"]), 10_000_000, "amortisation is not the fee spread")
	assert_eq(int(measured["agent"]), 5_000_000, "agent fees are not their own term")
	assert_eq(int(measured["measure"]), 80_000_000 - 30_000_000 - 10_000_000 - 5_000_000,
		"the measure is not revenue minus the three costs")


func test_season_one_is_monitored_and_never_sanctioned() -> void:
	var season := _shared()
	var club_id := _club()
	assert_eq(MarketFFPMeasure.season_index(), 0, "the save does not open in season one")
	assert_true(MarketFFPMeasure.monitored(0), "season one is not monitored")
	_breach(club_id, 0)
	var status := MarketFFPMeasure.status(club_id, 0)
	assert_lt(int(status["headroom"]), 0, "a club over the line still shows headroom")
	assert_eq(str(status["state"]), MarketFFP.MONITORED, "season one carries a live sanction state")
	assert_true(bool(status["compliant"]), "season one sanctioned a non-compliant club")
	assert_false(MarketFFPMeasure.sanctioned(club_id, 0), "season one sanctioned a club")
	assert_false(MarketFFPMeasure.embargoed(club_id, 0), "season one placed an embargo")


func test_a_non_compliant_club_is_refused_an_incoming_registration() -> void:
	var season := _fresh("FFP Embargo")
	var club_id := _club()
	season.save.set_season(1, "2027-28")
	_breach(club_id, 1)
	assert_true(MarketFFPMeasure.sanctioned(club_id, 1), "the club is not over the line")
	var competition_id := _competition(club_id)
	var outsider := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id <> ? AND club_id <> '' "
		+ "AND id NOT IN (SELECT player_id FROM player_registration WHERE competition_id = ?) "
		+ "ORDER BY ovr DESC LIMIT 1;", [club_id, competition_id]).get("id", ""))
	PLDatabase.execute("UPDATE player SET club_id = ?, homegrown_club_id = '' WHERE id = ?;",
		[club_id, outsider])
	var out := MarketRegistrationGate.register(outsider, club_id, competition_id, "permanent", "",
		1, DATE)
	assert_false(bool(out.get("ok", false)), "an embargoed club registered a signing")
	assert_eq(str(out.get("code", "")), MarketDealRules.FFP, "the refusal does not name FFP")
	season.save.set_season(0, "2026-27")


func test_the_booked_points_are_applied_exactly_once_at_the_next_table_start() -> void:
	var season := _fresh("FFP Deduction")
	var club_id := _club()
	var competition_id := _competition(club_id)
	var next := 1
	PLDatabase.execute("DELETE FROM club_ledger WHERE club_id = ?;", [club_id])
	_breach(club_id, next)
	assert_true(MarketFFPMeasure.sanctioned(club_id, next), "the club is not over the line")
	assert_true(MarketFFPSanctions.book_breach(club_id, competition_id, DATE, next),
		"the breach booked no deduction")
	var pending := MarketFFPSanctions.pending(club_id, competition_id, next + 1)
	assert_false(pending.is_empty(), "the deduction is not booked for the next season")
	assert_eq(int(pending.get("points", 0)), MarketFFPMeasure.deduction_points(),
		"the booked points are not the rule's deduction")
	assert_eq(MarketFFPSanctions.apply_at_table_start(competition_id, next + 1), 1,
		"the table start did not apply the booked points")
	var label := season.save.season_label()
	season.save.set_season(next + 1, label)
	season.record.standings.recompute()
	var points := int(PLDatabase.row(
		"SELECT points FROM league_table WHERE club_id = ? AND competition_id = ?;",
		[club_id, competition_id]).get("points", 0))
	assert_eq(points, -MarketFFPMeasure.deduction_points(), "the table did not carry the deduction")
	season.record.standings.recompute()
	var again := int(PLDatabase.row(
		"SELECT points FROM league_table WHERE club_id = ? AND competition_id = ?;",
		[club_id, competition_id]).get("points", 0))
	assert_eq(again, -MarketFFPMeasure.deduction_points(), "a recompute applied the deduction twice")
	assert_eq(MarketFFPSanctions.apply_at_table_start(competition_id, next + 1), 0,
		"a second table start re-applied the deduction")
	season.save.set_season(0, label)


func test_the_sheet_headroom_is_the_value_the_commit_check_uses() -> void:
	var season := _fresh("FFP Headroom")
	var club_id := _club()
	PLDatabase.execute("DELETE FROM club_ledger WHERE club_id = ?;", [club_id])
	var sheet := MarketFinance.ffp_headroom(club_id)
	var measure := MarketFFPMeasure.headroom(club_id)
	assert_eq(sheet, measure, "the sheet and the measure disagree")
	var fee := sheet + 10_000_000
	var page := WikiModel.page(WikiModel.TEAM, club_id)
	var shown := _kv_value(page, "FFP HEADROOM")
	assert_true(shown != "", "the club page lost its FFP headroom")
	var verdict := MarketFFPCommit.check_at_commit({"to_club_id": club_id, "fee": fee, "years": 1,
		"wage": 0, "agent_fee": 0}, {})
	assert_false(bool(verdict.get("ok", false)), "the commit check passed over the headroom")
	var over := MarketFFPCommit.check_at_commit({"to_club_id": club_id, "fee": fee, "years": 1,
		"wage": 0, "agent_fee": 0}, {"force": true})
	assert_true(bool(over.get("ok", false)), "force did not skip the FFP test")
	assert_eq(str(over.get("note", "")), "ffp_override", "a forced deal was not logged")


func test_a_uefa_entrant_is_not_assessed_against_a_uefa_rule_set() -> void:
	var season := _fresh("FFP Domestic")
	var club_id := _club()
	var index := MarketFFPMeasure.season_index()
	PLDatabase.execute("DELETE FROM club_ledger WHERE club_id = ?;", [club_id])
	var as_domestic := MarketFFPMeasure.measure(club_id, index)
	assert_eq(str(as_domestic["association"]), "ENG", "the domestic measure lost its association")
	assert_eq(int(as_domestic["allowed"]),
		MarketFFPMeasure.allowed_loss("ENG"), "the domestic threshold is not the association's")
	var ucl := MarketFFPMeasure.allowed_loss("Europe")
	assert_eq(ucl, MarketRules.count("ffp", "default_allowed_loss", 45000000),
		"a UEFA association was given its own threshold")


func test_the_ffp_verb_measures_embargoes_and_deducts_with_no_deal_engine() -> void:
	var script: Script = load("res://tools/market_sim/ffp.gd")
	assert_not_null(script, "the ffp verb does not load")
	for inject in ["none", "embargo", "deduction"]:
		var out: Dictionary = script.run({"inject": inject})
		assert_true(bool(out.get("ok", false)),
			"the ffp verb failed on %s: %s" % [inject, JSON.stringify(out)])
		assert_eq(str(out.get("injected", "")), inject, "the verb lost its injection name")
		assert_eq(str(out.get("state", "")), MarketFFP.MONITORED,
			"the verb did not open in a monitored season")


func test_a_blocked_deal_names_ffp_and_the_sheet_shows_headroom() -> void:
	var season := _fresh("FFP Deal")
	var from := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id LIMIT 1;").get("id", ""))
	var to := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id LIMIT 1 OFFSET 1;").get("id", ""))
	season.save.set_season(1, "2027-28")
	_breach(to, 1)
	PLDatabase.execute("UPDATE club_finance SET cash = 500000000 WHERE club_id = ?;", [to])
	assert_true(MarketFFPMeasure.sanctioned(to, 1), "the buyer is not over the line")
	var player := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? ORDER BY ovr DESC LIMIT 1;", [from]).get("id", ""))
	var contract := MarketDealRecords.active_contract(player)
	var terms := {"fee": 1_000_000, "wage": int(contract.get("wage", 5000)), "years": 2,
		"agent_fee": 0, "signing_bonus": 0, "sell_on": 0.0}
	var deal := str(MarketDeals.propose(season.save, from, to, player, terms, DATE).get("deal", ""))
	var agreed := MarketDeals.agree(deal, DATE)
	assert_false(bool(agreed.get("ok", false)), "an embargoed club agreed a deal")
	assert_eq(str(agreed.get("reason", "")), MarketDealRules.FFP, "the deal does not name FFP")
	var sheet := _kv_value(WikiModel.page(WikiModel.TEAM, to), "FFP HEADROOM")
	assert_true(sheet != "", "the finance sheet shows no headroom")
	season.save.set_season(0, "2026-27")


func test_the_month_tick_embargoes_but_never_books() -> void:
	var season := _fresh("FFP Tick")
	var club_id := _club()
	var competition_id := _competition(club_id)
	PLDatabase.execute("DELETE FROM club_ledger WHERE club_id = ?;", [club_id])
	_breach(club_id, 1)
	season.save.set_season(1, "2027-28")
	var out := MarketFFPSanctions.tick(season.save, DATE)
	assert_gte(int(out.get("embargoed", 0)), 1, "the month tick found no embargoed club")
	var pending := MarketFFPSanctions.pending(club_id, competition_id, 2)
	assert_true(pending.is_empty(), "the month tick booked a deduction")
	season.save.set_season(0, "2026-27")


func test_a_monitored_season_tick_books_nothing() -> void:
	var season := _fresh("FFP Tick Season One")
	var club_id := _club()
	PLDatabase.execute("DELETE FROM club_ledger WHERE club_id = ?;", [club_id])
	_breach(club_id, 0)
	var out := MarketFFPSanctions.tick(season.save, DATE)
	assert_eq(int(out.get("embargoed", 0)), 0, "season one placed an embargo on a tick")
	assert_eq(int(out.get("booked", 0)), 0, "season one booked a deduction on a tick")


func test_ffp_null_and_empty_edges() -> void:
	var season := _fresh("FFP Edges")
	var club_id := _club()
	assert_eq(int(MarketFFPSanctions.tick(null, DATE).get("embargoed", -1)), 0,
		"a null tick still embargoed")
	assert_eq(MarketFFPSanctions.apply_all(null), 0, "a null apply_all still deducted")
	assert_false(MarketFFPSanctions.book("", "PL", 6, "x", DATE), "an empty book still wrote")
	assert_false(MarketFFPSanctions.book(club_id, "", 6, "x", DATE), "a book without competition wrote")
	assert_false(MarketFFPSanctions.book(club_id, "PL", 0, "x", DATE), "a zero-point book still wrote")
	assert_eq(MarketFFPSanctions.apply_at_table_start(""), 0, "an empty apply still ran")
	assert_eq(str(MarketFFPMeasure.association_of("")), "", "an empty club still has an association")
	assert_eq(MarketFFPMeasure.allowed_loss("missing-association"),
		MarketRules.count("ffp", "default_allowed_loss", 45000000),
		"a missing association did not fall back")
	assert_eq(MarketFFPMeasure.season_index(), season.save.season_index(),
		"season_index lost the open save")
	assert_eq(MarketFFPSanctions.apply_all(season.save), 0, "season one still applied deductions")
	var status := MarketFFPMeasure.status(club_id, 1)
	assert_in(str(status.get("state", "")), [MarketFFP.COMPLIANT, MarketFFP.BREACH],
		"a live season had no FFP state")


func test_the_commit_cost_counts_the_signing_bonus() -> void:
	_fresh("FFP Bonus")
	var club_id := _club()
	PLDatabase.execute("DELETE FROM club_ledger WHERE club_id = ?;", [club_id])
	var room := MarketFFPMeasure.headroom(club_id)
	assert_gt(room, 0, "the scratch club has no headroom to spend")
	var deal := {"to_club_id": club_id, "player_id": "", "fee": 0, "years": 1, "wage": 0,
		"agent_fee": 0, "signing_bonus": room / 2, "id": ""}
	assert_eq(MarketFFPCommit.projected_cost(deal), room / 2, "a fee-free signing bonus was not costed")
	var seen := MarketFFPCommit.projection(deal)
	assert_eq(int(seen["remaining"]), room - room / 2, "the bonus did not move the headroom")
	assert_true(bool(seen["fits"]), "a bonus inside the headroom did not fit")
	assert_true(bool(MarketFFPCommit.check_at_commit(deal, {}).get("ok", false)),
		"the gate refused a bonus inside the headroom")
	deal["signing_bonus"] = room + 1
	var over := MarketFFPCommit.check_at_commit(deal, {})
	assert_false(bool(over.get("ok", true)), "a bonus past the headroom passed the gate")
	assert_eq(str(over.get("note", "")), "headroom", "the refusal does not name the headroom")


func test_the_commit_cost_has_every_term_exactly_once() -> void:
	var deal := {"to_club_id": "club", "player_id": "", "fee": 10_000_000, "years": 4,
		"wage": 100_000, "agent_fee": 1_000_000, "signing_bonus": 2_000_000, "id": ""}
	var expected := 2_500_000 + 5_200_000 + 1_000_000 + 2_000_000
	assert_eq(MarketFFPCommit.projected_cost(deal), expected,
		"the commit cost is not amort + wage + agent + bonus")
	deal.erase("signing_bonus")
	assert_eq(MarketFFPCommit.projected_cost(deal), expected - 2_000_000, "an absent bonus was still costed")
	deal["years"] = 1
	assert_eq(MarketFFPCommit.projected_cost(deal), 10_000_000 + 5_200_000 + 1_000_000,
		"a one-year fee was not costed in full")


func test_every_ledger_kind_has_exactly_one_ffp_term() -> void:
	assert_eq(MarketFFPMeasure.unmapped_kinds(), [], "a ledger kind has no FFP term")
	var seen := {}
	for kind in MarketFinance.KINDS:
		var name := MarketFFPMeasure.term(str(kind))
		assert_in(name, MarketFFP.TERMS, "%s has no FFP term" % str(kind))
		assert_false(seen.has(str(kind)), "%s is counted twice" % str(kind))
		seen[str(kind)] = name
	assert_eq(MarketFFPMeasure.kinds_of(MarketFFP.TERM_REVENUE).size(), 3, "the revenue kinds moved")
	assert_eq(MarketFFPMeasure.kinds_of(MarketFFP.TERM_COST).size(), 5, "the cost kinds moved")
	assert_eq(MarketFFPMeasure.kinds_of(MarketFFP.TERM_CAPITAL).size(), 5, "the capital kinds moved")
	assert_eq(str(MarketFFPMeasure.term("mystery")), "", "an unknown kind was given a term")


func test_the_measure_reads_revenue_and_costs_only() -> void:
	_fresh("FFP Capital")
	var club_id := _club()
	var index := MarketFFPMeasure.season_index()
	PLDatabase.execute("DELETE FROM club_ledger WHERE club_id = ?;", [club_id])
	MarketFinance.post(club_id, DATE, MarketFinance.KIND_COMMERCIAL, 50_000_000, "commercial")
	MarketFinance.post(club_id, DATE, MarketFinance.KIND_WAGE, -30_000_000, "squad")
	MarketFinance.post(club_id, DATE, MarketFinance.KIND_AGENT, -5_000_000, "agent")
	MarketFinance.post_amortisation(club_id, DATE, 40_000_000, 4, "")
	var before := MarketFFPMeasure.earnings(club_id, index, index)
	MarketFinance.post(club_id, DATE, MarketFinance.KIND_FEE, -20_000_000, "seller")
	MarketFinance.post(club_id, DATE, MarketFinance.KIND_SELL_ON, -3_000_000, "seller")
	MarketFinance.post(club_id, DATE, MarketFinance.KIND_SOLIDARITY, -2_000_000, "training")
	MarketFinance.post(club_id, DATE, MarketFinance.KIND_TRAINING, -1_000_000, "home")
	MarketFinance.post(club_id, DATE, MarketFinance.KIND_FFP, -4_000_000, "league")
	var after := MarketFFPMeasure.earnings(club_id, index, index)
	assert_eq(int(after["measure"]), int(before["measure"]), "a capital kind moved the measure")
	assert_eq(int(after["revenue"]), 50_000_000, "the revenue kinds moved")
	assert_eq(int(after["wages"]), 30_000_000, "the wage term moved")
	assert_eq(int(after["amortisation"]), 10_000_000, "the amortisation term moved")
	assert_eq(int(after["agent"]), 5_000_000, "the agent term moved")


func test_the_ffp_verb_costs_a_bonus_against_the_headroom() -> void:
	var script: Script = load("res://tools/market_sim/ffp.gd")
	assert_not_null(script, "the ffp verb does not load")
	var out: Dictionary = script.run({"inject": "cost"})
	assert_true(bool(out.get("ok", false)), "the cost case failed: %s" % JSON.stringify(out))
	var outcome: Dictionary = out.get("outcome", {})
	assert_eq(int(outcome.get("bonus", 0)), 5_000_000, "the cost case lost its bonus")
	assert_gte(int(outcome.get("cost", 0)), 5_000_000, "the bonus was not costed")
	assert_eq(int(outcome.get("remaining", 0)),
		int(outcome.get("headroom", 0)) - int(outcome.get("cost", 0)),
		"the cost did not come off the headroom")


func _kv_value(page: Dictionary, label: String) -> String:
	for block in page.get("blocks", []):
		if str((block as Dictionary).get("k", "")) != "kv":
			continue
		for item in (block as Dictionary).get("items", []):
			if str((item as Array)[0]) == label:
				return str((item as Array)[1])
	return ""


func _door_ids(page: Dictionary) -> Array:
	var out: Array = []
	for block in page.get("blocks", []):
		if str((block as Dictionary).get("k", "")) != "door":
			continue
		for item in (block as Dictionary).get("items", []):
			out.append(str((item as Dictionary).get("id", "")))
	return out


func _news_kinds(club_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT kind FROM market_news WHERE club_id = ? ORDER BY id;", [club_id]):
		out.append(str(row.get("kind", "")))
	return out


func _settle(save: LeagueSave, date: String) -> Dictionary:
	return MarketFFPSanctions.settle(save, date)


func test_the_settle_books_six_points_for_the_next_season_and_announces_it() -> void:
	var season := _fresh("FFP Settle Book")
	var club_id := _club()
	var competition_id := _competition(club_id)
	season.save.set_season(1, "2027-28")
	_breach(club_id, 1)
	var out := _settle(season.save, DATE)
	assert_gte(int(out.get("booked", 0)), 1, "the settle booked no deduction")
	var pending := MarketFFPSanctions.pending(club_id, competition_id, 2)
	assert_false(pending.is_empty(), "the settle left no next-season row")
	assert_eq(int(pending.get("points", 0)), MarketFFPMeasure.deduction_points(),
		"the settle booked the wrong points")
	assert_true(_news_kinds(club_id).has(MarketNews.FFP_BOOK), "the settle wrote no book news")
	season.save.set_season(0, "2026-27")


func test_a_club_that_recovers_before_settle_leaves_no_row() -> void:
	var season := _fresh("FFP Settle Recover")
	var club_id := _club()
	var competition_id := _competition(club_id)
	season.save.set_season(1, "2027-28")
	_breach(club_id, 1)
	MarketFFPSanctions.book_breach(club_id, competition_id, DATE, 1)
	assert_false(MarketFFPSanctions.pending(club_id, competition_id, 2).is_empty(),
		"a month tick left no row to void")
	PLDatabase.execute("DELETE FROM club_ledger WHERE club_id = ?;", [club_id])
	var out := _settle(season.save, DATE)
	assert_gte(int(out.get("voided", 0)), 1, "the settle voided no row")
	assert_true(MarketFFPSanctions.pending(club_id, competition_id, 2).is_empty(),
		"a recovered club still carries a pending row")
	season.save.set_season(0, "2026-27")


func test_the_settle_books_into_the_league_the_club_now_plays() -> void:
	var season := _fresh("FFP Settle Move")
	var club_id := _club()
	var competition_id := _competition(club_id)
	season.save.set_season(1, "2027-28")
	_breach(club_id, 1)
	_settle(season.save, DATE)
	assert_eq(str(MarketFFPSanctions.pending_for(club_id, 2).get("competition_id", "")),
		competition_id, "the settle did not book against the club's league")
	PLDatabase.execute("UPDATE club SET competition_id = 'CH' WHERE id = ?;", [club_id])
	season.save.set_season(2, "2028-29")
	MarketFFPSanctions.apply_all(season.save)
	var row := PLDatabase.row(
		"SELECT competition_id, applied FROM season_penalty WHERE club_id = ? AND season_index = 2;",
		[club_id])
	assert_eq(str(row.get("competition_id", "")), "CH",
		"the applied row did not follow the club into its new league")
	assert_eq(int(row.get("applied", 0)), 1, "the moved row did not apply")
	PLDatabase.execute("UPDATE club SET competition_id = 'PL' WHERE id = ?;", [club_id])
	season.save.set_season(0, "2026-27")


func test_clear_pending_voids_the_row_once_and_never_lifts_the_embargo() -> void:
	var season := _fresh("FFP Clear")
	var club_id := _club()
	var competition_id := _competition(club_id)
	season.save.set_season(1, "2027-28")
	_breach(club_id, 1)
	_settle(season.save, DATE)
	assert_false(MarketFFPSanctions.pending(club_id, competition_id, 2).is_empty(),
		"the settle left no row to clear")
	var before := _news_kinds(club_id)
	var out := MarketFFPSanctions.clear_pending(club_id, 2, DATE)
	assert_true(bool(out.get("ok", false)), "CLEAR PENDING refused a live row")
	var row := PLDatabase.row(
		"SELECT voided, voided_on, god FROM season_penalty WHERE club_id = ? AND season_index = 2;",
		[club_id])
	assert_eq(int(row.get("voided", 0)), 1, "the row was not voided")
	assert_eq(str(row.get("voided_on", "")), DATE, "the row carries no void date")
	assert_eq(str(row.get("god", "")), "clear", "the row carries no god stamp")
	assert_true(MarketFFPSanctions.pending(club_id, competition_id, 2).is_empty(),
		"a voided row still reads pending")
	assert_true(MarketFFPMeasure.embargoed(club_id), "clearing a row lifted the live embargo")
	assert_eq(_news_kinds(club_id).count(MarketNews.FFP_CLEAR), 1,
		"clearing wrote %d news rows" % _news_kinds(club_id).count(MarketNews.FFP_CLEAR))
	assert_true(_news_kinds(club_id).size() == before.size() + 1,
		"clearing wrote more than one news row")
	season.save.set_season(0, "2026-27")


func test_a_voided_row_does_not_block_the_next_seasons_booking() -> void:
	var season := _fresh("FFP Clear Rebook")
	var club_id := _club()
	var competition_id := _competition(club_id)
	season.save.set_season(1, "2027-28")
	_breach(club_id, 1)
	_settle(season.save, DATE)
	MarketFFPSanctions.clear_pending(club_id, 2, DATE)
	season.save.set_season(2, "2027-28")
	_breach(club_id, 2)
	_settle(season.save, DATE)
	var row := MarketFFPSanctions.pending(club_id, competition_id, 3)
	assert_false(row.is_empty(), "a cleared row blocked the next season's booking")
	assert_eq(int(row.get("points", 0)), MarketFFPMeasure.deduction_points(),
		"the rebooked row carries the wrong points")
	season.save.set_season(0, "2026-27")


func test_the_settle_writes_one_row_per_breach_and_none_for_a_compliant_club() -> void:
	var season := _fresh("FFP Settle Idempotent")
	var club_id := _club()
	var competition_id := _competition(club_id)
	season.save.set_season(1, "2027-28")
	_breach(club_id, 1)
	_settle(season.save, DATE)
	var first := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM season_penalty WHERE club_id = ? AND season_index = 2;",
		[club_id]).get("n", 0))
	_settle(season.save, DATE)
	var second := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM season_penalty WHERE club_id = ? AND season_index = 2;",
		[club_id]).get("n", 0))
	assert_eq(first, 1, "the settle stacked %d rows" % first)
	assert_eq(second, 1, "a second settle stacked another row")
	assert_eq(_news_kinds(club_id).count(MarketNews.FFP_BOOK), 1,
		"a second settle wrote a second book news row")
	season.save.set_season(0, "2026-27")


func test_the_team_page_reads_the_live_embargo_and_pending_and_offers_clear() -> void:
	var season := _fresh("FFP Team Page")
	var club_id := _club()
	var competition_id := _competition(club_id)
	season.save.set_season(1, "2027-28")
	_breach(club_id, 1)
	var live := WikiModel.page(WikiModel.TEAM, club_id)
	assert_eq(_kv_value(live, "EMBARGO"), "HEADROOM " + MarketCurrency.format(
		MarketFinance.ffp_headroom(club_id)), "the team page shows no live embargo")
	_settle(season.save, DATE)
	var booked := WikiModel.page(WikiModel.TEAM, club_id)
	assert_eq(_kv_value(booked, "PENDING −%d" % MarketFFPMeasure.deduction_points()),
		"NEXT SEASON", "the team page shows no pending deduction")
	assert_true(_door_ids(booked).has("ffp_clear:" + club_id),
		"the team page offers no CLEAR PENDING door")
	MarketFFPSanctions.clear_pending(club_id, 2, DATE)
	var cleared := WikiModel.page(WikiModel.TEAM, club_id)
	assert_eq(_kv_value(cleared, "PENDING −%d" % MarketFFPMeasure.deduction_points()), "",
		"a cleared row still reads PENDING")
	assert_false(_door_ids(cleared).has("ffp_clear:" + club_id),
		"a cleared club still offers CLEAR PENDING")
	assert_eq(_kv_value(cleared, "EMBARGO"), "HEADROOM " + MarketCurrency.format(
		MarketFinance.ffp_headroom(club_id)), "clearing a row lifted the live embargo line")
	assert_eq(str(MarketFFPSanctions.league_of(club_id)), competition_id,
		"the club lost its league")
	season.save.set_season(0, "2026-27")


func test_the_state_change_writes_exactly_one_news_row() -> void:
	var season := _fresh("FFP State News")
	var club_id := _club()
	season.save.set_season(1, "2027-28")
	_breach(club_id, 1)
	var first := MarketFFPSanctions.tick(season.save, DATE)
	assert_gte(int(first.get("announced", 0)), 1, "the breach wrote no embargo news")
	assert_eq(_news_kinds(club_id).count(MarketNews.FFP_EMBARGO), 1,
		"the breach wrote %d embargo rows" % _news_kinds(club_id).count(MarketNews.FFP_EMBARGO))
	MarketFFPSanctions.tick(season.save, DATE)
	assert_eq(_news_kinds(club_id).count(MarketNews.FFP_EMBARGO), 1,
		"a held breach wrote a second embargo row")
	PLDatabase.execute("DELETE FROM club_ledger WHERE club_id = ?;", [club_id])
	MarketFFPSanctions.tick(season.save, DATE)
	assert_eq(_news_kinds(club_id).count(MarketNews.FFP_LIFT), 1,
		"a recovery wrote no lift row")
	assert_eq(str(MarketFFPSanctions.stored_state(club_id)).split(":", true, 1)[1],
		MarketFFP.COMPLIANT, "the stored state did not follow the recovery")
	season.save.set_season(0, "2026-27")