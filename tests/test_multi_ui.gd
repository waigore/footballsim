extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_multi_ui")
var season: LeagueSeason = null

func before_all() -> void:
	PLDatabase.cache_dir = TestScratch.dir("cache_test_multi_ui")
	TestScratch.save_dir = SAVE_DIR
	TestScratch.clear(SAVE_DIR)
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	season = LeagueSeason.create("Shared World", "generated", "", 9101, ["PL", "LL"])

func after_all() -> void:
	if season != null:
		season.close()
		season = null
	TestScratch.clear(SAVE_DIR)
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()

func test_the_picker_filters_by_league_and_mixes_sides() -> void:
	var picker = load("res://scripts/ui/team_select.gd").new()
	picker.set_league("LL")
	assert_eq(picker.ids.size(), 20, "the La Liga filter is not one league")
	for id in picker.ids:
		assert_eq(str(PLRepositoryCatalogue.shared().club(str(id))["competition_id"]), "LL",
			"%s is not a La Liga club" % id)
	picker.set_league("")
	assert_eq(picker.ids.size(), 704, "the ALL filter is not every competition")
	picker.set_league("BL")
	assert_eq(picker.ids.size(), 18, "the Bundesliga filter is not one league")
	picker.set_league("BL2")
	assert_eq(picker.ids.size(), 18, "the 2. Bundesliga filter is not one league")
	for id in picker.ids:
		assert_eq(str(PLRepositoryCatalogue.shared().club(str(id))["competition_id"]), "BL2",
			"%s is not a 2. Bundesliga club" % id)
	picker.set_league("")
	picker.setup("ENG-ARS1", "ESP-BAR1")
	assert_eq(picker.home_id(), "ENG-ARS1", "the home pick was lost")
	assert_eq(picker.away_id(), "ESP-BAR1", "a cross-league away pick was refused")
	var seen: Array = []
	picker.confirmed.connect(func(home, away): seen.append([home, away]))
	picker.confirm()
	assert_eq(seen.size(), 1, "the cross-league fixture did not confirm")
	assert_eq(str(seen[0][0]), "ENG-ARS1", "the confirmed home side changed")
	assert_eq(str(seen[0][1]), "ESP-BAR1", "the confirmed away side changed")

func test_the_picker_offers_the_german_tiers() -> void:
	var picker = load("res://scripts/ui/team_select.gd").new()
	for pair in [["BL", 18], ["BL2", 18]]:
		picker.set_league(str(pair[0]))
		assert_eq(picker.ids.size(), int(pair[1]), "%s filter is not one league" % pair[0])
		for id in picker.ids:
			assert_eq(str(PLRepositoryCatalogue.shared().club(str(id))["competition_id"]), str(pair[0]),
				"%s is not a %s club" % [id, pair[0]])


	assert_eq(LeagueChromePicker.competition_chip_label({"id": "BL", "short_name": "BUNDESLIGA"}, 150.0),
		"BUNDESLIGA", "a wide chip lost its name")
	assert_eq(LeagueChromePicker.competition_chip_label({"id": "BL", "short_name": "BUNDESLIGA"}, 66.0),
		"BL", "a narrow chip did not fall back to its code")
	assert_eq(LeagueChromePicker.competition_chip_label({"id": "BL2", "short_name": "2. BUNDESLIGA"}, 66.0),
		"2.BL", "the second tier's narrow chip is not its code")
	assert_eq(LeagueChromePicker.competition_chip_label({"id": "", "short_name": "ALL"}, 66.0), "ALL",
		"the ALL chip was shortened")
	assert_eq(LeagueChromePicker.competition_chip_label({"id": "PL", "short_name": "PREMIER LEAGUE"}, 66.0),
		"PL", "the Premier League chip is not its code")
	assert_eq(LeagueChromePicker.competition_chip_label({"id": "LL", "short_name": "LA LIGA"}, 66.0),
		"LL", "the La Liga chip is not its code")
	assert_eq(LeagueChromePicker.competition_chip_label({"id": "XX", "short_name": "SOMEWHERE"}, 66.0),
		"SOMEW", "an unknown competition chip was not clipped")
	picker.set_league("")

func test_a_cross_league_german_friendly_names_both_tiers() -> void:
	var mixed := PreMatchModel.build("GER-FCB1", "ENG-ARS1", {}, null)
	assert_eq(str(mixed["caption"]), "FRIENDLY · BUNDESLIGA v PREMIER LEAGUE",
		"a Bundesliga v Premier League friendly has no mixed caption")
	var tiers := PreMatchModel.build("GER-DOR1", "GER-BSC1", {}, null)
	assert_eq(str(tiers["caption"]), "FRIENDLY · BUNDESLIGA v 2. BUNDESLIGA",
		"a cross-tier German friendly has no mixed caption")
	var same := PreMatchModel.build("GER-FCB1", "GER-DOR1", {}, null)
	assert_eq(str(same["caption"]), MatchBilling.FRIENDLY_CAPTION,
		"a same-league German friendly borrowed a league's round")

func test_a_cross_league_friendly_says_so() -> void:
	var mixed := PreMatchModel.build("ENG-ARS1", "ESP-BAR1", {}, null)
	assert_eq(str(mixed["caption"]), "FRIENDLY · PREMIER LEAGUE v LA LIGA",
		"a cross-league friendly has no mixed caption")
	var same := PreMatchModel.build("ENG-ARS1", "ENG-MUN1", {}, null)
	assert_eq(str(same["caption"]), MatchBilling.FRIENDLY_CAPTION,
		"a same-league friendly borrowed a league's round")

func test_the_hub_groups_a_mixed_day() -> void:
	var sheet := LeagueSheet.new()
	var plan := [
		{"id": "p1", "competition_id": "PL", "matchday": 3, "kickoff": "2026-08-29",
			"home_name": "Arsenal", "away_name": "Chelsea", "home_club_id": "ENG-ARS1",
			"away_club_id": "ENG-CHE1", "status": "pending", "watched": 0},
		{"id": "l1", "competition_id": "LL", "matchday": 3, "kickoff": "2026-08-29",
			"home_name": "Barcelona", "away_name": "Sevilla", "home_club_id": "ESP-BAR1",
			"away_club_id": "ESP-SEV1", "status": "pending", "watched": 0},
	]
	var items: Array = sheet.hub_layout(Vector2(1280, 720), {
		"plan": plan, "interests": [], "can_suggest": false,
		"competitions": [{"id": "PL", "short": "PREMIER LEAGUE", "matchday": 3},
			{"id": "LL", "short": "LA LIGA", "matchday": 3}],
		"played": 0, "total": 760,
	})
	var heads: Array = []
	for item in items:
		if str(item["kind"]) == "league_head":
			heads.append(str(item["competition"]))
	assert_eq(heads, ["PL", "LL"], "a mixed day is not grouped by league")
	assert_eq(items.filter(func(i): return str(i["kind"]) == "table_row").size(), 0,
		"the hub still lays out a side table")

func test_the_tables_sheet_tabs_per_league() -> void:
	var table := LeagueTableView.new()
	var rows_pl: Array = []
	var rows_ll: Array = []
	for i in range(20):
		rows_pl.append({"club_id": "PL-%d" % i, "club_abbr": "P%d" % i, "position": i + 1,
			"played": 1, "won": 1, "drawn": 0, "lost": 0, "gf": 2, "ga": 0, "points": 3})
		rows_ll.append({"club_id": "LL-%d" % i, "club_abbr": "L%d" % i, "position": i + 1,
			"played": 1, "won": 1, "drawn": 0, "lost": 0, "gf": 1, "ga": 0, "points": 3})
	var view := {"table": rows_pl, "rules": {}, "interests": [],
		"competitions": [{"id": "PL", "short": "PREMIER LEAGUE"}, {"id": "LL", "short": "LA LIGA"}]}
	var items: Array = table.layout(Vector2(1280, 720), view)
	var tabs: Array = []
	for item in items:
		if str(item["kind"]) == "choice":
			tabs.append(str(item["id"]))
	assert_eq(tabs, ["tbl:league:PL", "tbl:league:LL"], "the table has no league tabs")
	assert_true(table.press("tbl:league:LL", null), "the La Liga tab took no press")
	assert_eq(table.league_tab, "LL", "the table stayed on the first league")
	assert_false(table.press("tbl:league:LL", null), "a repeated tab press repainted")

func test_stats_filters_reports_and_leaders() -> void:
	var extra := LeagueStatsSheet.new()
	var view := {
		"filters": {"league": "LL", "month": "", "team": "BAR", "stat": "assists"},
		"competitions": [{"id": "PL", "short": "PREMIER LEAGUE"}, {"id": "LL", "short": "LA LIGA"}],
		"reports": [], "leaders": [{"name": "L. Yamal", "abbr": "BAR", "competition_id": "LL",
			"goals": 3, "assists": 7, "stat_value": 7}],
		"complete": false,
	}
	var items: Array = extra.layout(Vector2(1280, 720), view)
	var ids: Array = []
	for item in items:
		ids.append(str(item["id"]))
	assert_has(ids, "statsleague:LL", "the league filter has no selected league")
	assert_has(ids, "statsstat:assists", "the leader stat door is missing")
	assert_has(ids, "statsteam", "the team filter field is missing")
	var leaders := 0
	for item in items:
		if str(item["kind"]) == "leader":
			leaders += 1
			assert_eq(int((item["row"] as Dictionary)["stat_value"]), 7,
				"the assists chart printed another stat")
	assert_eq(leaders, 1, "the leader chart row is missing")


func test_the_picker_legend_names_every_league_key() -> void:
	var rows := LeagueChromePicker.competition_rows()
	assert_eq(rows.size(), 1 + ActiveCompetitions.active().size(), "the chip list lost a league")
	assert_eq(str(rows[0]["short_name"]), "ALL", "the first chip is not ALL")
	var legend := LeagueChromePicker.picker_league_keys(rows)
	assert_true(legend.begins_with("1  ALL"), "key 1 is not named as ALL: %s" % legend)
	var parts := legend.split("   ·   ")
	assert_eq(parts.size(), mini(rows.size(), LeagueChromePicker.PICKER_KEY_CHIPS),
		"the legend does not name one key per chip: %s" % legend)
	for i in range(parts.size()):
		var short: String = str(rows[i]["short_name"])
		var ordinal: String = "%d  %s" % [i + 1, short]
		var expected: String = ordinal
		if i >= 9:
			expected = "⇧%d  %s" % [i - 8, short]
		assert_eq(str(parts[i]), expected, "chip %d is not advertised as %s" % [i + 1, expected])
		assert_eq(str(parts[i]).length(), ordinal.length(),
			"the shift key made the footer longer at chip %d" % (i + 1))
	assert_false(legend.contains("/"), "the legend still prints a bare key range: %s" % legend)
	assert_eq(LeagueChromePicker.picker_league_keys([{"id": "", "short_name": "ALL"}]), "",
		"a sheet with no league chips advertised keys")
	assert_false(LeagueChromePicker.league_key_row(KEY_1, rows).is_empty(),
		"key 1 names no chip")
	assert_eq(str(LeagueChromePicker.league_key_row(KEY_1, rows)["id"]), "", "key 1 is not ALL")
	assert_true(LeagueChromePicker.league_key_row(KEY_1, []).is_empty(),
		"a key with no chips still named one")
	assert_true(LeagueChromePicker.league_key_row(KEY_1 + 2, rows.slice(0, 2)).is_empty(),
		"a key past the last chip named one")
	assert_true(LeagueChromePicker.league_key_row(KEY_0, rows).is_empty(), "key 0 named a chip")
	var picker = load("res://scripts/ui/team_select.gd").new()
	assert_true(picker.key(KEY_1), "key 1 is not taken")
	assert_eq(picker.league_filter, "", "key 1 did not select ALL")
	for i in range(1, mini(rows.size(), 9)):
		assert_true(picker.key(KEY_1 + i), "key %d is not taken" % (i + 1))
		assert_eq(picker.league_filter, str(rows[i]["id"]), "key %d selects the wrong chip" % (i + 1))
	picker.free()


func chip_rows(n: int) -> Array:
	var out: Array = []
	for i in range(n):
		out.append({"id": "X%d" % i, "short_name": "X%d" % i, "name": "Chip %d" % i})
	return out


func test_every_advertised_chip_key_is_accepted() -> void:
	var rows := chip_rows(LeagueChromePicker.PICKER_KEY_CHIPS + 2)
	var parts := LeagueChromePicker.picker_league_keys(rows).split("   ·   ")
	for part in parts:
		var bits := str(part).split("  ", false, 1)
		assert_eq(bits.size(), 2, "a footer entry names no chip: %s" % part)
		var key_name: String = str(bits[0])
		var shift := key_name.begins_with("⇧")
		var digits: String = key_name
		if shift:
			digits = key_name.substr(1)
		var row := LeagueChromePicker.league_key_row(KEY_1 + int(digits) - 1, rows, shift)
		assert_false(row.is_empty(), "the footer advertises %s and the sheet refuses it" % key_name)
		assert_eq(str(row["short_name"]), str(bits[1]), "%s selects the wrong chip" % key_name)
	var picker = load("res://scripts/ui/team_select.gd").new()
	for part in LeagueChromePicker.picker_league_keys(LeagueChromePicker.competition_rows()).split("   ·   "):
		var bits := str(part).split("  ", false, 1)
		var key_name: String = str(bits[0])
		var shift := key_name.begins_with("⇧")
		var digits: String = key_name
		if shift:
			digits = key_name.substr(1)
		assert_true(picker.key(KEY_1 + int(digits) - 1, shift),
			"the footer advertises %s and the picker refuses it" % key_name)
	picker.free()


func test_chips_past_the_last_key_are_click_only() -> void:
	var rows := chip_rows(LeagueChromePicker.PICKER_KEY_CHIPS + 2)
	var parts := LeagueChromePicker.picker_league_keys(rows).split("   ·   ")
	assert_eq(parts.size(), LeagueChromePicker.PICKER_KEY_CHIPS,
		"the footer named a key the picker has no room for")
	assert_eq(str(parts[9]), "⇧1  X9", "the tenth chip does not wear shift 1")
	assert_eq(str(parts[LeagueChromePicker.PICKER_KEY_CHIPS - 1]), "⇧9  X17",
		"the last keyed chip is not shift 9")
	assert_eq(str(LeagueChromePicker.league_key_row(KEY_1, rows, true)["id"]), "X9",
		"shift 1 does not reach the tenth chip")
	assert_eq(str(LeagueChromePicker.league_key_row(KEY_9, rows, true)["id"]), "X17",
		"shift 9 does not reach the eighteenth chip")
	assert_true(LeagueChromePicker.league_key_row(KEY_0, rows, true).is_empty(),
		"shift 0 named a chip")
	assert_false(LeagueChromePicker.picker_league_keys(rows).contains("X18"),
		"the footer named a chip past the last key")

func test_the_podium_frames_one_block_per_league() -> void:
	var book := LeagueBook.new()
	var one := {"champion": {"club": "A", "points": 1}, "runner_up": {"club": "B", "points": 0},
		"europe": [], "relegated": []}
	var summary := {"competitions": [one, one], "champion": one["champion"],
		"runner_up": one["runner_up"], "europe": [], "relegated": []}
	var two_h: float = book.frame_height({"summary": summary})
	var one_h: float = book.frame_height({"summary": one})
	assert_gt(two_h, one_h * 1.8, "the podium did not make room for a second league")
	assert_eq(LeagueBook._podium_sections(summary).size(), 2, "the podium lost a league block")

func test_the_podium_makes_room_for_the_promoting_tier_and_the_tie() -> void:
	var book := LeagueBook.new()
	var second := {"champion": {"club": "A", "points": 1}, "runner_up": {"club": "B", "points": 0},
		"europe": [], "relegated": [{"club": "C"}], "table": [],
		"rules": {"promotion_places": 2, "promotion_playoff_places": 1}}
	var plain := {"champion": {"club": "A", "points": 1}, "runner_up": {"club": "B", "points": 0},
		"europe": [], "relegated": [{"club": "C"}], "table": [], "rules": {}}
	var with_up: float = book.frame_height({"summary": second})
	var without: float = book.frame_height({"summary": plain})
	assert_gt(with_up, without, "a promoting tier painted without room")
	var tied := {"competitions": [plain, second], "relegation": {"text": "A 2 – 1 B"}}
	var untied := {"competitions": [plain, second]}
	assert_gt(book.frame_height({"summary": tied}), book.frame_height({"summary": untied}),
		"the Relegation block painted without room")

func test_the_stats_doors_write_their_filter() -> void:
	var screen := FakeStats.new()
	screen.state.stats_filter = {"league": "", "month": "", "team": "", "stat": "goals"}
	assert_true(LeagueStatsActions.press(screen, "statsleague:LL"), "the league door was not handled")
	assert_eq(str(screen.state.stats_filter["league"]), "LL", "the league filter did not change")
	assert_true(LeagueStatsActions.press(screen, "statsstat:assists"), "the stat door was not handled")
	assert_eq(str(screen.state.stats_filter["stat"]), "assists", "the leader stat did not change")
	assert_true(LeagueStatsActions.press(screen, "statsteam"), "the team field press was not handled")
	assert_false(LeagueStatsActions.press(screen, "back"), "a foreign door was swallowed")
	assert_eq(screen.refreshes, 3, "a filter door did not repaint")


	assert_true(LeagueStatsActions.press(screen, "statsmonth:1"), "the month door was not handled")
	assert_eq(str(screen.state.stats_filter["month"]), "", "a month was invented with no season")

func test_the_month_door_steps_from_the_clock() -> void:
	assert_not_null(season, "the shared season was not created")
	var screen := FakeStats.new()
	screen.season = season
	screen.state.stats_filter = {"league": "", "month": "", "team": "", "stat": "goals"}
	assert_true(LeagueStatsActions.press(screen, "statsmonth:1"), "the month door was not handled")
	var date := str(season.state().get("date", ""))
	var base := date.substr(0, 7)
	assert_eq(str(screen.state.stats_filter["month"]), LeagueMonth.shift(base, 1),
		"the month door did not step once from the clock")

func test_the_league_view_builders_cover_their_edges() -> void:
	assert_not_null(season, "the shared season was not created")
	PLDatabase.execute(
		"UPDATE league_fixture SET home_goals = 1, away_goals = 0, status = 'played' "
		+ "WHERE competition_id = 'PL';")
	season.record.standings.recompute()
	var dates: Array = season.record.fixtures.dates()
	assert_gt(dates.size(), 0, "the shared season has no fixture days")
	var month := str(dates[0]).substr(0, 7)
	var club_id := str(PLRepositoryCatalogue.shared().club_ids("PL")[0])
	var club: Dictionary = PLRepositoryCatalogue.shared().club(club_id)
	var abbr := str(club.get("abbr", ""))
	assert_ne(abbr, "", "a Premier League club has no abbr")
	var stats := FakeStats.new()
	stats.season = season
	stats.touch = true
	stats.state.stats_filter = {"league": "PL", "month": month, "team": abbr, "stat": "assists"}
	var filtered := LeagueStatsView.build(stats, season.state())
	assert_true(filtered.has("leaders"), "the stats view lost its leaders")
	assert_true(filtered.has("reports"), "the stats view lost its matchdays")
	assert_eq(str((filtered["filters"] as Dictionary).get("stat", "")), "assists",
		"the assists filter did not stick")
	stats.state.stats_filter = {"league": "", "month": "1900-01", "team": "", "stat": "goals"}
	var blank_month := LeagueStatsView.build(stats, season.state())
	assert_eq((blank_month["reports"] as Array).size(), 0, "a dead month still listed matchdays")
	stats.state.stats_filter = {"league": "", "month": "", "team": "zzznope", "stat": "goals"}
	var blank_team := LeagueStatsView.build(stats, season.state())
	assert_eq((blank_team["leaders"] as Array).size(), 0, "an unknown team still had leaders")
	assert_eq((blank_team["reports"] as Array).size(), 0, "an unknown team still had matchdays")
	stats.season = null
	var empty := LeagueStatsView.build(stats, {})
	assert_eq((empty["reports"] as Array).size(), 0, "a null season still listed matchdays")
	assert_eq((empty["leaders"] as Array).size(), 0, "a null season still listed leaders")
	var book := FakeBook.new()
	book.table.league_tab = "XX"
	var table_screen := FakeTableScreen.new()
	table_screen.sheets.book = book
	table_screen.touch = true
	var comps: Array = [{"id": "PL", "short": "PREMIER LEAGUE"}, {"id": "LL", "short": "LA LIGA"}]
	var table_view := LeagueTableViewBuilder.build(table_screen,
		{"competitions": comps, "primary": "LL", "tables": {"LL": [{"club": "A"}]},
			"rules_by": {"LL": {"places": 20}}, "name": "World", "date": "2026-08-01",
			"interests": []}, {})
	assert_eq(str(table_view["league_tab"]), "LL", "an unknown tab did not fall back")
	assert_false(LeagueTableViewBuilder.has_comp(comps, "XX"), "has_comp invented a league")
	assert_true(LeagueTableViewBuilder.has_comp(comps, "PL"), "has_comp missed PL")
	var interest := FakeInterestScreen.new()
	interest.state.interest_query = "ars"
	var no_season := LeagueInterestView.build(interest, {"interests": ["ENG-ARS1"]}, null)
	assert_eq((no_season["clubs"] as Array).size(), 0, "a null season kept a shortlist")
	var report := FakeReportScreen.new()
	report.state.roundup = [{"events": []}]
	report.state.report_filter = {}
	var bare := LeagueReportView.build(report, {"interests": []})
	assert_eq(str(bare.get("day", "x")), "", "a fixture-less roundup invented a day")
	report.state.roundup = [{"fixture": {"kickoff": "2026-08-15"}, "events": []}]
	var with_day := LeagueReportView.build(report, {"interests": []})
	assert_eq(str(with_day.get("day", "")), "2026-08-15", "a roundup lost its kickoff day")
	assert_eq(LeagueCalendarViewBuilder.filters(null, "").size(), 1,
		"a null season invented competition chips")
	var cal_screen := FakeCalScreen.new()
	cal_screen.season = season
	cal_screen.state.calendar_filter = ""
	cal_screen.state.month = month
	cal_screen.state.day = str(dates[0])
	cal_screen.state.days_cache = {}
	cal_screen.state.day_fixtures = []
	var cal_view := LeagueCalendarViewBuilder.build(cal_screen, {"interests": []}, season)
	assert_true(cal_view.has("filters"), "the calendar view lost its filter chips")
	if season.save != null:
		for cid in LeagueEurope.active_ids(season.save):
			var euro := LeagueCalendarViewBuilder.filters(season, str(cid))
			assert_gt(euro.size(), 1, "an active European competition offered no chips")

func test_the_wizard_floor_keeps_the_cascade_and_repaints() -> void:
	var screen := FakeWizard.new()
	LeagueWizardActions.set_floor(screen, "England", "PL")
	assert_eq(screen.state.wizard["competitions"], ["PL"], "England's top floor left the form")
	LeagueWizardActions.set_floor(screen, "Spain", "LL")
	assert_eq(screen.state.wizard["competitions"], ["PL", "LL"], "La Liga did not join the wizard")
	assert_eq(screen.refreshes, 2, "the wizard did not repaint after a pick")
	LeagueWizardActions.set_floor(screen, "England", LeagueFloors.OFF)
	assert_eq(screen.state.wizard["competitions"], ["LL"], "the Premier League did not come off")
	LeagueWizardActions.set_floor(screen, "", "SB")
	assert_eq(screen.state.wizard["competitions"], ["LL"], "an empty nation changed the set")
	LeagueWizardActions.set_floor(screen, "Spain", "LL2")
	assert_eq(screen.state.wizard["competitions"], ["LL", "LL2"],
		"La Liga 2 did not bring La Liga with it")


func test_a_region_fill_buys_the_deepest_floors_and_turns_its_cups_on() -> void:
	var screen := FakeWizard.new()
	screen.state.open_wizard(true, true)
	screen.state.wizard["uefa"] = false
	screen.state.wizard["cups_off"] = ["Spain", "Brazil"]
	LeagueWizardActions.press(screen, "wregion:europe")
	var floors: Dictionary = screen.state.wizard["floors"]
	for country in LeagueRegions.countries_in("europe"):
		var chain := LeagueTiers.chain(str(country))
		assert_eq(str(floors.get(country, "")), str(chain[chain.size() - 1]),
			"%s did not reach its deepest floor" % country)
	assert_eq(LeagueWizardActions.competitions_of(screen), LeagueFloors.floor_set(floors),
		"the payload is not the close-up of the filled floors")
	assert_eq(str(floors.get("Brazil", "")), LeagueFloors.OFF, "the fill touched South America")
	assert_false((screen.state.wizard["cups_off"] as Array).has("Spain"),
		"the fill kept a remembered cups-off entry")
	assert_true((screen.state.wizard["cups_off"] as Array).has("Brazil"),
		"the fill wiped another region's cups-off entry")
	for country in LeagueRegions.countries_in("europe"):
		assert_true(LeagueWizardActions.cups_on(screen).has(country),
			"%s cups did not turn on with the fill" % country)
	assert_true(LeagueWizardActions.continental_live(screen, "europe"),
		"Europe's continental toggle stayed dark after the fill")
	assert_true(bool(screen.state.wizard["uefa"]),
		"Europe's continental toggle is off after the fill")
	assert_false(LeagueWizardActions.continental_live(screen, "south_america"),
		"the fill made South America live")


func test_a_region_clear_turns_its_floors_and_continental_off_and_wipes_cups() -> void:
	var screen := FakeWizard.new()
	screen.state.open_wizard(true, true)
	LeagueWizardActions.press(screen, "wregion:europe")
	LeagueWizardActions.toggle_cups(screen, "Spain")
	assert_eq(screen.state.wizard["cups_off"], ["Spain"], "the cups tweak did not take")
	LeagueWizardActions.press(screen, "wregion:europe")
	var floors: Dictionary = screen.state.wizard["floors"]
	for country in LeagueRegions.countries_in("europe"):
		assert_eq(str(floors.get(country, "")), LeagueFloors.OFF,
			"%s stayed in the save after the clear" % country)
	assert_eq(screen.state.wizard["cups_off"], [], "the clear kept a remembered cups choice")
	assert_true(LeagueWizardActions.competitions_of(screen).is_empty(),
		"the cleared save still carries a competition")
	assert_false(LeagueWizardActions.continental_live(screen, "europe"),
		"Europe's continental toggle stayed live with no floor")
	assert_false(bool(screen.state.wizard["uefa"]),
		"Europe's continental toggle stayed on with no floor")


func test_fill_tweak_clear_fill_keeps_the_region_consistent() -> void:
	var screen := FakeWizard.new()
	screen.state.open_wizard(true, true)
	LeagueWizardActions.press(screen, "wregion:south_america")
	LeagueWizardActions.toggle_cups(screen, "Argentina")
	assert_false(LeagueWizardActions.cups_on(screen).has("Argentina"),
		"the per-nation cups tweak did not take")
	assert_eq(screen.state.wizard["cups_off"], ["Argentina"], "the tweak was not remembered")
	LeagueWizardActions.press(screen, "wregion:south_america")
	assert_eq(screen.state.wizard["cups_off"], [], "the clear kept the cups tweak")
	LeagueWizardActions.press(screen, "wregion:south_america")
	assert_true(LeagueWizardActions.cups_on(screen).has("Argentina"),
		"the refill kept a stale cups-off entry")
	var floors: Dictionary = screen.state.wizard["floors"]
	assert_eq(LeagueWizardRegions.state(floors, LeagueRegions.countries_in("south_america")),
		LeagueWizardRegions.FULL, "the refill did not fill every nation")
	assert_eq(LeagueWizardActions.competitions_of(screen), LeagueFloors.floor_set(floors),
		"the refilled payload is not the close-up of the floors")
	assert_true(LeagueWizardActions.continental_live(screen, "south_america"),
		"South America's continental toggle is dark after the refill")
	assert_true(bool(screen.state.wizard["conmebol"]),
		"South America's continental toggle is off after the refill")
	assert_eq(str(floors.get("England", "")), "PL", "the refill touched Europe")

class FakeStats:
	var state := LeagueUiState.new()
	var season = null
	var touch := false
	var refreshes := 0

	func refresh() -> void:
		refreshes += 1

class FakeTable:
	var league_tab := ""

class FakeBook:
	var table := FakeTable.new()

class FakeSheets:
	var book := FakeBook.new()

class FakeTableScreen:
	var sheets := FakeSheets.new()
	var touch := false
	var season = null

class FakeInterestScreen:
	var state := LeagueUiState.new()
	var touch := false
	var focus := LeagueFieldFocus.new()

class FakeReportScreen:
	var state := LeagueUiState.new()
	var touch := false

class FakeCalScreen:
	var state := LeagueUiState.new()
	var touch := false
	var season = null

class FakeWizard:
	var state := LeagueUiState.new()
	var refreshes := 0

	func _init() -> void:
		state.wizard = {"competitions": ["PL"]}

	func refresh() -> void:
		refreshes += 1
