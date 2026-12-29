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
		season.close()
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


func _fresh():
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


func _make_list(club_id: String, competition_id: String, turks: int,
		senior_foreign: int, young_foreign: int) -> void:
	PLDatabase.execute(
		"DELETE FROM player_registration WHERE club_id = ? AND competition_id = ?;",
		[club_id, competition_id])
	var total := turks + senior_foreign + young_foreign
	var ids: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM player WHERE club_id <> '' AND id NOT IN "
			+ "(SELECT player_id FROM player_registration WHERE competition_id = ?) "
			+ "ORDER BY id LIMIT ?;", [competition_id, total]):
		ids.append(str(row["id"]))
	assert_eq(ids.size(), total, "the seed ran out of players for the Turkish list")
	var rows: Array = []
	var index := 0
	for i in range(turks):
		var pid := str(ids[index])
		index += 1
		PLDatabase.execute(
			"UPDATE player SET nationality = 'Türkiye', age = 25, "
			+ "date_of_birth = '1995-01-01', pos = ? WHERE id = ?;",
			["GK" if i < 2 else "CB", pid])
		rows.append([pid, competition_id, club_id, "permanent", "registered", "", "", 0, 0,
			club_id, "TUR", "ok", ""])
	for i in range(senior_foreign):
		var pid := str(ids[index])
		index += 1
		PLDatabase.execute(
			"UPDATE player SET nationality = 'Brazil', age = 26, "
			+ "date_of_birth = '1994-01-01', pos = 'CB' WHERE id = ?;", [pid])
		rows.append([pid, competition_id, club_id, "permanent", "registered", "", "", 0, 0,
			"", "TUR", "ok", ""])
	for i in range(young_foreign):
		var pid := str(ids[index])
		index += 1
		PLDatabase.execute(
			"UPDATE player SET nationality = 'Brazil', age = 19, "
			+ "date_of_birth = '2007-01-01', pos = 'ST' WHERE id = ?;", [pid])
		rows.append([pid, competition_id, club_id, "permanent", "registered", "", "", 0, 1,
			"", "TUR", "ok", ""])
	PLDatabase.insert_many("player_registration",
		["player_id", "competition_id", "club_id", "kind", "state", "reason", "deal_id",
		"season_index", "u21_exempt", "homegrown_club_id", "association", "permit_state",
		"permit_reason"], rows, "REPLACE")
	PLDatabase.invalidate_caches()


func test_turkey_rules_and_bands_read_the_tff_chain_and_ladder() -> void:
	var current = _fresh()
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
	var tl1_rules = current.save.rules_for("TL1")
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
	var tsl_rules = current.save.rules_for("TSL")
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
	var current = _fresh()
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
	assert_true(tsl_kv.is_empty(),
		"a comfortable Super Lig roster printed a summary: %s" % str(tsl_kv))
	assert_false(" ".join(PackedStringArray(_notes_of(tsl_roster))).contains("CUP EXEMPTION"),
		"a healthy Season 1 Super Lig roster printed the cup exemption cue")
	_make_list(tsl, "TSL", 13, 15, 0)
	var short_roster := {"blocks": []}
	WikiTeamRoster.append_registration(short_roster, tsl)
	var short_kv := _kv_of(short_roster)
	assert_eq(str(short_kv.get("LIST STATUS", "")), "PROVISIONAL",
		"the short Super Lig roster lost its list status")
	assert_eq(str(short_kv.get("DOMESTIC", "")), "13 / MIN 14",
		"the Super Lig roster hid the Turkish floor: %s" % str(short_kv.get("DOMESTIC", "")))
	assert_eq(str(short_kv.get("FOREIGN", "")),
		"15 / MAX 14 · SENIOR 15 / MAX 10 · OVER LIMIT",
		"the Super Lig roster hid the foreign quota: %s" % str(short_kv.get("FOREIGN", "")))
	assert_true(" ".join(PackedStringArray(_notes_of(short_roster))).contains("CUP EXEMPTION"),
		"a non-registered Season 1 Super Lig roster hid the cup exemption cue")
	var tl1_roster := {"blocks": []}
	WikiTeamRoster.append_registration(tl1_roster, tl1)
	var tl1_kv := _kv_of(tl1_roster)
	assert_eq(tl1_kv, {"DOMESTIC": "18 / MIN 18"},
		"the 1. Lig roster lost its at-floor Turkish cue: %s" % str(tl1_kv))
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


func test_turkey_squad_list_reads_the_28_slot_ceiling_and_hides_the_homegrown_floor() -> void:
	var current = _fresh()
	var tsl := _club_of("TSL")
	var reading := MarketLists.list_reading(tsl, "TSL")
	assert_eq(int(reading.get("slots", 0)), 28,
		"the squad list reading kept the 25-slot ceiling")
	assert_eq(int(reading.get("homegrown_min", -1)), 0,
		"the squad list reading kept the 8-homegrown floor")
	assert_eq(int(reading.get("headroom", -1)),
		28 - int(reading.get("used", 0)), "the squad list headroom used the default ceiling")
	var roster := {"blocks": []}
	WikiTeamRoster.append_registration(roster, tsl)
	var kv := _kv_of(roster)
	assert_true(kv.is_empty(), "a comfortable 16-slot list printed a summary: %s" % str(kv))
	assert_false(kv.has("HOMEGROWN"), "the squad list view kept the 8-homegrown row")
	_make_list(tsl, "TSL", 18, 10, 0)
	var full := {"blocks": []}
	WikiTeamRoster.append_registration(full, tsl)
	var full_kv := _kv_of(full)
	assert_eq(str(full_kv.get("SLOTS", "")), "28 / 28",
		"the squad list view did not read the 28-slot ceiling: %s" % str(full_kv.get("SLOTS", "")))
	assert_false(full_kv.has("HOMEGROWN"), "the squad list view kept the 8-homegrown row")
	var tl1 := _club_of("TL1")
	assert_eq(int(MarketLists.list_reading(tl1, "TL1").get("slots", 0)), 28,
		"the 1. Lig squad list reading lost the 28-slot ceiling")
	assert_eq(MarketLists.homegrown_min(tl1), 0,
		"the 1. Lig squad list reading kept the homegrown floor")
	assert_eq(MarketLists.slots("PL"), 25, "the Premier League squad list ceiling moved")


func test_turkish_promotion_prompt_names_the_28_slot_ceiling() -> void:
	var current = _fresh()
	var row := PLDatabase.row(
		"SELECT p.id, p.club_id FROM player p JOIN club c ON c.id = p.club_id "
		+ "WHERE c.competition_id = 'TSL' AND p.roster = 'academy' ORDER BY p.id LIMIT 1;")
	assert_false(row.is_empty(), "a Super Lig club has no academy youth")
	var youth := str(row.get("id", ""))
	PLDatabase.execute("UPDATE player SET age = 18, date_of_birth = '' WHERE id = ?;", [youth])
	var flow := WikiPromote.new()
	var young := flow._body(youth)
	assert_false(young.contains("of 25"), "an under-21 Turkish promotion named the 25-slot default")
	assert_true(young.contains("of 28"), "an under-21 Turkish promotion hid the 28-slot ceiling")
	PLDatabase.execute("UPDATE player SET age = 22, date_of_birth = '' WHERE id = ?;", [youth])
	var senior := flow._body(youth)
	assert_false(senior.contains("of 25"), "a senior Turkish promotion named the 25-slot default")
	assert_true(senior.contains("of 28"), "a senior Turkish promotion hid the 28-slot ceiling")
	current.close()


func test_turkey_is_in_the_wizard_floor_and_cup_choices() -> void:
	var ids: Array = []
	for row in LeagueFloors.floor_choices("Turkey"):
		ids.append(str((row as Dictionary).get("id", "")))
	assert_eq(ids, ["", "TSL", "TL1"],
		"Turkey's floor options are not off, Super Lig and 1. Lig")
	assert_eq(LeagueFloors.floor_label("Turkey", "TSL"), "1 LEAGUE · SÜPER LIG",
		"the Super Lig floor label lost its name")
	assert_eq(LeagueFloors.floor_label("Turkey", "TL1"),
		"2 LEAGUES · SÜPER LIG, 1. LIG", "the 1. Lig floor label lost its name")
	assert_true(LeagueRegions.countries_in("europe").has("Turkey"),
		"Turkey left the European region")
	assert_true(LeagueFloors.cups_eligible("Turkey", {"Turkey": "TSL"}),
		"Turkey's cups tick is not offered in the wizard")
