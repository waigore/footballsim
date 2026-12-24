extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_denmark_ux")
var CACHE_DIR := TestScratch.dir("cache_test_denmark_ux")
const SEED := 1920

var season: LeagueSeasonCore = null


class StubScreen extends Node:
	var state := LeagueUiState.new()
	var season: LeagueSeasonCore = null
	var mode := "rules"
	var touch := false
	var save = null

	func refresh() -> void:
		pass


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	season = LeagueSeasonCore.create("Denmark UX", "generated", "fixture_days", SEED,
		["DSL", "DSL2"], true, ["Denmark"], true)
	assert_not_null(season, "the Danish UX season was not created")
	TestSeasonMint.mark_finished(season)
	LeagueSave.current = season.save


func after_all() -> void:
	if season != null:
		season.close()
		season = null
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()


func _row(rows: Array, position: int) -> Dictionary:
	for raw in rows:
		var row: Dictionary = raw
		if int(row.get("position", 0)) == position:
			return row
	return {}


func test_danish_competition_labels_ship() -> void:
	var short := {"DSL": "3F SUPERLIGA", "DSL2": "BETINIA LIGA", "DBP": "DBU POKALEN"}
	for cid in short.keys():
		assert_eq(str(WikiCompetitions.SHORT.get(cid, "")), str(short[cid]),
			"%s has no encyclopedia short label" % cid)
	var narrow := {"DSL": "DEN", "DSL2": "DEN2", "DBP": "DBP"}
	for cid in narrow.keys():
		assert_eq(str(LeagueChromePicker.NARROW_LABELS.get(cid, "")), str(narrow[cid]),
			"%s has no narrow picker label" % cid)


func test_the_danish_table_bands_and_legend_read_the_playoff() -> void:
	var dsl := season.save.rules_for("DSL")
	assert_eq(LeagueTableChrome.bands_for(dsl, "DSL"),
		["ucl", "uecl", "europe_playoff", "relegation"], "the Superliga legend is wrong")
	assert_eq(LeagueTableChrome.labels_for(LeagueTableChrome.bands_for(dsl, "DSL"), true),
		["UCL", "UECL", "ECL PLAY-OFF", "REL"], "the Superliga phone legend is wrong")
	var dsl2 := season.save.rules_for("DSL2")
	assert_eq(LeagueTableChrome.bands_for(dsl2, "DSL2"), ["promotion", "relegation"],
		"the Betinia Liga legend is wrong")
	assert_eq(LeagueTableChrome.labels_for(LeagueTableChrome.bands_for(dsl2, "DSL2"), true),
		["UP", "REL"], "the Betinia Liga phone legend is wrong")
	var zone := func(position: int) -> String:
		return LeagueTableChrome.zone_for(
			{"competition_id": "DSL", "position": position, "club_id": "X"}, dsl)
	assert_eq(zone.call(1), "ucl", "1st is not in the Champions League band")
	assert_eq(zone.call(2), "uecl", "2nd is not in the Conference League band")
	assert_eq(zone.call(3), "europe_playoff", "3rd is not the play-off host band")
	assert_eq(zone.call(4), "", "4th wears a European band")
	assert_eq(zone.call(5), "", "5th wears a European band")
	assert_eq(zone.call(6), "", "6th wears a European band")
	assert_eq(zone.call(7), "europe_playoff", "7th is not the play-off guest band")
	assert_eq(zone.call(8), "", "8th wears a European band")
	assert_eq(zone.call(11), "relegation", "11th is not relegated")
	assert_eq(zone.call(12), "relegation", "12th is not relegated")
	var zone2 := func(position: int) -> String:
		return LeagueTableChrome.zone_for(
			{"competition_id": "DSL2", "position": position, "club_id": "X"}, dsl2)
	assert_eq(zone2.call(1), "promotion", "Betinia Liga 1st is not promoted")
	assert_eq(zone2.call(2), "promotion", "Betinia Liga 2nd is not promoted")
	assert_eq(zone2.call(3), "", "Betinia Liga 3rd wears a promotion band")
	assert_eq(zone2.call(11), "relegation", "Betinia Liga 11th is not in the closed floor")
	assert_eq(zone2.call(12), "relegation", "Betinia Liga 12th is not in the closed floor")


func test_the_table_bands_shift_with_the_danish_cup_winner() -> void:
	var table: Array = season.record.standings.table("DSL")
	assert_eq(DanishEuropePlayoff.band_positions(season), [3, 7],
		"the default bands are not 3rd and 7th")
	assert_eq(DanishEuropePlayoff.band_positions(season, str(table[0]["club_id"])), [4, 7],
		"a top-three cup winner did not move the host to 4th")
	assert_eq(DanishEuropePlayoff.band_positions(season, str(table[3]["club_id"])), [3, 7],
		"a fourth-placed cup winner moved the host")
	assert_eq(DanishEuropePlayoff.band_positions(season, str(table[6]["club_id"])), [3, 8],
		"a 7th-placed cup winner did not move the guest to 8th")
	var saved := str(season.save.meta.get("cups", ""))
	season.save.put_meta("cups", "off")
	assert_eq(DanishEuropePlayoff.band_positions(season), [4, 7],
		"the cup-off bands did not move the host to 4th")
	season.save.put_meta("cups", saved)
	PLDatabase.execute(
		"INSERT OR REPLACE INTO cup_tie (competition_id, round_id, tie_index, home_club_id, "
		+ "away_club_id, winner_club_id, home_goals, away_goals, pens_home, pens_away, "
		+ "extra_time, season_index) VALUES ('DBP', 'F', 0, ?, ?, ?, 1, 0, -1, -1, 0, 0);",
		[str(table[6]["club_id"]), str(table[8]["club_id"]), str(table[6]["club_id"])])
	assert_eq(DanishEuropePlayoff.band_positions(season), [3, 8],
		"the live 7th-placed cup winner did not move the guest band")
	PLDatabase.execute(
		"DELETE FROM cup_tie WHERE competition_id = 'DBP' AND round_id = 'F';")


func test_the_danish_split_divider_names_each_band() -> void:
	var rows: Array = []
	for i in range(12):
		rows.append({"club_id": "D%d" % i, "position": i + 1, "club_name": "D%d" % i})
	var dsl := {"rules": LeagueRulesStore.normalize({"competition_id": "DSL"}), "league_tab": "DSL"}
	var marks := LeagueTableView._split_dividers(dsl, LeagueTableSort.new(), rows)
	assert_eq(marks.size(), 1, "the Superliga table lost its divider")
	assert_eq(int((marks[0] as Dictionary).get("after", -1)), 6, "the divider is not after six")
	assert_eq(str((marks[0] as Dictionary).get("label", "")),
		"CHAMPIONSHIP / QUALIFICATION SPLIT AFTER MD 22", "the Superliga divider label moved")
	var dsl2 := {"rules": LeagueRulesStore.normalize({"competition_id": "DSL2"}),
		"league_tab": "DSL2"}
	marks = LeagueTableView._split_dividers(dsl2, LeagueTableSort.new(), rows)
	assert_eq(str((marks[0] as Dictionary).get("label", "")),
		"PROMOTION / RELEGATION SPLIT AFTER MD 22", "the Betinia Liga divider label moved")
	season.save.put_meta("dsl_split_lock", "{\"settled\":true}")
	season.save.put_meta("dsl2_split_lock", "{\"settled\":true}")
	marks = LeagueTableView._split_dividers(dsl, LeagueTableSort.new(), rows)
	assert_true(bool((marks[0] as Dictionary).get("locked", false)),
		"the Superliga divider did not read its lock")
	assert_eq(str((marks[0] as Dictionary).get("label", "")),
		"CHAMPIONSHIP (1–6) / QUALIFICATION (7–12)", "the locked Superliga divider label moved")
	marks = LeagueTableView._split_dividers(dsl2, LeagueTableSort.new(), rows)
	assert_eq(str((marks[0] as Dictionary).get("label", "")),
		"PROMOTION (1–6) / RELEGATION (7–12)", "the locked Betinia Liga divider label moved")
	season.save.put_meta("dsl_split_lock", "{}")
	season.save.put_meta("dsl2_split_lock", "{}")


func test_the_rules_projection_shows_the_danish_playoff_pair() -> void:
	var projected := CompetitionProjection.project(season, "DSL")
	assert_true(bool(projected.get("ok", false)), "the Superliga did not project")
	var rows: Array = projected.get("rows", [])
	assert_eq(rows.size(), 12, "the projection is not twelve clubs")
	var first := _row(rows, 1)
	var second := _row(rows, 2)
	var third := _row(rows, 3)
	var fourth := _row(rows, 4)
	var seventh := _row(rows, 7)
	assert_true(str(first.get("destination", "")).begins_with("UCL · Q2"),
		"the champion is not in the Champions League: %s" % str(first.get("destination", "")))
	assert_true(str(second.get("destination", "")).begins_with("UECL · Q2"),
		"2nd is not in the Conference League: %s" % str(second.get("destination", "")))
	assert_eq(str(third.get("destination", "")), "ECL PLAY-OFF (HOST)",
		"3rd is not projected as the play-off host")
	assert_eq(str(third.get("reason", "")), "HIGHEST FREE TOP-6",
		"the host reason is not the highest free top-six")
	assert_eq(str(fourth.get("destination", "")), "—",
		"4th carries a destination in the default shape")
	assert_eq(str(seventh.get("destination", "")), "ECL PLAY-OFF (GUEST)",
		"7th is not projected as the play-off guest")
	assert_eq(str(seventh.get("reason", "")), "QUALIFICATION WINNER",
		"the guest reason is not the qualification winner")
	var rows_by_id := {}
	for raw in rows:
		var row: Dictionary = raw
		rows_by_id[str(row["club_id"])] = str(row.get("destination", ""))
	var table: Array = season.record.standings.table("DSL")
	var top_id := str(table[0]["club_id"])
	var seventh_id := str(table[6]["club_id"])
	var cup_top := CompetitionProjection.project(season, "DSL",
		{"club_id": top_id, "rank": 1, "cups": {"DBP": "focus"}})
	assert_eq(str(_row(cup_top.get("rows", []), 4).get("destination", "")),
		"ECL PLAY-OFF (HOST)", "a 1st-placed cup winner did not move the host to 4th")
	assert_eq(rows_by_id.size(), 12, "the projection lost a club")
	var cup_seventh := CompetitionProjection.project(season, "DSL",
		{"club_id": seventh_id, "rank": 7, "cups": {"DBP": "focus"}})
	var seventh_row := _row(cup_seventh.get("rows", []), 7)
	assert_true(str(seventh_row.get("destination", "")).begins_with("UEL · Q2"),
		"the 7th-placed cup winner did not take the Europa League berth")
	assert_eq(str(_row(cup_seventh.get("rows", []), 8).get("destination", "")),
		"ECL PLAY-OFF (GUEST)", "a 7th-placed cup winner did not move the guest to 8th")
	var off := CompetitionProjection.project(season, "DSL",
		{"cups": {"DBP": "cascade"}})
	assert_eq(str(_row(off.get("rows", []), 4).get("destination", "")),
		"ECL PLAY-OFF (HOST)", "a cup off did not move the host to 4th")
	assert_true(str(_row(off.get("rows", []), 2).get("destination", "")).begins_with("UEL · Q2"),
		"a cup off did not hand the Europa League berth to 2nd")


func test_the_rules_sheet_offers_the_danish_playoff_and_cup_chips() -> void:
	var screen := StubScreen.new()
	screen.season = season
	screen.state.rules = {"target": "DSL", "club_id": "", "rank": 0, "cups": {}, "playoff": ""}
	var sheet := LeagueRulesSheet.new()
	var view := sheet.view(screen)
	var items: Array = sheet.layout(Vector2(1280, 760), view)
	var labels := {}
	for raw in items:
		var item: Dictionary = raw
		if str(item.get("kind", "")) == "chip":
			labels[str(item.get("id", ""))] = str(item.get("label", ""))
	assert_true(labels.has("rules:playoff"), "the Superliga lost its play-off chip")
	assert_true(str(labels.get("rules:playoff", "")).begins_with("ECL PLAY-OFF"),
		"the play-off chip carries another label")
	assert_true(str(view.get("described", {}).get("special", [])).find(
		"6/6 FULL-POINTS SPLIT AFTER M22") >= 0, "the rules block lost its split note")
	assert_true(str(view.get("described", {}).get("special", [])).find(
		"2 RELEGATED TO DSL2") >= 0, "the rules block lost its two-down note")
	assert_true(labels.has("rules:cup:DBP"), "the Superliga lost its DBU Pokalen chip")
	assert_true(str(labels.get("rules:cup:DBP", "")).find("DBU POKALEN") >= 0,
		"the DBU Pokalen chip carries another label")
	assert_true(LeagueRulesDoors.press(screen, "rules:playoff"),
		"the Danish play-off chip did not answer")
	assert_eq(str(screen.state.rules.get("playoff", "")), "focus",
		"the play-off chip did not set the focus mode")
	screen.free()


func test_the_danish_setup_and_windows_ship() -> void:
	var choices := LeagueFloors.floor_choices("Denmark")
	assert_eq(choices.size(), 3, "Denmark does not ship its two floors and OFF")
	assert_true(LeagueFloors.floor_label("Denmark", "DSL2").find("BETINIA LIGA") >= 0,
		"the Danish floor picker does not read the Betinia Liga")
	assert_true(LeagueFloors.cups_eligible("Denmark", {"Denmark": "DSL2"}),
		"the Danish floor cannot turn its cups on")
	assert_true(bool(MarketWindows.state("2026-07-01", "DEN").get("open", false)),
		"the Danish summer window does not open in July")
	assert_true(bool(MarketWindows.state("2027-01-05", "DEN").get("open", false)),
		"the Danish winter window does not open in January")
	assert_eq(LeagueTiers.chain("Denmark"), ["DSL", "DSL2"], "the Danish setup chain is wrong")
