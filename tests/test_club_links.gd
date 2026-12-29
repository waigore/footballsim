extends GdToolsTest

const DATE := "2026-08-20"

var opened: Array = []


func before_all() -> void:
	TestClubLinksFixture.open("club_links_2255")


func after_all() -> void:
	TestClubLinksFixture.close_all(opened)


func _fresh(name: String):
	var season := TestClubLinksFixture.fresh(name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _club(index: int) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY id LIMIT 1 OFFSET ?;",
		[index]).get("id", ""))


func _player_at(club_id: String) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? ORDER BY ovr DESC, id LIMIT 1;",
		[club_id]).get("id", ""))


func _fund(club_id: String) -> void:
	PLDatabase.execute("UPDATE club_finance SET cash = 500000000 WHERE club_id = ?;", [club_id])


func _cash(club_id: String) -> int:
	return int(PLDatabase.row("SELECT cash FROM club_finance WHERE club_id = ?;",
		[club_id]).get("cash", 0))


func _terms(player_id: String, fee: int) -> Dictionary:
	var wage := int(PLDatabase.row("SELECT wage FROM player_contract WHERE player_id = ? "
		+ "AND status = 'active' LIMIT 1;", [player_id]).get("wage", 0))
	return {"kind": "permanent", "fee": fee,
		"wage": maxi(wage, 50000), "years": 3, "agent_fee": 0,
		"signing_bonus": 0, "sell_on": 0.0, "clause_met": 0}


func test_the_seed_writes_the_real_world_networks_once() -> void:
	var season = _fresh("seed")
	PLDatabase.execute("DELETE FROM club_link;")
	season.save.put_meta(ClubLinkSeed.META_KEY, "")
	var first := ClubLinkSeed.ensure(season.save)
	assert_true(bool(first.get("ok", false)), "the seed did not run")
	assert_gt(int(first.get("links", 0)), 10, "the seed wrote too few links")
	var city := ClubLinks.between("ESP-GIR1", "ENG-MCI1")
	assert_eq(str(city.get("kind", "")), ClubLinks.MULTI, "City Football Group lost Girona")
	assert_eq(str(city.get("group_name", "")), "City Football Group", "the group name was lost")
	assert_eq(str(city.get("origin", "")), "seed", "a seeded link lost its origin")
	var again := ClubLinkSeed.ensure(season.save)
	assert_true(bool(again.get("skipped", false)), "the seed ran twice on one save")
	assert_true(bool(FeederNetworkConstraints.scan("network").get("ok", false)),
		"the seeded network is not well formed")
	assert_false(bool(ClubLinkSeed.ensure(null).get("ok", true)), "a null save seeded links")


func test_forge_refuses_bad_links() -> void:
	_fresh("forge_refusals")
	var a := _club(0)
	var b := _club(1)
	var c := _club(2)
	var cases := [
		[a, a, ClubLinks.PACT, {}, "self_link"],
		["", b, ClubLinks.PACT, {}, "no_club"],
		[a, "XXX-NONE", ClubLinks.PACT, {}, "no_club"],
		[a, b, "franchise", {}, "kind"],
		[a, b, ClubLinks.MULTI, {"max_pair_loans": 5}, "loans"],
		[a, b, ClubLinks.AFFILIATION, {"annual_fee": -1}, "fee"],
		[a, b, ClubLinks.PACT, {"sell_on_rate": 0.6}, "sell_on"],
		[a, b, ClubLinks.AFFILIATION, {"loan_wage_parent": 101}, "wage_share"],
	]
	for item in cases:
		var out := ClubLinks.forge(item[0], item[1], item[2], item[3], DATE)
		assert_eq(str(out.get("code", "")), str(item[4]), "forge %s gave the wrong code" % str(item))
	assert_true(bool(ClubLinks.forge(a, b, ClubLinks.AFFILIATION, {}, DATE).get("ok", false)),
		"a clean affiliation was refused")
	assert_eq(str(ClubLinks.forge(b, a, ClubLinks.PACT, {}, DATE).get("code", "")), "duplicate",
		"a reversed pair was not a duplicate")
	assert_true(bool(ClubLinks.forge(b, c, ClubLinks.AFFILIATION, {}, DATE).get("ok", false)),
		"a chained affiliation was refused")
	assert_eq(str(ClubLinks.forge(c, a, ClubLinks.AFFILIATION, {}, DATE).get("code", "")), "cycle",
		"a retainer loop was forged")
	assert_true(bool(ClubLinks.forge(c, a, ClubLinks.PACT, {}, DATE).get("ok", false)),
		"a pact that closes no retainer loop was refused")


func test_edit_and_end_follow_god_actions() -> void:
	_fresh("edit_end")
	var a := _club(0)
	var b := _club(1)
	var made := ClubLinks.forge(a, b, ClubLinks.AFFILIATION, {}, DATE, "ai")
	var link_id := str(made.get("link", ""))
	var row := ClubLinks.read(link_id)
	assert_eq(int(row.get("annual_fee", 0)), 1200000, "the affiliation lost its default fee")
	assert_eq(int(row.get("first_option", 0)), 1, "the affiliation lost its first option")
	assert_eq(str(row.get("origin", "")), "ai", "the forge lost its origin")
	var edited := ClubLinks.edit(link_id, {"annual_fee": 500000, "max_pair_loans": 2})
	assert_true(bool(edited.get("ok", false)), "a clean edit was refused")
	row = ClubLinks.read(link_id)
	assert_eq(int(row.get("annual_fee", 0)), 500000, "the edit lost the fee")
	assert_eq(str(row.get("origin", "")), "god", "an edited link is not marked god")
	assert_eq(str(ClubLinks.edit(link_id, {"max_pair_loans": 9}).get("code", "")), "loans",
		"an off-band edit was written")
	assert_eq(ClubLinks.for_club(a).size(), 1, "the club lost its link")
	assert_eq(ClubLinks.first_option_parent(b), a, "the feeder lost its first option parent")
	assert_true(bool(ClubLinks.end(link_id, DATE).get("ok", false)), "the link did not end")
	assert_eq(str(ClubLinks.read(link_id).get("ended_on", "")), DATE, "the end date was lost")
	assert_eq(str(ClubLinks.end(link_id, DATE).get("code", "")), "no_link", "a link ended twice")
	assert_eq(str(ClubLinks.edit(link_id, {}).get("code", "")), "no_link", "an ended link was edited")
	assert_true(ClubLinks.between(a, b).is_empty(), "an ended link still reads active")
	assert_eq(ClubLinks.read(""), {}, "an empty id loaded a link")


func test_a_link_ceiling_overrides_the_pair_loan_cap() -> void:
	_fresh("pair_cap")
	var a := _club(0)
	var b := _club(1)
	assert_eq(ClubLinks.pair_cap(a, b, 2), 2, "an unlinked pair lost the default cap")
	ClubLinks.forge(a, b, ClubLinks.MULTI, {"max_pair_loans": 3}, DATE)
	assert_eq(ClubLinks.pair_cap(b, a, 2), 3, "the link ceiling was not read")
	assert_eq(ClubLinks.ceiling(), 4, "the global link ceiling drifted")
	assert_eq(ClubLinks.pair_key(b, a), ClubLinks.pair_key(a, b), "the pair key is not symmetric")
	assert_true(ClubLinks.partner_set().has(ClubLinks.pair_key(a, b)), "the partner set is empty")
	assert_eq(int(ClubLinks.defaults(ClubLinks.PACT).get("max_pair_loans", -1)), 0,
		"the pact defaults drifted")
	assert_eq(ClubLinks.defaults("ghost"), {}, "an unknown kind has defaults")


func test_retainers_post_once_a_season_and_balance() -> void:
	var season = _fresh("retainers")
	PLDatabase.execute("DELETE FROM club_link;")
	var a := _club(0)
	var b := _club(1)
	var c := _club(2)
	_fund(a)
	ClubLinks.forge(a, b, ClubLinks.AFFILIATION, {"annual_fee": 1000}, DATE)
	ClubLinks.forge(a, c, ClubLinks.PACT, {}, DATE)
	var index: int = season.save.season_index()
	var cash_a := _cash(a)
	var cash_b := _cash(b)
	assert_eq(ClubLinkSeason.pay_retainers(index, DATE), 1, "the retainer was not posted")
	assert_eq(ClubLinkSeason.pay_retainers(index, DATE), 0, "the retainer posted twice")
	assert_true(ClubLinkSeason.paid(a, b, index), "the paid check missed the retainer")
	assert_eq(_cash(a), cash_a - 1000, "the parent was not debited")
	assert_eq(_cash(b), cash_b + 1000, "the feeder was not credited")
	assert_true(bool(FeederNetworkConstraints.scan("network").get("ok", false)),
		"a posted retainer breached the network")


func test_renewal_ends_unaffordable_ai_affiliations_only() -> void:
	var season = _fresh("renewal")
	PLDatabase.execute("DELETE FROM club_link;")
	var a := _club(0)
	var b := _club(1)
	var c := _club(2)
	var ai := str(ClubLinks.forge(a, b, ClubLinks.AFFILIATION, {}, DATE, "ai").get("link", ""))
	var god := str(ClubLinks.forge(a, c, ClubLinks.AFFILIATION, {}, DATE, "god").get("link", ""))
	PLDatabase.execute("UPDATE club_finance SET cash = 0 WHERE club_id = ?;", [a])
	assert_eq(ClubLinkSeason.renew(DATE), 1, "the broke parent kept its ai affiliation")
	assert_eq(str(ClubLinks.read(ai).get("status", "")), ClubLinks.ENDED, "the ai link stayed")
	assert_eq(str(ClubLinks.read(god).get("status", "")), ClubLinks.ACTIVE, "the god link ended")
	var out := ClubLinkSeason.rollover(season.save, season.save.season_index(), DATE)
	assert_true(bool(out.get("ok", false)), "the rollover step failed")
	assert_eq(int(out.get("formed", -1)), 0, "an England-only save formed a South American pact")
	assert_false(bool(ClubLinkSeason.rollover(null, 0, DATE).get("ok", true)),
		"a null save rolled the network")


func test_the_first_option_parent_matches_and_ranks_first() -> void:
	var season = _fresh("first_option")
	PLDatabase.execute("DELETE FROM club_link;")
	var seller := _club(0)
	var buyer := _club(1)
	var parent := _club(2)
	var rival := _club(3)
	_fund(parent)
	_fund(buyer)
	_fund(rival)
	ClubLinks.forge(parent, seller, ClubLinks.AFFILIATION, {}, DATE)
	var player := _player_at(seller)
	var opened_war := MarketWars.open(season.save, buyer, player, _terms(player, 6_000_000), DATE)
	var war_id := str(opened_war.get("war", ""))
	assert_true(war_id != "", "the war did not open: %s" % str(opened_war))
	var held := MarketWarRecords.active_bid(war_id, parent)
	assert_false(held.is_empty(), "the first option parent did not match")
	assert_eq(int(held.get("fee", 0)), 6_000_000, "the parent did not match the lead")
	var war := MarketWarRecords.load(war_id)
	assert_eq(ClubLinkWars.holder(war), parent, "the war lost its option holder")
	assert_eq(ClubLinkWars.invoke(war_id, buyer, DATE), "", "the parent bid twice")
	MarketWars.join(war_id, rival, _terms(player, 9_000_000), DATE)
	ClubLinkWars.meet(war, DATE)
	held = MarketWarRecords.active_bid(war_id, parent)
	assert_eq(int(held.get("fee", 0)), 9_000_000, "the parent did not meet the raised lead")
	var rows := [{"buyer_id": rival, "fee": 9_000_000}, {"buyer_id": parent, "fee": 9_000_000}]
	assert_eq(str((ClubLinkWars.prioritise(war, rows)[0] as Dictionary).get("buyer_id", "")),
		parent, "the matched parent was not ranked first")
	var short := [{"buyer_id": rival, "fee": 9_000_000}, {"buyer_id": parent, "fee": 1}]
	assert_eq(ClubLinkWars.prioritise(war, short), short, "an underbidding parent jumped the queue")
	assert_eq(ClubLinkWars.invoke("ghost", buyer, DATE), "", "a ghost war was invoked")


func test_linked_clubs_are_preferred_as_friendly_opponents() -> void:
	var clubs: Array = []
	for i in range(8):
		clubs.append({"id": "C%02d" % i, "competition_id": "L%d" % (i % 2),
			"nation": "N%d" % (i % 2), "capacity": 30000})
	var links := {ClubLinks.pair_key("C00", "C05"): true}
	var filled := FriendlyPairing.fill_oneoffs(clubs, {}, 11, 0, links)
	var linked := false
	for pair in filled.get("pairs", []):
		var key := ClubLinks.pair_key(str(pair["home"]), str(pair["away"]))
		if links.has(key):
			linked = true
	assert_true(linked, "the linked clubs never met in a friendly")


func _network(name: String):
	var season = _fresh(name)
	ClubLinkSeed.ensure(season.save)
	return season


func _deal(id: String, from_club: String, to_club: String, fee: int, season_index: int,
		kind: String = "permanent") -> void:
	var player := str(PLDatabase.row("SELECT id FROM player WHERE club_id = ? ORDER BY id LIMIT 1;",
		[from_club]).get("id", ""))
	PLDatabase.execute(
		"INSERT INTO deal (id, kind, season_index, state, from_club_id, to_club_id, player_id, "
		+ "fee, sell_on, signed_on) VALUES (?, ?, ?, 'signed', ?, ?, ?, ?, 0.2, ?);",
		[id, kind, season_index, from_club, to_club, player, fee, DATE])


func test_networks_corridors_and_pipeline_flow() -> void:
	var season = _network("flows")
	var networks := ClubLinkFlows.networks()
	var city: Array = networks.filter(func(n) -> bool:
		return str((n as Dictionary).get("hub_id", "")) == "ENG-MCI1")
	assert_eq(city.size(), 1, "City Football Group is not one network")
	assert_gte(int((city[0] as Dictionary)["clubs"]), 3, "the City network lost clubs")
	assert_true(str((city[0] as Dictionary)["partners"]).contains("GIR"), "Girona left City")
	var bulls: Array = networks.filter(func(n) -> bool:
		return str((n as Dictionary).get("id", "")) == "Red Bull")
	assert_eq(str((bulls[0] as Dictionary)["hub_id"]), "GER-RBL1", "Red Bull is not hubbed on Leipzig")
	var index: int = season.save.season_index()
	_deal("deal:flow:1", "ESP-GIR1", "ENG-MCI1", 30000000, index)
	_deal("deal:flow:2", "ENG-MCI1", "ESP-GIR1", 0, index, "loan")
	var moves := ClubLinkFlows.club_moves("ESP-GIR1", index)
	assert_eq(moves.size(), 2, "the pipeline flow missed a linked move")
	var sale: Dictionary = moves.filter(func(m) -> bool:
		return str((m as Dictionary)["id"]) == "deal:flow:1")[0]
	assert_eq(int(sale.get("fee", 0)), 30000000, "the pipeline sale lost its fee")
	var corridors := ClubLinkFlows.corridors(index, 4)
	var lanes: Array = corridors.map(func(c) -> String:
		return "%s>%s" % [str((c as Dictionary)["from_country"]), str((c as Dictionary)["to_country"])])
	assert_true(lanes.has("ESP>ENG"), "the ESP → ENG corridor is missing")


const AI_COMPS := ["PL", "CH", "L1", "LL", "LL2", "LL3", "SA", "SB", "BSA", "BSB", "LP1",
	"LP2", "BL", "BL2", "ER", "ED"]


func _ai_save(name: String):
	var season = _fresh(name)
	PLDatabase.execute("DELETE FROM club_link;")
	season.save.actives = AI_COMPS.duplicate()
	return season


func _club_in(competition_id: String, index: int = 0) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = ? AND stub = 0 ORDER BY id "
		+ "LIMIT 1 OFFSET ?;", [competition_id, index]).get("id", ""))


func _count(sql: String, binds: Array = []) -> int:
	return int(PLDatabase.row(sql, binds).get("n", 0))


func _pair_fit(parent_id: String, feeder_id: String) -> String:
	var parent := PLDatabase.row(
		"SELECT country, competition_id FROM club WHERE id = ?;", [parent_id])
	var feeder := PLDatabase.row(
		"SELECT country, competition_id FROM club WHERE id = ?;", [feeder_id])
	if parent.is_empty() or feeder.is_empty():
		return ""
	var parent_country := str(parent.get("country", ""))
	var feeder_country := str(feeder.get("country", ""))
	var parent_comp := str(parent.get("competition_id", ""))
	var feeder_comp := str(feeder.get("competition_id", ""))
	var pipeline := ClubLinkPool.pipeline()
	var south_america: Array = pipeline.get("south_america", [])
	var corridors: Dictionary = pipeline.get("corridors", {})
	var bridges: Array = pipeline.get("bridge_leagues", [])
	var europe: Array = pipeline.get("europe", [])
	var parent_tier := ClubLinkPool.tier_of(parent_comp)
	var feeder_tier := ClubLinkPool.tier_of(feeder_comp)
	if parent_country == feeder_country and parent_tier >= 0 and feeder_tier >= 0 \
			and parent_tier < feeder_tier:
		return "domestic"
	if south_america.has(feeder_country) \
			and (corridors.get(feeder_country, []) as Array).has(parent_country):
		return "corridor"
	if bridges.has(feeder_comp) and europe.has(parent_country) \
			and parent_country != feeder_country:
		return "bridge"
	return ""


func test_ai_formation_uses_fast_snapshots_and_writes_no_finance_rows() -> void:
	var season = _ai_save("ai_form")
	var before := _count("SELECT COUNT(*) AS n FROM club_finance;")
	var index: int = season.save.season_index()
	var out := ClubLinkSeason.rollover(season.save, index, DATE)
	assert_true(bool(out.get("ok", false)), "the rollover failed")
	assert_gt(int(out.get("formed", 0)), 0, "the AI formed no links on a world save")
	assert_eq(_count("SELECT COUNT(*) AS n FROM club_finance;"), before,
		"club links created a club finance row")
	var fast_touched := false
	var any_ai := false
	for row in PLDatabase.rows(
			"SELECT parent_club_id, feeder_club_id, kind FROM club_link "
			+ "WHERE origin = 'ai' AND status = 'active';"):
		any_ai = true
		assert_ne(_pair_fit(str(row["parent_club_id"]), str(row["feeder_club_id"])), "",
			"an AI link joined a pair outside the allowed fits")
		for key in ["parent_club_id", "feeder_club_id"]:
			var club_id := str(row[key])
			if PLDatabase.row("SELECT club_id FROM club_finance WHERE club_id = ?;",
					[club_id]).is_empty():
				fast_touched = true
	assert_true(any_ai, "no active AI link landed")
	assert_true(fast_touched, "no AI link involved a Fast-scored club")
	var report := FeederNetworkConstraints.scan("network", {"date": DATE})
	assert_true(bool(report.get("ok", false)),
		"the formed links breached %s" % JSON.stringify(report.get("breaches")))
	var feed := MarketNews.feed(index, 50, DATE)
	var expected := {
		MarketNews.LINK_AFFILIATION_FORMED: "FORM A STRATEGIC AFFILIATION",
		MarketNews.LINK_PACT_FORMED: "SIGN A SCOUTING PACT",
	}
	var checked := false
	for raw in feed:
		var item: Dictionary = raw
		var kind := str(item.get("kind", ""))
		if expected.has(kind):
			assert_true(str(item.get("headline", "")).ends_with(str(expected[kind])),
				"a formed link headline is wrong: %s" % str(item.get("headline", "")))
			checked = true
	assert_true(checked, "the rollover wrote no formed-link market news")


func test_ai_kind_choice_and_penalties_follow_the_config() -> void:
	var config := ClubLinkPool.cfg()
	var fee := float(config["affiliation_fee"])
	var multiple := float(config["affiliation_cash_multiple"])
	var parent := {"has_finance": true, "cash": fee * multiple, "young": 0, "parent_links": 0,
		"cooling": false, "reputation": 90, "tier": 0, "id": "P"}
	var feeder := {"has_finance": true, "cash": 0, "young": 0, "cooling": false,
		"reputation": 60, "tier": 1, "id": "F"}
	var floor_cash := fee * multiple
	assert_eq(ClubLinkAi._pick_kind(60.0, parent, feeder, floor_cash, config),
		ClubLinks.AFFILIATION, "a rich full pair did not make an affiliation")
	assert_eq(ClubLinkAi._pick_kind(60.0, parent, feeder, floor_cash - 1.0, config),
		ClubLinks.PACT, "a short parent did not fall back to a pact")
	var fast_feeder := feeder.duplicate()
	fast_feeder["has_finance"] = false
	assert_eq(ClubLinkAi._pick_kind(60.0, parent, fast_feeder, floor_cash, config),
		ClubLinks.PACT, "a fast feeder did not fall back to a pact")
	assert_eq(ClubLinkAi._pick_kind(34.0, parent, feeder, floor_cash, config), "",
		"a low score formed a link")
	var warm := ClubLinkAi._pre(parent, feeder, "domestic", 20, config)
	var cooling_parent := parent.duplicate()
	cooling_parent["cooling"] = true
	assert_almost_eq(warm - ClubLinkAi._pre(cooling_parent, feeder, "domestic", 20, config),
		float(config["cooldown_penalty"]), 0.001, "a cooling parent lost no score")
	assert_almost_eq(warm - ClubLinkAi._pre(parent, feeder, "domestic", 20, config),
		0.0, 0.001, "the warm score drifted")
	var busy_parent := parent.duplicate()
	busy_parent["parent_links"] = 1
	assert_almost_eq(warm - ClubLinkAi._pre(busy_parent, feeder, "domestic", 20, config),
		float(config["second_link_penalty"]), 0.001, "a second parent link lost no score")
	var warm_base := ClubLinkAi._base(feeder, warm, config)
	var cooling_feeder := feeder.duplicate()
	cooling_feeder["cooling"] = true
	assert_almost_eq(warm_base - ClubLinkAi._base(cooling_feeder, warm, config),
		float(config["cooldown_penalty"]), 0.001, "a cooling feeder lost no score")


func test_ai_caps_count_seeded_links_and_keep_them() -> void:
	var season = _ai_save("ai_caps")
	var seeded_a := str(ClubLinks.forge("ENG-ARS1", "ENG-CHE1", ClubLinks.PACT, {}, DATE,
		"seed").get("link", ""))
	var seeded_b := str(ClubLinks.forge("ENG-ARS1", "ENG-LIV1", ClubLinks.PACT, {}, DATE,
		"seed").get("link", ""))
	var index: int = season.save.season_index()
	ClubLinkSeason.rollover(season.save, index, DATE)
	var capped := _count(
		"SELECT COUNT(*) AS n FROM club_link WHERE status = 'active' AND origin = 'ai' "
		+ "AND parent_club_id = 'ENG-ARS1';")
	assert_eq(capped, 0, "an AI link went onto a parent already at its cap")
	assert_eq(str(ClubLinks.read(seeded_a).get("status", "")), ClubLinks.ACTIVE,
		"the seeded link was ended to make room")
	assert_eq(str(ClubLinks.read(seeded_b).get("status", "")), ClubLinks.ACTIVE,
		"the second seeded link was ended to make room")
	for row in PLDatabase.rows(
			"SELECT parent_club_id AS id, COUNT(*) AS n FROM club_link "
			+ "WHERE status = 'active' GROUP BY parent_club_id;"):
		if int(row.get("n", 0)) > 2:
			assert_eq(_count(
				"SELECT COUNT(*) AS n FROM club_link WHERE status = 'active' AND origin = 'ai' "
				+ "AND parent_club_id = ?;", [str(row["id"])]), 0,
				"an AI link pushed %s over its parent cap" % str(row["id"]))
	for row in PLDatabase.rows(
			"SELECT feeder_club_id AS id, COUNT(*) AS n FROM club_link "
			+ "WHERE status = 'active' GROUP BY feeder_club_id;"):
		if int(row.get("n", 0)) > 1:
			assert_eq(_count(
				"SELECT COUNT(*) AS n FROM club_link WHERE status = 'active' AND origin = 'ai' "
				+ "AND feeder_club_id = ?;", [str(row["id"])]), 0,
				"an AI link pushed %s over its feeder cap" % str(row["id"]))


func test_ai_cooldown_blocks_the_pair_and_seeded_links_never_lapse() -> void:
	var season = _ai_save("ai_cooldown")
	var feeder := _club_in("CH")
	var old := str(ClubLinks.forge("ENG-ARS1", feeder, ClubLinks.PACT, {}, DATE, "ai")
		.get("link", ""))
	assert_true(bool(ClubLinks.end(old, DATE).get("ok", false)), "the old link did not end")
	ClubLinkAi.form(season.save, 0, DATE)
	assert_true(ClubLinks.between("ENG-ARS1", feeder).is_empty(),
		"a pair inside the cooldown window re-joined")
	var seeded = _fresh("ai_no_lapse")
	PLDatabase.execute("DELETE FROM club_link;")
	var seeded_parent := _club_in("PL")
	var seeded_feeder := _club_in("CH")
	ClubLinks.forge(seeded_parent, seeded_feeder, ClubLinks.AFFILIATION, {}, DATE, "seed")
	PLDatabase.execute("UPDATE club_finance SET cash = 0 WHERE club_id = ?;", [seeded_parent])
	ClubLinkSeason.pay_retainers(0, DATE)
	var before := _count(
		"SELECT COUNT(*) AS n FROM club_link WHERE status = 'ended';")
	ClubLinkSeason.renew(DATE)
	assert_eq(str(ClubLinks.between(seeded_parent, seeded_feeder).get("status", "")),
		ClubLinks.ACTIVE, "a seeded affiliation lapsed at rollover")
	assert_eq(_count("SELECT COUNT(*) AS n FROM club_link WHERE status = 'ended';"), before,
		"renewal ended a seeded link")


func test_ai_links_dissolve_on_promotion_gap_and_cash() -> void:
	var season = _ai_save("ai_dissolve")
	var promotion_parent := _club_in("PL")
	var promotion_feeder := _club_in("CH")
	var promotion := str(ClubLinks.forge(promotion_parent, promotion_feeder,
		ClubLinks.AFFILIATION, {}, DATE, "ai").get("link", ""))
	var gap_parent := _club_in("PL", 1)
	var gap_feeder := _club_in("BSA")
	var gap := str(ClubLinks.forge(gap_parent, gap_feeder, ClubLinks.AFFILIATION, {}, DATE,
		"ai").get("link", ""))
	PLDatabase.execute(
		"INSERT INTO club_finance (club_id, cash, reputation, revenue_base, wage_budget, "
		+ "updated_on, season_index) VALUES (?, 1000000, 95, 0, 0, ?, 0);", [gap_feeder, DATE])
	var broke_parent := _club_in("PL", 2)
	var broke_feeder := _club_in("CH", 1)
	var broke := str(ClubLinks.forge(broke_parent, broke_feeder, ClubLinks.AFFILIATION, {}, DATE,
		"ai").get("link", ""))
	PLDatabase.execute("UPDATE club_finance SET cash = 0 WHERE club_id = ?;", [broke_parent])
	PLDatabase.execute("UPDATE club SET competition_id = 'PL' WHERE id = ?;",
		[promotion_feeder])
	var ended := ClubLinkSeason.renew(DATE)
	assert_eq(ended, 3, "renewal did not end every lapsed AI link")
	for link_id in [promotion, gap, broke]:
		assert_eq(str(ClubLinks.read(str(link_id)).get("status", "")), ClubLinks.ENDED,
			"%s survived a lapsed rule" % str(link_id))
	var kinds := []
	for row in PLDatabase.rows(
			"SELECT kind, from_name, to_name FROM ("
			+ "SELECT n.kind AS kind, fc.name AS from_name, tc.name AS to_name "
			+ "FROM market_news n LEFT JOIN club fc ON fc.id = n.from_club_id "
			+ "LEFT JOIN club tc ON tc.id = n.to_club_id "
			+ "WHERE n.date = ? AND n.kind IN ('link_affiliation_ended', "
			+ "'link_pact_ended'));", [DATE]):
		kinds.append(str(row.get("kind", "")))
	assert_gte(kinds.size(), 3, "renewal wrote no ended-link news")
	var headline_item := {"kind": MarketNews.LINK_AFFILIATION_ENDED, "from_name": "Arsenal",
		"to_name": "Chelsea", "player_name": "", "club_name": ""}
	assert_eq(MarketNews.headline(headline_item),
		"ARSENAL AND CHELSEA END THEIR STRATEGIC AFFILIATION",
		"the ended affiliation headline changed")
	var pact_item := {"kind": MarketNews.LINK_PACT_ENDED, "from_name": "Arsenal",
		"to_name": "Chelsea", "player_name": "", "club_name": ""}
	assert_eq(MarketNews.headline(pact_item), "ARSENAL AND CHELSEA END THEIR SCOUTING PACT",
		"the ended pact headline changed")
	assert_eq(MarketNews.kind_label(MarketNews.LINK_AFFILIATION_FORMED), "AFFILIATION",
		"the news label lost AFFILIATION")
	assert_eq(MarketNews.kind_label(MarketNews.LINK_PACT_FORMED), "PACT",
		"the news label lost PACT")


func test_rollover_is_repeat_safe_for_the_same_season() -> void:
	var season = _ai_save("repeat")
	var index: int = season.save.season_index()
	var first := ClubLinkSeason.rollover(season.save, index, DATE)
	assert_true(bool(first.get("ok", false)), "the first rollover failed")
	var links := _count(
		"SELECT COUNT(*) AS n FROM club_link WHERE status = 'active' AND origin = 'ai';")
	var news := _count("SELECT COUNT(*) AS n FROM market_news WHERE date = ?;", [DATE])
	var second := ClubLinkSeason.rollover(season.save, index, DATE)
	assert_true(bool(second.get("ok", false)), "the repeat rollover failed")
	assert_eq(int(second.get("formed", -1)), 0, "a repeat rollover formed fresh links")
	assert_eq(int(second.get("paid", -1)), 0, "a repeat rollover paid retainers twice")
	assert_eq(int(second.get("ended", -1)), 0, "a repeat rollover ended live links")
	assert_eq(_count(
		"SELECT COUNT(*) AS n FROM club_link WHERE status = 'active' AND origin = 'ai';"),
		links, "the repeat rollover changed the link count")
	assert_eq(_count("SELECT COUNT(*) AS n FROM market_news WHERE date = ?;", [DATE]), news,
		"the repeat rollover wrote news twice")
