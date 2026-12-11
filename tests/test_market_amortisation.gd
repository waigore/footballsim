extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_market_amort_588")
var CACHE_DIR := TestScratch.dir("cache_market_amort_588")
const SEED := 6488
const DATE := "2026-08-20"

var opened: Array = []
var pristine_ready := false


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	var built := LeagueSeason.create("_amort_pristine", "generated", "fixture_days", SEED,
		["PL"], false)
	assert_not_null(built, "the amortisation pristine season was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR)
	built.close()
	pristine_ready = true


func after_all() -> void:
	for season in opened:
		(season as LeagueSeason).close()
	opened.clear()
	pristine_ready = false
	_clean()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _fresh(name: String) -> LeagueSeason:
	assert_true(pristine_ready, "the amortisation pristine season was never snapped")
	var season := TestSeasonMint.restore(SAVE_DIR, name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _club(offset: int = 0) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY name LIMIT 1 OFFSET ?;",
		[offset]).get("id", ""))


func _count(sql: String, bindings: Array = []) -> int:
	return int(PLDatabase.row(sql, bindings).get("n", 0))


func _slices(fee: int, years: int) -> Array:
	return MarketAmortisation.slices(fee, years)


func _walk(season: LeagueSeason, club_id: String, fee: int, years: int,
		post_first: bool = true) -> Dictionary:
	var deal := {
		"id": "deal:walk:%d:%d" % [fee, years], "to_club_id": club_id, "from_club_id": "",
		"player_id": "", "fee": fee, "years": years,
		"season_index": int(season.save.season_index()),
	}
	MarketAmortisation.schedule(deal, DATE)
	if not post_first:
		PLDatabase.execute("UPDATE amort_schedule SET posted = 0 WHERE deal_id = ?;",
			[str(deal["id"])])
		PLDatabase.execute("DELETE FROM club_ledger WHERE deal_id = ?;", [str(deal["id"])])
	return deal


func _deal_row(id: String, to: String, from: String, player: String, fee: int, years: int,
		season: int) -> Dictionary:
	var row := {
		"id": id, "kind": "permanent", "season_index": season, "state": "agreed",
		"from_club_id": from, "to_club_id": to, "player_id": player, "fee": fee,
		"wage": 1000, "signing_bonus": 0, "agent_fee": 0, "years": years, "sell_on": 0.0,
		"window_id": "", "reason": "", "god": "", "opened_on": DATE, "signed_on": "",
		"clears_on": "", "deal_terms": "{}",
	}
	assert_true(MarketDealRecords.create(row), "the deal row %s was not written" % id)
	return row


func test_the_schedule_table_has_seven_columns_and_its_pair_key() -> void:
	_fresh("Amort Schema")
	var columns: Array = []
	for row in PLDatabase.rows("PRAGMA table_info(amort_schedule);"):
		columns.append(str(row["name"]))
	assert_eq(columns.size(), 7, "amort_schedule does not hold seven columns: %s" % JSON.stringify(columns))
	for name in ["deal_id", "club_id", "player_id", "season_index", "amount", "posted", "voided"]:
		assert_in(name, columns, "amort_schedule lost its %s column" % name)
	var row := PLDatabase.row(
		"SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'amort_schedule';")
	assert_true("PRIMARY KEY (deal_id, season_index)" in str(row.get("sql", "")),
		"the schedule is not keyed by deal and season")


func test_an_exact_division_still_posts_the_fee_over_every_season() -> void:
	var season := _fresh("Amort Exact")
	var club_id := _club()
	var deal := _walk(season, club_id, 40_000_000, 4)
	for index in range(4):
		MarketAmortisation.post_due(club_id, index, DATE)
	var rows := MarketAmortisation.rows_of(str(deal["id"]))
	assert_eq(rows.size(), 4, "forty over four wrote %d schedule rows" % rows.size())
	for index in range(4):
		var line := _count(
			"SELECT COALESCE(SUM(amount), 0) AS n FROM club_ledger WHERE kind = ? "
			+ "AND deal_id = ? AND season_index = ?;",
			[MarketFinance.KIND_AMORTISATION, str(deal["id"]), index])
		assert_eq(line, 10_000_000, "season %d did not post ten million" % index)
	assert_eq(MarketAmortisation.posted_sum(str(deal["id"])), 40_000_000,
		"the four slices do not sum to the fee")
	var ledger := PLDatabase.row(
		"SELECT COUNT(*) AS n, COALESCE(SUM(amount), 0) AS total FROM club_ledger "
		+ "WHERE kind = ? AND deal_id = ?;",
		[MarketFinance.KIND_AMORTISATION, str(deal["id"])])
	assert_eq(int(ledger.get("n", 0)), 4, "the deal does not carry four amortisation rows")
	assert_eq(int(ledger.get("total", 0)), 40_000_000,
		"the four amortisation rows do not sum to forty million")


func test_a_non_divisible_fee_puts_the_remainder_on_the_last_slice() -> void:
	assert_eq(_slices(10_000_001, 3), [3_333_333, 3_333_333, 3_333_335],
		"ten million and one over three does not fold the remainder into the last slice")
	var season := _fresh("Amort Remainder")
	var club_id := _club()
	var deal := _walk(season, club_id, 10_000_001, 3)
	for index in range(3):
		MarketAmortisation.post_due(club_id, index, DATE)
	assert_eq(MarketAmortisation.posted_sum(str(deal["id"])), 10_000_001,
		"the folded remainder does not sum to the fee")
	var last := _count(
		"SELECT COALESCE(SUM(amount), 0) AS n FROM club_ledger WHERE deal_id = ? "
		+ "AND season_index = 2;", [str(deal["id"])])
	assert_eq(last, 3_333_335, "the last slice does not carry the remainder")


func test_a_fee_smaller_than_the_term_sums_to_the_fee() -> void:
	assert_eq(_slices(2, 4), [0, 0, 0, 2], "a fee below the term does not land on the last slice")
	assert_eq(_slices(0, 4), [], "a zero fee wrote a slice")
	assert_eq(_slices(-5, 3), [], "a negative fee wrote a slice")
	assert_eq(_slices(9, 1), [9], "a one-year term did not post the whole fee")


func test_the_rollover_posts_the_next_slice_once_and_never_twice() -> void:
	var season := _fresh("Amort Rollover")
	var club_id := _club()
	var deal := _walk(season, club_id, 40_000_000, 4, false)
	MarketAmortisation.post_due_for_save(season.save, 1, DATE)
	var first := _count(
		"SELECT COUNT(*) AS n FROM club_ledger WHERE kind = ? AND deal_id = ? AND season_index = 1;",
		[MarketFinance.KIND_AMORTISATION, str(deal["id"])])
	assert_eq(first, 1, "the first rollover did not post season two's slice")
	MarketAmortisation.post_due_for_save(season.save, 1, DATE)
	var again := _count(
		"SELECT COUNT(*) AS n FROM club_ledger WHERE kind = ? AND deal_id = ? AND season_index = 1;",
		[MarketFinance.KIND_AMORTISATION, str(deal["id"])])
	assert_eq(again, 1, "a second rollover re-posted season two's slice")
	var posted := _count(
		"SELECT COALESCE(SUM(posted), 0) AS n FROM amort_schedule WHERE deal_id = ?;",
		[str(deal["id"])])
	assert_eq(posted, 1, "the schedule does not record exactly one posted slice")


func test_the_amortisation_line_never_moves_cash() -> void:
	var season := _fresh("Amort Cash")
	var club_id := _club()
	var deal := _walk(season, club_id, 24_000_000, 4, false)
	var cash := MarketFinance.cash(club_id)
	for index in range(4):
		MarketAmortisation.post_due(club_id, index, DATE)
	assert_eq(MarketFinance.cash(club_id), cash, "amortisation moved the club's cash")
	assert_eq(_count("SELECT COUNT(*) AS n FROM club_ledger WHERE kind = ? AND deal_id = ?;",
		[MarketFinance.KIND_AMORTISATION, str(deal["id"])]), 4,
		"the deal does not carry four amortisation lines")


func test_the_measure_counts_the_slice_in_its_own_window() -> void:
	var season := _fresh("Amort Measure")
	var club_id := _club()
	var deal := _walk(season, club_id, 40_000_000, 4, false)
	PLDatabase.execute("DELETE FROM club_ledger WHERE club_id = ?;", [club_id])
	MarketAmortisation.post_due(club_id, 0, DATE)
	MarketAmortisation.post_due(club_id, 2, DATE)
	var first := MarketFFPMeasure.measure(club_id, 0)
	var both := MarketFFPMeasure.measure(club_id, 2)
	assert_eq(int(first["amortisation"]), 10_000_000,
		"season zero does not count only its own slice")
	assert_eq(int(both["amortisation"]), 20_000_000,
		"season two's window does not sum slices zero and two")
	assert_eq(MarketAmortisation.posted_sum(str(deal["id"])), 20_000_000,
		"the two posted slices do not sum")


func test_a_disposal_writes_off_the_remaining_book_value_once() -> void:
	var season := _fresh("Amort Disposal")
	var club_id := _club()
	var deal := _walk(season, club_id, 40_000_000, 4)
	MarketAmortisation.post_due(club_id, 0, DATE)
	var written := MarketAmortisation.dispose(str(deal["id"]), DATE, 1)
	assert_eq(written, 30_000_000, "the disposal did not write off the three remaining slices")
	var voided := _count(
		"SELECT COUNT(*) AS n FROM amort_schedule WHERE deal_id = ? AND voided = 1;",
		[str(deal["id"])])
	assert_eq(voided, 3, "three unposted slices were not voided")
	var season_three := _count(
		"SELECT COUNT(*) AS n FROM club_ledger WHERE deal_id = ? AND season_index = 3;",
		[str(deal["id"])])
	assert_eq(season_three, 0, "a voided slice still posted in its own season")
	assert_eq(MarketAmortisation.posted_sum(str(deal["id"])), 40_000_000,
		"amortisation over the deal's life is not exactly the fee")


func test_a_sale_in_season_two_voids_the_buyers_schedule() -> void:
	var season := _fresh("Amort Sale")
	var buyer := _club(0)
	var seller := _club(1)
	var reseller := _club(2)
	var player := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? AND roster = 'senior' "
		+ "ORDER BY ovr DESC LIMIT 1;", [seller]).get(
		"id", ""))
	var bought := _deal_row("deal:buy:1", buyer, seller, player, 40_000_000, 4, 0)
	var first := MarketDealCommit.run(bought, DATE, {"allow_all_list": true})
	assert_true(bool(first.get("ok", false)), "the first deal did not commit: %s" % JSON.stringify(first))
	MarketAmortisation.post_due(buyer, 1, DATE)
	var resale := _deal_row("deal:resale:1", reseller, buyer, player, 5_000_000, 2, 2)
	var sold := MarketDealCommit.run(resale, DATE, {"allow_all_list": true})
	assert_true(bool(sold.get("ok", false)), "the resale did not commit: %s" % JSON.stringify(sold))
	var after_sale := _count(
		"SELECT COUNT(*) AS n FROM club_ledger WHERE deal_id = ? AND season_index >= 3;",
		["deal:buy:1"])
	assert_eq(after_sale, 0, "a slice posted in a season after the sale")
	var write_off := _count(
		"SELECT COALESCE(SUM(amount), 0) AS n FROM club_ledger WHERE deal_id = ? "
		+ "AND season_index = 2;", ["deal:buy:1"])
	assert_eq(write_off, 20_000_000, "the disposal season did not carry the remaining write-off once")
	assert_eq(MarketAmortisation.posted_sum("deal:buy:1"), 40_000_000,
		"the buyer's total amortisation is not exactly the fee")


func test_a_deal_sealed_for_season_one_lands_in_season_one() -> void:
	var season := _fresh("Amort Attribution")
	var buyer := _club(0)
	var seller := _club(1)
	var player := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? AND roster = 'senior' "
		+ "ORDER BY ovr DESC LIMIT 1;", [seller]).get(
		"id", ""))
	assert_eq(season.save.season_index(), 0, "the save did not open in season zero")
	var row := _deal_row("deal:attr:1", buyer, seller, player, 30_000_000, 3, 1)
	var out := MarketDealCommit.run(row, DATE, {"allow_all_list": true})
	assert_true(bool(out.get("ok", false)), "the season-one deal did not commit: %s" % JSON.stringify(out))
	var in_season_zero := _count(
		"SELECT COUNT(*) AS n FROM club_ledger WHERE deal_id = 'deal:attr:1' AND season_index = 0 "
		+ "AND kind = ?;", [MarketFinance.KIND_AMORTISATION])
	assert_eq(in_season_zero, 0, "a season-one deal posted its amortisation in season zero")
	var in_season_one := _count(
		"SELECT COUNT(*) AS n FROM club_ledger WHERE deal_id = 'deal:attr:1' AND season_index = 1 "
		+ "AND kind = ?;", [MarketFinance.KIND_AMORTISATION])
	assert_eq(in_season_one, 1, "a season-one deal did not post its first slice in season one")


func test_a_three_year_loan_conversion_writes_three_schedule_rows() -> void:
	var season := _fresh("Amort Loan")
	var parent := _club(0)
	var loanee := _club(1)
	var player := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? AND roster = 'senior' "
		+ "ORDER BY ovr DESC LIMIT 1;", [parent]).get(
		"id", ""))
	var wage := int(MarketDealRecords.active_contract(player).get("wage", 5000))
	var loan := MarketLoans.propose(season.save, parent, loanee, player, {
		"wage": wage, "wage_loanee": wage / 2, "start_date": DATE, "end_date": "2027-05-31",
		"fee": 0, "option_kind": "obligation", "buy_fee": 9_000_000, "years": 3,
		"trigger_kind": "season_end", "trigger_value": ""}, DATE)
	assert_true(bool(loan.get("ok", false)), "the loan did not propose: %s" % JSON.stringify(loan))
	var sealed := MarketLoans.seal(str(loan.get("loan", "")), DATE)
	assert_true(bool(sealed.get("ok", false)), "the loan did not seal: %s" % JSON.stringify(sealed))
	PLDatabase.execute("UPDATE league_fixture SET status = 'played';")
	var fired := MarketLoans.fire_obligations(season.save, DATE)
	assert_eq(fired, 1, "the obligation did not fire")
	var row := MarketLoanRecords.load(str(loan.get("loan", "")))
	assert_eq(str(row.get("status", "")), MarketLoanRecords.CONVERTED, "the loan did not convert")
	var deal_id := str(row.get("deal_id", ""))
	var rows := MarketAmortisation.rows_of(deal_id)
	assert_eq(rows.size(), 3, "a three-year conversion wrote %d schedule rows" % rows.size())
	var scheduled := 0
	for line in rows:
		scheduled += int((line as Dictionary).get("amount", 0))
	assert_eq(scheduled, 9_000_000, "the conversion's schedule does not sum to the buy fee")
	assert_eq(MarketAmortisation.posted_sum(deal_id), 3_000_000,
		"the conversion posted more than its first slice at signing")


func test_a_retired_player_stops_charging_at_the_rollover() -> void:
	var season := _fresh("Amort Retire")
	var club_id := _club()
	var player := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? AND roster = 'senior' "
		+ "ORDER BY ovr ASC LIMIT 1;", [club_id]).get(
		"id", ""))
	var contract := MarketDealRecords.active_contract(player)
	var deal := {
		"id": "deal:retire:1", "to_club_id": club_id, "from_club_id": "",
		"player_id": player, "fee": 20_000_000, "years": 4, "season_index": 0,
	}
	assert_false(contract.is_empty(), "the seeded player holds no contract")
	MarketAmortisation.schedule(deal, DATE)
	PLDatabase.execute("DELETE FROM player WHERE id = ?;", [player])
	assert_eq(MarketAmortisation.dispose_orphaned(DATE, 1), 15_000_000,
		"the orphaned schedule was not written off")
	assert_eq(MarketAmortisation.posted_sum(str(deal["id"])), 20_000_000,
		"the retired player still totals more than his fee")


func test_the_ledger_verb_walks_a_fee_with_amort_and_prints_its_slices() -> void:
	var script: Script = load("res://tools/market_sim/ledger.gd")
	assert_not_null(script, "the ledger verb is missing")
	var out: Dictionary = script.run({"amort": "1", "fee": "10000001", "years": "3"})
	assert_true(bool(out.get("ok", false)), "the ledger --amort walk failed: %s" % JSON.stringify(out))
	assert_eq(out.get("posted", []), [3_333_333, 3_333_333, 3_333_335],
		"the ledger --amort walk printed the wrong slices")
	assert_eq(int(out.get("total", 0)), 10_000_001, "the ledger --amort walk did not total the fee")


func test_the_amort_verb_walks_and_prints_its_slices() -> void:
	var script: Script = load("res://tools/market_sim/amort.gd")
	assert_not_null(script, "the amort verb is missing")
	var out: Dictionary = script.run({"fee": "10000001", "years": "3"})
	assert_true(bool(out.get("ok", false)), "the amort walk failed: %s" % JSON.stringify(out))
	assert_eq(out.get("posted", []), [3_333_333, 3_333_333, 3_333_335],
		"the verb printed the wrong slices")
	assert_eq(int(out.get("total", 0)), 10_000_001, "the verb's total is not the fee")
	var disposed: Dictionary = script.run({"fee": "10000001", "years": "3", "dispose": "1"})
	assert_true(bool(disposed.get("ok", false)), "the disposal walk failed")
	assert_eq(int(disposed.get("total", 0)), 10_000_001,
		"the disposal walk did not still total the fee")


func test_the_commit_and_the_finance_split_post_one_kind_of_amortisation() -> void:
	var season := _fresh("Amort Commit")
	var buyer := _club(0)
	var seller := _club(1)
	var player := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? AND roster = 'senior' "
		+ "ORDER BY ovr DESC LIMIT 1;", [seller]).get(
		"id", ""))
	var row := _deal_row("deal:commit:1", buyer, seller, player, 40_000_000, 4, 0)
	var out := MarketDealCommit.run(row, DATE, {"allow_all_list": true})
	assert_true(bool(out.get("ok", false)), "the deal did not commit: %s" % JSON.stringify(out))
	var rows := _count(
		"SELECT COUNT(*) AS n FROM amort_schedule WHERE deal_id = 'deal:commit:1';")
	assert_eq(rows, 4, "the commit wrote %d schedule rows" % rows)
	assert_eq(_count(
		"SELECT COUNT(*) AS n FROM club_ledger WHERE deal_id = 'deal:commit:1' AND kind = ?;",
		[MarketFinance.KIND_AMORTISATION]), 1,
		"the commit did not post exactly one amortisation slice at signing")
