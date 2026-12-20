extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_turkey_ux")
var CACHE_DIR := TestScratch.dir("cache_test_turkey_ux")
const SEED := 1882

var opened: Array = []


func before_all() -> void:
	MarketWindows.reset()
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func after_all() -> void:
	for season in opened:
		(season as LeagueSeason).close()
	opened.clear()
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	MarketWindows.reset()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _fresh() -> LeagueSeason:
	var current := MarketSandbox.open_cached("Turkey UX", SEED, ["TSL", "TL1"], true,
		[], false, false)
	assert_not_null(current, "the Turkey UX season was not created")
	opened.append(current)
	return current


func _club_of(competition_id: String, offset: int = 0) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = ? AND stub = 0 ORDER BY id LIMIT 1 OFFSET ?;",
		[competition_id, offset]).get("id", ""))


func _kv_of(out: Dictionary) -> Dictionary:
	var values := {}
	for block in out.get("blocks", []):
		for item in (block as Dictionary).get("items", []):
			var pair: Array = item
			values[str(pair[0])] = str(pair[1])
	return values


func _notes_of(out: Dictionary) -> Array:
	var notes: Array = []
	for block in out.get("blocks", []):
		if str((block as Dictionary).get("k", "")) == "note":
			notes.append(str((block as Dictionary).get("text", "")))
	return notes


func test_turkey_rules_and_bands_read_the_tff_chain_and_ladder() -> void:
	var current := _fresh()
	var tsl := CompetitionProjectionRules.domestic(current, "TSL")
	var tff := ["POINTS", "HEAD-TO-HEAD POINTS", "HEAD-TO-HEAD GOAL DIFFERENCE",
		"HEAD-TO-HEAD GOALS FOR", "GOAL DIFFERENCE", "GOALS FOR", "FORFEIT LOSSES",
		"CLUB NAME"]
	assert_eq(tsl.get("tiebreakers", []), tff,
		"the Super Lig rules caption lost the TFF Art. 9 chain")
	assert_true((tsl.get("special", []) as Array).has(
		"TFF ART. 9 HEAD-TO-HEAD · NO DECIDER MATCH"),
		"the Super Lig rules caption is silent on the TFF head-to-head")
	var tl1 := CompetitionProjectionRules.domestic(current, "TL1")
	assert_eq(tl1.get("tiebreakers", []), tff,
		"the 1. Lig rules caption lost the TFF Art. 9 chain")
	assert_true((tl1.get("special", []) as Array).has(
		"1. LIG · 3RD–7TH LADDER · FINAL AT ATATÜRK OLYMPIC STADIUM"),
		"the 1. Lig rules caption is silent on the play-off ladder")
	var tl1_rules := current.save.rules_for("TL1")
	assert_eq(LeagueTableChrome.bands_for(tl1_rules), ["promotion", "playoff", "relegation"],
		"the 1. Lig table bands are wrong")
	assert_eq(LeagueTableChrome.zone_for({"position": 1}, tl1_rules), "promotion",
		"the 1. Lig champion is not in the promotion band")
	assert_eq(LeagueTableChrome.zone_for({"position": 7}, tl1_rules), "playoff",
		"the 1. Lig seventh place is not in the play-off band")
	assert_eq(LeagueTableChrome.zone_for({"position": 8}, tl1_rules), "",
		"the 1. Lig eighth place gained a band")
	assert_eq(LeagueTableChrome.zone_for({"position": 17}, tl1_rules), "relegation",
		"the 1. Lig seventeenth place is not in the relegation band")
	var rows: Array = []
	for i in range(20):
		rows.append({"club_id": "CLUB-%02d" % i, "club_name": "Club %d" % i,
			"position": i + 1, "points": 60 - i})
	var outcomes := CompetitionProjectionDomestic.outcomes(current, "TL1", tl1_rules, rows)
	assert_eq(str((outcomes[0] as Dictionary).get("label", "")), "PROMOTED",
		"the 1. Lig winner does not read PROMOTED")
	assert_eq(str((outcomes[2] as Dictionary).get("label", "")),
		"PROMOTION PLAY-OFF · QUARTER-FINALS",
		"the 1. Lig play-off row does not name its round")
	assert_eq(str((outcomes[16] as Dictionary).get("label", "")), "RELEGATED",
		"the 1. Lig closed floor does not read RELEGATED")
	assert_false(bool((outcomes[16] as Dictionary).get("provisional", true)),
		"the 1. Lig closed floor read provisional")
	var tsl_rules := current.save.rules_for("TSL")
	assert_eq(LeagueTableChrome.bands_for(tsl_rules), ["ucl", "uel", "uecl", "relegation"],
		"the Super Lig table bands are wrong")
	assert_eq(LeagueTableChrome.zone_for({"position": 1}, tsl_rules), "ucl",
		"the Super Lig champion is not in the UCL band")
	assert_eq(LeagueTableChrome.zone_for({"position": 3}, tsl_rules), "uel",
		"the Super Lig third place is not in the UEL band")
	assert_eq(LeagueTableChrome.zone_for({"position": 4}, tsl_rules), "uecl",
		"the Super Lig fourth place is not in the UECL band")
	assert_eq(LeagueTableChrome.zone_for({"position": 16}, tsl_rules), "relegation",
		"the Super Lig sixteenth place is not in the relegation band")


func test_turkey_registration_summary_exposes_foreign_quota_and_cup_exemption() -> void:
	var current := _fresh()
	var tsl := _club_of("TSL")
	var tl1 := _club_of("TL1")
	var tsl_summary := WikiRegistration.summary(tsl)
	assert_false(tsl_summary.is_empty(), "the Super Lig club has no registration summary")
	assert_eq(int(tsl_summary.get("slots_max", 0)), 28,
		"the Super Lig slot ceiling is not 28")
	assert_eq(int(tsl_summary.get("foreign_cap", -1)), 14,
		"the Super Lig foreign cap is not 14")
	assert_eq(int(tsl_summary.get("senior_foreign_cap", -1)), 10,
		"the Super Lig senior foreign cap is not 10")
	assert_eq(int(tsl_summary.get("domestic_min", -1)), 14,
		"the Super Lig Turkish floor is not 14")
	assert_eq(int(tsl_summary.get("matchday_foreign_cap", -2)), -1,
		"the Super Lig gained a matchday foreign cap")
	assert_true(bool(tsl_summary.get("cup_exemption", false)),
		"the Season 1 Super Lig club lost the cup exemption cue")
	var tl1_summary := WikiRegistration.summary(tl1)
	assert_false(tl1_summary.is_empty(), "the 1. Lig club has no registration summary")
	assert_eq(int(tl1_summary.get("foreign_cap", -1)), 8,
		"the 1. Lig foreign cap is not 8")
	assert_eq(int(tl1_summary.get("senior_foreign_cap", -1)), 6,
		"the 1. Lig senior foreign cap is not 6")
	assert_eq(int(tl1_summary.get("domestic_min", -1)), 18,
		"the 1. Lig Turkish floor is not 18")
	assert_eq(int(tl1_summary.get("matchday_foreign_cap", -2)), 6,
		"the 1. Lig matchday foreign cap is not 6")
	var tsl_roster := {"blocks": []}
	WikiTeamRoster.append_registration(tsl_roster, tsl)
	var tsl_kv := _kv_of(tsl_roster)
	assert_true(str(tsl_kv.get("FOREIGN", "")).contains("14 (10+4)"),
		"the Super Lig roster hid the foreign quota: %s" % str(tsl_kv.get("FOREIGN", "")))
	assert_true(str(tsl_kv.get("DOMESTIC", "")).contains("/ 14"),
		"the Super Lig roster hid the Turkish floor: %s" % str(tsl_kv.get("DOMESTIC", "")))
	assert_false(tsl_kv.has("HOMEGROWN"), "the Super Lig roster drew a homegrown floor")
	assert_false(tsl_kv.has("MATCHDAY"), "the Super Lig roster drew a matchday cap")
	assert_true(" ".join(PackedStringArray(_notes_of(tsl_roster))).contains("CUP EXEMPTION"),
		"the Season 1 Super Lig roster hid the cup exemption cue")
	var tl1_roster := {"blocks": []}
	WikiTeamRoster.append_registration(tl1_roster, tl1)
	var tl1_kv := _kv_of(tl1_roster)
	assert_true(str(tl1_kv.get("FOREIGN", "")).contains("8 (6+2)"),
		"the 1. Lig roster hid the foreign quota: %s" % str(tl1_kv.get("FOREIGN", "")))
	assert_true(str(tl1_kv.get("DOMESTIC", "")).contains("/ 18"),
		"the 1. Lig roster hid the Turkish floor: %s" % str(tl1_kv.get("DOMESTIC", "")))
	assert_eq(str(tl1_kv.get("MATCHDAY", "")), "MAX 6 FOREIGNERS ON PITCH",
		"the 1. Lig roster hid the on-pitch foreign cap")
	assert_eq(MarketDealCopy.reason("foreign_cap"), "OVER THE FOREIGN CAP",
		"the foreign cap has no copy")
	assert_eq(MarketDealCopy.reason("senior_foreign_cap"), "OVER THE SENIOR FOREIGN CAP",
		"the senior foreign cap has no copy")
	assert_eq(MarketDealCopy.reason("domestic_min"), "TOO FEW TURKISH PLAYERS",
		"the Turkish floor has no copy")
	assert_true(WikiTeamRoster.blocking_note("foreign_cap") != "STILL OVER THE CEILING",
		"the foreign cap blocking note is generic")
	assert_true(WikiTeamRoster.blocking_note("senior_foreign_cap") != "STILL OVER THE CEILING",
		"the senior foreign cap blocking note is generic")
	assert_true(WikiTeamRoster.blocking_note("domestic_min") != "STILL OVER THE CEILING",
		"the Turkish floor blocking note is generic")
	assert_true(current.save.set_season(1, "2027-28"), "season two did not set")
	assert_false(bool(WikiRegistration.summary(tsl).get("cup_exemption", true)),
		"Season 2 kept the cup exemption cue")
	var later := {"blocks": []}
	WikiTeamRoster.append_registration(later, tsl)
	assert_false(" ".join(PackedStringArray(_notes_of(later))).contains("CUP EXEMPTION"),
		"the Season 2 roster kept the cup exemption cue")


func test_turkey_cup_surfaces_name_the_field_and_venue_and_refill_pools() -> void:
	var current := _fresh()
	assert_eq(LeagueCupPools.TOP.get("Turkey", ""), "TSL",
		"the cup pool map lost Turkey")
	var tsk := LeagueCupView.cup(current, "TSK", "SF")
	var rounds: Array = tsk.get("rounds", [])
	assert_false(rounds.is_empty(), "the Super Kupa sheet has no rounds")
	var ties: Array = []
	for row in rounds:
		if str((row as Dictionary).get("id", "")) == "SF":
			ties = (row as Dictionary).get("ties", [])
	assert_eq(ties.size(), 2, "the Super Kupa semi-finals are not two ties")
	assert_eq(str((ties[0] as Dictionary).get("venue", "")), "Konya Büyükşehir Stadium",
		"the first Super Kupa semi-final lost its venue")
	assert_eq(str((ties[1] as Dictionary).get("venue", "")), "Gaziantep Stadium",
		"the second Super Kupa semi-final lost its venue")
	var note := WikiCup.draw_note("TSK", "SF")
	assert_true(note.contains("Konya Büyükşehir Stadium".to_upper())
		and note.contains("Gaziantep Stadium".to_upper()),
		"the Super Kupa draw note hid a neutral venue: %s" % note)
	var tk := LeagueCupView.cup(current, "TK", "R1")
	var tk_rounds: Array = tk.get("rounds", [])
	assert_eq(tk_rounds.size(), 7, "the Turkiye Kupasi bracket is not seven rounds")
	assert_eq(((tk_rounds[0] as Dictionary).get("ties", []) as Array).size(), 8,
		"the Turkiye Kupasi first round is not eight ties")
	var home := _club_of("TSL")
	var first := {"id": "cup-TSK-SF-00-1", "competition_id": "TSK", "stage": "SF",
		"home_club_id": home, "away_club_id": home}
	var second := {"id": "cup-TSK-SF-01-1", "competition_id": "TSK", "stage": "SF",
		"home_club_id": home, "away_club_id": home}
	assert_eq(MatchVenue.name_of(first, home), "Konya Büyükşehir Stadium",
		"the first Super Kupa semi-final fixture lost its venue")
	assert_eq(MatchVenue.name_of(second, home), "Gaziantep Stadium",
		"the second Super Kupa semi-final fixture lost its venue")
	var tsl_ids: Array = []
	for row in PLDatabase.rows(
			"SELECT id, name FROM club WHERE competition_id = 'TSL' AND stub = 0 "
			+ "ORDER BY id LIMIT 4;"):
		tsl_ids.append([str(row["id"]), str(row["name"])])
	assert_eq(tsl_ids.size(), 4, "the Super Lig has too few clubs for the archive")
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for i in range(tsl_ids.size()):
		var pair: Array = tsl_ids[i]
		PLDatabase.execute(
			"INSERT OR REPLACE INTO season_archive (season_index, competition_id, club_id, "
			+ "club_name, position, points) VALUES (?, ?, ?, ?, ?, ?);",
			[0, "TSL", str(pair[0]), str(pair[1]), i + 1, 90 - i])
	PLDatabase.transaction("COMMIT;")
	var winners := {"TK": _club_of("TL1")}
	var runners := {"TK": _club_of("TL1", 1)}
	var rebuilt := LeagueCupPools.rebuild(current, 0, winners, runners)
	assert_true(bool(rebuilt.get("ok", false)), "the Turkey cup pools did not rebuild")
	assert_true((rebuilt.get("countries", []) as Array).has("Turkey"),
		"the cup pool rebuild skipped Turkey")
	var entries := LeagueCupPools.reading(current.save, "TSK")
	assert_eq(entries.size(), 4, "the rebuilt Super Kupa field is not four clubs")
	var line := LeagueCupPools.field_line(current.save, "TSK")
	assert_true(line.begins_with("FIELD"), "the Super Kupa page carries no field line")
	assert_true(line.contains("TSL 1ST"), "the field line does not name the champion")
	assert_true(line.contains("TK WINNER"), "the field line does not name the cup winner")
	assert_eq(str(LeagueCupView.cup(current, "TSK", "SF").get("field", "")), line,
		"the Super Kupa view drops the field line")
	var counts := {}
	for row in PLDatabase.rows(
			"SELECT competition_id, role, COUNT(*) AS n FROM competition_member "
			+ "WHERE competition_id IN ('TK', 'TSK') GROUP BY competition_id, role;"):
		counts["%s:%s" % [str(row["competition_id"]), str(row["role"])]] = int(row["n"])
	assert_eq(int(counts.get("TK:R1", 0)), 16, "the rebuild lost a cup stub round")
	assert_eq(int(counts.get("TK:R2", 0)), 20, "the rebuild lost a 1. Lig cup round")
	assert_eq(int(counts.get("TK:R32", 0)), 18, "the rebuild lost a Super Lig cup round")
	assert_eq(int(counts.get("TSK:SF", 0)), 4, "the rebuild lost the Super Kupa field")


func test_turkey_is_in_the_wizard_floor_and_cup_choices() -> void:
	var ids: Array = []
	for row in LeagueFloors.floor_choices("Turkey"):
		ids.append(str((row as Dictionary).get("id", "")))
	assert_eq(ids, ["", "TSL", "TL1"],
		"Turkey's floor options are not off, Super Lig and 1. Lig")
	assert_true(LeagueFloors.floor_label("Turkey", "TSL").contains("SÜPER LIG"),
		"the Super Lig floor label lost its name")
	assert_true(LeagueFloors.floor_label("Turkey", "TL1").contains("1. LIG"),
		"the 1. Lig floor label lost its name")
	assert_true(LeagueRegions.countries_in("europe").has("Turkey"),
		"Turkey left the European region")
	assert_true(LeagueFloors.cups_eligible("Turkey", {"Turkey": "TSL"}),
		"Turkey's cups tick is not offered in the wizard")
