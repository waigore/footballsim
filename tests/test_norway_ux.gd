extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_norway_ux")
var CACHE_DIR := TestScratch.dir("cache_test_norway_ux")
const SEED := 1911

var opened: Array = []


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func after_all() -> void:
	GreeceSplitHarness.bind_save(null)
	for season in opened:
		season.close()
	opened.clear()
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _fresh():
	var current := MarketSandbox.open_cached("Norway UX", SEED, ["ELS", "OBO"], true,
		[], false, false)
	assert_not_null(current, "the Norway UX season was not created")
	opened.append(current)
	return current


func _club_of(competition_id: String) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = ? AND stub = 0 ORDER BY id LIMIT 1;",
		[competition_id]).get("id", ""))


func _kv_of(out: Dictionary) -> Dictionary:
	var values := {}
	for block in out.get("blocks", []):
		for item in (block as Dictionary).get("items", []):
			var pair: Array = item
			values[str(pair[0])] = str(pair[1])
	return values


func test_norway_codes_and_encyclopedia_names() -> void:
	for pair in [["ELS", "NOR", "ELITESERIEN"], ["OBO", "NOR2", "OBOS-LIGAEN"],
			["NMC", "NMC", "NM CUPEN"]]:
		assert_eq(LeagueCompetitionLabels.competition_code({"id": pair[0]}), pair[1],
			"%s has no picker code" % pair[0])
		assert_eq(str(WikiCompetitions.SHORT.get(pair[0], "")), pair[2],
			"%s has no encyclopedia short label" % pair[0])


func test_norway_rules_caption_the_nff_order_calendar_and_step_ladder() -> void:
	var current = _fresh()
	var nff := ["POINTS", "GOAL DIFFERENCE", "GOALS FOR", "HEAD-TO-HEAD POINTS",
		"HEAD-TO-HEAD GOAL DIFFERENCE", "HEAD-TO-HEAD GOALS FOR", "CLUB NAME"]
	var els := CompetitionProjectionRules.domestic(current, "ELS")
	assert_eq(els.get("tiebreakers", []), nff, "the Eliteserien RULES lost the NFF order")
	var els_notes: Array = els.get("special", [])
	assert_true(els_notes.has("NFF · GOAL DIFFERENCE AND GOALS FOR BEFORE HEAD-TO-HEAD"),
		"the Eliteserien RULES is silent on the NFF order")
	assert_true(els_notes.has("CALENDAR-YEAR SEASON · MARCH TO NOVEMBER · ROLLS IN DECEMBER"),
		"the Eliteserien RULES is silent on the calendar-year season")
	var obo := CompetitionProjectionRules.domestic(current, "OBO")
	var ladder := false
	for note in obo.get("special", []):
		ladder = ladder or str(note).contains("3RD–6TH STEP LADDER")
	assert_true(ladder, "the OBOS-ligaen RULES is silent on the step ladder")
	var rows: Array = []
	for i in range(16):
		rows.append({"club_id": "CLUB-%02d" % i, "club_name": "Club %d" % i,
			"position": i + 1, "points": 50 - i})
	var outcomes := CompetitionProjectionDomestic.outcomes(current, "OBO",
		current.save.rules_for("OBO"), rows)
	assert_eq(str((outcomes[2] as Dictionary).get("label", "")),
		"PROMOTION PLAY-OFF · ROUND 1", "the OBOS-ligaen play-off row does not name its round")
	var source := ""
	for note in (els.get("continental", {}) as Dictionary).get("notes", []):
		if str(note).begins_with("SOURCE · ELS"):
			source = str(note)
	assert_true(source.contains("FINAL TABLE") and source.contains("NMC"),
		"the Eliteserien UEFA block hid its cross-cycle source: %s" % source)


func test_norway_league_page_reads_the_calendar_year_label() -> void:
	var current = _fresh()
	GreeceSplitHarness.bind_save(current.save)
	var year := SeasonHemisphere.label(current.save, SeasonHemisphere.NORWAY)
	assert_eq(year.length(), 4, "the Norway label is not a calendar year: %s" % year)
	var eyebrow := str(WikiLeague.page("ELS").get("eyebrow", ""))
	assert_true(eyebrow.ends_with(year), "the Eliteserien page did not read %s: %s"
		% [year, eyebrow])
	assert_eq(str(current.state().get("season_label", "")), year,
		"the Norway hub state kept the August–May season label")
	GreeceSplitHarness.bind_save(null)


func test_the_encyclopedia_reads_the_calendar_year_without_a_save() -> void:
	GreeceSplitHarness.bind_save(null)
	for comp_id in ["ELS", "OBO"]:
		var eyebrow := str(WikiLeague.page(str(comp_id)).get("eyebrow", ""))
		assert_true(eyebrow.ends_with("2026"),
			"the %s encyclopedia page hid its calendar year: %s" % [comp_id, eyebrow])


func test_the_podium_header_reads_the_calendar_year_label() -> void:
	var current = _fresh()
	_finish(current, "ELS")
	_finish(current, "OBO")
	current.save.set_status("complete")
	current.save.reload()
	var year := SeasonHemisphere.label(current.save, SeasonHemisphere.NORWAY)
	var state: Dictionary = current.state()
	assert_eq(str(state.get("season_label", "")), year,
		"the podium state kept the August–May season label")
	var view := LeaguePodiumView.build(PodiumScreen.new(), state, current.rules)
	assert_eq(str(view.get("season", "")), year, "the podium header kept the August–May season label")


func _finish(season, competition_id: String) -> void:
	PLDatabase.execute("UPDATE league_fixture SET status = 'played', home_goals = 1, "
		+ "away_goals = 0 WHERE competition_id = ? AND status <> 'played';",
		[competition_id])
	season.record.standings.recompute()


func test_norway_registration_shows_the_max_nine_non_local_cue() -> void:
	var current = _fresh()
	var club := _club_of("ELS")
	var summary := WikiRegistration.summary(club)
	assert_false(summary.is_empty(), "the Eliteserien club has no registration summary")
	assert_eq(int(summary.get("slots_max", 0)), 25, "the Eliteserien slot ceiling is not 25")
	assert_eq(int(summary.get("non_local_cap", -1)), 9, "the non-local cap is not 9")
	var roster := {"blocks": []}
	WikiTeamRoster.append_registration(roster, club)
	var kv := _kv_of(roster)
	assert_true(kv.is_empty(),
		"a comfortable Eliteserien roster printed a summary: %s" % str(kv))
	assert_false(kv.has("HOMEGROWN"), "the Eliteserien roster drew a homegrown floor")
	for row in PLDatabase.rows(
			"SELECT player_id FROM player_registration WHERE club_id = ? "
			+ "AND competition_id = 'ELS' AND state = 'registered' ORDER BY player_id LIMIT 8;",
			[club]):
		var pid := str(row["player_id"])
		PLDatabase.execute(
			"UPDATE player_registration SET homegrown_club_id = '' "
			+ "WHERE club_id = ? AND competition_id = 'ELS' AND player_id = ?;", [club, pid])
		PLDatabase.execute(
			"UPDATE player SET nationality = 'Brazil', homegrown_club_id = '' WHERE id = ?;",
			[pid])
	PLDatabase.invalidate_caches()
	var tight := {"blocks": []}
	WikiTeamRoster.append_registration(tight, club)
	var tight_kv := _kv_of(tight)
	assert_eq(str(tight_kv.get("NON-LOCAL", "")), "8 / MAX 9",
		"the Eliteserien roster hid the non-local cap: %s" % str(tight_kv.get("NON-LOCAL", "")))
	assert_false(tight_kv.has("HOMEGROWN"), "the Eliteserien roster drew a homegrown floor")
	assert_true(WikiTeamRoster.blocking_note("non_local_cap") != "STILL OVER THE CEILING",
		"the non-local cap blocking note is generic")
	assert_eq(MarketDealCopy.reason("non_local_cap"), "OVER THE NON-LOCAL CAP",
		"the non-local cap has no copy")
	var windows: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/market_windows.json"))
	assert_true(JSON.stringify(windows).contains("\"NOR\""), "the Transfer Hub has no NOR windows")
	assert_not_null(current, "the season closed early")


class PodiumScreen extends RefCounted:
	var touch := false
