extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_scotland_ux")
var CACHE_DIR := TestScratch.dir("cache_test_scotland_ux")
const SEED := 9261
const FULL := ["SPL", "SCH", "SL1", "SL2"]

var season = null


class StubState extends RefCounted:
	var rules := {}
	var wizard := {}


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
	season = TestDenmarkMint.create("Scottish UX", SEED, FULL, true, ["Scotland"])
	assert_not_null(season, "the Scottish UX season was not created")
	_finish()


func after_all() -> void:
	if season != null:
		season.close()
		season = null
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		return
	for name in DirAccess.get_files_at(SAVE_DIR):
		if name.ends_with(".sqlite"):
			DirAccess.remove_absolute(SAVE_DIR.path_join(name))


func _finish() -> void:
	TestSeasonMint.mark_finished(season)
	season.record.standings.recompute()
	TwoBandSplit.clear(season, "SPL")
	assert_true(TwoBandSplit.maybe_apply(season, "SPL"), "the Scottish split did not install")
	TestSeasonMint.mark_finished(season)
	season.record.standings.recompute()


func _short_name(competition_id: String) -> String:
	return str(PLDatabase.row(
		"SELECT short_name FROM competition WHERE id = ?;", [competition_id])
		.get("short_name", ""))


func _row(rows: Array, position: int) -> Dictionary:
	for raw in rows:
		var row: Dictionary = raw
		if int(row.get("position", 0)) == position:
			return row
	return {}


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


func test_the_scottish_setup_cascades_four_tiers() -> void:
	var choices := LeagueFloors.floor_choices("Scotland")
	var ids: Array = []
	for raw in choices:
		var choice: Dictionary = raw
		ids.append(str(choice.get("id", "")))
	assert_eq(ids, ["", "SPL", "SCH", "SL1", "SL2"],
		"the Scottish setup does not offer the four-tier cascade")
	assert_eq(str((choices[3] as Dictionary).get("label", "")),
		"3 LEAGUES · SCOTTISH PREMIERSHIP, SCOTTISH CHAMPIONSHIP, SCOTTISH LEAGUE ONE",
		"League One carries the wrong setup label")
	assert_eq(str((choices[4] as Dictionary).get("label", "")),
		"4 LEAGUES · SCOTTISH PREMIERSHIP, SCOTTISH CHAMPIONSHIP, SCOTTISH LEAGUE ONE, SCOTTISH LEAGUE TWO",
		"League Two carries the wrong setup label")
	assert_eq(LeagueFloors.floor_set({"Scotland": "SL2"}), FULL,
		"picking League Two does not close up all four tiers")
	var screen := StubScreen.new()
	screen.state.wizard = {"floors": {"Scotland": "SPL"}, "competitions": ["SPL"]}
	LeagueWizardActions.set_floor(screen, "Scotland", "SL1")
	assert_eq(screen.state.wizard["competitions"], ["SPL", "SCH", "SL1"],
		"League One did not cascade its top-down slice")
	LeagueWizardActions.set_floor(screen, "Scotland", "SL2")
	assert_eq(screen.state.wizard["competitions"], FULL,
		"League Two did not cascade the full pyramid")
	LeagueWizardActions.set_floor(screen, "Scotland", "")
	assert_eq(screen.state.wizard["competitions"], [],
		"clearing Scotland left a tier behind")
	screen.free()


func test_the_league_switcher_names_the_scottish_lower_tiers() -> void:
	for cid in ["SPL", "SCH", "SL1", "SL2", "SCUP", "SLC"]:
		assert_eq(str(LeagueCompetitionLabels.NARROW_LABELS.get(cid, "")), cid,
			"%s has no narrow switcher label" % cid)
	for cid in ["SL1", "SL2"]:
		var row := {"id": cid, "short_name": _short_name(cid)}
		assert_eq(LeagueCompetitionLabels.competition_code(row), cid,
			"%s does not read its switcher code" % cid)
		assert_eq(LeagueCompetitionLabels.competition_chip_label(row, 44.0), cid,
			"%s chip does not read %s on a phone" % [cid, cid])


func test_the_scottish_table_bands_and_legends_read_each_tier() -> void:
	var spl: Dictionary = season.save.rules_for("SPL")
	assert_eq(LeagueTableChrome.bands_for(spl, "SPL"),
		["ucl", "uecl", "barrage", "relegation"], "the Premiership legend is wrong")
	var sch: Dictionary = season.save.rules_for("SCH")
	assert_eq(LeagueTableChrome.bands_for(sch, "SCH"),
		["promotion", "playoff", "barrage", "relegation"], "the Championship legend is wrong")
	assert_eq(LeagueTableChrome.labels_for(LeagueTableChrome.bands_for(sch, "SCH"), true),
		["UP", "PLO", "BARR", "REL"], "the Championship phone legend is wrong")
	var sl1: Dictionary = season.save.rules_for("SL1")
	assert_eq(LeagueTableChrome.bands_for(sl1, "SL1"),
		["promotion", "playoff", "barrage", "relegation"], "the League One legend is wrong")
	assert_eq(LeagueTableChrome.labels_for(LeagueTableChrome.bands_for(sl1, "SL1"), true),
		["UP", "PLO", "BARR", "REL"], "the League One phone legend is wrong")
	var sl2: Dictionary = season.save.rules_for("SL2")
	assert_eq(LeagueTableChrome.bands_for(sl2, "SL2"),
		["promotion", "playoff", "relegation"], "the League Two legend is wrong")
	assert_eq(LeagueTableChrome.labels_for(LeagueTableChrome.bands_for(sl2, "SL2"), true),
		["UP", "PLO", "REL"], "the League Two phone legend is wrong")
	var sch_zone := func(position: int) -> String:
		return LeagueTableChrome.zone_for(
			{"competition_id": "SCH", "position": position, "club_id": "X"}, sch)
	assert_eq([sch_zone.call(1), sch_zone.call(2), sch_zone.call(4), sch_zone.call(9),
		sch_zone.call(10)], ["promotion", "playoff", "playoff", "barrage", "relegation"],
		"the Championship bands are misplaced")
	var sl1_zone := func(position: int) -> String:
		return LeagueTableChrome.zone_for(
			{"competition_id": "SL1", "position": position, "club_id": "X"}, sl1)
	assert_eq([sl1_zone.call(1), sl1_zone.call(2), sl1_zone.call(4), sl1_zone.call(9),
		sl1_zone.call(10)], ["promotion", "playoff", "playoff", "barrage", "relegation"],
		"the League One bands are misplaced")
	var sl2_zone := func(position: int) -> String:
		return LeagueTableChrome.zone_for(
			{"competition_id": "SL2", "position": position, "club_id": "X"}, sl2)
	assert_eq([sl2_zone.call(1), sl2_zone.call(2), sl2_zone.call(4), sl2_zone.call(10)],
		["promotion", "playoff", "playoff", "relegation"],
		"the League Two bands are misplaced")


func test_the_scottish_rules_notes_call_the_lower_playoff() -> void:
	var sl1 := CompetitionProjectionRules.describe(season, "SL1")
	var l1_notes: Array = sl1.get("special", [])
	assert_true(l1_notes.has("SPFL LOWER PLAY-OFF · UPPER 9TH v LOWER 2ND–4TH · TWO LEGS"),
		"League One lost its lower play-off callout")
	assert_true(l1_notes.has("SPFL LOWER PLAY-OFF · LOWER WINNER SWAPS WITH UPPER 9TH"),
		"League One lost the swap callout")
	assert_true(l1_notes.has("RELEGATION HANDS THE BOTTOM PLACES TO SL2"),
		"League One lost its drop to League Two")
	var sl2 := CompetitionProjectionRules.describe(season, "SL2")
	var l2_notes: Array = sl2.get("special", [])
	assert_true(l2_notes.has("SPFL LOWER PLAY-OFF · UPPER 9TH v LOWER 2ND–4TH · TWO LEGS"),
		"League Two lost the lower play-off callout")
	assert_true(l2_notes.has("SPFL LOWER PLAY-OFF · LOWER WINNER SWAPS WITH UPPER 9TH"),
		"League Two lost the swap callout")
	assert_true(l2_notes.has("SPFL LEAGUE TWO · CLOSED FLOOR OF 1"),
		"League Two lost its closed-floor callout")
	assert_false(l2_notes.has("RELEGATION HANDS THE BOTTOM PLACES TO SL1"),
		"League Two claims a tier it does not have")
	var sch := CompetitionProjectionRules.describe(season, "SCH")
	var ch_notes: Array = sch.get("special", [])
	assert_true(ch_notes.has("SPFL PLAY-OFF LADDER · 2ND–4TH · FINAL VS PREMIERSHIP 11TH"),
		"the Championship lost its promotion ladder callout")
	assert_true(ch_notes.has("SPFL LOWER PLAY-OFF · UPPER 9TH v LOWER 2ND–4TH · TWO LEGS"),
		"the Championship lost the lower play-off callout")
	assert_true(ch_notes.has("RELEGATION HANDS THE BOTTOM PLACES TO SL1"),
		"the Championship lost its drop to League One")


func test_the_scottish_rules_sheet_fits_desktop_and_phone() -> void:
	var screen := StubScreen.new()
	screen.season = season
	for target in ["SCH", "SL1", "SL2"]:
		screen.state.rules = {"target": target, "club_id": "", "rank": 0, "cups": {},
			"playoff": ""}
		for touch in [false, true]:
			screen.touch = touch
			var vp: Vector2 = Vector2(411, 914) if touch else Vector2(1280, 760)
			var sheet := LeagueRulesSheet.new()
			var view := sheet.view(screen)
			var font: Font = UiTheme.medium()
			var notes := 0
			for raw in sheet.layout(vp, view):
				var item: Dictionary = raw
				var rect: Rect2 = item["rect"]
				if bool(item.get("pinned", false)):
					continue
				assert_lte(rect.end.x, vp.x + 0.01,
					"%s rules item runs past %s: %s" % [target, vp, str(item.get("label", ""))])
				if str(item.get("kind", "")) == "note":
					notes += 1
					var label := str(item.get("label", ""))
					assert_lte(font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1,
						maxi(UiTheme.font_size(&"TypeCaption"), ChromeDensity.min_units())).x, rect.size.x,
						"a %s note runs past its column at %s: %s" % [target, vp, label])
			assert_gt(notes, 2, "the %s rules sheet lost its notes" % target)
			sheet.board.free()
	screen.free()


func test_the_scottish_projection_marks_inactive_lower_tiers() -> void:
	_set_actives(["SPL", "SCH"])
	var sch := CompetitionProjection.project(season, "SCH")
	var rows: Array = sch.get("rows", [])
	var ninth := _row(rows, 9)
	var tenth := _row(rows, 10)
	assert_true(bool(ninth.get("provisional", false)),
		"the Championship ninth is not provisional without League One")
	assert_eq(str(ninth.get("band", "")), "barrage",
		"the Championship ninth lost its barrage band")
	assert_true(str(ninth.get("reason", "")).contains("LINKED TIER INACTIVE"),
		"the Championship ninth lost its inactive-tier label")
	assert_true(bool(tenth.get("provisional", false)),
		"the Championship tenth is not provisional without League One")
	assert_true(str(tenth.get("label", "")).contains("LINKED TIER INACTIVE"),
		"the Championship tenth lost its inactive-tier label")
	assert_true(str(tenth.get("reason", "")).contains("SL1"),
		"the Championship tenth does not name the inactive tier")
	_set_actives(["SPL", "SCH", "SL1"])
	var sl1 := CompetitionProjection.project(season, "SL1")
	var l1_rows: Array = sl1.get("rows", [])
	var l1_ninth := _row(l1_rows, 9)
	var l1_tenth := _row(l1_rows, 10)
	assert_true(bool(l1_ninth.get("provisional", false)),
		"League One ninth is not provisional without League Two")
	assert_true(str(l1_ninth.get("reason", "")).contains("LINKED TIER INACTIVE"),
		"League One ninth lost its inactive-tier label")
	assert_true(bool(l1_tenth.get("provisional", false)),
		"League One tenth is not provisional without League Two")
	assert_true(str(l1_tenth.get("label", "")).contains("LINKED TIER INACTIVE"),
		"League One tenth lost its inactive-tier label")
	assert_true(str(l1_tenth.get("reason", "")).contains("SL2"),
		"League One tenth does not name the inactive tier")
	_set_actives(FULL)


func test_the_lower_playoff_bracket_and_podium_render() -> void:
	var summary := LeagueSeasonSummary.build(season)
	var brackets: Dictionary = summary.get("playoffs", {})
	assert_true(brackets.has("SL1"), "the summary lost League One's lower bracket")
	assert_true(brackets.has("SL2"), "the summary lost League Two's lower bracket")
	var sl1: Dictionary = brackets["SL1"]
	var lines := LeaguePodiumModel.playoff_lines(sl1, season.save.rules_for("SL1"))
	assert_gt(lines.size(), 4, "the League One podium lost its bracket ties")
	var joined := "\n".join(PackedStringArray(lines))
	assert_true(joined.contains("SEMI-FINAL 1"), "the podium lost semi-final 1")
	assert_true(joined.contains("SEMI-FINAL 2"), "the podium lost semi-final 2")
	assert_true(joined.contains("FINAL"), "the podium lost the final")
	assert_true(joined.contains("LOWER WINNER SWAPS WITH UPPER 9TH"),
		"the podium lost the swap note")
	var sheet := LeaguePodiumSheet.new()
	for touch in [false, true]:
		var vp: Vector2 = Vector2(411, 914) if touch else Vector2(1280, 760)
		sheet.layout(vp, {"summary": summary, "touch": touch})
		var font: Font = UiTheme.medium()
		var texts: Array = _label_texts(sheet.body)
		for line in lines:
			var found := false
			for raw in texts:
				var text := str(raw)
				if text == str(line) or (touch and text.ends_with("…")
						and str(line).begins_with(text.substr(0, text.length() - 1))):
					found = true
					assert_lte(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1,
						ChromeDensity.read_size(10)).x, maxf(vp.x - 48.0, 1.0),
						"a bracket line clips on %s: %s" % [vp, text])
					break
			assert_true(found, "the podium dropped a bracket line on %s: %s" % [vp, str(line)])
	sheet.body.free()


func _label_texts(node: Node) -> Array:
	var out: Array = []
	for child in node.get_children():
		if child is Label:
			out.append((child as Label).text)
		out.append_array(_label_texts(child))
	return out


func _member_tiers(competition_id: String, role: String) -> Dictionary:
	var out := {}
	for row in PLDatabase.rows(
			"SELECT c.competition_id AS comp, COUNT(*) AS n FROM competition_member m "
			+ "JOIN club c ON c.id = m.member_id WHERE m.competition_id = ? AND m.role = ? "
			+ "AND m.member_kind = 'club' GROUP BY 1;", [competition_id, role]):
		out[str(row["comp"])] = int(row["n"])
	return out


func test_the_scottish_cup_views_and_pools_ship() -> void:
	assert_eq(_member_tiers("SCUP", "R1"),
		{"SCH": 10, "SCUP": 10, "SL1": 10, "SL2": 10},
		"the Scottish Cup opening round field is wrong")
	assert_eq(_member_tiers("SCUP", "R32"), {"SPL": 12},
		"the Scottish Cup round of 32 field is wrong")
	assert_eq(_member_tiers("SLC", "R1"), {"SCH": 10, "SL1": 5, "SPL": 7},
		"the League Cup opening round field is wrong")
	assert_eq(_member_tiers("SLC", "R16"), {"SPL": 5},
		"the League Cup UEFA bye field is wrong")
	for cid in ["SCUP", "SLC"]:
		var view := LeagueCupView.cup(season, cid, "R1")
		assert_false(bool(view.get("inactive", true)), "%s cup view is inactive" % cid)
		var rounds: Array = view.get("rounds", [])
		assert_eq(rounds.size(), 6 if cid == "SCUP" else 5,
			"%s view lost a round" % cid)
		assert_eq(str((rounds[0] as Dictionary)["id"]), "R1",
			"%s view opens on the wrong round" % cid)
		var first: Dictionary = rounds[0]
		assert_eq(int(first.get("count", 0)), 20 if cid == "SCUP" else 11,
			"%s opening round tie count is wrong" % cid)
		var tier_mix := {}
		for raw in view.get("ties", []):
			var tie: Dictionary = raw
			for side in ["home", "away"]:
				assert_true(str(tie.get("%s_name" % side, "")) != "",
					"%s tie lost a club name" % cid)
				var comp := str(PLDatabase.row(
					"SELECT competition_id FROM club WHERE id = ?;", [str(tie.get(side, ""))])
					.get("competition_id", ""))
				tier_mix[comp] = int(tier_mix.get(comp, 0)) + 1
		if cid == "SCUP":
			assert_eq(tier_mix, {"SCH": 10, "SCUP": 10, "SL1": 10, "SL2": 10},
				"the Scottish Cup opening round lost a tier")
		else:
			assert_eq(tier_mix, {"SCH": 10, "SL1": 5, "SPL": 7},
				"the League Cup opening round lost a tier")
		assert_false(str(view.get("field", "")).contains("STUB"),
			"%s view lists a stub club" % cid)


func test_the_scottish_encyclopedia_pages_name_every_tier() -> void:
	for cid in ["SCUP", "SLC"]:
		var cup := WikiCup.page(cid)
		assert_eq(str(cup.get("title", "")), _short_name(cid).to_upper(),
			"%s encyclopedia page lost its title" % cid)
	var index: Array = WikiCompetitions.index("SL1")["items"]
	var shorts := {}
	for raw in index:
		var item: Dictionary = raw
		shorts[str(item.get("short", ""))] = str(item.get("country", ""))
	for label in ["SCOTTISH LEAGUE ONE", "SCOTTISH LEAGUE TWO", "SCOTTISH CUP",
			"SCOTTISH LEAGUE CUP"]:
		assert_true(shorts.has(label), "the competition index lost %s" % label)
