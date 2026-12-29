extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_squad_list_448")
var CACHE_DIR := TestScratch.dir("cache_squad_list_448")
const SEED := 4480
const DATE := "2026-08-20"

var opened: Array = []
var open_ready := false


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var built := LeagueSeasonStateDoor.create("_europe_pristine", "generated", "fixture_days",
		SEED, ["PL"], false, [], true)
	assert_not_null(built, "the Europe pristine was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR)
	built.close()
	open_ready = true


func after_all() -> void:
	for season in opened:
		season.close()
	opened.clear()
	open_ready = false
	_clean()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _europe(name: String) -> LeagueSeasonStateDoor:
	assert_true(open_ready, "the Europe pristine was never minted")
	var season := TestSeasonMint.restore(SAVE_DIR, name)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _count(sql: String, bindings: Array = []) -> int:
	return int(PLDatabase.row(sql, bindings).get("n", 0))


func _real_entrant(competition_id: String) -> String:
	var rows := PLDatabase.rows(
		"SELECT cm.member_id FROM competition_member cm JOIN club c ON c.id = cm.member_id "
		+ "JOIN player p ON p.club_id = c.id "
		+ "WHERE cm.competition_id = ? AND cm.member_kind = 'club' AND c.stub = 0 "
		+ "GROUP BY cm.member_id ORDER BY COUNT(p.id) DESC, cm.member_id;", [competition_id])
	assert_false(rows.is_empty(), "%s has no real entrant" % competition_id)
	return str(rows[0]["member_id"])


func _eng_entrant() -> String:
	var rows := PLDatabase.rows(
		"SELECT cm.member_id FROM competition_member cm JOIN club c ON c.id = cm.member_id "
		+ "JOIN player p ON p.club_id = c.id "
		+ "WHERE cm.competition_id = 'UCL' AND cm.member_kind = 'club' AND c.stub = 0 "
		+ "AND c.competition_id = 'PL' GROUP BY cm.member_id "
		+ "ORDER BY COUNT(p.id) DESC, cm.member_id;")
	assert_false(rows.is_empty(), "no English club is in the Champions League")
	return str(rows[0]["member_id"])


func _seller() -> String:
	var rows := PLDatabase.rows(
		"SELECT c.id FROM club c WHERE c.competition_id = 'PL' AND c.stub = 0 "
		+ "AND NOT EXISTS (SELECT 1 FROM competition_member cm WHERE cm.member_kind = 'club' "
		+ "AND cm.member_id = c.id AND cm.competition_id IN ('UCL', 'UEL', 'UECL')) "
		+ "ORDER BY c.id;")
	assert_false(rows.is_empty(), "the league has no club outside Europe")
	return str(rows[0]["id"])


func _terms(player_id: String, overrides: Dictionary = {}) -> Dictionary:
	var contract := MarketDealRecords.active_contract(player_id)
	var terms := {
		"fee": 5_000_000, "wage": int(contract.get("wage", 5000)), "years": 4,
		"agent_fee": 0, "signing_bonus": 0, "sell_on": 0.0,
	}
	for key in overrides:
		terms[key] = overrides[key]
	return terms


func _propose(season: LeagueSeasonStateDoor, from: String, to: String, player: String,
		terms: Dictionary, date: String = DATE) -> String:
	var out := MarketDeals.propose(season.save, from, to, player, terms, date)
	assert_true(str(out.get("deal", "")) != "", "the deal was not proposed")
	return str(out.get("deal", ""))


func _extra_adult(seller: String) -> String:
	for row in PLDatabase.rows(
			"SELECT id FROM player WHERE club_id = ? AND age >= 21 ORDER BY ovr, id;", [seller]):
		return str(row["id"])
	var spare := PLDatabase.rows(
		"SELECT p.id FROM player p JOIN club c ON c.id = p.club_id "
		+ "WHERE c.competition_id = 'PL' AND c.stub = 0 AND p.club_id <> ? AND p.age >= 21 "
		+ "AND NOT EXISTS (SELECT 1 FROM competition_member cm WHERE cm.member_kind = 'club' "
		+ "AND cm.member_id = c.id AND cm.competition_id IN ('UCL', 'UEL', 'UECL')) "
		+ "ORDER BY p.ovr, p.id LIMIT 1;", [seller])
	if spare.is_empty():
		return ""
	return str((spare[0] as Dictionary)["id"])


func _fill_list(club: String, competition_id: String, seller: String) -> void:
	var squad := PLDatabase.rows(
		"SELECT id FROM player WHERE club_id = ? AND age >= 21 ORDER BY id;", [club])
	for row in squad:
		SquadList.register(club, competition_id, str(row["id"]), SquadList.REGISTERED)
	var used := SquadListEligibility.slots_used(club, competition_id)
	while used < SquadList.slots():
		var rider := _extra_adult(seller)
		assert_true(rider != "", "the league ran out of adults")
		PLDatabase.execute("UPDATE player SET club_id = ? WHERE id = ?;", [club, rider])
		SquadList.register(club, competition_id, rider, SquadList.REGISTERED)
		used += 1


func test_the_seed_registers_every_uefa_entrant() -> void:
	var season := _europe("List Seed")
	var members := _count(
		"SELECT COUNT(DISTINCT member_id) AS n FROM competition_member "
		+ "WHERE member_kind = 'club' AND competition_id IN ('UCL', 'UEL', 'UECL');")
	assert_gt(members, 0, "the seed names no UEFA entrant")
	var registered := _count(
		"SELECT COUNT(DISTINCT club_id) AS n FROM player_registration "
		+ "WHERE competition_id IN ('UCL', 'UEL', 'UECL');")
	assert_eq(registered, members, "not every UEFA entrant holds a list")
	var stub := PLDatabase.row(
		"SELECT c.id FROM competition_member cm JOIN club c ON c.id = cm.member_id "
		+ "WHERE cm.competition_id IN ('UCL', 'UEL', 'UECL') AND c.stub = 1 "
		+ "ORDER BY c.id LIMIT 1;")
	assert_false(stub.is_empty(), "the seed ships no stub entrant")
	var eleven := _count(
		"SELECT COUNT(*) AS n FROM player_registration WHERE club_id = ?;",
		[str(stub["id"])])
	assert_eq(eleven, 11, "a stub entrant did not register its playable eleven")
	season.close()


func test_a_real_club_reads_a_twenty_five_slot_list() -> void:
	var season := _europe("List Reading")
	var club := _real_entrant("UCL")
	var reading := SquadListBootstrap.reading(club, "UCL")
	assert_false(reading.is_empty(), "the entrant publishes no list")
	assert_eq(int(reading["slots"]), 25, "the list is not twenty-five slots")
	assert_eq(int(reading["trained_min"]), 4, "the list lost its trained places")
	assert_eq(int(reading["slots_used"]), SquadListEligibility.slots_used(club, "UCL"),
		"the reading disagrees with the list")
	assert_true((reading["players"] as Array).size() > 0, "the list names nobody")
	assert_eq(str(reading["competition"]), "UCL", "the reading names the wrong competition")
	season.close()


func test_an_under_21_player_takes_no_slot() -> void:
	var season := _europe("List U21")
	var club := _real_entrant("UCL")
	var youth := str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? AND age > 0 AND age < 21 "
		+ "AND roster = 'senior' ORDER BY id LIMIT 1;", [club]).get("id", ""))
	if youth == "":
		var academy := str(PLDatabase.row(
			"SELECT id FROM player WHERE club_id = ? AND roster = 'academy' "
			+ "ORDER BY id LIMIT 1;", [club]).get("id", ""))
		assert_ne(academy, "", "the entrant has no under-21 player")
		PLDatabase.execute("UPDATE player SET age = 17, date_of_birth = '' WHERE id = ?;",
			[academy])
		assert_true(bool(AcademyPromotion.promote(academy, DATE, "god").get("ok", false)),
			"the probe could not promote an under-21 player")
		youth = academy
	assert_true(youth != "", "the entrant has no under-21 player")
	assert_true(SquadListEligibility.exempt(youth), "an under-21 player was counted")
	var before := SquadListEligibility.slots_used(club, "UCL")
	SquadList.register(club, "UCL", youth, SquadList.REGISTERED)
	assert_eq(SquadListEligibility.slots_used(club, "UCL"), before, "an exempt player consumed a slot")
	var reading := SquadListBootstrap.reading(club, "UCL")
	var exempt := 0
	for player in reading["players"]:
		if bool(player["exempt"]):
			exempt += 1
	assert_gte(exempt, 1, "the reading does not mark the under-21 place")
	season.close()


func test_the_twenty_sixth_signing_is_signed_but_not_registered() -> void:
	var season := _europe("List Full")
	var club := _eng_entrant()
	var seller := _seller()
	_fill_list(club, "UCL", seller)
	assert_eq(SquadListEligibility.slots_used(club, "UCL"), SquadList.slots(),
		"the list did not fill to its cap")
	var rider := _extra_adult(seller)
	assert_true(rider != "", "the seller has no adult left")
	var verdict := SquadListEligibility.verdict(club, "UCL", rider)
	assert_false(bool(verdict.get("ok", true)), "a full list accepted a registration")
	assert_eq(str(verdict.get("code", "")), SquadList.FULL, "the refusal has no code")
	var agreed := MarketDeals.agree(_propose(season, seller, club, rider,
		_terms(rider, {"fee": 1_000})), DATE)
	assert_eq(str(agreed.get("state", "")), MarketDealRecords.AGREED,
		"a full list refused the signing: %s" % str(agreed.get("reason", "")))
	var done := MarketDeals.seal(str(agreed.get("deal", "")), DATE)
	assert_eq(str(done.get("state", "")), MarketDealRecords.SIGNED,
		"a full list blocked the signing")
	assert_eq(str(PLDatabase.row("SELECT club_id FROM player WHERE id = ?;", [rider]).get(
		"club_id", "")), club, "the signing did not move")
	assert_eq(SquadList.state_of(rider, "UCL"), SquadList.INELIGIBLE,
		"a signing with no slot reads as registered")
	assert_eq(str(MarketDealRecords.registration(rider, "UCL").get("reason", "")),
		SquadList.FULL, "the registration lost its blocking reason")
	season.close()


func test_force_never_skips_the_list() -> void:
	var season := _europe("List Force")
	var club := _eng_entrant()
	var seller := _seller()
	_fill_list(club, "UCL", seller)
	var rider := _extra_adult(seller)
	assert_true(rider != "", "the seller has no adult left")
	var forced := MarketDeals.force(_propose(season, seller, club, rider,
		_terms(rider, {"fee": 1_000})), DATE)
	assert_eq(str(forced.get("state", "")), MarketDealRecords.SIGNED,
		"a forced deal was voided by the list: %s" % str(forced.get("reason", "")))
	assert_eq(str(PLDatabase.row("SELECT club_id FROM player WHERE id = ?;", [rider]).get(
		"club_id", "")), club, "a forced signing did not move")
	assert_eq(SquadList.state_of(rider, "UCL"), SquadList.INELIGIBLE,
		"a forced signing past the list reads selectable")
	var xi: Array = []
	for picked in LineupPick.pick(PLRepositoryPlayers.shared().team(club), "UCL"):
		xi.append(str((picked as Dictionary).get("id", "")))
	assert_false(xi.has(rider), "the XI picked a UEFA-ineligible player")
	season.close()


func test_the_club_page_shows_the_uefa_list() -> void:
	var season := _europe("List Page")
	var club := _real_entrant("UCL")
	var page := WikiTeam.page(club)
	var heading := "%s LIST  ·  %d / %d" % [LeagueUefa.name_of("UCL").to_upper(),
		SquadListEligibility.slots_used(club, "UCL"), SquadList.slots()]
	var found := false
	var rows := 0
	var lines: Array = []
	var notes: Array = []
	for block in page.get("blocks", []):
		if str(block.get("k", "")) == "section" and str(block.get("text", "")) == heading:
			found = true
			continue
		if not found:
			continue
		if str(block.get("k", "")) == "kv":
			lines = block.get("items", [])
		if str(block.get("k", "")) == "note":
			notes.append(str(block.get("text", "")))
		if str(block.get("k", "")) == "table":
			rows = (block.get("rows", []) as Array).size()
			break
	assert_true(found, "the club page has no %s section" % heading)
	assert_gte(rows, 11, "the UEFA list block printed too few rows")
	var reading := SquadListBootstrap.reading(club, "UCL")
	assert_eq(lines, WikiRegistration.uefa_lines(reading),
		"the UEFA list block disagrees with the attention rows")
	for raw in lines:
		assert_ne(str((raw as Array)[0]), "STATE", "the UEFA list block kept the old STATE row")
	var window := SubsequentRegistration.window(club, "UCL")
	if bool(window.get("open", false)) \
			and int(window.get("used", 0)) < SubsequentRegistration.CAP:
		assert_eq(notes, [SubsequentRegistration.window_line(window)],
			"the open UEFA window printed the wrong note")
	else:
		assert_true(notes.is_empty(),
			"a shut or spent UEFA window printed a note: %s" % str(notes))
	season.close()


func test_a_domestic_club_without_europe_shows_no_uefa_list() -> void:
	var season := _europe("List Domestic")
	var club := _seller()
	assert_true(SquadList.entries(club).is_empty(), "the fixture club is in Europe")
	var page := WikiTeam.page(club)
	for block in page.get("blocks", []):
		if str(block.get("k", "")) == "section":
			assert_false(" LIST  ·  " in str(block.get("text", "")),
				"a club outside Europe printed a UEFA list")
	season.close()


func test_a_refused_registration_also_refuses_the_uefa_row() -> void:
	var season := _europe("List Refusal")
	var club := _eng_entrant()
	var seller := _seller()
	var rider := _extra_adult(seller)
	assert_true(rider != "", "the seller has no adult")
	var deal := _propose(season, seller, club, rider, _terms(rider, {"fee": 1_000}))
	assert_eq(str(MarketDeals.agree(deal, DATE).get("state", "")), MarketDealRecords.AGREED,
		"the deal did not agree")
	var done := MarketDeals.seal(deal, DATE, {"registration": "refuse"})
	assert_eq(str(done.get("state", "")), MarketDealRecords.SIGNED,
		"a refused registration voided the deal")
	assert_eq(SquadList.state_of(rider, "UCL"), SquadList.INELIGIBLE,
		"the UEFA row escaped the refused registration")
	assert_eq(str(PLDatabase.row(
		"SELECT state FROM player_registration WHERE player_id = ? AND competition_id = 'PL';",
		[rider]).get("state", "")), SquadList.INELIGIBLE, "the domestic row was overwritten")
	season.close()


func _settle_league_phase(club: String, competition_id: String = "UCL") -> void:
	var opponent := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' AND id <> ? ORDER BY id LIMIT 1;",
		[club]).get("id", ""))
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_fixture (id, competition_id, matchday, kickoff, "
		+ "kickoff_time, home_club_id, away_club_id, status, stage, season_index) "
		+ "VALUES (?, ?, 1, '2026-12-01', '15:00', ?, ?, 'played', 'LP', ?);",
		["subsequent-lp-" + club, competition_id, club, opponent,
			LeagueSave.current.season_index()])


func _spare_adults(seller: String, count: int) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id, nationality, ovr FROM player WHERE club_id = ? AND age >= 21 "
			+ "ORDER BY ovr DESC, id;", [seller]):
		var pid := str(row["id"])
		if not MarketEligibility.is_non_eu(str(row["nationality"]), "ENG") \
				or int(row["ovr"]) >= MarketEligibility.permit_threshold("ENG"):
			out.append(pid)
		if out.size() >= count:
			break
	return out


func _unlist_room(club: String, competition_id: String, count: int,
		keep_homegrown: bool) -> void:
	var removed := 0
	while removed < count:
		var player_id := str(PLDatabase.row(
			"SELECT r.player_id FROM player_registration r "
			+ "JOIN player p ON p.id = r.player_id WHERE r.club_id = ? "
			+ "AND r.competition_id = ? AND r.state = 'registered' "
			+ ("AND p.homegrown_club_id <> r.club_id " if keep_homegrown else "")
			+ "ORDER BY p.ovr ASC LIMIT 1;", [club, competition_id]).get("player_id", ""))
		if player_id == "":
			break
		PLDatabase.execute(
			"UPDATE player_registration SET state = 'unlisted' "
			+ "WHERE club_id = ? AND competition_id = ? AND player_id = ?;",
			[club, competition_id, player_id])
		removed += 1


func test_the_subsequent_window_opens_after_the_league_phase_and_closes_on_four_february() -> void:
	var season := _europe("Subsequent Window")
	var club := _eng_entrant()
	_settle_league_phase(club)
	season.save.set_date("2027-01-10")
	var state := SubsequentRegistration.window(club, "UCL")
	assert_true(bool(state["open"]), "the subsequent door stayed shut after the league phase")
	assert_eq(str(state["closes_on"]), "2027-02-04", "the door closed on the wrong day")
	assert_true(str(state["opens_on"]) != "", "the door named no opening fixture")
	assert_eq(int(state["used"]), 0, "a fresh window spent a name")
	assert_eq(SubsequentRegistration.line(club, "UCL"),
		"SUBSEQUENT · OPENS 4/FEB · 0 / 3 USED", "the open door printed the wrong line")
	season.save.set_date("2027-02-05")
	assert_false(bool(SubsequentRegistration.window(club, "UCL")["open"]),
		"the door stayed open past 4 February")
	assert_true(SubsequentRegistration.line(club, "UCL").begins_with("LIST FROZEN"),
		"the shut door did not read LIST FROZEN")
	season.close()


func test_a_subsequent_signing_joins_the_list_and_the_fourth_name_is_ineligible() -> void:
	var season := _europe("Subsequent Cap")
	var club := _eng_entrant()
	var seller := _seller()
	_settle_league_phase(club)
	season.save.set_date("2027-01-10")
	_unlist_room(club, "UCL", 4, false)
	_unlist_room(club, "PL", 4, true)
	PLDatabase.invalidate_caches()
	var riders := _spare_adults(seller, 4)
	assert_eq(riders.size(), 4, "the seller had too few spare adults")
	var first := str(riders[0])
	var deal := _propose(season, seller, club, first, _terms(first, {"fee": 1_000}),
		"2027-01-10")
	assert_eq(str(MarketDeals.agree(deal, "2027-01-10").get("state", "")),
		MarketDealRecords.AGREED, "the subsequent deal did not agree")
	var done := MarketDeals.seal(deal, "2027-01-10")
	assert_eq(str(done.get("state", "")), MarketDealRecords.SIGNED,
		"the subsequent deal did not sign")
	assert_eq(SquadList.state_of(first, "UCL"), SquadList.REGISTERED,
		"the subsequent name did not join the list")
	assert_true(SubsequentRegistration.listed(club, "UCL", first),
		"the subsequent name was not stamped")
	assert_eq(SubsequentRegistration.used(club, "UCL"), 1, "the window spent no name")
	for index in range(1, 3):
		SubsequentRegistration.record(club, "UCL", str(riders[index]), "2027-01-10")
	assert_eq(SubsequentRegistration.used(club, "UCL"), 3, "the window did not spend three")
	var fourth := str(riders[3])
	var verdict := SquadListEligibility.verdict(club, "UCL", fourth)
	assert_false(bool(verdict.get("ok", true)), "a fourth subsequent name passed the verdict")
	assert_eq(str(verdict.get("code", "")), SubsequentRegistration.CAP_CODE,
		"the fourth name failed for another reason")
	var forced := MarketDeals.force(_propose(season, seller, club, fourth,
		_terms(fourth, {"fee": 1_000}), "2027-01-10"), "2027-01-10")
	assert_eq(str(forced.get("state", "")), MarketDealRecords.SIGNED,
		"force voided the fourth deal")
	assert_eq(SquadList.state_of(fourth, "UCL"), SquadList.INELIGIBLE,
		"force skipped the subsequent cap")
	season.close()


func test_the_subsequent_window_engine_reads_its_edges() -> void:
	var season := _europe("Subsequent Edges")
	var club := _eng_entrant()
	var seller := _seller()
	assert_eq(SubsequentRegistration.cap(), SubsequentRegistration.CAP, "the cap moved")
	assert_eq(SubsequentRegistration.cap(), 3, "the subsequent cap is not three")
	assert_true(SubsequentRegistration.available(), "the window engine has no table")
	assert_eq(SubsequentRegistration.current_date(), season.save.current_date(),
		"the engine read another date")
	assert_eq(SubsequentRegistration.season_index(), season.save.season_index(),
		"the engine read another season")
	assert_eq(SubsequentRegistration.season_year("UCL"), 2027, "the season year is wrong")
	assert_eq(SubsequentRegistration.season_year(""), 2027, "the bare season year is wrong")
	assert_eq(SubsequentRegistration.close_date("UCL"), "2027-02-04", "the close date is wrong")
	var label := str(season.save.meta.get("season_label", ""))
	season.save.meta["season_label"] = ""
	assert_eq(SubsequentRegistration.season_year("UCL"), 2027,
		"the season_end fallback is not read")
	season.save.meta["season_label"] = label
	assert_eq(SubsequentRegistration.last_phase_fixture("", "UCL"), "",
		"an empty club named a fixture")
	assert_eq(SubsequentRegistration.last_phase_fixture(club, ""), "",
		"an empty competition named a fixture")
	assert_false(SubsequentRegistration.phase_settled("", "UCL"), "an empty club settled")
	assert_false(SubsequentRegistration.phase_settled(club, ""), "an empty competition settled")
	assert_false(SubsequentRegistration.open("", "UCL"), "an empty club opened")
	assert_false(SubsequentRegistration.open(club, ""), "an empty competition opened")
	assert_false(SubsequentRegistration.open(club, "UCL"), "a door with no fixture opened")
	_settle_league_phase(club)
	assert_eq(SubsequentRegistration.opens_on(club, "UCL"), "2026-12-01",
		"the door opened off another fixture")
	assert_true(SubsequentRegistration.phase_settled(club, "UCL"), "the phase did not settle")
	assert_false(SubsequentRegistration.open(club, "UCL", "2026-11-01"),
		"the door opened before the phase end")
	assert_true(SubsequentRegistration.open(club, "UCL", "2027-01-10"), "the door stayed shut")
	assert_false(SubsequentRegistration.open(club, "UCL", "2027-02-05"),
		"the door stayed open past 4 February")
	season.save.set_date("2027-01-10")
	assert_true(SubsequentRegistration.open(club, "UCL"), "the door ignored the current date")
	assert_eq(SubsequentRegistration.used("", "UCL"), 0, "an empty club spent a name")
	assert_eq(SubsequentRegistration.used(club, ""), 0, "an empty competition spent a name")
	assert_eq(SubsequentRegistration.used(club, "UCL"), 0, "a fresh window spent a name")
	assert_eq(SubsequentRegistration.remaining(club, "UCL"), 3, "the window has no room")
	var riders := _spare_adults(seller, 5)
	assert_eq(riders.size(), 5, "the seller had too few spare adults")
	var first := str(riders[0])
	assert_false(SubsequentRegistration.listed("", "UCL", first), "an empty club listed a player")
	assert_false(SubsequentRegistration.listed(club, "UCL", ""), "an empty player was listed")
	assert_false(SubsequentRegistration.listed(club, "UCL", first), "an unlisted player read listed")
	assert_false(SubsequentRegistration.record("", "UCL", first), "an empty club stamped a name")
	assert_false(SubsequentRegistration.record(club, "UCL", ""), "an empty player was stamped")
	assert_true(SubsequentRegistration.record(club, "UCL", first, "2027-01-10"),
		"the first name was not stamped")
	assert_eq(SubsequentRegistration.used(club, "UCL"), 1, "the first name was not spent")
	assert_eq(SubsequentRegistration.remaining(club, "UCL"), 2, "the window lost its room")
	assert_false(SubsequentRegistration.on_list("", "UCL", club), "an empty player read listed")
	assert_false(SubsequentRegistration.on_list(first, "UCL", ""), "an empty club read listed")
	assert_false(SubsequentRegistration.on_list(first, "UCL", club),
		"a stamp without a list row read on the list")
	assert_false(SubsequentRegistration.blocked(club, "UCL", first),
		"a spent window blocked before the cap")
	PLDatabase.execute(
		"INSERT OR REPLACE INTO player_registration (player_id, competition_id, club_id, kind, "
		+ "state, reason, deal_id, season_index, u21_exempt) VALUES (?, 'UCL', ?, 'permanent', "
		+ "'registered', '', '', ?, 0);", [first, club, season.save.season_index()])
	assert_true(SubsequentRegistration.listed(club, "UCL", first), "a listed player did not read")
	assert_false(SubsequentRegistration.blocked(club, "UCL", first), "a listed player was blocked")
	assert_true(SubsequentRegistration.on_list(first, "UCL", club),
		"a subsequent name on the list was not read")
	assert_false(SubsequentRegistration.record_if_open(club, "UCL", first, "2027-01-10"),
		"an already-listed name spent a slot")
	assert_false(SubsequentRegistration.record_if_open(club, "UCL", str(riders[1]), "2027-02-05"),
		"a shut door stamped a name")
	assert_true(SubsequentRegistration.record_if_open(club, "UCL", str(riders[1]), "2027-01-10"),
		"the open door refused a name")
	assert_eq(SubsequentRegistration.used(club, "UCL"), 2, "the second name was not spent")
	assert_true(SubsequentRegistration.record(club, "UCL", str(riders[2]), "2027-01-10"),
		"the third name was not stamped")
	assert_eq(SubsequentRegistration.used(club, "UCL"), 3, "the window did not reach its cap")
	assert_false(SubsequentRegistration.record_if_open(club, "UCL", str(riders[3]), "2027-01-10"),
		"a full window stamped a fourth name")
	assert_true(SubsequentRegistration.blocked(club, "UCL", str(riders[3])),
		"the cap did not block a fourth name")
	assert_false(SubsequentRegistration.blocked("", "UCL", str(riders[3])),
		"a shut door blocked a name")
	assert_true(SubsequentRegistration.record(club, "UCL", str(riders[4]), "2027-01-10"),
		"the witness name was not stamped")
	assert_false(SubsequentRegistration.on_list(str(riders[4]), "UCL", club),
		"a stamp without a list row read on the list")
	var found := false
	for item in ConstraintListing.check({"scope": "world"}):
		if str(item.get("id", "")) == "C-ELIG-16":
			found = true
	assert_true(found, "the oracle missed a club over the subsequent cap")
	assert_true(SubsequentRegistration.line(club, "UCL", "2027-01-10").begins_with(
		"SUBSEQUENT · OPENS 4/FEB"), "the open door printed the wrong line")
	assert_eq(SubsequentRegistration.line(club, "UCL", "2027-02-05"),
		"LIST FROZEN · CLOSED 4/FEB/2027", "the shut door printed the wrong line")
	var window := SubsequentRegistration.window(club, "UCL", "2027-01-10")
	assert_true(bool(window["open"]), "the window read shut")
	assert_eq(int(window["cap"]), 3, "the window named another cap")
	season.close()


func test_the_engine_refuses_an_empty_list_call() -> void:
	assert_true(SquadList.entries("").is_empty(), "an empty club named a list")
	assert_true(SquadListBootstrap.reading("", "UCL").is_empty(), "an empty club read a list")
	assert_eq(SquadList.state_of("", "UCL"), "", "an empty player held a state")
	assert_false(SquadList.register("", "UCL", "", SquadList.REGISTERED), "an empty row wrote")
	assert_true(bool(SquadListEligibility.verdict("", "UCL", "").get("ok", false)), "an empty verdict refused")
	assert_true(bool(SquadListEligibility.verdict("ENG-ARS1", "PL", "x").get("ok", false)),
		"a domestic competition was listed")
	assert_true(SquadList.ineligible_ids("", "UCL").is_empty(), "an empty club refused a player")


func test_the_uefa_and_squad_wrappers_reuse_the_cached_club_identity() -> void:
	var row := PLDatabase.row(
		"SELECT id, name, country FROM club WHERE competition_id = 'PL' AND stub = 0 "
		+ "ORDER BY name LIMIT 1;")
	var club_id := str(row.get("id", ""))
	assert_true(club_id != "", "the seed has no Premier League club")
	LeagueUefa.club_name(club_id)
	LeagueUefa.association_of(club_id)
	PLDatabase.query_count = 0
	assert_eq(LeagueUefa.club_name(club_id), str(row.get("name", "")),
		"LeagueUefa read a different name")
	assert_eq(LeagueUefa.association_of(club_id), str(row.get("country", "")),
		"LeagueUefa read a different country")
	assert_eq(SquadList.association(club_id), str(row.get("country", "")),
		"SquadList read a different country")
	assert_eq(PLDatabase.query_count, 0, "a warm club name or country was re-queried")
	assert_eq(LeagueUefa.club_name("NO_SUCH_CLUB"), "NO_SUCH_CLUB",
		"LeagueUefa lost the id fallback")
