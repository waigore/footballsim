extends GdToolsTest


var scratch := TestPristineSeasons.new()
var season: LeagueSeason = null
var expected_bracket: Dictionary = {}
const SEED := 9310
const DUTCH := ["ER", "ED"]


func before_all() -> void:
	scratch.open(null, "test_dutch_pyramid")
	scratch.mint(_finished("Dutch Pair", SEED, DUTCH), "test_dutch_pyramid")
	season = scratch.restore(scratch.name)
	assert_not_null(season, "the Dutch pair season was not created")
	expected_bracket = LeaguePlayoffs.build(season, "ED")


func after_all() -> void:
	if season != null:
		season.close()
		season = null
	scratch.release()


func _fresh() -> LeagueSeason:
	season = scratch.restore(scratch.name)
	assert_not_null(season, "the Dutch pair did not reopen")
	return season


func _breach_ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		out.append(str((item as Dictionary).get("id", "")))
	return out


func test_the_seed_ships_the_dutch_pair() -> void:
	for cid in DUTCH:
		assert_true(PLCompetitions.exists(cid), "the seed carries no %s" % cid)
	assert_eq(int(PLCompetitions.clubs("ER")), 18, "the Eredivisie is not eighteen clubs")
	assert_eq(int(PLCompetitions.clubs("ED")), 20, "the Eerste Divisie is not twenty clubs")
	for club_id in TeamData.team_ids("ED"):
		var team := TeamData.get_team(str(club_id))
		assert_eq((team["starters"] as Array).size(), 11, "%s has no XI" % club_id)
		assert_true(str(team.get("stadium", "")) != "", "%s has no ground" % club_id)


func test_the_seed_flags_the_jong_sides() -> void:
	var found := 0
	for club_id in TeamData.team_ids("ED"):
		var club := PLRepositoryDoors.shared().club(str(club_id))
		var senior := str(club.get("reserve_of", ""))
		if senior == "":
			continue
		found += 1
		assert_eq(LeaguePyramid.competition_of(senior), "ER",
			"%s names a senior club outside the Eredivisie" % club_id)
	assert_eq(found, 4, "the Eerste Divisie does not carry its four Jong sides")


func test_the_tier_graph_chains_the_netherlands() -> void:
	assert_eq(LeagueTiers.chain("Netherlands"), ["ER", "ED"], "the Dutch chain is wrong")
	assert_eq(LeagueTiers.country_of("ED"), "Netherlands", "the Eerste Divisie is not Dutch")
	assert_eq(LeagueTiers.above("ED"), "ER", "the Eerste Divisie's tier above is wrong")
	assert_eq(LeagueTiers.below("ER"), "ED", "the Eredivisie's tier below is wrong")
	assert_eq(LeagueTiers.pairs(DUTCH), [["ER", "ED"]], "the Dutch pair is not one link")


func test_every_dutch_tier_has_its_own_rules_row() -> void:
	var er := LeagueRules.template("ER")
	var ed := LeagueRules.template("ED")
	assert_eq(int(er["clubs"]), 18, "the Eredivisie changed size")
	assert_eq(int(er["matchdays"]), 34, "the Eredivisie changed matchdays")
	assert_eq(int(er["relegation_places"]), 2, "the Eredivisie drops two directly")
	assert_eq(int(er["relegation_playoff_places"]), 1, "the 16th does not play the nacompetitie")
	assert_eq(int(er["ucl_places"]), 3, "the Eredivisie's UCL band changed")
	assert_eq(int(er["uel_places"]), 1, "the Eredivisie's UEL band changed")
	assert_eq(int(er["uecl_places"]), 0, "the Eredivisie was given a UECL count")
	assert_eq(int(er["europe_playoff_places"]), 4, "the European play-off band is not four")
	assert_eq(int(ed["clubs"]), 20, "the Eerste Divisie is not twenty clubs")
	assert_eq(int(ed["matchdays"]), 38, "the Eerste Divisie is not thirty-eight matchdays")
	assert_eq(int(ed["promotion_places"]), 2, "the Eerste Divisie promotes two directly")
	assert_eq(int(ed["promotion_playoff_places"]), 6, "the nacompetitie pool is not six")
	assert_eq(int(ed["relegation_places"]), 0, "the Eerste Divisie ships a direct drop")
	assert_eq(int(ed["floor_places"]), 2, "the Eerste Divisie floor band is not two")
	assert_eq(str(ed["playoff_format"]), "dutch_nacompetitie", "the Eerste Divisie bracket changed")
	assert_eq(str(ed["period_rounds"]), "1-9,10-19,20-28,29-38", "the period breaks moved")


func test_the_bands_read_each_dutch_tier() -> void:
	var er := LeagueRules.template("ER")
	assert_eq(LeagueRules.zone(1, er), "ucl", "the Eredivisie champion is not in Europe")
	assert_eq(LeagueRules.zone(3, er), "ucl", "the Eredivisie's third lost its UCL band")
	assert_eq(LeagueRules.zone(4, er), "uel", "the Eredivisie's fourth is not UEL")
	assert_eq(LeagueRules.zone(5, er), "europe_playoff", "the fifth is not in the play-off band")
	assert_eq(LeagueRules.zone(8, er), "europe_playoff", "the eighth is not in the play-off band")
	assert_eq(LeagueRules.zone(9, er), "", "the ninth wears a European band")
	assert_eq(LeagueRules.zone(17, er), "relegation", "the Eredivisie's 17th does not go down")
	assert_eq(LeagueRules.zone(18, er), "relegation", "the Eredivisie's 18th does not go down")
	var ed := LeagueRules.template("ED")
	assert_eq(LeagueRules.zone(1, ed), "promotion", "the Eerste Divisie winner does not go up")
	assert_eq(LeagueRules.zone(3, ed), "playoff", "the third is not in the nacompetitie band")
	assert_eq(LeagueRules.zone(8, ed), "playoff", "the eighth is not in the nacompetitie band")
	assert_eq(LeagueRules.zone(19, ed), "relegation", "the 19th does not read RELEGATED")
	assert_eq(LeagueRules.zone(20, ed), "relegation", "the 20th does not read RELEGATED")
	assert_eq(LeagueRules.zone(16, er), "barrage", "the 16th does not play the nacompetitie")
	assert_eq(LeagueTableChrome.bands_for(er),
		["ucl", "uel", "europe_playoff", "barrage", "relegation"],
		"the Eredivisie legend is wrong")
	assert_eq(LeagueTableChrome.labels_for(LeagueTableChrome.bands_for(er), true),
		["UCL", "UEL", "ECL PLAY-OFF", "BARR", "REL"],
		"the Eredivisie phone legend is wrong")


func test_the_pair_builds_two_full_calendars() -> void:
	var current := _fresh()
	assert_eq(current.save.competition_ids(), DUTCH, "the save lost a tier")
	var total := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE stage <> ?;",
		[TieReports.STAGE]).get("n", 0))
	assert_eq(int(current.state()["total"]), total, "the Dutch pair is not two full calendars")
	assert_eq(current.record.fixtures.all(-1, "ER").size(), 306, "the Eredivisie is not a double round robin")
	assert_eq(current.record.fixtures.all(-1, "ED").size(), 380, "the Eerste Divisie is not a double round robin")
	assert_eq(current.record.standings.table("ER").size(), 18, "the Eredivisie table is the wrong size")
	assert_eq(current.record.standings.table("ED").size(), 20, "the Eerste Divisie table is the wrong size")
	current.close()


func test_the_four_period_breaks_come_from_data() -> void:
	var current := _fresh()
	var spans := DutchPeriods.breaks("ED")
	assert_eq(spans.size(), 4, "the Eerste Divisie does not hold four periods")
	assert_eq(int((spans[0] as Dictionary)["from"]), 1, "the first period does not open on matchday 1")
	assert_eq(int((spans[3] as Dictionary)["to"]), 38, "the fourth period does not close on 38")
	current.close()


func test_the_period_honours_read_the_archive() -> void:
	var current := _fresh()
	var honours := DutchPeriods.honours("ED")
	assert_eq(honours.size(), 4, "the Eerste Divisie does not crown four period champions")
	for honour in honours:
		assert_true(str((honour as Dictionary).get("club_id", "")) != "",
			"a period crowned no club")
	current.close()


func test_the_nacompetitie_is_the_seven_club_bracket() -> void:
	var current := _fresh()
	var bracket := LeaguePlayoffs.build(current, "ED")
	assert_false(bracket.is_empty(), "a finished Eerste Divisie has no nacompetitie")
	assert_eq(str(bracket["format"]), "dutch_nacompetitie", "the bracket changed shape")
	var rounds: Array = bracket["rounds"]
	assert_eq(rounds.size(), 3, "the nacompetitie is not three rounds")
	assert_eq(((rounds[0]["ties"] as Array)).size(), 3, "round 1 is not three ties")
	assert_eq(((rounds[1]["ties"] as Array)).size(), 2, "round 2 is not two ties")
	assert_eq(((rounds[2]["ties"] as Array)).size(), 1, "the final is not one tie")
	for tie in (rounds[0]["ties"] as Array):
		assert_eq((tie["legs"] as Array).size(), 2, "a first-round tie is not two legs")
	current.close()


func test_the_nacompetitie_field_is_four_periods_plus_two_by_place() -> void:
	var current := _fresh()
	var rules := current.save.rules_for("ED")
	var six := DutchEurope.seven_club_entrants("ED", int(rules.get("promotion_places", 2)))
	assert_eq(six.size(), 6, "the period pool is not six clubs")
	var unique := {}
	for club_id in six:
		assert_false(unique.has(str(club_id)), "a club entered the nacompetitie twice")
		unique[str(club_id)] = true
		assert_eq(str(PLRepositoryDoors.shared().club(str(club_id)).get("reserve_of", "")), "",
			"a Jong side entered the nacompetitie")
	current.close()


func test_one_seed_settles_one_nacompetitie() -> void:
	var current := _fresh()
	var bracket := LeaguePlayoffs.build(current, "ED")
	current.close()
	assert_eq(bracket["rounds"], expected_bracket["rounds"],
		"the nacompetitie differs for one seed")
	assert_eq(str(bracket["winner_club_id"]), str(expected_bracket["winner_club_id"]),
		"the nacompetitie winner moved between runs of one seed")


func test_the_conditional_swap_never_drops_the_playoff_winner() -> void:
	var current := _fresh()
	var summary := current.summary()
	var pyramid: Dictionary = summary.get("pyramid", {})
	assert_true(bool(pyramid.get("applied", false)), "the Dutch swap was never applied")
	var links: Array = pyramid.get("links", [])
	assert_eq(links.size(), 1, "the Dutch pair is not one link")
	var link: Dictionary = links[0]
	var bracket: Dictionary = (summary.get("playoffs", {}) as Dictionary).get("ED", {})
	var promoted := str(bracket.get("promoted_club_id", ""))
	var relegated := str(bracket.get("relegated_club_id", ""))
	assert_true((link["to_top"] as Array).size() == (link["to_bottom"] as Array).size(),
		"the Dutch swap branches are not equal in size")
	for club_id in link["to_bottom"]:
		assert_eq(LeaguePyramid.competition_of(str(club_id)), "ED", "%s did not go down" % club_id)
	if promoted != "":
		assert_true((link["to_top"] as Array).has(promoted),
			"the nacompetitie winner did not go up")
		assert_eq(LeaguePyramid.competition_of(promoted), "ER",
			"the nacompetitie winner did not land in the Eredivisie")
	if relegated != "":
		assert_true((link["to_bottom"] as Array).has(relegated),
			"the relegated Eredivisie 16th did not go down")
	assert_eq(int(PLCompetitions.clubs("ER")), 18, "the Eredivisie changed size in the swap")
	assert_eq(int(PLCompetitions.clubs("ED")), 20, "the Eerste Divisie changed size in the swap")
	current.close()


func test_the_european_playoff_field_reads_the_cup() -> void:
	var er := LeagueRules.template("ER")
	var table: Array = []
	for i in range(18):
		table.append("NED-T%d" % i)
	var slot := DutchEurope.cup_slot(table, str(table[1]))
	assert_eq(str(slot["club"]), str(table[4]), "a UCL cup winner did not hand the slot to the fifth")
	assert_eq((slot["field"] as Array).size(), 4, "the field is not four after a UCL cup winner")
	assert_eq(str((slot["field"] as Array)[0]), str(table[5]),
		"the field does not start at sixth after a UCL cup winner")
	var mid := DutchEurope.cup_slot(table, str(table[6]))
	assert_eq(str(mid["club"]), str(table[6]), "a mid-table cup winner lost its own slot")
	assert_true((mid["field"] as Array).has(str(table[8])),
		"the ninth is not in the field when the cup winner is in the play-off band")


func test_the_dutch_access_picks_name_each_slot() -> void:
	var er := LeagueRules.template("ER")
	var table: Array = []
	for i in range(18):
		table.append("NED-T%d" % i)
	var picks := DutchEurope.picks(table, str(table[2]), str(table[6]))
	var comps: Array = []
	for pick in picks:
		comps.append("%s:%s" % [str((pick as Dictionary)["comp"]),
			str((pick as Dictionary)["club"])])
	assert_true(comps.has("UCL:%s" % table[0]), "1st is not in the UCL league phase")
	assert_true(comps.has("UCL:%s" % table[1]), "2nd is not in the UCL league phase")
	assert_true(comps.has("UCL:%s" % table[2]), "3rd is not in UCL Q3")
	assert_true(comps.has("UEL:%s" % table[4]),
		"a UCL cup winner did not hand the UEL slot to the fifth")
	assert_true(comps.has("UEL:%s" % table[3]), "4th is not in UEL Q2")
	assert_true(comps.has("UECL:%s" % table[6]), "the play-off winner is not in UECL Q2")
	assert_eq(DutchEurope.ordinal(4), "4TH", "the ordinal helper is wrong")


func test_the_european_playoff_band_still_paints_with_uefa_off() -> void:
	var current := _fresh()
	current.save.put_meta("uefa", "off")
	var rules := current.save.rules_for("ER")
	var bracket := DutchEuropeanPlayoff.build(current, "ER", rules, "")
	assert_false(bracket.is_empty(), "the European play-off band vanished with UEFA off")
	assert_true(bool(bracket.get("skipped", false)), "the ties were played with UEFA off")
	assert_eq(str(bracket.get("reason", "")), "UEFA OFF", "the skip carries no reason")
	assert_true(DutchEuropeanPlayoff.runs(current, "ED") == false,
		"the European play-off ran off the Eerste Divisie")
	current.close()


func test_the_european_playoff_band_skips_when_the_rank_grants_no_slot() -> void:
	var current := _fresh()
	current.save.put_meta("uefa", "on")
	var effective := current.save.season_index() + 1
	PLDatabase.execute(
		"DELETE FROM uefa_access_binding WHERE effective_season = ?;", [effective])
	PLDatabase.execute(
		"INSERT INTO uefa_access_binding (effective_season, competition_id, association, "
		+ "round_id, slots, source, slot_kind) VALUES (?, 'UECL', 'NED', 'Q2MP', 1, "
		+ "'base:place', 'place');", [effective])
	assert_false(DutchEuropeanPlayoff.granted(current),
		"the band was granted with only a place slot")
	var rules := current.save.rules_for("ER")
	var bracket := DutchEuropeanPlayoff.build(current, "ER", rules, "")
	assert_true(bool(bracket.get("skipped", false)), "the off-rank band still played")
	assert_eq(str(bracket.get("reason", "")), "NO CONTINENTAL SLOT AT THIS RANK",
		"the off-rank skip is not named")
	PLDatabase.execute(
		"DELETE FROM uefa_access_binding WHERE effective_season = ?;", [effective])
	current.close()


func test_the_period_table_and_honours_read_the_archive() -> void:
	var current := _fresh()
	var table := DutchPeriods.table("ED", 1, 9)
	assert_eq(table.size(), 20, "a period table is not twenty clubs")
	for i in range(table.size()):
		assert_eq(int((table[i] as Dictionary)["position"]), i + 1,
			"a period table is not in position order")
	var honours := DutchPeriods.honours("ED")
	assert_eq(honours.size(), 4, "the Eerste Divisie does not crown four period champions")
	for honour in honours:
		assert_true(str((honour as Dictionary).get("club_id", "")) != "", "a period crowned no club")
	var er_rules := LeagueRules.template("ER")
	assert_eq(DutchPeriods.breaks("ER").size(), 0, "the Eredivisie grew period breaks")
	assert_true(DutchNacompetitie.format(er_rules) == false, "the Eredivisie read as a nacompetitie")
	current.close()


func test_the_uefa_dutch_entrants_are_real_clubs() -> void:
	var rows := PLDatabase.rows(
		"SELECT m.member_id FROM competition_member m JOIN club c ON c.id = m.member_id "
		+ "WHERE m.competition_id IN ('UCL','UEL','UECL') AND c.country = 'NED' AND c.stub = 0;")
	assert_gte(rows.size(), 6, "the seed entered fewer than six real Dutch clubs into Europe")
	for row in rows:
		var club := PLRepositoryDoors.shared().club(str(row["member_id"]))
		assert_eq(str(club["country"]), "NED", "a Dutch entrant carries another country")
		assert_eq(str(club.get("stub", 0)), "0", "%s should be a real club" % row["member_id"])


func test_the_readings_refuse_what_they_cannot_settle() -> void:
	var ed := LeagueRules.template("ED")
	var er := LeagueRules.template("ER")
	assert_true(DutchNacompetitie.format(ed), "the Eerste Divisie bracket is not recognised")
	assert_false(DutchNacompetitie.format(er), "the Eredivisie was read as the nacompetitie")
	assert_true(DutchNacompetitie.build(null, "ED", ed).is_empty(),
		"a missing season played a nacompetitie")
	assert_false(DutchNacompetitie.runs(null, "ED"), "a missing season ran the nacompetitie")
	var current := _fresh()
	assert_eq(DutchPeriods.honours("ER").size(), 0, "the Eredivisie crowned period titles")
	var empty := DutchEurope.cup_slot([], "")
	assert_eq(str(empty["club"]), "", "an empty table named a cup winner")
	assert_false(DutchNacompetitie.runs(current, "ER"), "the nacompetitie ran off the Eredivisie")
	current.close()
	_fresh().close()


func test_a_lone_tier_plays_no_dutch_tie() -> void:
	var current := _fresh()
	PLDatabase.execute("UPDATE save_competition SET active = 0 WHERE competition_id = 'ED';")
	var keep: Array = []
	for cid in current.save.actives:
		if str(cid) != "ED":
			keep.append(str(cid))
	current.save.put_meta("competitions", ",".join(PackedStringArray(keep)))
	current.save.reload()
	current.rules_by = current.save.rules_by
	current.rules = current.save.rules
	assert_true(LeaguePlayoffs.build(current, "ED").is_empty(),
		"the Eerste Divisie played a nacompetitie without the Eredivisie above it")
	current.close()


func _finished(name: String, seed: int, comps: Array) -> LeagueSeason:
	var built := LeagueSeason.create(name, "generated", "fixture_days", seed, comps)
	if built == null:
		return null
	TestSeasonMint.mark_finished(built)
	return built


func test_a_dutch_season_runs_with_cups_and_uefa() -> void:
	_fresh().close()
	var built := LeagueSeason.create("Dutch Cups", "generated", "fixture_days", SEED,
		DUTCH, true, [], true)
	assert_not_null(built, "the Dutch cups+uefa season was not created")
	TestSeasonMint.mark_finished(built)
	var active: Array = LeagueCup.active_ids(built.save)
	assert_true(active.has("KNVB"), "the KNVB Beker never activated")
	assert_true(active.has("JCS"), "the Johan Cruijff Schaal never activated")
	var summary := built.summary()
	assert_false(summary.is_empty(), "the Dutch season built no podium")
	var euro_playoff: Variant = summary.get("europe_playoff", {})
	assert_true(euro_playoff is Dictionary and not (euro_playoff as Dictionary).is_empty(),
		"the European play-off never settled")
	assert_true((summary.get("pyramid", {}) as Dictionary).has("links"),
		"the Dutch swap never settled")
	var winners := SeasonRolloverRun.cup_winners()
	assert_true(winners.has("_europe_playoff_winner"),
		"the rollover did not read the European play-off winner")
	built.close()
	_fresh().close()


func test_the_geometry_scans_cover_the_dutch_pair() -> void:
	var previous := SeasonGeometryConstraints.assert_on_breach
	SeasonGeometryConstraints.assert_on_breach = false
	var current := _fresh()
	for scope in SeasonGeometryConstraints.SCOPES:
		var report := SeasonGeometryConstraints.scan(str(scope))
		assert_true(report.has("checked"), "the Dutch %s scan returned nothing" % str(scope))
	current.save.put_meta("uefa_entries", JSON.stringify({"entries": {
		"UECL": {"NED-OK": {"kind": "playoff", "source": "ECL PLAY-OFF WINNER"}},
		"UEL": {"NED-CUP": {"kind": "cup", "source": "KNVB BEKER WINNER"}},
	}}))
	current.save.reload()
	SeasonGeometryConstraints.scan("europe")
	current.save.put_meta("uefa_entries", JSON.stringify({"entries": {
		"UECL": {"NED-FAKE": {"kind": "playoff", "source": "STUB SLOT"}},
		"UEL": {"NED-A": {"kind": "cup", "source": "A"},
			"NED-B": {"kind": "cup", "source": "B"}},
	}}))
	current.save.reload()
	var breach := SeasonGeometryConstraints.scan("europe")
	assert_true(_breach_ids(breach).has(SeasonGeometryConstraints.ID_ACCESS),
		"the Dutch access breach was not reported")
	SeasonGeometryConstraints.assert_on_breach = previous
	current.close()


func test_the_period_breaks_ignore_a_malformed_cell() -> void:
	var current := _fresh()
	PLDatabase.execute(
		"UPDATE league_rules SET period_rounds = '1-9,bad,29-38' WHERE competition_id = 'ED';")
	var spans := DutchPeriods.breaks("ED")
	assert_eq(spans.size(), 2, "a malformed period cell was not skipped")
	current.close()


func test_the_dutch_europe_helpers_cover_the_edges() -> void:
	var table: Array = []
	for i in range(18):
		table.append("NED-T%d" % i)
	var low := DutchEurope.cup_slot(table, str(table[8]))
	assert_eq((low["field"] as Array).size(), 4,
		"a ninth-placed cup winner should still field four")
	assert_eq(str((low["field"] as Array)[0]), str(table[4]),
		"a low cup winner should leave the field at fifth")
	assert_true(DutchEurope.field_is_top(table, str(table[0])),
		"a champion cup winner should read top")
	assert_false(DutchEurope.field_is_top(table, str(table[6])),
		"a mid-table cup winner should not read top")
	assert_true(DutchEurope.field_is_top(table, ""), "no cup winner should keep the field top")
	assert_eq(DutchEurope.ordinal(5), "5TH", "the fifth ordinal is wrong")
	assert_eq(DutchEurope.ordinal(12), "12TH", "the twelfth ordinal is wrong")


func test_the_nacompetitie_readings_refuse_and_order() -> void:
	var ed := LeagueRules.template("ED")
	assert_true(DutchNacompetitie.build(null, "ED", ed).is_empty(),
		"a missing season played a nacompetitie")
	assert_false(DutchNacompetitie.runs(null, "ED"), "a missing season ran the nacompetitie")
	assert_true(SeasonSettle._dutch_europe_playoff(null).is_empty(),
		"a null season settled a European play-off")
	var current := _fresh()
	assert_true(DutchNacompetitie.build(current, "ER", ed).is_empty(),
		"the Eredivisie read as the nacompetitie")
	var er_table: Array = current.record.standings.table("ER")
	var ed_table: Array = current.record.standings.table("ED")
	var er_seed := {"club_id": str((er_table[15] as Dictionary)["club_id"]),
		"name": str((er_table[15] as Dictionary)["club_name"]),
		"position": 16, "points": 0, "tier": "ER"}
	var ed_seed := {"club_id": str((ed_table[2] as Dictionary)["club_id"]),
		"name": str((ed_table[2] as Dictionary)["club_name"]),
		"position": 3, "points": 0, "tier": "ED"}
	var tie := DutchNacompetitie._cross_tie(current, "TEST", ed_seed, er_seed)
	assert_true(tie.has("winner_club_id"), "the cross-tier tie settled nothing")
	var fallback := DutchNacompetitie._side([ed_seed],
		{"winner_club_id": "NED-MISSING", "winner_tier": "ED"})
	assert_eq(str(fallback["club_id"]), "NED-MISSING", "the missing seed lost its winner")
	var missing := LeagueTie.seed_by_club_id([], "NED-NONE", {"tier": "ED"})
	assert_eq(str(missing["club_id"]), "NED-NONE", "the missing seed lost its id")
	current.close()


func test_the_dutch_cup_pool_rows_and_access_picks() -> void:
	var current := _fresh()
	var index := current.save.season_index()
	var rows := LeagueCupPoolRows.for_country("Netherlands", index, {"KNVB": ""}, {})
	assert_true(rows is Array, "the Dutch cup pool rows were not built")
	var places: Array = []
	for i in range(18):
		places.append("NED-T%d" % i)
	var playoff := LeagueEuropePicks.draw("NED", "Q2MP", "base", "playoff", places, {},
		"ER", "UECL", {"_europe_playoff_winner": str(places[7])})
	assert_eq(str(playoff.get("kind", "")), "playoff", "the play-off slot did not draw")
	var cup := LeagueEuropePicks.draw("NED", "LP", "base", "cup", places, {}, "ER", "UEL",
		{"KNVB": str(places[1])})
	assert_eq(str(cup.get("kind", "")), "cup", "the Dutch cup slot did not draw")
	assert_eq(str(cup.get("club", "")), str(places[4]),
		"a UCL cup winner did not hand the UEL slot to the fifth")
	current.close()
