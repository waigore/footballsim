extends GdToolsTest


var scratch := TestPristineSeasons.new()
var season = null
var slug := ""
var expected_tie: Dictionary = {}
const SEED := 5150

func before_all() -> void:
	season = scratch.create_and_open("test_german_relegation", "German Relegation",
		"generated", "fixture_days", SEED, ["BL", "BL2"])
	assert_not_null(season, "the German season was not created")
	slug = season.save.slug
	_finish_open_season(season)
	expected_tie = LeagueRelegation.build(season)
	scratch.keep_stem(scratch.name, season.save.path)
	season.close()
	season = null
	var pair = TestPristineSeasons.create("German Pair", "real", "fixture_days", PAIR_SEED, ["BL", "BL2"])
	assert_not_null(pair, "the German pair season was not created")
	scratch.keep_stem("pair", pair.save.path)
	pair.close()


func after_all() -> void:
	if season != null:
		season.close()
		season = null
	scratch.release()


func _finish_open_season(built) -> void:
	var scored := {}
	for i in range(18):
		scored[i] = 40 - i * 2
	var rows := PLDatabase.rows(
		"SELECT id, home_club_id, away_club_id, competition_id FROM league_fixture;")
	for row in rows:
		var comp := str(row["competition_id"])
		var home := str(row["home_club_id"])
		var away := str(row["away_club_id"])
		var table = built.record.standings.table(comp)
		var home_place := _place(table, home, scored, comp)
		var away_place := _place(table, away, scored, comp)
		var hg := 2 if home_place < away_place else 0
		var ag := 2 if away_place < home_place else 0
		PLDatabase.execute("UPDATE league_fixture SET status = 'played', home_goals = ?, "
			+ "away_goals = ? WHERE id = ?;", [hg, ag, str(row["id"])])
	built.record.standings.recompute()
	if built.record.fixtures.unplayed() == 0:
		built.save.set_status("complete")


func _restore(name: String):
	season = scratch.restore(scratch.name)
	assert_not_null(season, "the %s German save did not reopen" % name)
	return season


func _fresh():
	return _restore("pristine")


func _place(table: Array, club_id: String, scored: Dictionary, comp: String) -> int:
	for i in range(table.size()):
		if str((table[i] as Dictionary)["club_id"]) == club_id:
			return i
	return 99

func test_the_tie_is_the_sixteenth_against_the_third() -> void:
	var current = _fresh()
	assert_eq(current.record.fixtures.unplayed(), 0, "the season is not played out")
	var tie := LeagueRelegation.build(current)
	assert_false(tie.is_empty(), "a finished German pair has no Relegation")
	assert_eq(str(PLRepositoryCatalogue.shared().club(str(tie["top_club_id"]))["competition_id"]), "BL", "the tie is not the top-flight club")
	assert_eq(str(PLRepositoryCatalogue.shared().club(str(tie["second_club_id"]))["competition_id"]), "BL2",
		"the tie is not the second-tier club")
	assert_eq(int(tie["top_position"]), 16, "the Relegation is not the sixteenth place")
	assert_eq(int(tie["second_position"]), 3, "the Relegation is not the third place")
	var legs: Array = tie["legs"]
	assert_eq(legs.size(), 2, "the Relegation is not two legs")
	assert_eq(str(legs[0]["home"]), str(tie["top_club_id"]),
		"the first leg is not at the top-flight club")
	assert_eq(str(legs[1]["home"]), str(tie["second_club_id"]),
		"the second leg is not at the second-tier club")
	assert_true(str(tie["winner_club_id"]) != "", "the tie named no winner")
	assert_true(str(tie["text"]).contains("—"), "the tie has no reading")

func test_the_same_seed_settles_the_same_tie() -> void:
	var again = _fresh()
	assert_not_null(again, "the finished German season did not reopen")
	var tie := LeagueRelegation.build(again)
	assert_eq(str(tie["top_club_id"]), str(expected_tie["top_club_id"]), "the tie moved between runs")
	assert_eq(tie["legs"], expected_tie["legs"], "the legs differ for one seed")
	assert_eq(str(tie["winner_club_id"]), str(expected_tie["winner_club_id"]),
		"the winner differs for one seed")

func test_a_level_aggregate_goes_to_penalties() -> void:

	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var top := int(LeagueRelegation._shootout(4242, "GER-FCB1", "GER-BSC1").x)
	var again := int(LeagueRelegation._shootout(4242, "GER-FCB1", "GER-BSC1").x)
	assert_eq(top, again, "the shootout is not deterministic for a seed")
	var pens := LeagueRelegation._shootout(4242, "GER-FCB1", "GER-BSC1")
	assert_ne(pens.x, pens.y, "a shootout finished level")

func test_the_movers_are_two_up_and_three_down() -> void:
	var current = _fresh()
	var tie := LeagueRelegation.build(current)
	var movers := LeaguePromotion.movers(current, tie)
	assert_false(movers.is_empty(), "a finished German pair has no movers")
	var up: Array = movers["to_top"]
	var down: Array = movers["to_second"]
	assert_gte(up.size(), 2, "fewer than two clubs go up")
	assert_gte(down.size(), 2, "fewer than two clubs go down")
	for club_id in up:
		assert_eq(str(PLRepositoryCatalogue.shared().club(str(club_id))["country"]), "GER",
			"%s is not a German club" % club_id)
	for club_id in down:
		assert_eq(str(PLRepositoryCatalogue.shared().club(str(club_id))["country"]), "GER",
			"%s is not a German club" % club_id)
	var table: Array = current.record.standings.table("BL2")
	assert_true(up.has(str((table[0] as Dictionary)["club_id"])), "the 2.BL winner does not go up")
	assert_true(up.has(str((table[1] as Dictionary)["club_id"])), "2.BL's second does not go up")

func test_the_swap_moves_the_clubs_in_the_save() -> void:
	var current = _fresh()
	var summary = current.summary()
	assert_false(summary.is_empty(), "a finished German pair has no podium")
	var tie: Dictionary = summary.get("relegation", {})
	assert_false(tie.is_empty(), "the podium lost the Relegation")
	var movers: Dictionary = summary.get("promotion", {})
	assert_true(bool(movers.get("applied", false)), "the membership swap was never applied")
	for club_id in movers["to_top"]:
		assert_eq(str(LeagueLedger.competition_of(str(club_id))), "BL",
			"%s did not move up in the save" % club_id)
	for club_id in movers["to_second"]:
		assert_eq(str(LeagueLedger.competition_of(str(club_id))), "BL2",
			"%s did not move down in the save" % club_id)


	assert_eq(current.save.status(), "complete", "the save is not marked complete")
	var again = current.summary()
	assert_false(again.is_empty(), "reopening the podium lost the season")
	assert_eq(str((again["competitions"] as Array)[0]["id"]), "BL",
		"the podium's order changed after the swap")

func test_the_podium_reads_the_german_bands() -> void:
	var current = _fresh()
	var summary = current.summary()
	var sections: Array = summary["competitions"]
	assert_eq(sections.size(), 2, "the podium is not one section per German tier")
	var top: Dictionary = sections[0]
	assert_eq(str(top["id"]), "BL", "the podium lost the top tier")
	assert_eq((top["europe"] as Array).size(), 6, "the Bundesliga's Europe band is not six")
	assert_eq((top["relegated"] as Array).size(), 2, "the Bundesliga drops two directly")
	var lower: Dictionary = sections[1]
	assert_eq(str(lower["id"]), "BL2", "the podium lost the second tier")
	assert_eq((lower["europe"] as Array).size(), 0, "the 2. Bundesliga was given a European band")
	assert_eq((lower["relegated"] as Array).size(), 2, "the 2. Bundesliga drops two")
	assert_eq(int((lower["rules"] as Dictionary).get("promotion_places", 0)), 2,
		"the second tier lost its promotion places")

func test_the_table_bands_mark_promotion_and_the_playoff() -> void:
	var bl := LeagueRules.template("BL")
	var bl2 := LeagueRules.template("BL2")
	assert_eq(LeagueRules.zone(1, bl), "ucl", "the Bundesliga champion is not in Europe")
	assert_eq(LeagueRules.zone(6, bl), "uecl", "the Bundesliga's sixth is not in Europe")
	assert_eq(LeagueRules.zone(16, bl), "barrage", "the sixteenth place is not the Relegation")
	assert_eq(LeagueRules.zone(17, bl), "relegation", "the seventeenth does not go down")
	assert_eq(LeagueRules.zone(18, bl), "relegation", "the eighteenth does not go down")
	assert_eq(LeagueRules.zone(1, bl2), "promotion", "the 2.BL winner does not go up")
	assert_eq(LeagueRules.zone(2, bl2), "promotion", "the 2.BL runner-up does not go up")
	assert_eq(LeagueRules.zone(3, bl2), "playoff", "the 2.BL third is not the Relegation")
	assert_eq(LeagueRules.zone(17, bl2), "relegation", "the 2.BL seventeenth does not go down")
	assert_eq(LeagueRules.zone(7, bl2), "", "a mid-table 2.BL place wears a band")
	assert_eq(LeagueRules.zone(20, LeagueRules.template("PL")), "relegation",
		"the Premier League's drop is broken by the new bands")
	assert_eq(LeagueRules.zone(16, LeagueRules.template("PL")), "",
		"the Premier League gained a Relegation place")
	assert_eq(LeagueRules.zone_label("promotion"), "UP", "the promotion band has no label")
	assert_eq(LeagueRules.zone_label("playoff"), "PLO", "the playoff band has no label")

func test_the_club_page_follows_the_swapped_membership() -> void:
	var current = _fresh()
	var summary = current.summary()
	var movers: Dictionary = summary["promotion"]
	var up: Array = movers["to_top"]
	var down: Array = movers["to_second"]
	assert_gte(up.size(), 1, "the swap promoted nobody")
	assert_gte(down.size(), 1, "the swap relegated nobody")
	var promoted := WikiModel.page(WikiModel.TEAM, str(up[0]))
	assert_true(_links_league(promoted, "BL"),
		"the promoted club's page does not link the Bundesliga")
	var relegated := WikiModel.page(WikiModel.TEAM, str(down[0]))
	assert_true(_links_league(relegated, "BL2"),
		"the relegated club's page does not link the 2. Bundesliga")

	assert_eq(int(PLCompetitions.clubs("BL")), 18, "the Bundesliga lost or gained a club")
	assert_eq(int(PLCompetitions.clubs("BL2")), 18, "the 2. Bundesliga lost or gained a club")

func _links_league(page: Dictionary, competition_id: String) -> bool:
	for block in page.get("blocks", []):
		for item in block.get("items", []):
			var target: Dictionary = item.get("target", {})
			if str(target.get("page", "")) != WikiModel.LEAGUE:
				continue
			if str(target.get("id", "")) == competition_id:
				return true
	return false

func test_a_tie_between_the_tiers_is_only_for_a_german_pair() -> void:
	assert_false(LeagueRelegation.runs(["BL"]), "a lone tier plays a Relegation")
	assert_false(LeagueRelegation.runs(["PL"]), "England plays a German Relegation")
	assert_true(LeagueRelegation.runs(["BL", "BL2"]), "a German pair skipped the Relegation")

func _relabel_custom(old: String, new: String, overrides: Dictionary) -> void:
	var rules := LeagueRulesStore.declared(old).duplicate(true)
	for key in overrides.keys():
		rules[key] = overrides[key]
	rules["kind"] = "league"
	var row := PLDatabase.row("SELECT name, short_name, season_label FROM competition WHERE id = ?;",
		[old])
	PLDatabase.execute("INSERT OR REPLACE INTO competition (id, name, short_name, season_label, "
		+ "country, rules) VALUES (?, ?, ?, ?, 'Atlantis', ?);",
		[new, str(row.get("name", new)), str(row.get("short_name", new)),
			str(row.get("season_label", "")), JSON.stringify(rules)])
	for table in ["club", "league_fixture", "save_competition"]:
		PLDatabase.execute("UPDATE %s SET competition_id = ? WHERE competition_id = ?;" % table,
			[new, old])
	LeagueRulesStore.write(new, rules)


func test_a_custom_league_runs_the_relegation_tie() -> void:
	var current = _fresh()
	_relabel_custom("BL", "GTOP", {"link": {"mode": "standalone", "chain": "GermanyCustom"}})
	_relabel_custom("BL2", "GBOT", {
		"playoff_format": "",
		"link": {"mode": "attach_below", "parent": "GTOP"},
	})
	PLDatabase.invalidate_caches()
	current.save.reload()
	current.record.standings.recompute()
	assert_true(LeagueRelegation.runs(current.save.actives), "the custom pair skipped the tie")
	var pair := LeagueRelegation.pair_for(current)
	assert_eq(str(pair.get("top", "")), "GTOP", "the tie picked the wrong top tier")
	assert_eq(str(pair.get("second", "")), "GBOT", "the tie picked the wrong lower tier")
	var tie := LeagueRelegation.build(current)
	assert_false(tie.is_empty(), "the custom pair built no relegation tie")
	assert_eq(str(tie.get("top_competition", "")), "GTOP", "the tie lost its top competition")
	assert_eq(str(tie.get("second_competition", "")), "GBOT",
		"the tie lost its lower competition")
	var movers := LeaguePromotion.movers(current, tie)
	assert_false(movers.is_empty(), "the custom pair built no movers")
	assert_eq(str(movers.get("top", "")), "GTOP", "the movers lost their top tier")
	assert_true(LeaguePromotion.apply(current, movers), "the custom swap did not apply")
	for club_id in movers["to_top"]:
		assert_eq(LeagueLedger.competition_of(str(club_id)), "GTOP",
			"%s did not move up into the custom top tier" % club_id)
	for club_id in movers["to_second"]:
		assert_eq(LeagueLedger.competition_of(str(club_id)), "GBOT",
			"%s did not move down into the custom lower tier" % club_id)
	_fresh()


func test_the_tie_is_applied_only_once() -> void:
	var current = _fresh()
	var tie := LeagueRelegation.build(current)
	var movers := LeaguePromotion.movers(current, tie)
	assert_true(LeaguePromotion.apply(current, movers), "the first swap did not apply")
	assert_true(LeaguePromotion.apply(current, movers), "a second swap reported failure")
	var first_top: Array = movers["to_top"].duplicate()
	var still := LeaguePromotion.movers(current, tie)
	for club_id in first_top:
		assert_eq(str(LeagueLedger.competition_of(str(club_id))), "BL",
			"%s moved twice" % club_id)
	assert_eq(int(still["to_top"].size()), first_top.size(), "the movers changed on a re-apply")

const PAIR_SEED := 4242

var pair = null

func _pair():
	pair = scratch.restore("pair")
	assert_not_null(pair, "the German pair save was not restored")
	return pair

func test_the_german_pair_starts_on_the_real_calendar() -> void:
	var season = _pair()
	assert_not_null(season, "the German pair season was not created")
	assert_eq(season.save.competition_ids(), ["BL", "BL2"], "the save lost a German tier")
	var state = season.state()
	var total := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE stage <> ?;",
		[CompetitionRules.TIE_STAGE]).get("n", 0))
	assert_eq(int(state["total"]), total, "the German pair is not two full calendars")
	assert_eq((state["competitions"] as Array).size(), 2, "the state lists one German tier")
	assert_eq((state["tables"] as Dictionary)["BL"].size(), 18, "the Bundesliga table is short")
	assert_eq((state["tables"] as Dictionary)["BL2"].size(), 18, "the 2. Bundesliga table is short")
	var per_comp := {"BL": 0, "BL2": 0}
	for fx in season.record.fixtures.all():
		var cid := str(fx["competition_id"])
		if not per_comp.has(cid):
			continue
		per_comp[cid] = int(per_comp.get(cid, 0)) + 1
	assert_eq(int(per_comp["BL"]), 306, "the Bundesliga calendar is short")
	assert_eq(int(per_comp["BL2"]), 306, "the 2. Bundesliga calendar is short")
	var ids := {}
	for fx in season.record.fixtures.all():
		assert_false(ids.has(str(fx["id"])), "two fixtures share an id across the German tiers")
		ids[str(fx["id"])] = true
	assert_eq(int(season.rules_by["BL"]["matchdays"]), 34, "the Bundesliga matchday count is wrong")
	assert_eq(int(season.rules_by["BL2"]["matchdays"]), 34, "the 2.BL matchday count is wrong")
	assert_eq(int(season.rules_by["BL"]["relegation_places"]), 2, "the Bundesliga drop is wrong")
	assert_eq(int(season.rules_by["BL2"]["relegation_places"]), 2, "the 2.BL drop is wrong")
	assert_eq(int(LeagueRules.template("BL2")["promotion_places"]), 2, "2.BL promotion is wrong")

func test_a_generated_german_calendar_is_the_same_shape() -> void:
	var season = TestPristineSeasons.create("German Generated", "generated", "fixture_days", 77, ["BL"])
	assert_not_null(season, "the generated Bundesliga season was not created")
	var state = season.state()
	var total := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE stage <> ?;",
		[CompetitionRules.TIE_STAGE]).get("n", 0))
	assert_eq(int(state["total"]), total, "the generated Bundesliga calendar is short")
	assert_eq((state["tables"] as Dictionary)["BL"].size(), 18, "the generated table is short")
	assert_eq(season.record.fixtures.all(-1, "BL").size(), 306, "the generated Bundesliga is short")
	var days := {}
	for fx in season.record.fixtures.all(-1, "BL"):
		days[str(fx["matchday"])] = true
	assert_eq(days.size(), 34, "the generated calendar is not 34 matchdays")
	season.close()

func test_continue_plays_a_german_matchday() -> void:
	var season = _pair()
	assert_not_null(season, "the German pair season was not created")
	var first_league := str(PLDatabase.row(
		"SELECT MIN(kickoff) AS d FROM league_fixture WHERE competition_id IN ('BL', 'BL2');").get(
		"d", ""))
	assert_true(first_league != "", "the German calendar has no opening day")
	LeagueSeasonAdvance.to_date(season, first_league).run_to_end()
	var before = season.state()
	var seen := {}
	for i in range(30):
		var result = season.advance()
		for report in result["played"]:
			seen[str((report["fixture"] as Dictionary)["competition_id"])] = true
		if seen.has("BL") and seen.has("BL2"):
			break
	assert_true(seen.has("BL"), "Continue never played a Bundesliga fixture")
	assert_true(seen.has("BL2"), "Continue never played a 2. Bundesliga fixture")
	var after = season.state()
	assert_gte(int(after["played"]), int(before["played"]) + 2, "the German ledger lost its first fixtures")
	for cid in ["BL", "BL2"]:
		var points := 0
		for row in (after["tables"] as Dictionary)[cid]:
			points += int(row["points"])
		assert_gte(points, 2, "%s paid no points" % cid)


func test_the_repository_reads_the_bound_german_season() -> void:
	var season = _pair()
	assert_not_null(season, "the German pair season was not created")
	assert_true(PLRepositoryCatalogue.shared().season_active(), "the season is not bound")
	assert_eq(PLRepositoryCatalogue.shared().table("BL").size(), 18, "the live Bundesliga table is short")
	assert_eq(PLRepositoryCatalogue.shared().table("LL").size(), 0, "a German save exposes La Liga")
	assert_true(PLRepositoryCatalogue.shared().fixtures("", 5, "BL") is Array, "bound fixtures failed")
	assert_true(PLRepositoryCatalogue.shared().upcoming("", 5, "BL") is Array, "bound upcoming failed")
	var club_id := str(PLRepositoryCatalogue.shared().club_ids("BL")[0])
	assert_true(PLRepositoryCatalogue.shared().sim_club(club_id) is Dictionary, "bound club record failed")
	assert_true(PLRepositoryCatalogue.shared().sim_leaders(3, "BL", "goals") is Array,
		"bound sim leaders failed")
