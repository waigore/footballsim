extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_sweden_ux")
var CACHE_DIR := TestScratch.dir("cache_test_sweden_ux")
const SEED := 2367
const SNAP := "_sweden_ux.sqlite"
const FULL := ["ASV", "SUP"]

var season = null
var _restores := 0


class StubState extends RefCounted:
	var rules := {}
	var wizard := {}
	var market_pages := {}
	var loan_pick := ""


class StubScreen extends Node:
	var state := StubState.new()
	var season = null
	var touch := false
	var save = null

	func refresh() -> void:
		pass


func before_all() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	season = TestSwedenMint.create("Sweden UX", SEED, FULL, true, ["Sweden"])
	assert_not_null(season, "the Swedish UX season was not created")
	TestSeasonMint.snapshot(season, SAVE_DIR, SNAP)


func after_all() -> void:
	TestSwedenProbe.bind_save(null)
	if season != null:
		season.close()
		season = null
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _fresh():
	_restores += 1
	season = TestSeasonMint.restore(SAVE_DIR, "sweden-ux-%d" % _restores, SNAP, season)
	assert_not_null(season, "the Swedish UX season did not restore")
	TestSwedenProbe.bind_save(season.save)
	TestSwedenProbe.invalidate()
	return season


func _club_row(competition_id: String) -> Dictionary:
	return PLDatabase.row(
		"SELECT id, name FROM club WHERE competition_id = ? AND stub = 0 ORDER BY id LIMIT 1;",
		[competition_id])


func _kv_of(out: Dictionary) -> Dictionary:
	var values := {}
	for block in out.get("blocks", []):
		for item in (block as Dictionary).get("items", []):
			var pair: Array = item
			values[str(pair[0])] = str(pair[1])
	return values


func _set_actives(keep: Array) -> void:
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for cid in FULL:
		PLDatabase.execute(
			"UPDATE save_competition SET active = ? WHERE competition_id = ?;",
			[1 if keep.has(cid) else 0, str(cid)])
	PLDatabase.transaction("COMMIT;")
	season.save.put_meta("competitions", ",".join(PackedStringArray(keep)))
	season.save.reload()
	season.rules_by = season.save.rules_by
	season.rules = season.save.rules
	season.record.standings.recompute()
	PLDatabase.invalidate_caches()


func test_the_swedish_setup_and_labels_ship() -> void:
	var short := {"ASV": "ALLSVENSKAN", "SUP": "SUPERETTAN", "SVC": "SVENSKA CUPEN"}
	for cid in short.keys():
		assert_eq(str(WikiCompetitions.SHORT.get(cid, "")), str(short[cid]),
			"%s has no encyclopedia short label" % cid)
	var narrow := {"ASV": "SWE", "SUP": "SWE2", "SVC": "SVC"}
	for cid in narrow.keys():
		assert_eq(str(LeagueCompetitionLabels.NARROW_LABELS.get(cid, "")), str(narrow[cid]),
			"%s has no narrow picker label" % cid)
	for cid in ["ASV", "SUP"]:
		var row := {"id": cid, "short_name": str(short[cid])}
		assert_eq(LeagueCompetitionLabels.competition_code(row), str(narrow[cid]),
			"%s does not read its switcher code" % cid)
		assert_eq(LeagueCompetitionLabels.competition_chip_label(row, 44.0), str(narrow[cid]),
			"%s chip does not read %s on a phone" % [cid, str(narrow[cid])])
	var choices := LeagueFloors.floor_choices("Sweden")
	assert_eq(choices.size(), 3, "Sweden does not ship its two floors and OFF")
	assert_eq(str((choices[1] as Dictionary).get("label", "")),
		"1 LEAGUE · ALLSVENSKAN", "the Swedish top floor label is wrong")
	assert_eq(str((choices[2] as Dictionary).get("label", "")),
		"2 LEAGUES · ALLSVENSKAN, SUPERETTAN", "the Swedish second floor label is wrong")
	assert_eq(LeagueFloors.floor_set({"Sweden": "SUP"}), FULL,
		"picking Superettan does not close up Allsvenskan")
	assert_true(LeagueFloors.cups_eligible("Sweden", {"Sweden": "SUP"}),
		"the Swedish floor cannot turn its cups on")
	var screen := StubScreen.new()
	screen.state.wizard = {"floors": {"Sweden": "ASV"}, "competitions": ["ASV"]}
	LeagueWizardActions.set_floor(screen, "Sweden", "SUP")
	assert_eq(screen.state.wizard["competitions"], FULL,
		"Superettan did not cascade Allsvenskan")
	LeagueWizardActions.set_floor(screen, "Sweden", "")
	assert_eq(screen.state.wizard["competitions"], [],
		"clearing Sweden left a tier behind")
	screen.free()
	var index: Array = WikiCompetitions.index("ASV").get("items", [])
	var shorts := {}
	for raw in index:
		var item: Dictionary = raw
		shorts[str(item.get("short", ""))] = str(item.get("country", ""))
	for label in short.keys():
		var wanted := str(short[label])
		assert_true(shorts.has(wanted), "the competition index lost %s" % wanted)
		if wanted != "SVENSKA CUPEN":
			assert_eq(str(shorts[wanted]), "Sweden",
				"%s is not filed under Sweden" % wanted)


func test_the_swedish_table_bands_and_legend_read_the_two_stage_playoff() -> void:
	var current = _fresh()
	var asv: Dictionary = current.save.rules_for("ASV")
	assert_eq(LeagueTableChrome.bands_for(asv, "ASV"),
		["ucl", "uecl", "barrage", "relegation"], "the Allsvenskan legend is wrong")
	assert_eq(LeagueTableChrome.labels_for(LeagueTableChrome.bands_for(asv, "ASV"), true, "ASV"),
		["UCL", "UECL", "PLO", "REL"], "the Allsvenskan phone legend is wrong")
	assert_eq(LeagueTableChrome.labels_for(LeagueTableChrome.bands_for(asv, "ASV"), false, "ASV"),
		["UCL", "UECL", "PLAY-OFF", "RELEGATION"], "the Allsvenskan wide legend is wrong")
	var sup: Dictionary = current.save.rules_for("SUP")
	assert_eq(LeagueTableChrome.bands_for(sup, "SUP"),
		["promotion", "playoff", "relegation"], "the Superettan legend is wrong")
	assert_eq(LeagueTableChrome.labels_for(LeagueTableChrome.bands_for(sup, "SUP"), true, "SUP"),
		["UP", "PLO", "REL"], "the Superettan phone legend is wrong")
	assert_eq(LeagueTableChrome.labels_for(LeagueTableChrome.bands_for(sup, "SUP"), false, "SUP"),
		["UP", "PLAY-OFF", "RELEGATION"], "the Superettan wide legend is wrong")
	var asv_zone := func(position: int) -> String:
		return LeagueTableChrome.zone_for(
			{"competition_id": "ASV", "position": position, "club_id": "X"}, asv)
	assert_eq([asv_zone.call(1), asv_zone.call(2), asv_zone.call(3), asv_zone.call(13),
		asv_zone.call(14), asv_zone.call(15), asv_zone.call(16)],
		["ucl", "uecl", "uecl", "", "barrage", "relegation", "relegation"],
		"the Allsvenskan bands are misplaced")
	var sup_zone := func(position: int) -> String:
		return LeagueTableChrome.zone_for(
			{"competition_id": "SUP", "position": position, "club_id": "X"}, sup)
	assert_eq([sup_zone.call(1), sup_zone.call(2), sup_zone.call(3), sup_zone.call(4),
		sup_zone.call(5), sup_zone.call(15), sup_zone.call(16)],
		["promotion", "promotion", "playoff", "playoff", "", "relegation", "relegation"],
		"the Superettan bands are misplaced")


func test_the_swedish_rules_notes_and_cross_cycle_source_caption() -> void:
	var current = _fresh()
	var asv := TestSwedenProbe.projection_describe(current, "ASV")
	assert_eq(asv.get("tiebreakers", []), ["POINTS", "GOAL DIFFERENCE", "GOALS FOR",
		"HEAD-TO-HEAD POINTS", "HEAD-TO-HEAD GOAL DIFFERENCE", "HEAD-TO-HEAD GOALS FOR",
		"CLUB NAME"], "the Allsvenskan RULES lost the SvFF order")
	var asv_notes: Array = asv.get("special", [])
	assert_true(asv_notes.has("SVFF · GOAL DIFFERENCE AND GOALS FOR BEFORE HEAD-TO-HEAD"),
		"the Allsvenskan RULES is silent on the SvFF order")
	assert_true(asv_notes.has("CALENDAR-YEAR SEASON · APRIL TO NOVEMBER · ROLLS IN DECEMBER"),
		"the Allsvenskan RULES is silent on the calendar-year season")
	assert_true(asv_notes.has("SVFF HEMMAFOSTRADE · MATCHDAY SQUAD MIN 50% HOMEGROWN "
		+ "· MAX 9 NON-HOMEGROWN"),
		"the Allsvenskan RULES is silent on the homegrown rule")
	assert_true(asv_notes.has("ALLSVENSKAN 14TH PLAYS THE SUPERETTAN PLAY-OFF WINNER "
		+ "OVER TWO LEGS"), "the Allsvenskan RULES is silent on its play-off")
	var sup := TestSwedenProbe.projection_describe(current, "SUP")
	var sup_notes: Array = sup.get("special", [])
	assert_true(sup_notes.has("SUPERETTAN · 3RD V 4TH PRELIMINARY → ALLSVENSKAN 14TH FINAL "
		+ "· BOTH TWO-LEGGED"), "the Superettan RULES lost its two-stage play-off")
	assert_true(sup_notes.has("SVFF HEMMAFOSTRADE · MATCHDAY SQUAD MIN 50% HOMEGROWN "
		+ "· MAX 9 NON-HOMEGROWN"),
		"the Superettan RULES is silent on the homegrown rule")
	var source := ""
	for note in (asv.get("continental", {}) as Dictionary).get("notes", []):
		if str(note).begins_with("SOURCE · ASV"):
			source = str(note)
	assert_true(source.contains("FINAL TABLE") and source.contains("SVC")
		and source.contains("WINNER"),
		"the Allsvenskan UEFA block hid its cross-cycle source: %s" % source)
	var screen := StubScreen.new()
	screen.season = current
	screen.state.rules = {"target": "SUP", "club_id": "", "rank": 0, "cups": {}, "playoff": ""}
	var sheet := LeagueRulesSheet.new()
	for touch in [false, true]:
		screen.touch = touch
		var vp: Vector2 = Vector2(411, 914) if touch else Vector2(1280, 760)
		var view := sheet.view(screen)
		var labels: Array = []
		for raw in sheet.layout(vp, view):
			var item: Dictionary = raw
			if str(item.get("kind", "")) == "note" or str(item.get("kind", "")) == "caption":
				labels.append(str(item.get("label", "")))
		var joined := "\n".join(PackedStringArray(labels))
		assert_true(joined.contains("TIEBREAK · POINTS › GOAL DIFFERENCE › GOALS FOR"),
			"the Superettan rules sheet lost its tiebreak caption")
		assert_true(joined.contains("SVFF HEMMAFOSTRADE"),
			"the Superettan rules sheet lost the homegrown note")
		assert_true(joined.contains("SUPERETTAN · 3RD V 4TH PRELIMINARY"),
			"the Superettan rules sheet lost its two-stage play-off")
	sheet.board.free()
	screen.free()


func test_the_swedish_calendar_year_appears_on_the_hub_and_encyclopedia() -> void:
	var current = _fresh()
	var year := TestSwedenMint.label_of(current.save, TestSwedenMint.hemisphere_sweden())
	assert_eq(year.length(), 4, "the Sweden label is not a calendar year: %s" % year)
	assert_eq(str(current.state().get("season_label", "")), year,
		"the Sweden hub state kept the August–May season label")
	for pair in [["ASV", "ALLSVENSKAN"], ["SUP", "SUPERETTAN"]]:
		var eyebrow := str(TestSwedenProbe.wiki_league_page(str(pair[0])).get("eyebrow", ""))
		assert_true(eyebrow.ends_with(year),
			"the %s encyclopedia page did not read %s: %s" % [str(pair[0]), year, eyebrow])
		assert_true(eyebrow.contains(str(pair[1])),
			"the %s eyebrow lost its name: %s" % [str(pair[0]), eyebrow])
	TestSwedenProbe.bind_save(null)
	for comp_id in ["ASV", "SUP"]:
		var eyebrow := str(TestSwedenProbe.wiki_league_page(comp_id).get("eyebrow", ""))
		assert_true(eyebrow.ends_with("2026"),
			"the %s encyclopedia page hid its calendar year: %s" % [comp_id, eyebrow])


func test_the_svff_matchday_homegrown_cue_reads_on_the_briefing_and_squad() -> void:
	var current = _fresh()
	var club_row := _club_row("ASV")
	var club := str(club_row.get("id", ""))
	assert_true(club != "", "no Allsvenskan club was seeded")
	var summary := WikiRegistration.summary(club)
	assert_false(summary.is_empty(), "the Allsvenskan club has no registration summary")
	assert_eq(WikiRegistration.sweden_lines(summary, club), [
		["MATCHDAY", "MIN 50% HOMEGROWN · MAX 9 NON-HOMEGROWN", false]],
		"the SvFF registration cue is wrong")
	var roster := {"blocks": []}
	WikiTeamRoster.append_registration(roster, club)
	var kv := _kv_of(roster)
	assert_false(kv.has("MATCHDAY"),
		"the Allsvenskan roster still printed the static SvFF matchday rule")
	assert_true(kv.is_empty(),
		"a comfortable Allsvenskan roster printed a summary: %s" % str(kv))
	var other_row: Dictionary = PLDatabase.row(
		"SELECT id, name FROM club WHERE competition_id = 'ASV' AND stub = 0 "
		+ "AND id <> ? ORDER BY id LIMIT 1;", [club])
	var other := str(other_row.get("id", ""))
	var starter_row: Dictionary = PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? ORDER BY id LIMIT 1;", [club])
	var starter := str(starter_row.get("id", ""))
	assert_true(starter != "", "the Allsvenskan club has no players")
	PLDatabase.execute(
		"UPDATE player SET nationality = 'Brazil', homegrown_club_id = '' WHERE id = ?;",
		[starter])
	var non_homegrown := MarketSweden.non_homegrown_ids(club)
	assert_true(non_homegrown.has(starter), "the foreign starter is not non-homegrown")
	var line := PreMatchModel.cap_notice("ASV",
		{"id": club, "name": str(club_row.get("name", ""))},
		{"id": other, "name": str(other_row.get("name", ""))},
		[{"id": starter}], [])
	assert_eq(line, "SvFF matchday rule: at least 50% homegrown, max 9 non-homegrown — "
		+ "%s start 1, %s start 0." % [str(club_row.get("name", "")),
			str(other_row.get("name", ""))],
		"the pre-match briefing lost the SvFF matchday cue")
	assert_eq(PreMatchModel.cap_notice("PL", {"id": club, "name": "X"},
		{"id": other, "name": "Y"}, [], []), "",
		"the SvFF cue leaked into England")
	assert_not_null(current, "the season closed early")


func test_the_swedish_playoff_podium_lines_and_skip_note() -> void:
	var current = _fresh()
	TestSeasonMint.mark_finished(current)
	var payload := TestSwedenMint.settle_build(current)
	var bracket: Variant = (payload.get("playoffs", {}) as Dictionary).get("SUP", {})
	assert_true(bracket is Dictionary and not (bracket as Dictionary).is_empty(),
		"the Swedish two-stage play-off did not build")
	var rounds: Array = (bracket as Dictionary).get("rounds", [])
	var names: Array = []
	for row in rounds:
		names.append(str((row as Dictionary).get("name", "")))
	assert_eq(names, ["PRELIMINARY ROUND", "FINAL"], "the Swedish play-off shape moved")
	var lines := LeaguePodiumModel.playoff_lines(bracket, current.save.rules_for("SUP"))
	var joined := "\n".join(PackedStringArray(lines))
	assert_true(joined.contains("SUPERETTAN 3RD v 4TH → ALLSVENSKAN 14TH · TWO LEGS"),
		"the podium lost the two-stage play-off shape")
	assert_true(joined.contains("PRELIMINARY ROUND"), "the podium lost the preliminary round")
	assert_true(joined.contains("FINAL"), "the podium lost the final")
	assert_true(joined.contains("AGG") and joined.contains("LEG 1") and joined.contains("LEG 2"),
		"the podium lost a two-leg line")
	assert_true(joined.contains("GOES UP") or joined.contains("STAYS UP"),
		"the podium lost its outcome line")
	var section_asv := {
		"id": "ASV", "name": "Allsvenskan", "short": "ALLSVENSKAN",
		"champion": {"club": "Allsvenskan Club", "club_id": "SWE-POD-0", "points": 60},
		"runner_up": {"club": "Runner", "club_id": "SWE-POD-1", "points": 55},
		"europe": [], "relegated": [], "rules": current.save.rules_for("ASV"), "table": [],
	}
	var section_sup := {
		"id": "SUP", "name": "Superettan", "short": "SUPERETTAN",
		"champion": {"club": "Superettan Club", "club_id": "SWE-POD-2", "points": 58},
		"runner_up": {"club": "Runner Two", "club_id": "SWE-POD-3", "points": 52},
		"europe": [], "relegated": [], "rules": current.save.rules_for("SUP"), "table": [],
	}
	var summary := {"competitions": [section_asv, section_sup], "cups": [],
		"playoffs": {"SUP": bracket}}
	var sheet := LeaguePodiumSheet.new()
	for touch in [false, true]:
		var vp: Vector2 = Vector2(411, 914) if touch else Vector2(1280, 760)
		sheet.layout(vp, {"summary": summary, "touch": touch})
		var texts: Array = []
		_collect_texts(sheet.body, texts)
		var rendered := "\n".join(PackedStringArray(texts))
		assert_true(rendered.contains("PRELIMINARY ROUND"),
			"the podium sheet lost the preliminary round on %s" % vp)
		if not touch:
			assert_true(rendered.contains("GOES UP") or rendered.contains("STAYS UP")
				or rendered.contains("GOES DOWN"),
				"the podium sheet lost the play-off outcome on %s" % vp)
	sheet.body.free()
	var lone_section: Dictionary = section_asv.duplicate(true)
	lone_section["champion"] = {"club": "Allsvenskan Club", "club_id": "SWE-POD-0",
		"points": 60}
	var lone := {"competitions": [lone_section], "cups": [], "playoffs": {}}
	var lone_sheet := LeaguePodiumSheet.new()
	for touch in [false, true]:
		var vp: Vector2 = Vector2(411, 914) if touch else Vector2(1280, 760)
		lone_sheet.layout(vp, {"summary": lone, "touch": touch})
		var texts: Array = []
		_collect_texts(lone_sheet.body, texts)
		var rendered := "\n".join(PackedStringArray(texts))
		assert_true(rendered.contains("SUPERETTAN INACTIVE"),
			"the podium sheet lost the Allsvenskan-only skip note on %s" % vp)
	lone_sheet.body.free()
	_set_actives(["ASV"])
	var asv := TestSwedenProbe.projection_describe(current, "ASV")
	assert_true((asv.get("special", []) as Array).has(
		"SUPERETTAN INACTIVE · ALLSVENSKAN PLAY-OFF SKIPPED"),
		"the Allsvenskan RULES lost its Allsvenskan-only skip note")
	_set_actives(FULL)


func _collect_texts(node: Node, out: Array) -> void:
	for child in node.get_children():
		if child is Label:
			out.append((child as Label).text)
		_collect_texts(child, out)


func test_the_svenska_cupen_surface_bills_the_strawberry_arena_final() -> void:
	var current = _fresh()
	assert_eq(LeagueCupActive.ids(current.save), ["SVC"],
		"the Swedish save activated a cup other than the Svenska Cupen")
	var cup := LeagueCupView.cup(current, "SVC", "F")
	assert_false(bool(cup.get("inactive", true)), "the Svenska Cupen view is inactive")
	var rounds: Array = cup.get("rounds", [])
	assert_eq(rounds.size(), 6, "the Svenska Cupen lost a round")
	var first_row: Dictionary = rounds[0]
	assert_eq(str(first_row.get("id", "")), "R1", "the Svenska Cupen opens on another round")
	assert_eq(int(first_row.get("count", 0)), 32,
		"the Svenska Cupen first round should have 32 ties")
	var final_row: Dictionary = rounds[rounds.size() - 1]
	assert_eq(str(final_row.get("id", "")), "F", "the Svenska Cupen season ends on another round")
	assert_true(str(final_row.get("venue", "")).contains("Strawberry Arena"),
		"the Svenska Cupen round rail lost the Strawberry Arena final")
	assert_eq(str(cup.get("qualification", "")), "WINNER QUALIFIES FOR · UEL · Q2",
		"the Svenska Cupen lost its European billing")
	assert_true(LeagueCupSheet.round_caption(final_row).contains("STRAWBERRY ARENA, SOLNA"),
		"the Svenska Cupen sheet round caption lost the final venue")
	var sheet_items := LeagueCupSheet.new().cup_layout(Vector2(1280, 760), cup)
	var cup_text: Array = []
	for raw in sheet_items:
		var item: Dictionary = raw
		if str(item.get("kind", "")) == "note" or str(item.get("kind", "")) == "field":
			cup_text.append(str(item.get("label", "")))
	var cup_joined := "\n".join(PackedStringArray(cup_text))
	assert_true(cup_joined.contains("WINNER QUALIFIES FOR · UEL · Q2"),
		"the Cup page lost its European billing")
	var drawn := LeagueCupView.draw(current, "SVC", "F")
	assert_true(str(drawn.get("venue", "")).contains("Strawberry Arena"),
		"the Svenska Cupen draw view lost the final venue")
	assert_true(WikiCup.draw_note("SVC", "F").contains("STRAWBERRY ARENA, SOLNA"),
		"the encyclopedia lost the Svenska Cupen final venue")
	var facts := WikiCup.facts("SVC", "R1", {}, false)
	assert_eq(_fact(facts, "ROUNDS"), "6", "the Svenska Cupen is not six rounds")
	assert_eq(_fact(facts, "LEGS"), "ONE", "the Svenska Cupen first round reads two legs")
	assert_eq(_fact(facts, "EXTRA TIME"), "YES", "the Svenska Cupen lost extra time")
	assert_eq(str(WikiCup.page("SVC").get("title", "")), "SVENSKA CUPEN",
		"the Svenska Cupen encyclopedia lost its title")


func _fact(items: Array, key: String) -> String:
	for item in items:
		if str((item as Array)[0]) == key:
			return str((item as Array)[1])
	return ""


func test_the_swedish_transfer_hub_windows_ship() -> void:
	var current = _fresh()
	var summer := TestSwedenProbe.market_state("2026-07-10", "SWE")
	assert_true(bool(summer.get("open", false)), "the SWE summer window is shut on 10 July")
	assert_eq(str(summer.get("opens_on", "")), "2026-07-07", "the SWE summer window opens late")
	assert_eq(str(summer.get("closes_on", "")), "2026-08-31", "the SWE summer window closes early")
	var winter := TestSwedenProbe.market_state("2027-02-10", "SWE")
	assert_true(bool(winter.get("open", false)), "the SWE winter window is shut on 10 February")
	assert_eq(str(winter.get("opens_on", "")), "2027-01-29",
		"the SWE winter window opens late")
	assert_eq(str(winter.get("closes_on", "")), "2027-03-25",
		"the SWE winter window closes early")
	var windows := TestSwedenProbe.market_windows("2026-27", "SWE")
	assert_eq(windows.size(), 2, "the SWE association does not ship two windows")
	var screen := StubScreen.new()
	screen.season = current
	var hub := LeagueMarketView.hub(screen)
	var found: Dictionary = {}
	for raw in hub.get("windows", []):
		var row: Dictionary = raw
		if str(row.get("country", "")) == "SWE":
			found = row
	assert_false(found.is_empty(), "the Transfer Hub lost the SWE windows")
	assert_eq(str(found.get("code", "")), "SvFF", "the Transfer Hub lost the SvFF code")
	screen.free()
