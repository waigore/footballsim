extends GdToolsTest

const DATE := "2026-09-01"

var opened: Array = []


func before_all() -> void:
	TestClubLinksFixture.open("market_pipeline_2256")


func after_all() -> void:
	MarketResidency.invalidate()
	TestClubLinksFixture.close_all(opened)


func _fresh(name: String):
	var season := TestClubLinksFixture.fresh(name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	MarketResidency.invalidate()
	return season


func _club_in(country: String, offset: int = 0) -> String:
	return str(PLDatabase.row(
		"SELECT c.id FROM club c WHERE c.country = ? AND c.stub = 0 AND EXISTS (SELECT 1 FROM "
		+ "player p WHERE p.club_id = c.id) ORDER BY c.id LIMIT 1 OFFSET ?;",
		[country, offset]).get("id", ""))


func _players_at(club_id: String, count: int) -> Array:
	var out: Array = []
	for row in PLDatabase.rows("SELECT id FROM player WHERE club_id = ? ORDER BY id LIMIT ?;",
			[club_id, count]):
		out.append(str(row.get("id", "")))
	return out


func _settle_in(player_id: String, nationality: String, start: String) -> void:
	PLDatabase.execute("UPDATE player SET nationality = ? WHERE id = ?;", [nationality, player_id])
	PLDatabase.execute("DELETE FROM player_history WHERE player_id = ?;", [player_id])
	PLDatabase.execute("DELETE FROM player_loan WHERE player_id = ?;", [player_id])
	PLDatabase.execute("UPDATE player_contract SET start_date = ? WHERE player_id = ? "
		+ "AND status = 'active';", [start, player_id])


func _snapshot() -> Array:
	return PLDatabase.rows("SELECT * FROM player_residency ORDER BY player_id, association;")


func test_upward_sales_carry_a_default_sell_on() -> void:
	_fresh("sell_on_defaults")
	PLDatabase.execute("DELETE FROM club_link;")
	var brazil := _club_in("BRA")
	var england := _club_in("ENG")
	var portugal := _club_in("POR")
	assert_true(brazil != "" and england != "" and portugal != "", "the fixture lost a nation")
	var young := {"id": "p-young", "age": 20}
	var rate := MarketPipeline.sell_on(brazil, england, young, 7, DATE)
	assert_true(rate >= 0.10 and rate <= 0.20, "the unlinked rate left its band: %f" % rate)
	assert_eq(rate, MarketPipeline.sell_on(brazil, england, young, 7, DATE),
		"the unlinked rate is not deterministic")
	assert_eq(MarketPipeline.sell_on(brazil, england, {"id": "p-old", "age": 25}, 7, DATE), 0.0,
		"a senior sale carried a sell-on")
	assert_eq(MarketPipeline.sell_on(england, brazil, young, 7, DATE), 0.0,
		"a downward sale carried a sell-on")
	assert_eq(MarketPipeline.sell_on(england, england, young, 7, DATE), 0.0, "a club sold to itself")
	ClubLinks.forge(portugal, brazil, ClubLinks.AFFILIATION, {"sell_on_rate": 0.25}, DATE)
	assert_eq(MarketPipeline.sell_on(brazil, portugal, young, 7, DATE), 0.25,
		"the feeder did not take the link's sell-on")
	assert_eq(MarketPipeline.sell_on(portugal, brazil, young, 7, DATE), 0.0,
		"the parent took a sell-on from its feeder")
	assert_true(MarketPipeline.upward("ARG", "ESP"), "ARG → ESP is not upward")
	assert_false(MarketPipeline.upward("ESP", "ARG"), "ESP → ARG is upward")


func test_a_resale_pays_the_feeder_and_never_the_buyer() -> void:
	_fresh("cascade")
	var feeder := _club_in("BRA")
	var bridge := _club_in("POR")
	var top := _club_in("ENG")
	var player := str(_players_at(feeder, 1)[0])
	PLDatabase.execute(
		"INSERT INTO deal (id, kind, state, from_club_id, to_club_id, player_id, fee, sell_on, "
		+ "signed_on) VALUES ('d-up', 'permanent', 'signed', ?, ?, ?, 5000000, 0.2, '2026-07-01');",
		[feeder, bridge, player])
	var share := MarketAttribution.sell_on_share(player, bridge, 30000000, "d-on", top)
	assert_eq(str(share.get("club_id", "")), feeder, "the feeder was not the payee")
	assert_eq(int(share.get("amount", 0)), 6000000, "the cascade paid the wrong amount")
	assert_eq(MarketAttribution.sell_on_share(player, bridge, 30000000, "d-on", feeder), {},
		"a returning player paid his buyer its own sell-on")
	var resale := {"id": "d-on", "player_id": player, "from_club_id": bridge, "to_club_id": top,
		"fee": 30000000}
	PLDatabase.execute(
		"INSERT INTO deal (id, kind, state, from_club_id, to_club_id, player_id, fee, sell_on, "
		+ "signed_on) VALUES ('d-on', 'permanent', 'signed', ?, ?, ?, 30000000, 0, '2026-09-01');",
		[bridge, top, player])
	MarketAttribution.apply(resale, DATE)
	var paid := PLDatabase.row("SELECT SUM(amount) AS net, COUNT(*) AS n FROM club_ledger "
		+ "WHERE kind = 'sell_on' AND deal_id = 'd-on';")
	assert_eq(int(paid.get("n", 0)), 2, "the payout is not one debit and one credit")
	assert_eq(int(paid.get("net", -1)), 0, "the payout does not balance")
	assert_eq(FeederPipelineChecks.sell_on(), [], "the cascade breached C-FEED-05")


func test_residency_grants_on_the_clock() -> void:
	_fresh("residency")
	var spain := _club_in("ESP")
	var ids := _players_at(spain, 2)
	var settled := str(ids[0])
	var newcomer := str(ids[1])
	_settle_in(settled, "Brazil", "2024-06-01")
	_settle_in(newcomer, "Brazil", "2026-01-01")
	assert_gte(MarketResidency.month(DATE), 1, "nobody earned a passport")
	var rows := MarketResidency.rows()
	var done: Dictionary = rows.get(settled + "|ESP", {})
	assert_eq(str(done.get("granted_on", "")), DATE, "the settled Brazilian was not granted")
	assert_eq(str(done.get("nationality", "")), "Spain", "the grant named the wrong passport")
	var waiting: Dictionary = rows.get(newcomer + "|ESP", {})
	assert_eq(str(waiting.get("granted_on", "")), "", "the newcomer was granted early")
	assert_eq(int(waiting.get("days", 0)), 243, "the newcomer's clock is wrong")
	assert_false(MarketEligibility.is_non_eu("Brazil", "ESP", settled), "the passport did not count")
	assert_true(MarketEligibility.is_non_eu("Brazil", "ESP", newcomer), "the newcomer lost his status")
	assert_false(MarketEligibility.is_non_eu("Brazil", "ITA", settled), "a Spanish passport is not EU")
	assert_true(MarketEligibility.is_non_eu("Brazil", "ENG", settled), "England took an EU passport")
	assert_eq(FeederPipelineChecks.residency(), [], "the clock breached C-FEED-06")


func test_thresholds_follow_the_published_table() -> void:
	assert_eq(MarketResidency.threshold_days("Brazil", "ESP"), 730, "the Ibero-American fast track")
	assert_eq(MarketResidency.threshold_days("Japan", "ESP"), 0, "Spain fast-tracked a non-Ibero")
	assert_eq(MarketResidency.threshold_days("Japan", "POR"), 1825, "Portugal is five years")
	assert_eq(MarketResidency.threshold_days("Germany", "ITA"), 0, "an EU national needs no clock")
	assert_eq(MarketResidency.threshold_days("Brazil", "ENG"), 0, "England has no clock")
	assert_eq(MarketResidency.threshold_days("", "ESP"), 0, "a blank nationality has a clock")


func test_overlapping_spells_count_once() -> void:
	var world := {"spans": {"p": [["ESP", "2020-01-01", "2021-01-01"],
		["ESP", "2020-06-01", "2021-06-01"], ["POR", "2019-01-01", "2020-01-01"]]},
		"stints": {"p": {"country": "ESP", "start": "2022-01-01"}}}
	assert_eq(MarketResidency.count(world, "p", "ESP", "2022-01-31"), 547, "overlap was double counted")
	assert_eq(MarketResidency.count(world, "p", "POR", "2022-01-31"), 365, "Portugal lost its spell")
	assert_eq(MarketResidency.count(world, "p", "ESP", "2020-03-01"), 60, "the cut date leaked")


func test_seeded_month_fuzz_replays_and_stays_green() -> void:
	_fresh("residency_fuzz")
	var pool: Array = []
	for country in ["ESP", "POR", "ITA"]:
		pool.append_array(_players_at(_club_in(country), 4))
	var rng := RandomNumberGenerator.new()
	rng.seed = 2256
	var nations := ["Brazil", "Argentina", "Colombia", "Japan", "Germany"]
	for player_id in pool:
		_settle_in(str(player_id), str(nations[rng.randi_range(0, nations.size() - 1)]),
			FixtureCalendar.add_days("2026-09-01", -rng.randi_range(30, 2400)))
	var day := "2026-09-01"
	for step in range(6):
		MarketResidency.month(day)
		var report := FeederNetworkConstraints.scan("network")
		assert_true(bool(report.get("ok", false)), "month %d breached %s" % [step,
			JSON.stringify(report.get("breaches"))])
		day = FixtureCalendar.add_days(day, 30)
	var first := _snapshot()
	assert_false(first.is_empty(), "the fuzz wrote no residency rows")
	PLDatabase.execute("DELETE FROM player_residency;")
	MarketResidency.invalidate()
	day = "2026-09-01"
	for step in range(6):
		MarketResidency.month(day)
		day = FixtureCalendar.add_days(day, 30)
	assert_eq(_snapshot(), first, "the same history replayed to different residency rows")
