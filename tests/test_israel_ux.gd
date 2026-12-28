extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_israel_ux")
var CACHE_DIR := TestScratch.dir("cache_test_israel_ux")
const SEED := 2570
const PAIR := ["IPL", "IL2"]
const SNAP := "_israel_ux.sqlite"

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
	var wizard := {}
	var market_pages := {}
	var loan_pick := ""


class StubScreen extends Node:
	var state := StubState.new()
	var season = null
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
	TestIsraelMint.invalidate()
	season = TestIsraelMint.create("Israel UX", SEED, PAIR, true, ["Israel"], true)
	assert_not_null(season, "the Israeli UX season was not created")
	TestSeasonMint.snapshot(season, SAVE_DIR, SNAP)


func after_all() -> void:
	if season != null:
		season.close()
		season = null
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	TestIsraelMint.invalidate()


func _clean() -> void:
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		return
	for name in DirAccess.get_files_at(SAVE_DIR):
		if name.ends_with(".sqlite"):
			DirAccess.remove_absolute(SAVE_DIR.path_join(name))


func _fresh():
	_restores += 1
	season = TestSeasonMint.restore(SAVE_DIR, "israel-ux-%d" % _restores, SNAP, season)
	assert_not_null(season, "the Israeli UX season did not restore")
	TestIsraelMint.bind_save(season.save)
	TestIsraelMint.invalidate()
	return season


func _ids(competition_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = ? AND stub = 0 ORDER BY id;",
			[competition_id]):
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


func _fact(items: Array, key: String) -> String:
	for item in items:
		if str((item as Array)[0]) == key:
			return str((item as Array)[1])
	return ""


func _collect_texts(node: Node, out: Array) -> void:
	for child in node.get_children():
		if child is Label:
			out.append((child as Label).text)
		_collect_texts(child, out)


func test_the_israeli_setup_and_labels_ship() -> void:
	var short := {"IPL": "LIGAT HA'AL", "IL2": "LIGA LEUMIT",
		"ISC": "ISRAEL STATE CUP", "ISSC": "ISRAEL SUPER CUP"}
	for cid in short.keys():
		assert_eq(str(WikiCompetitions.SHORT.get(cid, "")), str(short[cid]),
			"%s has no encyclopedia short label" % cid)
	var narrow := {"IPL": "ISR", "IL2": "ISR2", "ISC": "ISC", "ISSC": "ISSC"}
	for cid in narrow.keys():
		assert_eq(str(LeagueCompetitionLabels.NARROW_LABELS.get(cid, "")), str(narrow[cid]),
			"%s has no narrow picker label" % cid)
	for cid in ["IPL", "IL2"]:
		var row := {"id": cid, "short_name": str(short[cid])}
		assert_eq(LeagueCompetitionLabels.competition_code(row), str(narrow[cid]),
			"%s does not read its switcher code" % cid)
		assert_eq(LeagueCompetitionLabels.competition_chip_label(row, 44.0), str(narrow[cid]),
			"%s chip does not read %s on a phone" % [cid, str(narrow[cid])])
	var choices := LeagueFloors.floor_choices("Israel")
	assert_eq(choices.size(), 3, "Israel does not ship its two floors and OFF")
	assert_eq(str((choices[1] as Dictionary).get("label", "")),
		"1 LEAGUE · LIGAT HA'AL", "the Israeli top floor label is wrong")
	assert_eq(str((choices[2] as Dictionary).get("label", "")),
		"2 LEAGUES · LIGAT HA'AL, LIGA LEUMIT", "the Israeli second floor label is wrong")
	assert_eq(LeagueFloors.floor_set({"Israel": "IL2"}), PAIR,
		"picking Liga Leumit does not close up Ligat Ha'Al")
	assert_true(LeagueFloors.cups_eligible("Israel", {"Israel": "IL2"}),
		"the Israeli floor cannot turn its cups on")
	var screen := StubScreen.new()
	screen.state.wizard = {"floors": {"Israel": "IPL"}, "competitions": ["IPL"]}
	LeagueWizardActions.set_floor(screen, "Israel", "IL2")
	assert_eq(screen.state.wizard["competitions"], PAIR,
		"Liga Leumit did not cascade Ligat Ha'Al")
	LeagueWizardActions.set_floor(screen, "Israel", "")
	assert_eq(screen.state.wizard["competitions"], [],
		"clearing Israel left a tier behind")
	screen.free()
	var index: Array = WikiCompetitions.index("IPL").get("items", [])
	var shorts := {}
	for raw in index:
		var item: Dictionary = raw
		shorts[str(item.get("short", ""))] = str(item.get("country", ""))
	for label in short.keys():
		var wanted := str(short[label])
		assert_true(shorts.has(wanted), "the competition index lost %s" % wanted)
		if wanted != "ISRAEL STATE CUP" and wanted != "ISRAEL SUPER CUP":
			assert_eq(str(shorts[wanted]), "Israel", "%s is not filed under Israel" % wanted)


func test_the_israeli_table_bands_legend_and_split_dividers_read_the_design() -> void:
	var current = _fresh()
	var ipl: Dictionary = current.save.rules_for("IPL")
	assert_eq(LeagueTableChrome.bands_for(ipl, "IPL"),
		["ucl", "uecl", "relegation"], "the Ligat Ha'Al legend is wrong")
	assert_eq(LeagueTableChrome.labels_for(["ucl", "uecl", "relegation"], true, "IPL"),
		["UCL", "UECL", "REL"], "the Ligat Ha'Al phone legend is wrong")
	assert_eq(LeagueTableChrome.labels_for(["ucl", "uecl", "relegation"], false, "IPL"),
		["UCL", "UECL", "RELEGATION"], "the Ligat Ha'Al wide legend is wrong")
	var il2: Dictionary = current.save.rules_for("IL2")
	assert_eq(LeagueTableChrome.bands_for(il2, "IL2"),
		["promotion", "relegation"], "the Liga Leumit legend is wrong")
	assert_eq(LeagueTableChrome.labels_for(["promotion", "relegation"], true, "IL2"),
		["PROM", "REL"], "the Liga Leumit phone legend is wrong")
	assert_eq(LeagueTableChrome.labels_for(["promotion", "relegation"], false, "IL2"),
		["PROM", "RELEGATION"], "the Liga Leumit wide legend is wrong")
	var ipl_zone := func(position: int) -> String:
		return LeagueTableChrome.zone_for(
			{"competition_id": "IPL", "position": position, "club_id": "X"}, ipl)
	assert_eq([ipl_zone.call(1), ipl_zone.call(2), ipl_zone.call(3), ipl_zone.call(4),
		ipl_zone.call(12), ipl_zone.call(13), ipl_zone.call(14)],
		["ucl", "uecl", "uecl", "", "", "relegation", "relegation"],
		"the Ligat Ha'Al bands are misplaced")
	var il2_zone := func(position: int) -> String:
		return LeagueTableChrome.zone_for(
			{"competition_id": "IL2", "position": position, "club_id": "X"}, il2)
	assert_eq([il2_zone.call(1), il2_zone.call(2), il2_zone.call(3), il2_zone.call(14),
		il2_zone.call(15), il2_zone.call(16)],
		["promotion", "promotion", "", "", "relegation", "relegation"],
		"the Liga Leumit bands are misplaced")
	var ipl_rows: Array = []
	for i in range(14):
		ipl_rows.append({"club_id": "I%d" % i, "position": i + 1, "club_name": "I%d" % i})
	var ipl_view := {"rules": LeagueRulesStore.normalize({"competition_id": "IPL"}),
		"league_tab": "IPL"}
	var marks := LeagueTableView._split_dividers(ipl_view, LeagueTableSort.new(), ipl_rows)
	assert_eq(marks.size(), 1, "the Ligat Ha'Al table lost its divider")
	assert_eq(int((marks[0] as Dictionary).get("after", -1)), 6, "the divider is not after six")
	assert_eq(str((marks[0] as Dictionary).get("label", "")),
		"CHAMPIONSHIP / RELEGATION SPLIT AFTER MD 26",
		"the unlocked Ligat Ha'Al divider label moved")
	current.save.put_meta("ipl_split_lock", "{\"settled\":true}")
	marks = LeagueTableView._split_dividers(ipl_view, LeagueTableSort.new(), ipl_rows)
	assert_true(bool((marks[0] as Dictionary).get("locked", false)),
		"the Ligat Ha'Al divider did not read its lock")
	assert_true(str((marks[0] as Dictionary).get("label", "")).contains("CHAMPIONSHIP 1–6"),
		"the locked Ligat Ha'Al divider lost its Championship group")
	assert_true(str((marks[0] as Dictionary).get("label", "")).contains("36 MDs"),
		"the locked Ligat Ha'Al divider lost the 36 matchdays")
	assert_true(str((marks[0] as Dictionary).get("label", "")).contains("33 MDs"),
		"the locked Ligat Ha'Al divider lost the 33 matchdays")
	current.save.put_meta("ipl_split_lock", "{}")
	var il2_rows: Array = []
	for i in range(16):
		il2_rows.append({"club_id": "L%d" % i, "position": i + 1, "club_name": "L%d" % i})
	var il2_view := {"rules": LeagueRulesStore.normalize({"competition_id": "IL2"}),
		"league_tab": "IL2"}
	marks = LeagueTableView._split_dividers(il2_view, LeagueTableSort.new(), il2_rows)
	assert_eq(marks.size(), 1, "the Liga Leumit table lost its divider")
	assert_eq(int((marks[0] as Dictionary).get("after", -1)), 8, "the divider is not after eight")
	assert_eq(str((marks[0] as Dictionary).get("label", "")),
		"PROMOTION / RELEGATION SPLIT AFTER MD 30",
		"the unlocked Liga Leumit divider label moved")
	current.save.put_meta("il2_split_lock", "{\"settled\":true}")
	marks = LeagueTableView._split_dividers(il2_view, LeagueTableSort.new(), il2_rows)
	assert_true(bool((marks[0] as Dictionary).get("locked", false)),
		"the Liga Leumit divider did not read its lock")
	assert_true(str((marks[0] as Dictionary).get("label", "")).contains("PROMOTION 1–8"),
		"the locked Liga Leumit divider lost its Promotion group")
	assert_true(str((marks[0] as Dictionary).get("label", "")).contains("37 MDs"),
		"the locked Liga Leumit divider lost the 37 matchdays")
	current.save.put_meta("il2_split_lock", "{}")
	var screen := StubScreen.new()
	screen.season = current
	for pair in [["IPL", ipl_rows], ["IL2", il2_rows]]:
		var cid := str(pair[0])
		screen.sheets.book.table.league_tab = cid
		var state := {"tables": {cid: pair[1]},
			"rules_by": {cid: current.save.rules_for(cid)},
			"competitions": [{"id": "IPL", "name": "Ligat Ha'Al"},
				{"id": "IL2", "name": "Liga Leumit"}],
			"name": "Israel UX", "date": "2027-04-25", "interests": []}
		var view := LeagueTableViewBuilder.build(screen, state, current.save.rules_for(cid))
		var board := LeagueTableView.new()
		var items: Array = board.layout(Vector2(1280, 760), view)
		var dividers := 0
		var rows := 0
		for raw in items:
			var item: Dictionary = raw
			if str(item.get("kind", "")) == "divider":
				dividers += 1
				assert_true(str(item.get("label", "")) != "",
					"%s lost its split divider label" % cid)
			elif str(item.get("kind", "")) == "table_row":
				rows += 1
		assert_eq(dividers, 1, "%s did not draw its split divider" % cid)
		assert_eq(rows, (pair[1] as Array).size(), "%s lost table rows" % cid)
		board.board.free()
	screen.free()


func test_the_israeli_rules_sheet_lists_every_rule_desktop_and_phone() -> void:
	_fresh()
	var screen := StubScreen.new()
	screen.season = season
	for target in ["IPL", "IL2"]:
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
				if str(item.get("kind", "")) == "note" \
						or str(item.get("kind", "")) == "caption":
					labels.append(str(item.get("label", "")))
			var joined := "\n".join(PackedStringArray(labels))
			if target == "IPL":
				assert_true(joined.contains("WIN 3 · DRAW 1 · 14 CLUBS · 36 MATCHDAYS"),
					"the Ligat Ha'Al rules lost its structure")
				assert_true(joined.contains("TIEBREAK · POINTS › GOAL DIFFERENCE › GOALS FOR"),
					"the Ligat Ha'Al rules lost its tiebreak chain")
				assert_true(joined.contains("6/8 FULL-POINTS SPLIT AFTER M26"),
					"the Ligat Ha'Al rules lost the split note")
				assert_true(joined.contains("CHAMPIONSHIP GROUP 1–6 · 36 MATCHDAYS"),
					"the Ligat Ha'Al rules lost the Championship group note")
				assert_true(joined.contains("RELEGATION GROUP 7–14 · 33 MATCHDAYS"),
					"the Ligat Ha'Al rules lost the Relegation group note")
				assert_true(joined.contains("BAND-LOCKED FINAL ORDER"),
					"the Ligat Ha'Al rules lost the band lock note")
				assert_true(joined.contains("ISRAEL STATE CUP · 64 CLUBS · ISRAEL SUPER CUP"),
					"the Ligat Ha'Al rules lost the cup note")
			else:
				assert_true(joined.contains("WIN 3 · DRAW 1 · 16 CLUBS · 37 MATCHDAYS"),
					"the Liga Leumit rules lost its structure")
				assert_true(joined.contains("8/8 FULL-POINTS SPLIT AFTER M30"),
					"the Liga Leumit rules lost the split note")
				assert_true(joined.contains("PROMOTION GROUP 1–8 · RELEGATION GROUP 9–16"),
					"the Liga Leumit rules lost its group note")
				assert_true(joined.contains("15TH–16TH READ RELEGATED · CLOSED FLOOR OF 2"),
					"the Liga Leumit rules lost the closed-floor note")
			sheet.board.free()
	screen.free()


func test_the_israeli_cup_pages_bill_the_state_cup_and_super_cup() -> void:
	var current = _fresh()
	_seed_archive(0)
	assert_true(bool(LeagueCupPools.rebuild(current, 0, {}, {}).get("ok", false)),
		"the Israeli cup pools did not rebuild")
	var active := LeagueCupActive.ids(current.save)
	assert_true(active.has("ISC"), "an Israeli save did not activate the Israel State Cup")
	assert_true(active.has("ISSC"), "an Israeli save did not activate the Israel Super Cup")
	var cards := LeagueCupView.cups(current)
	var card_ids: Array = []
	var super_card := {}
	for raw in cards:
		var card: Dictionary = raw
		card_ids.append(str(card.get("id", "")))
		if str(card.get("id", "")) == "ISSC":
			super_card = card
	assert_true(card_ids.has("ISC") and not super_card.is_empty(),
		"the cups hub lost an Israeli cup card")
	assert_eq(str(super_card.get("name", "")), "ISRAEL SUPER CUP",
		"the cups hub lost the Israel Super Cup name")
	assert_eq(str(super_card.get("stage_name", "")), "FINAL",
		"the Israel Super Cup card lost its final stage")
	var first_draw := LeagueCupView.draw(current, "ISC", "R1")
	assert_eq((first_draw.get("pairs", []) as Array).size(), 32,
		"the Israel State Cup first-round draw lost its 32 ties")
	assert_true(LeagueCupView.pending_draw(current, "ISC", "R1"),
		"the undrawn Israel State Cup round is not pending")
	LeagueCupView.mark_draw_seen(current, "ISC", "R1")
	assert_false(LeagueCupView.pending_draw(current, "ISC", "R1"),
		"the Israel State Cup draw reveal did not settle")
	var cup := LeagueCupView.cup(current, "ISC", "F")
	assert_false(bool(cup.get("inactive", true)), "the Israel State Cup view is inactive")
	var rounds: Array = cup.get("rounds", [])
	assert_eq(rounds.size(), 6, "the Israel State Cup lost a round")
	var round_ids: Array = []
	for raw in rounds:
		round_ids.append(str((raw as Dictionary).get("id", "")))
	assert_eq(round_ids, ["R1", "R32", "R16", "QF", "SF", "F"],
		"the Israel State Cup round rail moved")
	assert_eq(int((rounds[0] as Dictionary).get("count", 0)), 32,
		"the Israel State Cup first round should have 32 ties")
	var final_row: Dictionary = rounds[rounds.size() - 1]
	assert_true(str(final_row.get("venue", "")).contains("Teddy Stadium"),
		"the Israel State Cup round rail lost the Teddy Stadium final")
	assert_eq(str(cup.get("qualification", "")), "WINNER QUALIFIES FOR · UEL · Q2",
		"the Israel State Cup lost its European billing")
	assert_true(LeagueCupSheet.round_caption(final_row).contains("TEDDY STADIUM, JERUSALEM"),
		"the Israel State Cup sheet round caption lost the final venue")
	var sheet_items := LeagueCupSheet.new().cup_layout(Vector2(1280, 760), cup)
	var cup_text: Array = []
	for raw in sheet_items:
		var item: Dictionary = raw
		if str(item.get("kind", "")) == "note" or str(item.get("kind", "")) == "field":
			cup_text.append(str(item.get("label", "")))
	var cup_joined := "\n".join(PackedStringArray(cup_text))
	assert_true(cup_joined.contains("WINNER QUALIFIES FOR · UEL · Q2"),
		"the Israel State Cup page lost its European billing")
	var drawn := LeagueCupView.draw(current, "ISC", "F")
	assert_true(str(drawn.get("venue", "")).contains("Teddy Stadium"),
		"the Israel State Cup draw view lost the final venue")
	assert_true(LeagueCupDrawSheet.regional_note(drawn).contains("TEDDY STADIUM, JERUSALEM"),
		"the Israel State Cup draw ceremony lost the neutral final venue")
	assert_true(WikiCup.draw_note("ISC", "F").contains("TEDDY STADIUM, JERUSALEM"),
		"the encyclopedia lost the Israel State Cup final venue")
	assert_eq(str(WikiCup.page("ISC").get("title", "")), "ISRAEL STATE CUP",
		"the encyclopedia lost the Israel State Cup title")
	var facts := WikiCup.facts("ISC", "F", {}, false)
	assert_eq(_fact(facts, "ROUNDS"), "6", "the Israel State Cup is not six rounds")
	assert_eq(_fact(facts, "LEGS"), "ONE", "the Israel State Cup final reads two legs")
	assert_eq(_fact(facts, "EXTRA TIME"), "YES", "the Israel State Cup lost extra time")
	var ipl := _ids("IPL")
	assert_true(bool(LeagueCupPools.rebuild(current, 0, {"ISC": str(ipl[4])}, {}).get(
		"ok", false)), "the Israel State Cup pool did not rebuild with a winner")
	var super_cup := LeagueCupView.cup(current, "ISSC", "F")
	assert_false(bool(super_cup.get("inactive", true)),
		"the Israel Super Cup view is inactive")
	var super_rounds: Array = super_cup.get("rounds", [])
	assert_eq(super_rounds.size(), 1, "the Israel Super Cup is not one round")
	var super_row: Dictionary = super_rounds[0]
	assert_eq(str(super_row.get("id", "")), "F", "the Israel Super Cup lost its final")
	assert_eq(int(super_row.get("count", 0)), 1, "the Israel Super Cup is not one match")
	assert_true(str(super_cup.get("field", "")).contains("IPL 1ST"),
		"the Israel Super Cup lost the IPL champion source")
	assert_true(str(super_cup.get("field", "")).contains("ISC WINNER"),
		"the Israel Super Cup lost the State Cup winner source")
	assert_eq(super_cup.get("notes", []),
		["SEASON OPENER · AT THE IPL CHAMPION'S GROUND"],
		"the Israel Super Cup lost its season-opener billing")
	assert_true(LeagueCupSheet.round_caption(super_row).contains("15/AUG/2026"),
		"the Israel Super Cup round caption lost the August date")
	var super_items := LeagueCupSheet.new().cup_layout(Vector2(1280, 760), super_cup)
	var super_text: Array = []
	for raw in super_items:
		var item: Dictionary = raw
		if str(item.get("kind", "")) == "note" or str(item.get("kind", "")) == "field":
			super_text.append(str(item.get("label", "")))
	var super_joined := "\n".join(PackedStringArray(super_text))
	assert_true(super_joined.contains("SEASON OPENER · AT THE IPL CHAMPION'S GROUND"),
		"the Israel Super Cup page lost its season-opener note")
	assert_true(WikiCup.draw_note("ISSC", "F").contains("THE LEAGUE CHAMPION HOSTS"),
		"the encyclopedia lost the Israel Super Cup hosting rule")
	assert_eq(str(WikiCup.page("ISSC").get("title", "")), "ISRAEL SUPER CUP",
		"the encyclopedia lost the Israel Super Cup title")
	assert_eq(_fact(WikiCup.facts("ISSC", "F", {}, false), "KIND"), "SUPERCUP",
		"the Israel Super Cup facts lost their kind")
	assert_true(bool(LeagueCupPools.rebuild(current, 0, {}, {}).get("ok", false)),
		"the Israeli cup pools did not rebuild without winners")
	var fallback := LeagueCupView.cup(current, "ISSC", "F")
	assert_true(str(fallback.get("field", "")).contains("ISC OFF · IPL 2ND"),
		"an off State Cup lost its runner-up fallback billing")


func test_the_israeli_podium_and_encyclopedia_and_search_show_israel() -> void:
	var current = _fresh()
	TestSeasonMint.mark_finished(current)
	var ipl := _ids("IPL")
	var il2 := _ids("IL2")
	_rank("IPL", ipl)
	_rank("IL2", il2)
	var built := LeagueSeasonState.build(current)
	assert_true(str(built.get("season_label", "")).contains("2026"),
		"the Israeli hub lost its season label")
	var hub_comps: Array = built.get("competitions", [])
	var hub_shorts := {}
	for raw in hub_comps:
		var comp: Dictionary = raw
		hub_shorts[str(comp.get("id", ""))] = str(comp.get("short", ""))
	assert_eq(str(hub_shorts.get("IPL", "")), "LIGAT HA'AL",
		"the Israeli hub lost the Ligat Ha'Al short name")
	assert_eq(str(hub_shorts.get("IL2", "")), "LIGA LEUMIT",
		"the Israeli hub lost the Liga Leumit short name")
	var sections: Array = (built.get("summary", {}) as Dictionary).get("competitions", [])
	assert_eq(sections.size(), 2, "the Israeli season summary lost a tier")
	var ipl_section := {}
	var il2_section := {}
	for raw in sections:
		var section: Dictionary = raw
		if str(section.get("id", "")) == "IPL":
			ipl_section = section
		elif str(section.get("id", "")) == "IL2":
			il2_section = section
	assert_false(ipl_section.is_empty(), "the Israeli season summary lost IPL")
	assert_false(il2_section.is_empty(), "the Israeli season summary lost IL2")
	assert_eq((ipl_section.get("europe", []) as Array).size(), 3,
		"the Ligat Ha'Al podium lost its three European places")
	assert_eq((ipl_section.get("relegated", []) as Array).size(), 2,
		"the Ligat Ha'Al podium lost its two relegation places")
	assert_eq(LeaguePodiumModel.promoted_count(il2_section), 2,
		"the Liga Leumit podium lost its two promotion places")
	assert_eq((il2_section.get("relegated", []) as Array).size(), 2,
		"the Liga Leumit podium lost its two closed-floor places")
	assert_eq(str((ipl_section.get("champion", {}) as Dictionary).get("club_id", "")),
		str(ipl[0]), "the Ligat Ha'Al champion did not read the table leader")
	assert_eq(str((il2_section.get("champion", {}) as Dictionary).get("club_id", "")),
		str(il2[0]), "the Liga Leumit champion did not read the table leader")
	var sheet := LeaguePodiumSheet.new()
	for touch in [false, true]:
		var vp: Vector2 = Vector2(411, 914) if touch else Vector2(1280, 760)
		sheet.layout(vp, {"summary": built.get("summary", {}), "touch": touch})
		var texts: Array = []
		_collect_texts(sheet.body, texts)
		var joined := "\n".join(PackedStringArray(texts))
		assert_true(joined.contains("LIGAT HA'AL"),
			"the podium lost the Ligat Ha'Al section on %s" % vp)
		assert_true(joined.contains("LIGA LEUMIT"),
			"the podium lost the Liga Leumit section on %s" % vp)
		assert_true(joined.contains("EUROPEAN PLACES"),
			"the podium lost the Ligat Ha'Al European places on %s" % vp)
		assert_true(joined.contains("PROMOTION"),
			"the podium lost the Liga Leumit promotion block on %s" % vp)
		assert_true(joined.contains("RELEGATED"),
			"the podium lost the relegation rows on %s" % vp)
	sheet.body.free()
	for pair in [["IPL", "LIGAT HA'AL", "2026-27"], ["IL2", "LIGA LEUMIT", "2026-27"]]:
		var page := TestIsraelMint.wiki_league_page(str(pair[0]))
		assert_eq(str(page.get("title", "")), str(pair[1]),
			"the %s encyclopedia title moved" % str(pair[0]))
		var eyebrow := str(page.get("eyebrow", ""))
		assert_true(eyebrow.contains(str(pair[1])),
			"the %s encyclopedia eyebrow lost its name: %s" % [str(pair[0]), eyebrow])
		assert_true(eyebrow.ends_with(str(pair[2])),
			"the %s encyclopedia eyebrow lost its season: %s" % [str(pair[0]), eyebrow])
	assert_eq(str(LeagueCupView.long_name("ISC")), "Israel State Cup",
		"the State Cup long name moved")
	assert_eq(str(LeagueCupView.long_name("ISSC")), "Israel Super Cup",
		"the Super Cup long name moved")
	var leagues: Array = EntitySearch.run("Ligat", EntitySearch.LEAGUE)
	var league_ids: Array = []
	for raw in leagues:
		league_ids.append(str((raw as Dictionary).get("id", "")))
	assert_true(league_ids.has("IPL"), "search cannot find Ligat Ha'Al")
	var cups: Array = EntitySearch.run("Israel State", EntitySearch.CUP)
	var cup_ids: Array = []
	for raw in cups:
		cup_ids.append(str((raw as Dictionary).get("id", "")))
	assert_true(cup_ids.has("ISC"), "search cannot find the Israel State Cup")
