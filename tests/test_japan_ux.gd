extends GdToolsTest


const SAVE_DIR := "saves_japan_ux"
const CACHE_DIR := "cache_japan_ux"
const SNAP := "_jpn_ux.sqlite"
const JAPAN := ["J1L", "J2L"]

var pristine_ready := false
var opened: Array = []
var save_path := ""


func before_all() -> void:
	PLDatabase.cache_dir = TestScratch.dir(CACHE_DIR)
	save_path = TestScratch.dir(SAVE_DIR)
	TestScratch.save_dir = save_path
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var base = LeagueSeasonBoot.create("_jpn_ux_base", "generated", "", 2284, JAPAN, true,
		["Japan"])
	assert_not_null(base, "the Japanese UX save was not created")
	TestSeasonMint.snapshot(base, save_path, SNAP)
	base.close()
	pristine_ready = true


func after_all() -> void:
	for season in opened:
		season.close()
	opened.clear()
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(save_path)
	TestScratch.clear(PLDatabase.cache_dir)


func _fresh(name: String):
	assert_true(pristine_ready, "the Japanese UX pristine was never snapped")
	var season = TestSeasonMint.restore(save_path, name, SNAP)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _club(competition_id: String) -> String:
	return str(PLDatabase.row("SELECT id FROM club WHERE competition_id = ? AND stub = 0 "
		+ "ORDER BY id LIMIT 1;", [competition_id]).get("id", ""))


func _kv(out: Dictionary) -> Array:
	var items: Array = []
	for block in out["blocks"]:
		if str((block as Dictionary).get("k", "")) == "kv":
			items.append_array((block as Dictionary)["items"])
	return items


func test_the_j1_table_draws_asian_bands_above_the_drop() -> void:
	var season = _fresh("bands")
	var rules: Dictionary = season.save.rules_for("J1L")
	var bands := LeagueTableChrome.bands_for(rules)
	assert_true(bands.has("acle") and bands.has("acle_ps"), "J1 lost its Asian bands")
	assert_eq(LeagueTableChrome.labels_for(["acle", "acle_ps"], true), ["ACLE", "ACLE PS"])
	assert_eq(LeagueTableChrome.labels_for(["acle_ps"], false), ["ACLE PRELIM"])
	var zones: Array = []
	for position in [1, 3, 4, 5]:
		zones.append(LeagueTableChrome.zone_for({"position": position}, rules))
	assert_eq(zones, ["acle", "acle", "acle_ps", ""], "the J1 Asian places are misplaced")
	assert_eq(LeagueTableChrome.zone_for({"position": 20}, rules), "relegation")
	assert_eq(LeagueChrome.zone_color("acle"), LeagueChrome.zone_color("ucl"))
	assert_ne(LeagueChrome.zone_color("acle_ps"), LeagueChrome.zone_color("acle"))
	var j2: Dictionary = season.save.rules_for("J2L")
	assert_false(LeagueTableChrome.bands_for(j2).has("acle"), "J2 drew Asian bands")


func test_asian_bands_skip_ineligible_and_finals_leagues() -> void:
	assert_eq(LeagueTableChrome.asia_places({"afc": {"ACLE": 2, "ACLE PS": 1}}), [2, 1])
	assert_eq(LeagueTableChrome.asia_places({"afc": {"ACLE": 1,
		"ineligible_country": "New Zealand"}}), [0, 0])
	assert_eq(LeagueTableChrome.asia_places({"afc": "none"}), [0, 0])
	assert_eq(LeagueTableChrome.asia_places({}), [0, 0])


func test_the_rules_notes_name_the_winter_break_and_no_extra_time() -> void:
	var season = _fresh("notes")
	var j1 := "\n".join(PackedStringArray(CompetitionProjectionDomestic.notes("J1L",
		season.save.rules_for("J1L"))))
	assert_true(j1.contains("WINTER BREAK · 20/DEC/2026 – 12/FEB/2027"),
		"the J1 winter break is missing: %s" % j1)
	var j2 := "\n".join(PackedStringArray(CompetitionProjectionDomestic.notes("J2L",
		season.save.rules_for("J2L"))))
	assert_true(j2.contains("NO EXTRA TIME OR PENALTIES"), "the J2 play-off lost its rule")
	assert_true(j2.contains("WINTER BREAK"), "the J2 winter break is missing")


func test_the_j1_podium_section_lists_asian_places() -> void:
	var season = _fresh("asia")
	var asia: Array = LeagueSeasonSummary._section(season, "J1L").get("asia", [])
	assert_eq(asia.size(), 4, "J1 did not list three ACLE places and a play-off")
	var reasons: Array = asia.map(func(row): return str((row as Dictionary)["reason"]))
	assert_eq(reasons.count("ACLE LS"), 3)
	assert_eq(reasons.count("ACLE PS"), 1)
	assert_false(LeagueSeasonSummary._section(season, "J2L").has("asia"), "J2 listed Asia")


func test_the_levain_cup_lists_its_byes_and_the_emperors_cup_does_not() -> void:
	var season = _fresh("byes")
	var levain := LeagueCupView.byes_line(season.save, "LEVC")
	assert_true(levain.begins_with("4 BYES TO "), "the Levain byes are missing: %s" % levain)
	assert_eq(levain.split("  /  ").size(), 4, "the Levain byes are not four clubs")
	assert_eq(str(LeagueCupView.cup(season, "LEVC", "R1")["field"]), levain)
	assert_eq(LeagueCupView.byes_line(season.save, "EMPC"), "",
		"the Emperor's Cup listed a crowd of late entrants")
	assert_eq(LeagueCupView.byes_line(season.save, "NOPE"), "")


func test_the_encyclopedia_marks_partner_nations_and_the_matchday_cap() -> void:
	_fresh("roster")
	var club := _club("J2L")
	var rows := MarketRegistration.rows_of(club, "J2L")
	assert_gt(rows.size(), 1, "the J2 club has no registrations")
	var partner := str(rows[0]["player_id"])
	var foreign := str(rows[1]["player_id"])
	PLDatabase.execute("UPDATE player SET nationality = 'Thailand' WHERE id = ?;", [partner])
	PLDatabase.execute("UPDATE player SET nationality = 'Brazil' WHERE id = ?;", [foreign])
	PLDatabase.invalidate_caches()
	var flags := WikiRegistration.nation_flags(club, "J2L")
	assert_eq(str(flags.get(partner, "")), WikiRegistration.PARTNER_TAG)
	assert_eq(str(flags.get(foreign, "")), WikiRegistration.FOREIGN_TAG)
	assert_eq(WikiRegistration.nation_flags(club, "PL"), {})
	var out := {"blocks": []}
	WikiTeamRoster.append_registration(out, club)
	var items := _kv(out)
	var matchday: Array = items.filter(func(item): return str(item[0]) == "MATCHDAY")
	assert_eq(matchday.size(), 1, "the matchday cap is listed twice")
	assert_eq(str(matchday[0][1]), "MAX 4 FOREIGN · XI + BENCH · CUPS UNCAPPED")
	assert_true(items.any(func(item): return str(item[1]).contains("PARTNER NATIONS")),
		"the partner nations count is missing")
	assert_eq(WikiRegistration.japan_lines({"competition_id": "PL"}, club), [])
	var squad := {"blocks": []}
	WikiTeamRoster.append_squad_list(squad, club)
	var tagged: Array = []
	for block in squad["blocks"]:
		if str((block as Dictionary).get("k", "")) == "table":
			for row in (block as Dictionary)["rows"]:
				tagged.append(str((row as Dictionary)["cells"][3]))
	assert_true(tagged.has(WikiRegistration.PARTNER_TAG), "the squad list lost the PN badge")


func test_the_pre_match_card_counts_foreign_starters() -> void:
	var home := {"name": "Kashima"}
	var away := {"name": "Urawa"}
	var xi := [{"nationality": "Brazil"}, {"nationality": "Japan"}, {"nationality": "Thailand"}]
	var line := PreMatchModel.cap_notice("J1L", home, away, xi, [{"nationality": "Japan"}])
	assert_eq(line, "Foreign cap 5 per matchday squad, Partner Nations exempt — "
		+ "Kashima start 1, Urawa start 0.")
	assert_eq(PreMatchModel.cap_notice("PL", home, away, xi, []), "")
	assert_eq(PreMatchModel._joined(["", "a", "b"]), "a · b")


func test_the_picker_reads_japanese_codes() -> void:
	var want := {"J1L": "JPN", "J2L": "JPN2", "EMPC": "EMPC", "LEVC": "LEVC"}
	for competition_id in want:
		assert_eq(str(LeagueChromePicker.NARROW_LABELS.get(competition_id, "")),
			want[competition_id], "%s has no narrow picker label" % competition_id)
