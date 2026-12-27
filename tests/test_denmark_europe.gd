extends GdToolsTest


const SEED := 1916
const PLACES := ["P1", "P2", "P3", "P4", "P5", "P6",
	"P7", "P8", "P9", "P10", "P11", "P12"]

var season = null


func before_all() -> void:
	PLDatabase.cache_dir = TestScratch.dir("cache_test_denmark_europe")
	TestScratch.save_dir = TestScratch.dir("saves_test_denmark_europe")
	season = TestDenmarkMint.create("Danish Europe", SEED, ["DSL"], true, ["Denmark"], true)
	assert_not_null(season, "the Danish European season was not created")
	TestSeasonMint.mark_finished(season)


func after_all() -> void:
	if season != null:
		season.close()
		season = null
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()


func _rank16_bound() -> Dictionary:
	return {
		"UCL": {"DEN": {"Q2CH|place": {"round": "Q2CH", "slots": 1, "source": "base",
			"slot_kind": "place"}}},
		"UEL": {"DEN": {"Q2|cup": {"round": "Q2", "slots": 1, "source": "base",
			"slot_kind": "cup"}}},
		"UECL": {"DEN": {
			"Q2MP|place": {"round": "Q2MP", "slots": 1, "source": "base",
				"slot_kind": "place"},
			"Q2MP|playoff": {"round": "Q2MP", "slots": 1, "source": "base",
				"slot_kind": "playoff"},
		}},
	}


func _pair_for(cup_winner: String) -> Dictionary:
	var marked := DanishEuropePlayoff.taken(PLACES, cup_winner, _rank16_bound())
	return DanishEuropePlayoff.pairing(PLACES, marked)


func test_denmark_reads_the_superliga_and_dbu_pokalen() -> void:
	assert_eq(str(LeagueEuropePicks.ASSOCIATION_LEAGUE.get("DEN", "")), "DSL",
		"the picks do not read the Superliga")
	assert_eq(str(LeagueEuropeEntries.ASSOCIATION_LEAGUE.get("DEN", "")), "DSL",
		"the entries do not read the Superliga")
	assert_eq(LeagueEuropePicks.cup_of("DEN", "UEL", "Q2"), "DBP",
		"Denmark does not read the DBU Pokalen")
	assert_true(EuropePlayoffs.has("DEN"), "Denmark runs no European play-off")
	assert_false(EuropePlayoffs.has("SWE"), "Sweden grew a European play-off")
	var places := PLACES
	var cup := LeagueEuropePicks.draw("DEN", "Q2", "base", "cup", places, {}, "DSL", "UEL",
		{"DBP": "P9"})
	assert_eq(str(cup.get("club", "")), "P9", "the cup winner lost the UEL slot")
	assert_eq(str(cup.get("source", "")), "DBU POKALEN WINNER", "the cup is not named")
	var held := LeagueEuropePicks.draw("DEN", "Q2", "base", "cup", places, {"P1": true},
		"DSL", "UEL", {"DBP": "P1"})
	assert_eq(str(held.get("club", "")), "P2", "a qualified cup winner did not cascade")
	var pick := LeagueEuropePicks.draw("DEN", "Q2MP", "base", "playoff", places, {}, "DSL",
		"UECL", {"_europe_playoff_winner_den": "P8", "_europe_playoff_winner": "P9"})
	assert_eq(str(pick.get("club", "")), "P8", "the Danish slot did not read its own winner")
	assert_eq(str(pick.get("kind", "")), "playoff", "the Danish slot is not a play-off slot")
	assert_eq(str(pick.get("source", "")), "ECL PLAY-OFF WINNER", "the source is not named")


func test_every_cup_winner_finish_reads_the_agreed_pairing() -> void:
	var cases := [
		["P1", "P4", "P7"], ["P2", "P4", "P7"], ["P3", "P4", "P7"],
		["P4", "P3", "P7"], ["P5", "P3", "P7"], ["P6", "P3", "P7"],
		["P7", "P3", "P8"], ["P8", "P3", "P7"], ["P12", "P3", "P7"],
		["AL2-CLUB", "P3", "P7"], ["", "P4", "P7"],
	]
	for case in cases:
		var winner := str(case[0])
		var pair := _pair_for(winner)
		var label := "cup winner %s" % winner
		assert_eq(str(pair.get("host", "")), str(case[1]), "%s: wrong host" % label)
		assert_eq(str(pair.get("guest", "")), str(case[2]), "%s: wrong guest" % label)
		assert_false(bool(pair.get("walkover", true)), "%s: false walkover" % label)
		if winner != "":
			assert_ne(str(pair.get("host", "")), winner, "%s: double-entered at host" % label)
			assert_ne(str(pair.get("guest", "")), winner, "%s: double-entered as guest" % label)


func test_the_walkover_guest_fills_a_full_top_six_taken_set() -> void:
	var six := {"P1": true, "P2": true, "P3": true, "P4": true, "P5": true, "P6": true}
	var pair := DanishEuropePlayoff.pairing(PLACES, six)
	assert_eq(str(pair.get("host", "")), "", "a free top-six host was found")
	assert_eq(str(pair.get("guest", "")), "P7", "7th is not the walkover guest")
	assert_true(bool(pair.get("walkover", false)), "a full top-six taken set is not a walkover")
	var seven := six.duplicate()
	seven["P7"] = true
	var shifted := DanishEuropePlayoff.pairing(PLACES, seven)
	assert_eq(str(shifted.get("guest", "")), "P8",
		"the walkover guest did not shift to 8th when 7th was taken")
	assert_eq(DanishEuropePlayoff.pairing(PLACES, {}).get("host", ""), "P1",
		"a free field did not start at 1st")


func test_the_finished_season_settles_the_agreed_bracket() -> void:
	season.save.put_meta("uefa", "on")
	var table: Array = season.record.standings.table("DSL")
	assert_eq(table.size(), 12, "the Superliga table is not twelve clubs")
	var bracket := DanishEuropePlayoff.build(season, "")
	assert_false(bool(bracket.get("skipped", true)), "the play-off did not play with UEFA on")
	var field: Array = bracket["field"]
	assert_eq(field.size(), 2, "the play-off field is not two clubs")
	assert_eq(int(field[0]["position"]), 4, "the host is not the highest free top-six club")
	assert_eq(int(field[1]["position"]), 7, "the guest is not 7th")
	assert_eq(str(field[0]["club_id"]), str(table[3]["club_id"]), "4th is not the host")
	assert_eq(str(field[1]["club_id"]), str(table[6]["club_id"]), "7th is not the guest")
	var tie: Dictionary = (bracket["rounds"][0]["ties"] as Array)[0]
	assert_eq((tie["legs"] as Array).size(), 1, "the play-off is not one leg")
	assert_eq(str(tie["legs"][0]["home"]), str(table[3]["club_id"]),
		"the host did not host the single leg")
	assert_eq(tie.get("winner_club_id"), bracket.get("winner_club_id"),
		"the tie winner is not the bracket winner")
	var again := DanishEuropePlayoff.build(season, "")
	assert_eq(str(again["winner_club_id"]), str(bracket["winner_club_id"]),
		"the play-off is not deterministic")
	assert_eq(GeometryEuropeScopes.danish_faults({DanishEuropePlayoff.KEY: bracket}, ""), [],
		"the played bracket breaches C-GEOM-08")
	var payload := TestDenmarkMint.settle_payload(season)
	var settled: Variant = payload.get(DanishEuropePlayoff.KEY, {})
	assert_true(settled is Dictionary and not (settled as Dictionary).is_empty(),
		"the season did not settle the Danish play-off")
	assert_eq(str(EuropePlayoffs.winners(payload).get("_europe_playoff_winner_den", "")),
		str(bracket["winner_club_id"]), "the winner is not keyed for the entries")
	assert_eq(str(EuropePlayoffs.for_league(payload, "DSL").get("name", "")),
		"CONFERENCE LEAGUE PLAY-OFF", "the Superliga podium misses its play-off")


func test_the_checker_names_a_broken_danish_bracket() -> void:
	season.save.put_meta("uefa", "on")
	var bracket := DanishEuropePlayoff.build(season, "")
	var field: Array = bracket["field"]
	var winner := str(bracket["winner_club_id"])
	var faults := GeometryEuropeScopes.danish_faults({DanishEuropePlayoff.KEY: bracket},
		str(field[0]["club_id"]))
	assert_eq(faults.size(), 1, "a cup winner in the field was not named")
	var swapped: Dictionary = bracket.duplicate(true)
	var ties: Array = swapped["rounds"][0]["ties"]
	var legs: Array = ties[0]["legs"]
	legs[0]["home"] = str(field[1]["club_id"])
	faults = GeometryEuropeScopes.danish_faults({DanishEuropePlayoff.KEY: swapped}, "")
	assert_eq(faults.size(), 1, "a tie not hosted by the host club was not named")
	var no_ties: Dictionary = bracket.duplicate(true)
	no_ties["rounds"] = []
	assert_eq(GeometryEuropeScopes.danish_faults({DanishEuropePlayoff.KEY: no_ties}, "").size(),
		1, "a bracket with no tie was not named")
	assert_eq(GeometryEuropeScopes.danish_faults({}, ""), [], "an empty payload breached")


func test_the_play_off_skips_with_uefa_off_or_no_slot() -> void:
	season.save.put_meta("uefa", "off")
	assert_true(DanishEuropePlayoff.taken_for(season, PLACES, "").is_empty(),
		"UEFA OFF still took places")
	var off := DanishEuropePlayoff.build(season, "")
	assert_true(bool(off.get("skipped", false)), "the ties were played with UEFA off")
	assert_eq(str(off.get("reason", "")), "UEFA OFF", "the skip carries no reason")
	season.save.put_meta("uefa", "on")
	var effective = season.save.season_index() + 1
	PLDatabase.execute("DELETE FROM uefa_access_binding WHERE effective_season = ?;", [effective])
	PLDatabase.execute(
		"INSERT INTO uefa_access_binding (effective_season, competition_id, association, "
		+ "round_id, slots, source, slot_kind) VALUES (?, 'UECL', 'DEN', 'Q2MP', 1, "
		+ "'base:place', 'place');", [effective])
	var ranked := DanishEuropePlayoff.build(season, "")
	assert_eq(str(ranked.get("reason", "")), "NO CONTINENTAL SLOT AT THIS RANK",
		"the off-rank skip is not named")
	PLDatabase.execute("DELETE FROM uefa_access_binding WHERE effective_season = ?;", [effective])
	assert_true(DanishEuropePlayoff.settle(null).is_empty(), "a null season settled")


func test_pairing_edges_and_taken_guards() -> void:
	assert_false(DanishEuropePlayoff.runs(null), "a null season ran")
	assert_true(DanishEuropePlayoff.build(null, "").is_empty(), "a null season built")
	assert_true(DanishEuropePlayoff.taken_for(null, PLACES, "").is_empty(), "null took places")
	assert_eq(DanishEuropePlayoff.taken(PLACES, "", {"UCL": "bad", "UEL": {"DEN": "bad"}}),
		{}, "a malformed binding took places")
	assert_true(DanishEuropePlayoff.pairing(["P1"], {}).is_empty(), "a short table paired")
	var all := {}
	for club in PLACES:
		all[str(club)] = true
	assert_true(DanishEuropePlayoff.pairing(PLACES, all).is_empty(), "an all-taken field paired")
	var saved: Array = season.save.actives.duplicate()
	season.save.actives.erase("DSL")
	assert_false(DanishEuropePlayoff.runs(season), "a non-Danish save ran the play-off")
	assert_true(DanishEuropePlayoff.build(season, "").is_empty(), "a non-Danish save built")
	season.save.actives = saved
	var table: Array = season.record.standings.table("DSL")
	var guest := str(table[6]["club_id"])
	var seeds := DanishEuropePlayoff._seeds(table, ["", str(table[0]["club_id"])])
	assert_eq(seeds.size(), 1, "the empty seed was not skipped")
	var walkover := DanishEuropePlayoff._walkover(table, guest)
	assert_true(bool(walkover.get("walkover", false)), "the walkover shell is not marked")
	assert_eq(str(walkover.get("winner_club_id", "")), guest, "the walkover winner is wrong")
	assert_eq(GeometryEuropeScopes.danish_faults({DanishEuropePlayoff.KEY: walkover}, ""), [],
		"a clean walkover breached C-GEOM-08")
	var skipped := DanishEuropePlayoff._skipped(table, str(table[3]["club_id"]), guest, "UEFA OFF")
	assert_eq(GeometryEuropeScopes.danish_faults({DanishEuropePlayoff.KEY: skipped}, ""), [],
		"a clean skipped band breached C-GEOM-08")
	var empty_field := walkover.duplicate(true)
	empty_field["field"] = []
	assert_eq(GeometryEuropeScopes.danish_faults({DanishEuropePlayoff.KEY: empty_field}, "").size(),
		1, "a walkover with no guest was not named")
	var wrong_win := walkover.duplicate(true)
	wrong_win["winner_club_id"] = "WRONG"
	assert_eq(GeometryEuropeScopes.danish_faults({DanishEuropePlayoff.KEY: wrong_win}, "").size(),
		1, "a walkover winner that is not its guest was not named")
	var bracket := DanishEuropePlayoff.build(season, "")
	var bad_field: Dictionary = bracket.duplicate(true)
	var field: Array = bad_field["field"]
	field[0]["position"] = 7
	field[1]["position"] = 3
	assert_eq(GeometryEuropeScopes.danish_faults({DanishEuropePlayoff.KEY: bad_field}, "").size(),
		1, "a play-off field outside its bands was not named")


func test_season_two_danish_entrants_come_from_live_results() -> void:
	season.save.put_meta("uefa", "on")
	SeasonArchive.write(season, 0)
	var table: Array = season.record.standings.table("DSL")
	var cup := str(table[8]["club_id"])
	var playoff := str(table[9]["club_id"])
	var first := str(table[0]["club_id"])
	var second := str(table[1]["club_id"])
	var out := LeagueEuropeEntries.regenerate(season, 0,
		{"DBP": cup, "_europe_playoff_winner_den": playoff})
	assert_true(bool(out.get("ok", false)), "the Danish UEFA entries did not regenerate")
	var ucl := LeagueEuropeEntries.reading(season.save, "UCL")
	assert_true(ucl.has(first), "the Superliga champion is not in the Champions League")
	assert_eq(str((ucl[first] as Dictionary).get("round", "")), "Q2CH",
		"the champion entered the wrong Champions League round")
	assert_eq(str((ucl[first] as Dictionary).get("source", "")), "DSL 1ST",
		"the champion does not carry the league-place label")
	var uel := LeagueEuropeEntries.reading(season.save, "UEL")
	assert_true(uel.has(cup), "the DBU Pokalen winner is not in the Europa League")
	assert_eq(str((uel[cup] as Dictionary).get("source", "")), "DBU POKALEN WINNER",
		"the cup winner does not carry the cup label")
	var uecl := LeagueEuropeEntries.reading(season.save, "UECL")
	assert_true(uecl.has(second), "the Superliga runner-up is not in the Conference League")
	assert_eq(str((uecl[second] as Dictionary).get("source", "")), "DSL 2ND",
		"the runner-up does not carry the league-place label")
	assert_true(uecl.has(playoff), "the play-off winner is not in the Conference League")
	assert_eq(str((uecl[playoff] as Dictionary).get("kind", "")), "playoff",
		"the play-off winner is not a play-off entry")
	assert_eq(str((uecl[playoff] as Dictionary).get("source", "")), "ECL PLAY-OFF WINNER",
		"the play-off winner source is wrong")


func test_danish_jobs_and_youth_read_denmark() -> void:
	assert_eq(str(JobMint.COUNTRY_KEYS.get("DEN", "")), "Denmark",
		"the job mint has no Danish name pool")
	assert_eq(YouthIntake._nationality({"competition_id": "DSL", "country": "DEN"}), "Denmark",
		"a Danish academy intake is not Danish")


func test_the_swiss_picks_skip_vaduz_and_keep_lie_in_its_own_slot() -> void:
	assert_eq(str(LeagueEuropePicks.ASSOCIATION_LEAGUE.get("SUI", "")), "SSL",
		"the SUI picks do not read the Super League")
	assert_eq(str(LeagueEuropeEntries.ASSOCIATION_LEAGUE.get("SUI", "")), "SSL",
		"the SUI entries do not read the Super League")
	assert_eq(str((LeagueEuropePicks.CUP_BY_ASSOCIATION.get("SUI", {}) as Dictionary)
		.get("UEL", "")), "SC", "the SUI UEL slot is not the Swiss Cup")
	assert_eq(LeagueEuropePicks.cup_of("SUI", "UEL", "Q2"), "SC",
		"the SUI cup slot does not read the Swiss Cup")
	assert_eq(str(LeagueEuropePicks.CUP_NAMES.get("SC", "")), "SWISS CUP",
		"the Swiss Cup has no projection name")
	var vaduz := SwissCrossBorder.lie_club_id()
	var sui: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = 'SSL' AND country = 'SUI' AND stub = 0 "
			+ "ORDER BY id;"):
		sui.append(str(row["id"]))
	assert_eq(sui.size(), 12, "the seeded Super League lost its SUI clubs")
	var places: Array = [vaduz, str(sui[0]), str(sui[1]), str(sui[2])]
	var champion := LeagueEuropePicks.draw("SUI", "Q2CH", "base", "place", places, {},
		"SSL", "UCL")
	assert_eq(str(champion.get("club", "")), str(sui[0]), "the UCL pick selected a LIE club")
	assert_eq(str(champion.get("source", "")), "SSL 2ND",
		"the passed-down UCL place is not named SSL 2ND")
	var runner := LeagueEuropePicks.draw("SUI", "Q2MP", "base", "place", places,
		{str(sui[0]): true}, "SSL", "UECL")
	assert_eq(str(runner.get("club", "")), str(sui[1]), "the UECL pick selected a LIE club")
	assert_eq(str(runner.get("source", "")), "SSL 3RD",
		"the passed-down UECL place is not named SSL 3RD")
	var cup := LeagueEuropePicks.draw("SUI", "Q2", "base", "cup", places, {},
		"SSL", "UEL", {"SC": str(sui[1])})
	assert_eq(str(cup.get("club", "")), str(sui[1]), "the Swiss Cup winner lost the UEL slot")
	assert_eq(str(cup.get("source", "")), "SWISS CUP WINNER",
		"the Swiss Cup winner is not named")
	assert_eq(str(cup.get("kind", "")), "cup", "the Swiss Cup slot is not a cup slot")
	var fallback := LeagueEuropePicks.draw("SUI", "Q2", "base", "cup", places, {},
		"SSL", "UEL", {"SC": ""})
	assert_eq(str(fallback.get("club", "")), str(sui[0]),
		"the cup cascade fallback selected a LIE club")
	assert_eq(str(fallback.get("source", "")), "CASCADE FALLBACK · SSL 2ND",
		"the Swiss cup cascade fallback label drifted")
	assert_eq(str(fallback.get("kind", "")), "fallback",
		"the Swiss cup cascade is not a fallback")
	var all_taken := {str(sui[0]): true, str(sui[1]): true, str(sui[2]): true}
	var carried := LeagueEuropePicks.draw("SUI", "Q2MP", "base", "place", places,
		all_taken, "SSL", "UECL")
	assert_ne(str(carried.get("club", "")), vaduz,
		"a carried-over SUI place selected FC Vaduz")
	var lie := LeagueEuropePicks.draw("LIE", "Q2MP", "base", "cup", [], {},
		"LIE", "UECL", {})
	assert_eq(str(lie.get("club", "")), vaduz, "the LIE slot did not select FC Vaduz")
	assert_eq(str(lie.get("source", "")), "LIECHTENSTEIN CUP WINNER",
		"the LIE slot lost its source")
	assert_eq(str(lie.get("kind", "")), "cup", "the LIE slot is not a cup slot")
	assert_eq(LeagueEuropePicks.draw("LIE", "Q2MP", "base", "cup", [],
		{str(vaduz): true}, "LIE", "UECL"), {}, "a taken LIE slot fell back to another club")
	var count := PLDatabase.row("SELECT COUNT(*) AS n FROM club WHERE country = 'LIE';")
	assert_eq(int(count.get("n", 0)), 1, "the LIE slot minted a second LIE club")


func test_the_israel_picks_read_the_state_cup_and_no_playoff() -> void:
	assert_eq(str(LeagueEuropePicks.ASSOCIATION_LEAGUE.get("ISR", "")), "IPL",
		"the ISR picks do not read Ligat Ha'Al")
	assert_eq(str(LeagueEuropeEntries.ASSOCIATION_LEAGUE.get("ISR", "")), "IPL",
		"the ISR entries do not read Ligat Ha'Al")
	assert_eq(str((LeagueEuropePicks.CUP_BY_ASSOCIATION.get("ISR", {}) as Dictionary)
		.get("UEL", "")), "ISC", "the ISR UEL slot is not the Israel State Cup")
	assert_eq(LeagueEuropePicks.cup_of("ISR", "UEL", "Q2"), "ISC",
		"the ISR cup slot does not read the Israel State Cup")
	assert_eq(str(LeagueEuropePicks.CUP_NAMES.get("ISC", "")), "ISRAEL STATE CUP",
		"the Israel State Cup has no projection name")
	var ipl: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = 'IPL' AND stub = 0 ORDER BY id;"):
		ipl.append(str(row["id"]))
	assert_eq(ipl.size(), 14, "the seeded Ligat Ha'Al lost its IPL clubs")
	var places: Array = [str(ipl[0]), str(ipl[1]), str(ipl[2]), str(ipl[3])]
	var champion := LeagueEuropePicks.draw("ISR", "Q2CH", "base", "place", places, {},
		"IPL", "UCL")
	assert_eq(str(champion.get("club", "")), str(ipl[0]), "the UCL pick missed IPL 1st")
	assert_eq(str(champion.get("source", "")), "IPL 1ST", "the UCL pick lost IPL 1ST")
	assert_eq(str(champion.get("kind", "")), "place", "the UCL pick is not a place slot")
	var cup := LeagueEuropePicks.draw("ISR", "Q2", "base", "cup", places, {},
		"IPL", "UEL", {"ISC": str(ipl[3])})
	assert_eq(str(cup.get("club", "")), str(ipl[3]), "the State Cup winner lost the UEL slot")
	assert_eq(str(cup.get("source", "")), "ISRAEL STATE CUP WINNER",
		"the State Cup winner is not named")
	assert_eq(str(cup.get("kind", "")), "cup", "the State Cup slot is not a cup slot")
	var fallback := LeagueEuropePicks.draw("ISR", "Q2", "base", "cup", places,
		{str(ipl[0]): true}, "IPL", "UEL", {"ISC": str(ipl[0])})
	assert_eq(str(fallback.get("club", "")), str(ipl[1]),
		"a cup winner already placed did not pass the place down")
	assert_eq(str(fallback.get("source", "")), "CASCADE FALLBACK · IPL 2ND",
		"the Israeli cup cascade label drifted")
	assert_eq(str(fallback.get("kind", "")), "fallback", "the Israeli cascade is not a fallback")
	var qualified := {str(ipl[0]): true, str(ipl[3]): true}
	var first_uecl := LeagueEuropePicks.draw("ISR", "Q2MP", "base", "place", places, qualified,
		"IPL", "UECL")
	assert_eq(str(first_uecl.get("club", "")), str(ipl[1]), "the first UECL pick missed IPL 2nd")
	assert_eq(str(first_uecl.get("source", "")), "IPL 2ND",
		"the first UECL pick lost IPL 2ND")
	var second_taken := qualified.duplicate()
	second_taken[str(ipl[1])] = true
	var second_uecl := LeagueEuropePicks.draw("ISR", "Q2MP", "base", "place", places,
		second_taken, "IPL", "UECL")
	assert_eq(str(second_uecl.get("club", "")), str(ipl[2]), "the second UECL pick missed IPL 3rd")
	assert_eq(str(second_uecl.get("source", "")), "IPL 3RD",
		"the second UECL pick lost IPL 3RD")
	var playoff := LeagueEuropePicks.draw("ISR", "Q2MP", "base", "playoff", places, {},
		"IPL", "UECL")
	assert_ne(str(playoff.get("kind", "")), "playoff",
		"Israel filled a play-off slot it does not run")
	var carried := LeagueEuropePicks.draw("ISR", "Q2MP", "base", "place", [], {},
		"IPL", "UECL")
	assert_eq(str(carried.get("source", "")), "CARRIED OVER",
		"an inactive IPL did not carry Israel's places over")
