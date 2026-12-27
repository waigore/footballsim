extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_switzerland_ux")
var CACHE_DIR := TestScratch.dir("cache_test_switzerland_ux")
const SEED := 2561
const PAIR := ["SSL", "SCL"]
const SNAP := "_swiss_ux.sqlite"

var season = null
var _restores := 0


class StubTable extends RefCounted:
	var league_tab := ""


class StubBook extends RefCounted:
	var table := StubTable.new()


class StubSheets extends RefCounted:
	var book := StubBook.new()


class StubState extends RefCounted:
	var rules := {}
	var market_pages := {}
	var market_menu := ""
	var loan_pick := ""


class StubScreen extends Node:
	var state := StubState.new()
	var season = null
	var mode := "rules"
	var touch := false
	var sheets := StubSheets.new()

	func refresh() -> void:
		pass


func before_all() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	GreeceSplitHarness.invalidate()
	season = TestSwissMint.create("Swiss UX", SEED, PAIR, true, ["Switzerland"], true)
	assert_not_null(season, "the Swiss UX season was not created")
	TestSeasonMint.snapshot(season, SAVE_DIR, SNAP)


func after_all() -> void:
	if season != null:
		season.close()
		season = null
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	GreeceSplitHarness.invalidate()


func _clean() -> void:
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		return
	for name in DirAccess.get_files_at(SAVE_DIR):
		if name.ends_with(".sqlite"):
			DirAccess.remove_absolute(SAVE_DIR.path_join(name))


func _fresh() -> void:
	_restores += 1
	season = TestSeasonMint.restore(SAVE_DIR, "swiss-ux-%d" % _restores, SNAP, season)
	assert_not_null(season, "the Swiss UX season did not restore")
	GreeceSplitHarness.bind_save(season.save)
	GreeceSplitHarness.invalidate()


func _ids(competition_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = ? AND stub = 0 ORDER BY id;",
			[competition_id]):
		out.append(str(row["id"]))
	return out


func _sui_ids(competition_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = ? AND country = 'SUI' AND stub = 0 "
			+ "ORDER BY id;", [competition_id]):
		out.append(str(row["id"]))
	return out


func _rank(competition_id: String, order: Array) -> void:
	PLDatabase.execute(
		"UPDATE league_table SET points = 100, gf = 10, ga = 10 WHERE competition_id = ?;",
		[competition_id])
	for i in range(order.size()):
		PLDatabase.execute(
			"UPDATE league_table SET points = ? WHERE club_id = ? AND competition_id = ?;",
			[900 - i, str(order[i]), competition_id])


func _vaduz_in_ssl() -> Dictionary:
	var vaduz := SwissCrossBorder.lie_club_id()
	var ssl_sui := _sui_ids("SSL")
	var out := str(ssl_sui[ssl_sui.size() - 1])
	PLDatabase.transaction("BEGIN TRANSACTION;")
	PLDatabase.execute("DELETE FROM league_table WHERE club_id IN (?, ?);", [vaduz, out])
	PLDatabase.execute("UPDATE club SET competition_id = 'SCL' WHERE id = ?;", [out])
	PLDatabase.execute("UPDATE club SET competition_id = 'SSL' WHERE id = ?;", [vaduz])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_table (club_id, competition_id, points) "
		+ "VALUES (?, 'SCL', 0);", [out])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_table (club_id, competition_id, points) "
		+ "VALUES (?, 'SSL', 0);", [vaduz])
	PLDatabase.transaction("COMMIT;")
	PLDatabase.invalidate_caches()
	TestSwissMint.invalidate()
	var sui: Array = []
	for club_id in ssl_sui:
		if str(club_id) != out:
			sui.append(str(club_id))
	return {"vaduz": vaduz, "out": out, "sui": sui}


func _seed_archive(index: int) -> void:
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for competition_id in PAIR:
		var pos := 0
		for row in PLDatabase.rows(
				"SELECT id, name FROM club WHERE competition_id = ? AND stub = 0 ORDER BY id;",
				[competition_id]):
			pos += 1
			PLDatabase.execute(
				"INSERT OR REPLACE INTO season_archive (season_index, competition_id, club_id, "
				+ "club_name, position, points) VALUES (?, ?, ?, ?, ?, ?);",
				[index, competition_id, str(row["id"]), str(row["name"]), pos, 100 - pos])
	PLDatabase.transaction("COMMIT;")


func _row(rows: Array, position: int) -> Dictionary:
	for raw in rows:
		var row: Dictionary = raw
		if int(row.get("position", 0)) == position:
			return row
	return {}


func _by_club(rows: Array, club_id: String) -> Dictionary:
	for raw in rows:
		var row: Dictionary = raw
		if str(row.get("club_id", "")) == club_id:
			return row
	return {}


func test_the_swiss_labels_and_setup_ship() -> void:
	var short := {"SSL": "SWISS SUPER LEAGUE", "SCL": "SWISS CHALLENGE LEAGUE",
		"SC": "SWISS CUP"}
	for cid in short.keys():
		assert_eq(str(WikiCompetitions.SHORT.get(cid, "")), str(short[cid]),
			"%s has no encyclopedia short label" % cid)
	var narrow := {"SSL": "SUI", "SCL": "SUI2", "SC": "SC"}
	for cid in narrow.keys():
		assert_eq(str(LeagueCompetitionLabels.NARROW_LABELS.get(cid, "")), str(narrow[cid]),
			"%s has no narrow picker label" % cid)
	var choices := LeagueFloors.floor_choices("Switzerland")
	assert_eq(choices.size(), 3, "Switzerland does not ship its two floors and OFF")
	assert_eq(str((choices[1] as Dictionary).get("label", "")),
		"1 LEAGUE · SWISS SUPER LEAGUE", "the Swiss top floor label is wrong")
	assert_eq(str((choices[2] as Dictionary).get("label", "")),
		"2 LEAGUES · SWISS SUPER LEAGUE, SWISS CHALLENGE LEAGUE",
		"the Swiss second floor label is wrong")
	assert_true(LeagueFloors.cups_eligible("Switzerland", {"Switzerland": "SCL"}),
		"the Swiss floor cannot turn its cups on")
	var index: Array = WikiCompetitions.index("SSL").get("items", [])
	var shorts := {}
	for raw in index:
		var item: Dictionary = raw
		shorts[str(item.get("short", ""))] = str(item.get("country", ""))
	for label in short.keys():
		var wanted := str(short[label])
		assert_true(shorts.has(wanted), "the competition index lost %s" % wanted)
		if wanted != "SWISS CUP":
			assert_eq(str(shorts[wanted]), "Switzerland",
				"%s is not filed under Switzerland" % wanted)


func test_the_swiss_table_bands_legends_and_split_divider_read_the_design() -> void:
	_fresh()
	var ssl: Dictionary = season.save.rules_for("SSL")
	assert_eq(LeagueTableChrome.bands_for(ssl, "SSL"),
		["ucl", "uecl", "barrage", "relegation"], "the Super League legend is wrong")
	assert_eq(LeagueTableChrome.labels_for(["ucl", "uecl", "barrage", "relegation"], true, "SSL"),
		["UCL", "UECL", "BARR", "REL"], "the Super League phone legend is wrong")
	assert_eq(LeagueTableChrome.labels_for(["ucl", "uecl", "barrage", "relegation"], false, "SSL"),
		["UCL", "UECL", "BARRAGE", "RELEGATION"],
		"the Super League wide legend is wrong")
	var scl: Dictionary = season.save.rules_for("SCL")
	assert_eq(LeagueTableChrome.bands_for(scl, "SCL"),
		["promotion", "barrage", "relegation"], "the Challenge League legend is wrong")
	assert_eq(LeagueTableChrome.labels_for(["promotion", "barrage", "relegation"], true, "SCL"),
		["PROM", "BARR", "REL"], "the Challenge League phone legend is wrong")
	assert_eq(LeagueTableChrome.labels_for(["promotion", "barrage", "relegation"], false, "SCL"),
		["PROM", "BARRAGE", "RELEGATION"], "the Challenge League wide legend is wrong")
	var ssl_zone := func(position: int) -> String:
		return LeagueTableChrome.zone_for(
			{"competition_id": "SSL", "position": position, "club_id": "X"}, ssl)
	assert_eq([ssl_zone.call(1), ssl_zone.call(2), ssl_zone.call(3), ssl_zone.call(10),
		ssl_zone.call(11), ssl_zone.call(12)], ["ucl", "uecl", "uecl", "", "barrage", "relegation"],
		"the Super League bands are misplaced")
	var scl_zone := func(position: int) -> String:
		return LeagueTableChrome.zone_for(
			{"competition_id": "SCL", "position": position, "club_id": "X"}, scl)
	assert_eq([scl_zone.call(1), scl_zone.call(2), scl_zone.call(3), scl_zone.call(10)],
		["promotion", "barrage", "", "relegation"], "the Challenge League bands are misplaced")
	var rows: Array = []
	for i in range(12):
		rows.append({"club_id": "S%d" % i, "position": i + 1, "club_name": "S%d" % i})
	var view := {"rules": LeagueRulesStore.normalize({"competition_id": "SSL"}),
		"league_tab": "SSL"}
	var marks := LeagueTableView._split_dividers(view, LeagueTableSort.new(), rows)
	assert_eq(marks.size(), 1, "the Super League table lost its divider")
	assert_eq(int((marks[0] as Dictionary).get("after", -1)), 6, "the divider is not after six")
	assert_eq(str((marks[0] as Dictionary).get("label", "")),
		"CHAMPIONSHIP / RELEGATION SPLIT AFTER MD 33",
		"the unlocked Super League divider label moved")
	season.save.put_meta("ssl_split_lock", "{\"settled\":true}")
	marks = LeagueTableView._split_dividers(view, LeagueTableSort.new(), rows)
	assert_true(bool((marks[0] as Dictionary).get("locked", false)),
		"the Super League divider did not read its lock")
	assert_eq(str((marks[0] as Dictionary).get("label", "")),
		"CHAMPIONSHIP (1–6) / RELEGATION (7–12)",
		"the locked Super League divider label moved")
	season.save.put_meta("ssl_split_lock", "{}")
	var scl_view := {"rules": LeagueRulesStore.normalize({"competition_id": "SCL"}),
		"league_tab": "SCL"}
	marks = LeagueTableView._split_dividers(scl_view, LeagueTableSort.new(), rows.slice(0, 10))
	assert_true(marks.is_empty(), "the Challenge League drew a split divider")
	var scl_swiss := SwissProjection.table("SCL", season.record.standings.table("SCL"), scl)
	assert_eq(str(scl_swiss.get("notice", "")), SwissProjection.SCL_NOTICE,
		"the Challenge League Barrage notice is wrong")
	var vaduz := SwissCrossBorder.lie_club_id()
	assert_eq(str((scl_swiss["markers"] as Dictionary).get(vaduz, "")),
		"LIE · CUP ONLY", "the Challenge League lost FC Vaduz's marker")


func test_the_swiss_vaduz_pass_down_reaches_the_table_and_rules_projection() -> void:
	_fresh()
	TestSeasonMint.mark_finished(season)
	var swap := _vaduz_in_ssl()
	var vaduz := str(swap["vaduz"])
	var sui: Array = swap["sui"]
	_rank("SSL", [str(sui[0]), vaduz] + sui.slice(1))
	_rank("SCL", _ids("SCL"))
	TestSwissMint.archive_write(season, 0)
	assert_true(bool(LeagueEuropeEntries.regenerate(season, 0,
		{"SC": str(sui[5])}).get("ok", false)), "the Swiss UEFA entries did not regenerate")
	var table: Array = season.record.standings.table("SSL")
	var rules: Dictionary = season.save.rules_for("SSL")
	var swiss := SwissProjection.table("SSL", table, rules)
	var recipient := str((table[3] as Dictionary).get("club_id", ""))
	var recipient_name := str((table[3] as Dictionary).get("club_name", "")).to_upper()
	var third := str((table[2] as Dictionary).get("club_id", ""))
	assert_eq(str((swiss["zones"] as Dictionary).get(vaduz, "")), "ineligible",
		"FC Vaduz wears a European band")
	assert_eq(str((swiss["markers"] as Dictionary).get(vaduz, "")), "LIE · CUP ONLY",
		"FC Vaduz lost its cup-only marker")
	assert_true((swiss["ineligible"] as Array).has(vaduz),
		"FC Vaduz is not marked ineligible")
	assert_eq(str((swiss["zones"] as Dictionary).get(third, "")), "uecl",
		"the third-placed Swiss club lost its own UECL band")
	assert_eq(str((swiss["zones"] as Dictionary).get(recipient, "")), "uecl",
		"the fourth-placed Swiss club did not receive the pass-down band")
	assert_eq(str(swiss.get("notice", "")),
		"FC VADUZ (LIE) CANNOT TAKE A SWISS UEFA PLACE · SLOT PASSES TO %s (4TH)"
		% recipient_name, "the Super League pass-down notice is wrong")
	assert_true((swiss["passed_down"] as Array).has(recipient),
		"the pass-down recipient is not highlighted")
	assert_false((swiss["passed_down"] as Array).has(third),
		"an unchanged UECL club is highlighted as a pass-down")
	var screen := StubScreen.new()
	screen.season = season
	screen.sheets.book.table.league_tab = "SSL"
	var state := {"tables": {"SSL": table, "SCL": season.record.standings.table("SCL")},
		"rules_by": {"SSL": rules, "SCL": season.save.rules_for("SCL")},
		"competitions": [{"id": "SSL", "name": "Swiss Super League"},
			{"id": "SCL", "name": "Swiss Challenge League"}],
		"name": "Swiss UX", "date": "2027-04-25", "interests": []}
	var view := LeagueTableViewBuilder.build(screen, state, rules)
	assert_eq(str((view["zones"] as Dictionary).get(vaduz, "")), "ineligible",
		"the table view lost the pass-down zone")
	assert_eq(str(view.get("notice", "")), str(swiss.get("notice", "")),
		"the table view lost the pass-down notice")
	var board := LeagueTableView.new()
	var rows: Array = board.layout(Vector2(1280, 760), view)
	var vaduz_item := {}
	for raw in rows:
		var item: Dictionary = raw
		if str(item.get("id", "")) == "club:" + vaduz:
			vaduz_item = item
	assert_false(vaduz_item.is_empty(), "the table row dropped FC Vaduz")
	assert_eq(str(vaduz_item.get("zone", "")), "ineligible",
		"the Vaduz table row lost its ineligible band")
	assert_eq(str(vaduz_item.get("marker", "")), "LIE · CUP ONLY",
		"the Vaduz table row lost its marker")
	var notice_lines := LeagueTableChrome.notice_lines(str(view["notice"]), UiTheme.medium(),
		1232.0)
	assert_gt(notice_lines.size(), 0, "the pass-down notice did not wrap")
	assert_eq(" ".join(PackedStringArray(notice_lines)), str(view["notice"]),
		"the wrapped notice lost its words")
	var notice := LeagueTableChrome.notice_rect(Vector2(1280, 760), notice_lines.size())
	assert_true(notice.end.x <= 1280.0 + 0.01 and notice.position.y > 0.0,
		"the notice runs outside the desktop table")
	var phone_lines := LeagueTableChrome.notice_lines(str(view["notice"]), UiTheme.medium(),
		363.0)
	assert_gt(phone_lines.size(), 0, "the phone notice disappeared")
	assert_eq(" ".join(PackedStringArray(phone_lines)), str(view["notice"]),
		"the wrapped phone notice lost its words")
	var font: Font = UiTheme.medium()
	for line in phone_lines:
		var line_w := font.get_string_size(str(line), HORIZONTAL_ALIGNMENT_LEFT, -1,
			ChromeDensity.read_size(9)).x
		assert_lte(line_w, 363.0 + 0.01,
			"a phone notice line runs off the sheet: %s" % str(line))
	var phone_vp := Vector2(411, 914)
	var phone_box := LeagueTableChrome.notice_rect(phone_vp, phone_lines.size())
	var phone_bar := LeagueTableChrome.notice_reserve(str(view["notice"]), font, phone_vp)
	var phone_floor: float = ChromeRhythm.usable_bottom(phone_vp, DisplayCaps.safe_bottom(phone_vp))
	assert_true(phone_bar >= LeagueChrome.BAR_H, "the phone notice shrank the mode bar")
	assert_lte(phone_floor - phone_bar, phone_box.position.y,
		"the phone table body still runs under the notice")
	assert_eq(LeagueTableChrome.notice_reserve("", font, phone_vp), 0.0,
		"a table without a notice reserved phone notice space")
	board.board.free()
	screen.state.rules = {"target": "SSL"}
	var rules_sheet := LeagueRulesSheet.new()
	var projected: Dictionary = rules_sheet.view(screen).get("projected", {})
	rules_sheet.board.free()
	screen.free()
	var prows: Array = projected.get("rows", [])
	var vaduz_row := _by_club(prows, vaduz)
	assert_true(bool(vaduz_row.get("ineligible", false)),
		"the rules projection did not mark FC Vaduz ineligible")
	assert_eq(str(vaduz_row.get("table_zone", "")), "ineligible",
		"the rules projection lost the ineligible zone")
	assert_eq(str(vaduz_row.get("destination", "")), "LIE · UECL Q2MP",
		"FC Vaduz's Liechtenstein path is not shown")
	assert_eq(str(vaduz_row.get("reason", "")),
		"LIECHTENSTEIN CUP · NOT ELIGIBLE FOR SUI PLACE",
		"FC Vaduz's ineligible reason is wrong")
	assert_false(vaduz_row.has("continental_comp"),
		"the rules projection gave FC Vaduz a Swiss place")
	var passed_row := _by_club(prows, recipient)
	assert_true(bool(passed_row.get("passed_down", false)),
		"the rules projection did not flag the pass-down recipient")
	assert_true(str(passed_row.get("reason", "")).contains("SSL "),
		"the pass-down recipient kept its place source: %s" % str(passed_row))
	var notes: Array = projected.get("notes", [])
	assert_true(notes.has("6/6 FULL-POINTS SPLIT AFTER M33"),
		"the rules projection lost the Swiss split note")
	assert_true(notes.has("CHAMPIONSHIP GROUP 1–6 · RELEGATION GROUP 7–12 "
		+ "· BAND-LOCKED FINAL ORDER"), "the Swiss group note is missing")
	assert_true(notes.has("11TH PLAYS THE BARRAGE OVER TWO LEGS AGAINST SCL 2ND"),
		"the Super League Barrage note is missing")
	assert_true(notes.has("SWISS CUP · 64 CLUBS · NO SUPER CUP"),
		"the Swiss Cup note is missing")
	assert_true(notes.has("FC VADUZ (LIE) · NOT ELIGIBLE FOR THE SWISS CUP OR SWISS UEFA "
		+ "PLACES · UEFA PATH IS THE LIECHTENSTEIN CUP (UECL Q2MP)"),
		"the Vaduz cross-border note is missing")
	var uefa := SwissProjection.summary_uefa(season)
	assert_false(uefa.is_empty(), "the podium lost the Swiss UEFA qualifiers")
	var vaduz_uefa := false
	for raw in uefa:
		var row: Dictionary = raw
		if str(row.get("club_id", "")) == vaduz:
			vaduz_uefa = true
			assert_eq(str(row.get("reason", "")), "UEFA VIA LIECHTENSTEIN CUP",
				"FC Vaduz's podium UEFA path is wrong")
	assert_true(vaduz_uefa, "the podium did not list FC Vaduz's Liechtenstein path")
	var built := LeagueSeasonState.build(season)
	var swiss_section := {}
	for raw in (built.get("summary", {}) as Dictionary).get("competitions", []):
		var section: Dictionary = raw
		if str(section.get("id", "")) == "SSL":
			swiss_section = section
	assert_eq(swiss_section.get("swiss_uefa", []), uefa,
		"the league state lost the Swiss UEFA qualifiers")


func test_the_swiss_rules_sheet_lists_every_rule_desktop_and_phone() -> void:
	_fresh()
	var screen := StubScreen.new()
	screen.season = season
	for target in ["SSL", "SCL"]:
		screen.state.rules = {"target": target, "club_id": "", "rank": 0, "cups": {},
			"playoff": ""}
		for touch in [false, true]:
			screen.touch = touch
			var vp: Vector2 = Vector2(411, 914) if touch else Vector2(1280, 760)
			var sheet := LeagueRulesSheet.new()
			var view := sheet.view(screen)
			var items := sheet.layout(vp, view)
			var labels: Array = []
			for raw in items:
				var item: Dictionary = raw
				var rect: Rect2 = item["rect"]
				if bool(item.get("pinned", false)):
					continue
				assert_lte(rect.end.x, vp.x + 0.01,
					"%s rules item runs past %s: %s" % [target, vp, str(item.get("label", ""))])
				if str(item.get("kind", "")) == "note" or str(item.get("kind", "")) == "chip":
					labels.append(str(item.get("label", "")))
			var joined := "\n".join(PackedStringArray(labels))
			if target == "SSL":
				assert_true(joined.contains("6/6 FULL-POINTS SPLIT AFTER M33"),
					"the Super League rules lost the split note")
				assert_true(joined.contains("11TH PLAYS THE BARRAGE OVER TWO LEGS AGAINST SCL 2ND"),
					"the Super League rules lost the Barrage note")
				assert_true(joined.contains("FC VADUZ (LIE)"), "the Super League rules lost Vaduz")
				assert_true(joined.contains("SWISS CUP · 64 CLUBS · NO SUPER CUP"),
					"the Super League rules lost the Swiss Cup note")
				assert_true(joined.contains("SWISS CUP · TOP SPOTS"),
					"the Super League rules lost its cup chip")
			else:
				assert_true(joined.contains("SWISS BARRAGE · SSL 11TH v SCL 2ND · TWO LEGS"),
					"the Challenge League rules lost the Barrage note")
				assert_true(joined.contains("10TH READS RELEGATED · CLOSED FLOOR OF 1"),
					"the Challenge League rules lost the closed-floor note")
				assert_true(joined.contains("FC VADUZ (LIE)"), "the Challenge League rules lost Vaduz")
			sheet.board.free()
	screen.free()


func test_the_swiss_cup_and_europe_surfaces_bill_the_swiss_rules() -> void:
	_fresh()
	_seed_archive(0)
	assert_true(bool(LeagueCupPools.rebuild(season, 0, {}, {}).get("ok", false)),
		"the Swiss Cup pool did not rebuild")
	assert_eq(LeagueCupActive.ids(season.save), ["SC"],
		"the Swiss save activated a cup other than the Swiss Cup")
	var cup := LeagueCupView.cup(season, "SC", "F")
	assert_false(bool(cup.get("inactive", true)), "the Swiss Cup view is inactive")
	var rounds: Array = cup.get("rounds", [])
	assert_eq(rounds.size(), 6, "the Swiss Cup lost a round")
	var final_row: Dictionary = rounds[rounds.size() - 1]
	assert_eq(str(final_row.get("id", "")), "F", "the Swiss Cup season ends on another round")
	assert_true(str(final_row.get("venue", "")).contains("Stadion Wankdorf"),
		"the Cup round rail lost the Wankdorf final")
	assert_eq(str(cup.get("field", "")),
		"POOL  64 ENTRANTS · 21 SWISS LEAGUE CLUBS + 43 LOWER-TIER STUBS",
		"the Swiss Cup pool line is wrong")
	assert_eq(cup.get("notes", []),
		["FC VADUZ (LIE) IS NOT ELIGIBLE · ITS PLACE GOES TO A SWISS STUB"],
		"the Swiss Cup lost the Vaduz exclusion note")
	assert_eq(str(cup.get("qualification", "")), "WINNER QUALIFIES FOR · UEL · Q2",
		"the Swiss Cup lost its European billing")
	assert_true(LeagueCupSheet.round_caption(final_row).contains("STADION WANKDORF, BERN"),
		"the Cup sheet round caption lost the final venue")
	var sheet_items := LeagueCupSheet.new().cup_layout(Vector2(1280, 760), cup)
	var cup_text: Array = []
	for raw in sheet_items:
		var item: Dictionary = raw
		if str(item.get("kind", "")) == "note" or str(item.get("kind", "")) == "field":
			cup_text.append(str(item.get("label", "")))
	var cup_joined := "\n".join(PackedStringArray(cup_text))
	assert_true(cup_joined.contains("POOL  64 ENTRANTS"), "the Cup page lost its pool line")
	assert_true(cup_joined.contains("FC VADUZ (LIE) IS NOT ELIGIBLE"),
		"the Cup page lost its Vaduz note")
	assert_true(cup_joined.contains("WINNER QUALIFIES FOR · UEL · Q2"),
		"the Cup page lost its European billing")
	var drawn := LeagueCupView.draw(season, "SC", "F")
	assert_true(str(drawn.get("venue", "")).contains("Stadion Wankdorf"),
		"the draw view lost the final venue")
	assert_true(LeagueCupDrawSheet.regional_note(drawn).contains("STADION WANKDORF, BERN"),
		"the draw ceremony lost the neutral final venue")
	assert_true(WikiCup.draw_note("SC", "F").contains("STADION WANKDORF, BERN"),
		"the encyclopedia lost the final venue")
	var notes := SwissCrossBorder.entrants_notes("UECL", [{"association": "LIE"}])
	assert_eq(notes, ["FC VADUZ PLAYS IN THE SWISS PYRAMID BUT COUNTS AS LIE",
		"IT NEVER TAKES A SWISS UEFA PLACE"], "the UECL entrants note is wrong")
	assert_true(SwissCrossBorder.entrants_notes("UEL", [{"association": "LIE"}]).is_empty(),
		"a UEL entrants note was invented")
	var stage := {"entrants": [{"club": "FC Vaduz", "association": "LIE", "round": "Q2MP"}],
		"entrants_caption": "", "entrants_notes": notes, "touch": false}
	var stage_items := LeagueEuropeStage.new()._entrants(Vector2(1280, 760), stage, 0.0, false)
	var stage_text: Array = []
	for raw in stage_items:
		var item: Dictionary = raw
		if str(item.get("kind", "")) == "note":
			stage_text.append(str(item.get("label", "")))
	assert_eq(stage_text, notes, "the Europe entrants page lost the Vaduz note")
	var screen := StubScreen.new()
	screen.season = season
	var hub := LeagueMarketView.hub(screen)
	assert_eq(str(hub.get("windows_note", "")),
		"FC VADUZ (LIE) USES SWITZERLAND'S WINDOWS WHILE IN THE SWISS PYRAMID",
		"the Transfer Hub lost the Vaduz windows note")
	var transfer_items: Array = LeagueTransferSheet.new().layout(Vector2(1600, 900), hub)
	var transfer_found := false
	for raw in transfer_items:
		var item: Dictionary = raw
		if str(item.get("label", "")) == str(hub["windows_note"]):
			transfer_found = true
	assert_true(transfer_found, "the Transfer Hub did not render the Swiss windows note")
	screen.free()


func test_the_swiss_barrage_podium_lines_render() -> void:
	_fresh()
	TestSeasonMint.mark_finished(season)
	var ssl := _ids("SSL")
	var scl := _ids("SCL")
	_rank("SSL", ssl)
	_rank("SCL", scl)
	var payload := TestSwissMint.settle_build(season)
	var bracket: Variant = (payload.get("playoffs", {}) as Dictionary).get("SCL", {})
	assert_true(bracket is Dictionary and not (bracket as Dictionary).is_empty(),
		"the Swiss Barrage bracket did not build")
	var lines := LeaguePodiumModel.playoff_lines(bracket, season.save.rules_for("SCL"))
	var joined := "\n".join(PackedStringArray(lines))
	assert_true(joined.contains("SSL 11TH v SCL 2ND · TWO LEGS · SCL 2ND HOSTS LEG 1"),
		"the Barrage podium lost its shape line")
	assert_true(joined.contains("LEG 1"), "the Barrage podium lost leg one")
	assert_true(joined.contains("LEG 2"), "the Barrage podium lost leg two")
	assert_true(joined.contains("AGG"), "the Barrage podium lost the aggregate line")
	assert_true(joined.contains("GOES UP") or joined.contains("STAYS UP"),
		"the Barrage podium lost its outcome line")


func test_the_swiss_podium_section_renders_uefa_and_barrage() -> void:
	_fresh()
	var bucket := "SUI-PODIUM"
	var rows: Array = []
	var rules: Dictionary = season.save.rules_for("SSL")
	var names := ["BSC Young Boys", "FC Lugano", "FC Sion", "FC Basel", "FC Thun"]
	for i in range(5):
		rows.append({"club_id": "%s-%d" % [bucket, i], "club_name": names[i],
			"position": i + 1, "points": 80 - i})
	var bracket := {"format": "swiss_barrage", "name": "Swiss Challenge League — BARRAGE",
		"competition": "SCL", "rounds": [{"name": "BARRAGE", "ties": [{
			"home_name": "FC Winterthur", "away_name": "FC Aarau",
			"home_position": 11, "away_position": 2,
			"home_goals": 2, "away_goals": 1, "pens_home": -1, "pens_away": -1,
			"legs": [{"leg": 1, "home_name": "FC Aarau", "away_name": "FC Winterthur",
				"home_goals": 1, "away_goals": 0},
				{"leg": 2, "home_name": "FC Winterthur", "away_name": "FC Aarau",
					"home_goals": 2, "away_goals": 0}]}]}],
		"promoted_club_id": "", "relegated_club_id": "", "winner_club_id": "FC Winterthur",
		"text": "FC Winterthur beat FC Aarau in the Barrage"}
	var summary := {
		"competitions": [{
			"id": "SSL", "name": "Swiss Super League", "short": "SSL",
			"champion": {"club": "BSC Young Boys", "club_id": "SUI-PODIUM-0", "points": 80},
			"runner_up": {"club": "FC Lugano", "club_id": "SUI-PODIUM-1", "points": 79},
			"europe": [], "relegated": [], "rules": rules, "table": rows,
			"swiss_uefa": [
				{"label": "UCL Q2CH", "club": "BSC Young Boys", "reason": "SSL 1ST"},
				{"label": "LIE UECL Q2MP", "club": "FC Vaduz",
					"reason": "UEFA VIA LIECHTENSTEIN CUP"},
				{"label": "UECL Q2MP", "club": "FC Sion", "reason": "SSL 1ST"},
			]}],
		"cups": [], "playoffs": {"SCL": bracket}}
	var sheet := LeaguePodiumSheet.new()
	for touch in [false, true]:
		var vp: Vector2 = Vector2(411, 914) if touch else Vector2(1280, 760)
		sheet.layout(vp, {"summary": summary, "touch": touch})
		var texts: Array = []
		_collect_texts(sheet.body, texts)
		var joined := "\n".join(PackedStringArray(texts))
		assert_true(joined.contains("UEFA"), "the podium lost its UEFA heading")
		assert_true(joined.contains("UCL Q2CH"), "the podium lost the UCL qualifier")
		assert_true(joined.contains("UEFA VIA LIECHTENSTEIN CUP"),
			"the podium lost FC Vaduz's Liechtenstein path")
		assert_true(joined.contains("BARRAGE  FC Winterthur beat FC Aarau in the Barrage"),
			"the podium lost the Barrage result")
		assert_true(joined.contains("LEG 1") and joined.contains("LEG 2"),
			"the podium lost the Barrage legs")
	sheet.body.free()


func _collect_texts(node: Node, out: Array) -> void:
	for child in node.get_children():
		if child is Label:
			out.append((child as Label).text)
		_collect_texts(child, out)
