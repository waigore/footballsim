extends GdToolsTest


const SEED := 1897
const CASES := [
	["P1", "P4", "P5", "P7"], ["P2", "P4", "P5", "P7"], ["P3", "P4", "P5", "P7"],
	["P4", "P5", "P6", "P7"], ["P5", "P4", "P6", "P7"], ["P6", "P4", "P5", "P7"],
	["P7", "P4", "P5", "P8"], ["P8", "P4", "P5", "P7"], ["P12", "P4", "P5", "P7"],
	["AL2-CLUB", "P4", "P5", "P7"], ["", "P4", "P5", "P7"],
]

var season = null


func before_all() -> void:
	season = LeagueSeasonCore.create("Austrian Play-off", "generated", "fixture_days", SEED,
		["ABL"], false, [], true)
	assert_not_null(season, "the Austrian season was not created")
	TestSeasonMint.mark_finished(season)


func after_all() -> void:
	if season != null:
		season.close()
		season = null


func _places() -> Array:
	var out: Array = []
	for i in range(12):
		out.append("P%d" % (i + 1))
	return out


func test_austria_reads_the_bundesliga_and_the_ofb_cup() -> void:
	assert_eq(str(LeagueEuropePicks.ASSOCIATION_LEAGUE.get("AUT", "")), "ABL",
		"the picks do not read the Bundesliga")
	assert_eq(str(LeagueEuropeEntries.ASSOCIATION_LEAGUE.get("AUT", "")), "ABL",
		"the entries do not read the Bundesliga")
	assert_eq(LeagueEuropePicks.cup_of("AUT", "UEL", "Q3MP"), "OFC",
		"Austria does not read the ÖFB-Cup")
	assert_true(EuropePlayoffs.has("AUT"), "Austria runs no European play-off")
	assert_true(EuropePlayoffs.has("NED"), "the Netherlands lost its European play-off")
	assert_false(EuropePlayoffs.has("GRE"), "Greece grew a European play-off")


func test_every_cup_winner_finish_reads_the_agreed_field() -> void:
	for case in CASES:
		var slot := AustrianEuropePlayoff.field(_places(), str(case[0]))
		var label := "cup winner %s" % str(case[0])
		assert_eq(str(slot.get("bye", "")), str(case[1]), "%s: wrong final bye" % label)
		assert_eq(str(slot.get("semi_away", "")), str(case[2]),
			"%s: wrong Championship Group semi-finalist" % label)
		assert_eq(str(slot.get("semi_host", "")), str(case[3]),
			"%s: wrong Qualification Group host" % label)
	assert_true(AustrianEuropePlayoff.field(["P1", "P2"], "").is_empty(),
		"a short table built a play-off field")


func test_the_play_off_slot_reads_the_austrian_winner_only() -> void:
	var places := _places()
	var cups := {"_europe_playoff_winner": "P9", "_europe_playoff_winner_aut": "P5"}
	var pick := LeagueEuropePicks.draw("AUT", "Q2MP", "base", "playoff", places, {}, "ABL",
		"UECL", cups)
	assert_eq(str(pick.get("club", "")), "P5", "the Austrian slot did not take its winner")
	assert_eq(str(pick.get("kind", "")), "playoff", "the Austrian slot is not a play-off slot")
	assert_eq(str(pick.get("source", "")), "ECL PLAY-OFF WINNER", "the source is not named")
	var dutch := LeagueEuropePicks.draw("NED", "Q2MP", "base", "playoff", places, {}, "ER",
		"UECL", cups)
	assert_eq(str(dutch.get("club", "")), "P9", "the Dutch slot read the Austrian winner")
	var taken := LeagueEuropePicks.draw("AUT", "Q2MP", "base", "playoff", places,
		{"P1": true, "P5": true}, "ABL", "UECL", cups)
	assert_eq(str(taken.get("club", "")), "P2", "a qualified winner did not pass the slot down")
	var greek := LeagueEuropePicks.draw("GRE", "Q2MP", "base", "playoff", places, {}, "GSL",
		"UECL", cups)
	assert_eq(str(greek.get("kind", "")), "place", "Greece read a play-off winner")


func test_the_cup_slot_names_the_ofb_cup_or_cascades() -> void:
	var places := _places()
	var cup := LeagueEuropePicks.draw("AUT", "Q3MP", "base", "cup", places, {}, "ABL", "UEL",
		{"OFC": "P9"})
	assert_eq(str(cup.get("club", "")), "P9", "the cup winner lost the UEL slot")
	assert_eq(str(cup.get("source", "")), "ÖFB-CUP WINNER", "the cup is not named")
	var held := LeagueEuropePicks.draw("AUT", "Q3MP", "base", "cup", places,
		{"P1": true, "P2": true}, "ABL", "UEL", {"OFC": "P1"})
	assert_eq(str(held.get("club", "")), "P3", "a qualified cup winner did not cascade to 3rd")


func test_winners_map_each_association_to_its_own_key() -> void:
	var settled := {"europe_playoff": {"winner_club_id": "NED-1"},
		"europe_playoff_aut": {"winner_club_id": "AUT-1"}}
	var won := EuropePlayoffs.winners(settled)
	assert_eq(str(won.get("_europe_playoff_winner", "")), "NED-1", "the Dutch winner moved")
	assert_eq(str(won.get("_europe_playoff_winner_aut", "")), "AUT-1",
		"the Austrian winner is not keyed")
	var cups := {}
	EuropePlayoffs.focus(cups, "AUT-9", "AUT")
	assert_eq(str(cups.get("_europe_playoff_winner_aut", "")), "AUT-9",
		"the what-if did not seat the Austrian focus club")
	assert_eq(str(cups.get("_europe_playoff_winner", "x")), "", "the what-if leaked to Dutch")


func test_each_league_finds_its_own_play_off() -> void:
	var settled := {"europe_playoff": {"competition": "ER", "name": "EUROPEAN PLAY-OFF"},
		"europe_playoff_aut": {"competition": "ABL", "name": "CONFERENCE LEAGUE PLAY-OFF"}}
	assert_eq(str(EuropePlayoffs.for_league(settled, "ABL").get("name", "")),
		"CONFERENCE LEAGUE PLAY-OFF", "the Bundesliga podium misses its play-off")
	assert_eq(str(EuropePlayoffs.for_league(settled, "ER").get("name", "")),
		"EUROPEAN PLAY-OFF", "the Eredivisie podium lost its play-off")
	assert_true(EuropePlayoffs.for_league(settled, "PL").is_empty(), "the PL got a play-off")


func test_a_finished_bundesliga_plays_the_agreed_bracket() -> void:
	season.save.put_meta("uefa", "on")
	var table: Array = season.record.standings.table("ABL")
	assert_eq(table.size(), 12, "the Bundesliga table is not twelve clubs")
	var bracket := AustrianEuropePlayoff.build(season, "")
	assert_false(bool(bracket.get("skipped", true)), "the play-off did not play with UEFA on")
	var field: Array = bracket["field"]
	assert_eq(str(field[0]["club_id"]), str(table[3]["club_id"]), "4th is not the bye club")
	assert_eq(str(field[1]["club_id"]), str(table[4]["club_id"]), "5th is not the semi-finalist")
	assert_eq(str(field[2]["club_id"]), str(table[6]["club_id"]), "7th is not the host")
	var semi: Dictionary = (bracket["rounds"][0]["ties"] as Array)[0]
	var final: Dictionary = (bracket["rounds"][1]["ties"] as Array)[0]
	assert_eq((semi["legs"] as Array).size(), 1, "the semi-final is not one leg")
	assert_eq(str(semi["legs"][0]["home"]), str(table[6]["club_id"]),
		"the Qualification Group club did not host the semi-final")
	assert_eq((final["legs"] as Array).size(), 2, "the final is not two legs")
	assert_eq(str(final["legs"][0]["home"]), str(table[3]["club_id"]),
		"the bye club did not host the first leg")
	assert_eq(str(final["legs"][1]["home"]), str(semi["winner_club_id"]),
		"the semi-final winner did not host the second leg")
	assert_true([str(table[3]["club_id"]), str(semi["winner_club_id"])].has(
		str(bracket["winner_club_id"])), "the winner did not reach the final")
	var again := AustrianEuropePlayoff.build(season, "")
	assert_eq(str(again["winner_club_id"]), str(bracket["winner_club_id"]),
		"the play-off is not deterministic")
	assert_eq(GeometryEuropeScopes.austrian_faults({"europe_playoff_aut": bracket}, ""), [],
		"the played bracket breaches C-GEOM-08")


func test_the_checker_names_a_broken_bracket() -> void:
	season.save.put_meta("uefa", "on")
	var bracket := AustrianEuropePlayoff.build(season, "")
	var winner := str(bracket["field"][0]["club_id"])
	var faults := GeometryEuropeScopes.austrian_faults({"europe_playoff_aut": bracket}, winner)
	assert_eq(faults.size(), 1, "a cup winner in the field was not named")
	var broken: Dictionary = bracket.duplicate(true)
	var legs: Array = broken["rounds"][1]["ties"][0]["legs"]
	legs.reverse()
	assert_eq(GeometryEuropeScopes.austrian_faults({"europe_playoff_aut": broken}, "").size(), 1,
		"a final opened at the semi-final winner was not named")
	broken["rounds"] = []
	assert_eq(GeometryEuropeScopes.austrian_faults({"europe_playoff_aut": broken}, "").size(), 1,
		"a bracket with no rounds was not named")
	assert_eq(GeometryEuropeScopes.austrian_faults({}, ""), [], "an empty payload breached")


func test_the_band_skips_with_uefa_off_or_no_slot() -> void:
	season.save.put_meta("uefa", "off")
	var off := AustrianEuropePlayoff.build(season, "")
	assert_true(bool(off.get("skipped", false)), "the ties were played with UEFA off")
	assert_eq(str(off.get("reason", "")), "UEFA OFF", "the skip carries no reason")
	assert_eq((off["field"] as Array).size(), 3, "the skipped band lost its field")
	season.save.put_meta("uefa", "on")
	var effective = season.save.season_index() + 1
	PLDatabase.execute("DELETE FROM uefa_access_binding WHERE effective_season = ?;", [effective])
	PLDatabase.execute(
		"INSERT INTO uefa_access_binding (effective_season, competition_id, association, "
		+ "round_id, slots, source, slot_kind) VALUES (?, 'UECL', 'AUT', 'Q2MP', 1, "
		+ "'base:place', 'place');", [effective])
	var ranked := AustrianEuropePlayoff.build(season, "")
	assert_eq(str(ranked.get("reason", "")), "NO CONTINENTAL SLOT AT THIS RANK",
		"the off-rank skip is not named")
	PLDatabase.execute("DELETE FROM uefa_access_binding WHERE effective_season = ?;", [effective])
	assert_true(AustrianEuropePlayoff.settle(null).is_empty(), "a null season settled")


func test_the_season_settles_the_austrian_bracket() -> void:
	season.save.put_meta("uefa", "on")
	assert_eq(int(season.save.rules_for("ABL").get("europe_playoff_places", 0)), 4,
		"the Bundesliga paints no play-off band")
	var payload := SeasonSettle.build(season)
	var bracket: Variant = payload.get(AustrianEuropePlayoff.KEY, {})
	assert_true(bracket is Dictionary and not (bracket as Dictionary).is_empty(),
		"the season did not settle the Austrian play-off")
	assert_false(payload.has("europe_playoff"), "a Dutch play-off settled in Austria")
