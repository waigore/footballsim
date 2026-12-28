extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_italian_ux")
var CACHE_DIR := TestScratch.dir("cache_test_italian_ux")
const SEED := 2589
const CHAIN := ["SA", "SB", "SC3", "SD"]
const PRISTINE := "_pristine.sqlite"
const FINISHED := "_finished.sqlite"

var season = null
var slug := ""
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


class InputBook extends RefCounted:
	var table = null


class InputSheets extends RefCounted:
	var book := InputBook.new()


class InputScreen extends Control:
	var mode := "table"
	var sheets := InputSheets.new()
	var drag_from := Vector2.ZERO
	var mouse := Vector2.ZERO
	var state := {}
	var refresh_count := 0

	func refresh() -> void:
		refresh_count += 1


class StubScreen extends Node:
	var state := StubState.new()
	var season = null
	var touch := false
	var sheets := StubSheets.new()

	func refresh() -> void:
		pass


func before_all() -> void:
	TestItalyProbe.allow_breach(false)
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	EntitySearch.invalidate()
	season = TestItalyProbe.create_cups("Italian UX", "generated", "fixture_days", SEED,
		CHAIN)
	assert_not_null(season, "the Italian UX season was not created")
	slug = season.save.slug
	TestSeasonMint.snapshot(season, SAVE_DIR, PRISTINE)
	_finish(season)
	TestSeasonMint.snapshot(season, SAVE_DIR, FINISHED)
	season.close()
	season = null


func after_all() -> void:
	TestItalyProbe.allow_breach(true)
	if season != null:
		season.close()
		season = null
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	EntitySearch.invalidate()


func _clean() -> void:
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		return
	for name in DirAccess.get_files_at(SAVE_DIR):
		if name.ends_with(".sqlite"):
			DirAccess.remove_absolute(SAVE_DIR.path_join(name))


func _finish(built) -> void:
	PLDatabase.execute(
		"UPDATE league_fixture SET status = 'played', "
		+ "home_goals = CASE WHEN home_club_id < away_club_id THEN 2 ELSE 0 END, "
		+ "away_goals = CASE WHEN away_club_id < home_club_id THEN 2 ELSE 0 END "
		+ "WHERE status <> 'played';")
	built.record.standings.recompute()
	built.save.set_status("complete")
	built.save.reload()


func _fresh(name: String = PRISTINE):
	_restores += 1
	season = TestSeasonMint.restore(SAVE_DIR, "italian-ux-%d" % _restores, name, season)
	assert_not_null(season, "the Italian UX save did not restore")
	PLDatabase.invalidate_caches()
	EntitySearch.invalidate()
	return season


func _rows(competition_id: String, groups: Array, per_group: int) -> Array:
	var out: Array = []
	for group in groups:
		for i in range(per_group):
			out.append({
				"position": i + 1, "group": str(group),
				"club_id": "%s-%s%d" % [competition_id, str(group), i],
				"club_abbr": "%s%s%d" % [str(group), str(group), i],
				"club_name": "Club %s%d" % [str(group), i], "played": 0, "won": 0,
				"drawn": 0, "lost": 0, "gf": 0, "ga": 0, "points": 0,
				"home_played": 0, "home_won": 0, "home_drawn": 0, "home_lost": 0,
				"home_gf": 0, "home_ga": 0, "away_played": 0, "away_won": 0,
				"away_drawn": 0, "away_lost": 0, "away_gf": 0, "away_ga": 0,
				"form": [],
			})
	return out


func _of_kind(items: Array, kind: String) -> Array:
	var out: Array = []
	for item in items:
		if str((item as Dictionary).get("kind", "")) == kind:
			out.append(item)
	return out


func _item(items: Array, id: String) -> Dictionary:
	for raw in items:
		var item: Dictionary = raw
		if str(item.get("id", "")) == id:
			return item
	return {}


func _collect_texts(node: Node, out: Array) -> void:
	for child in node.get_children():
		if child is Label:
			out.append((child as Label).text)
		_collect_texts(child, out)


func _by_club(rows: Array, club_id: String) -> Dictionary:
	for raw in rows:
		var row: Dictionary = raw
		if str(row.get("club_id", "")) == club_id:
			return row
	return {}


func test_the_italian_setup_labels_hub_sidebar_and_search_list_four_tiers() -> void:
	var current = _fresh()
	var short := {"SC3": "SERIE C", "SD": "SERIE D", "CI": "COPPA ITALIA",
		"SCI": "SUPERCOPPA"}
	for cid in short.keys():
		assert_eq(str(WikiCompetitions.SHORT.get(cid, "")), str(short[cid]),
			"%s has no encyclopedia short label" % cid)
	for cid in ["SC3", "SD"]:
		assert_eq(str(LeagueCompetitionLabels.NARROW_LABELS.get(cid, "")), cid,
			"%s has no narrow picker label" % cid)
		var row := {"id": cid, "short_name": str(short[cid])}
		assert_eq(LeagueCompetitionLabels.competition_code(row), cid,
			"%s does not read its switcher code" % cid)
		assert_eq(LeagueCompetitionLabels.competition_chip_label(row, 44.0), cid,
			"%s chip does not read %s on a phone" % [cid, cid])
	var choices := LeagueFloors.floor_choices("Italy")
	assert_eq(choices.size(), 5, "Italy does not ship its four floors and OFF")
	assert_eq(str((choices[1] as Dictionary).get("label", "")),
		"1 LEAGUE · SERIE A", "the Italian top floor label is wrong")
	assert_eq(str((choices[2] as Dictionary).get("label", "")),
		"2 LEAGUES · SERIE A, SERIE B", "the Italian second floor label is wrong")
	assert_eq(str((choices[3] as Dictionary).get("label", "")),
		"3 LEAGUES · SERIE A, SERIE B, SERIE C", "the Italian Serie C floor is wrong")
	assert_eq(str((choices[4] as Dictionary).get("label", "")),
		"4 LEAGUES · SERIE A, SERIE B, SERIE C, SERIE D",
		"the Italian Serie D floor lost a tier")
	assert_eq(LeagueFloors.floor_set({"Italy": "SD"}), CHAIN,
		"picking Serie D does not close up the four Italian tiers")
	assert_true(LeagueFloors.cups_eligible("Italy", {"Italy": "SD"}),
		"the Italian floor cannot turn its cups on")
	var screen := StubScreen.new()
	screen.state.wizard = {"floors": {"Italy": "SA"}, "competitions": ["SA"]}
	LeagueWizardActions.set_floor(screen, "Italy", "SD")
	assert_eq(screen.state.wizard["competitions"], CHAIN,
		"Serie D did not cascade the Italian pyramid")
	LeagueWizardActions.set_floor(screen, "Italy", "")
	assert_eq(screen.state.wizard["competitions"], [],
		"clearing Italy left a tier behind")
	screen.free()
	var index: Array = WikiCompetitions.index("SC3").get("items", [])
	var shorts := {}
	for raw in index:
		var item: Dictionary = raw
		shorts[str(item.get("short", ""))] = str(item.get("country", ""))
	for wanted in ["SERIE A", "SERIE B", "SERIE C", "SERIE D", "COPPA ITALIA",
			"SUPERCOPPA"]:
		assert_true(shorts.has(wanted), "the competition index lost %s" % wanted)
	assert_eq(str(shorts["SERIE A"]), "Italy", "Serie A is not filed under Italy")
	assert_eq(str(shorts["SERIE D"]), "Italy", "Serie D is not filed under Italy")
	var hub := LeagueSeasonState.build(current)
	var hub_shorts := {}
	for raw in hub.get("competitions", []):
		var comp: Dictionary = raw
		hub_shorts[str(comp.get("id", ""))] = str(comp.get("short", ""))
	for cid in CHAIN:
		assert_true(hub_shorts.has(str(cid)), "the hub lost %s" % str(cid))
	var active := LeagueSetupView.active_leagues(current.save)
	for cid in CHAIN:
		assert_true(active.has(str(cid)), "the setup sidebar lost %s" % str(cid))
	var groups := LeaguePicker.nations(active, LeagueWizardCustom.docs())
	var ws: Array = []
	for raw in LeaguePicker.flat(groups):
		ws.append(str((raw as Dictionary).get("label", "")))
	for name in ["Serie A", "Serie B", "Serie C", "Serie D"]:
		assert_true(ws.has(name), "the league sidebar lost %s" % name)
	var cup_ids: Array = []
	for raw in LeagueCupView.cups(current):
		cup_ids.append(str((raw as Dictionary).get("id", "")))
	assert_true(cup_ids.has("CI"), "the cups hub lost the Coppa Italia")
	assert_true(cup_ids.has("SCI"), "the cups hub lost the Supercoppa Italiana")
	var leagues := EntitySearch.run("Serie C", EntitySearch.LEAGUE)
	var league_ids: Array = []
	for raw in leagues:
		league_ids.append(str((raw as Dictionary).get("id", "")))
	assert_true(league_ids.has("SC3"), "search cannot find Serie C")
	leagues = EntitySearch.run("Serie D", EntitySearch.LEAGUE)
	league_ids = []
	for raw in leagues:
		league_ids.append(str((raw as Dictionary).get("id", "")))
	assert_true(league_ids.has("SD"), "search cannot find Serie D")
	var cups := EntitySearch.run("Coppa Italia", EntitySearch.CUP)
	var found_cups: Array = []
	for raw in cups:
		found_cups.append(str((raw as Dictionary).get("id", "")))
	assert_true(found_cups.has("CI"), "search cannot find the Coppa Italia")
	cups = EntitySearch.run("Supercoppa", EntitySearch.CUP)
	found_cups = []
	for raw in cups:
		found_cups.append(str((raw as Dictionary).get("id", "")))
	assert_true(found_cups.has("SCI"), "search cannot find the Supercoppa Italiana")


func test_the_italian_bands_legends_and_group_tabs_read_the_design() -> void:
	var current = _fresh()
	var sc3: Dictionary = current.save.rules_for("SC3")
	var sd: Dictionary = current.save.rules_for("SD")
	assert_eq(LeagueTableBands.bands_for(sc3, "SC3"),
		["promotion", "playoff", "playout", "relegation"], "the Serie C legend is wrong")
	assert_eq(LeagueTableBands.labels_for(["promotion", "playoff", "playout", "relegation"],
		true, "SC3"), ["UP", "PLO", "PLY", "REL"], "the Serie C phone legend is wrong")
	assert_eq(LeagueTableBands.labels_for(["promotion", "playoff", "playout", "relegation"],
		false, "SC3"), ["UP", "PLO", "PLAY-OUT", "RELEGATION"],
		"the Serie C wide legend is wrong")
	assert_eq(LeagueTableBands.bands_for(sd, "SD"), ["promotion", "relegation"],
		"the Serie D legend is wrong")
	assert_eq(LeagueTableBands.labels_for(["promotion", "relegation"], true, "SD"),
		["UP", "REL"], "the Serie D phone legend is wrong")
	assert_eq(LeagueTableBands.labels_for(["promotion", "relegation"], false, "SD"),
		["UP", "RELEGATION"], "the Serie D wide legend is wrong")
	var sc3_zone := func(position: int) -> String:
		return LeagueTableBands.zone_for({"competition_id": "SC3", "position": position,
			"club_id": "X"}, sc3, "SC3")
	assert_eq([sc3_zone.call(1), sc3_zone.call(2), sc3_zone.call(5), sc3_zone.call(6),
		sc3_zone.call(15), sc3_zone.call(16), sc3_zone.call(19), sc3_zone.call(20)],
		["promotion", "playoff", "playoff", "", "", "playout", "playout", "relegation"],
		"the Serie C bands are misplaced")
	var sd_zone := func(position: int) -> String:
		return LeagueTableBands.zone_for({"competition_id": "SD", "position": position,
			"club_id": "X"}, sd, "SD")
	assert_eq([sd_zone.call(1), sd_zone.call(2), sd_zone.call(16), sd_zone.call(17),
		sd_zone.call(18)], ["promotion", "", "", "relegation", "relegation"],
		"the Serie D bands are misplaced")
	assert_eq(LeagueTableBands.zone_for({"position": 1, "filial": true,
		"u23_blocked": false}, sc3, "SC3"), "promotion",
		"an eligible U23 lost its promotion band")
	assert_eq(LeagueTableBands.zone_for({"position": 1, "filial": true,
		"u23_blocked": true}, sc3, "SC3"), "",
		"a blocked U23 kept a promotion band")
	assert_eq(LeagueTableGroups.label("A", "SC3"), "GIRONE A", "Serie C lost its Girone label")
	assert_eq(LeagueTableGroups.label("I", "SD"), "GIRONE I", "Serie D lost its Girone label")
	assert_eq(LeagueTableGroups.label("A", "LL3"), "GROUP A", "Spain lost its Group label")
	var groups: Array = ["A", "B", "C", "D", "E", "F", "G", "H", "I"]
	var phone := Vector2(411, 914)
	var phone_strip := LeagueTableGroups.tabs(groups, "SD", "A", phone, true, 0.0)
	assert_gt(float(phone_strip["max_scroll"]), 0.0,
		"Serie D's nine groups fit a phone without scrolling")
	assert_true(bool(phone_strip["cue_right"]), "a busy group strip drew no right cue")
	assert_false(bool(phone_strip["cue_left"]), "the first group drew a left cue")
	var phone_view: Rect2 = phone_strip["view"]
	for raw in phone_strip["items"]:
		var item: Dictionary = raw
		if str(item.get("kind", "")) != "choice":
			continue
		var rect: Rect2 = item["rect"]
		assert_gte(rect.size.y, UiTokens.TAP_H, "%s is under the touch floor" % str(item["id"]))
		assert_gte(rect.size.x, LeagueTableGroups.MIN_W, "%s is too narrow to read" % str(item["id"]))
		assert_true(rect.position.y >= phone_view.position.y - 0.01,
			"%s fell above the strip" % str(item["id"]))
		assert_true(rect.end.y <= phone_view.end.y + 0.01,
			"%s fell below the strip" % str(item["id"]))
	var brought := LeagueTableGroups.tabs(groups, "SD", "I", phone, true, 0.0, 0.0, true)
	var last := _item(brought["items"], "tbl:group:I")
	var brought_view: Rect2 = brought["view"]
	var last_rect: Rect2 = last["rect"]
	assert_gte(last_rect.position.x, brought_view.position.x - 0.5,
		"the selected group sat before the strip view")
	assert_lte(last_rect.end.x, brought_view.end.x + 0.5,
		"the selected group sat past the strip view")
	assert_gt(float(brought["scroll"]), 0.0, "bringing the last group did not scroll")
	var desktop := LeagueTableGroups.tabs(groups, "SD", "A", Vector2(1280, 760), false, 0.0)
	assert_lte(float(desktop["max_scroll"]), 0.5,
		"Serie D's nine groups needed a scroll on desktop")
	assert_false(bool(desktop["cue_right"]), "a fitting desktop strip drew a right cue")
	var desktop_view: Rect2 = desktop["view"]
	for raw in desktop["items"]:
		var item: Dictionary = raw
		if str(item.get("kind", "")) != "choice":
			continue
		assert_true(desktop_view.encloses(item["rect"]),
			"%s fell outside the desktop strip" % str(item["id"]))
	var rows := _rows("SD", groups, 18)
	var board := LeagueTableView.new()
	board.mode = LeagueTableView.COMPACT
	board.board.size = phone
	var view := {"table": rows, "rules": sd, "league_tab": "SD", "touch": true,
		"competitions": []}
	var items: Array = board.layout(phone, view)
	assert_eq(board.group_tab, "A", "the first group did not open")
	for group in groups:
		var chip := _item(items, "tbl:group:" + str(group))
		assert_false(chip.is_empty(), "the Serie D table lost group %s" % str(group))
		assert_eq(str(chip["label"]), "GIRONE " + str(group),
			"the Serie D group tab lost its Girone label")
		assert_true(bool(chip.get("in_band", false)), "a group chip is not clipped to its band")
		assert_gte((chip["rect"] as Rect2).size.y, UiTokens.TAP_H,
			"a group chip is under the thumb")
	assert_gt(board.group_max, 0.0, "the table did not hold a scrolling group strip")
	assert_eq(_of_kind(items, "table_row").size(), 18, "the table lost its first group rows")
	assert_true(board.press("tbl:group:I", null), "the last group tab took no press")
	assert_eq(board.group_tab, "I", "the last group tab did not switch")
	items = board.layout(phone, view)
	var shown: Array = _of_kind(items, "table_row")
	assert_eq(shown.size(), 18, "the last group lost its rows")
	for raw in shown:
		assert_eq(str((raw["row"] as Dictionary).get("group", "")), "I",
			"the last group table mixed another group")
	assert_gte((_item(items, "tbl:group:I")["rect"] as Rect2).position.x,
		board.group_band.position.x - 0.5, "the selected group stayed off view")
	assert_true(board.group_scroll > 0.0, "the selected group did not scroll into view")
	board.group_scroll = 0.0
	items = board.layout(phone, view)
	var before: float = (_item(items, "tbl:group:A")["rect"] as Rect2).position.x
	board.group_scroll = minf(board.group_max, 40.0)
	items = board.layout(phone, view)
	var after: float = (_item(items, "tbl:group:A")["rect"] as Rect2).position.x
	assert_lt(after, before, "scrolling the group strip did not shift its chips")
	var pinned := LeaguePinned.new()
	add_child(pinned)
	pinned.size = phone
	var body := LeagueBody.new()
	for raw in items:
		var item: Dictionary = raw
		if bool(item.get("pinned", false)) or bool(item.get("sticky", false)) \
				or LeagueBody.STICKY_KINDS.has(str(item.get("kind", ""))):
			body.pinned.append(item)
	pinned.body = body
	pinned._process(0.0)
	var band := pinned.group_strip.get_node("Band") as Control
	assert_true(band.visible, "the group strip band was not shown")
	assert_true(band.clip_contents, "the group strip band does not clip its chips")
	assert_almost_eq(band.size.x, board.group_band.size.x, 0.5,
		"the group strip band took the wrong width")
	assert_gte(band.get_child_count(), groups.size(),
		"the group strip band pooled fewer doors than groups")
	pinned.body = null
	pinned.free()
	body.free()
	var host := InputScreen.new()
	add_child(host)
	var scroll_board := LeagueTableView.new()
	scroll_board.group_max = 120.0
	scroll_board.group_scroll = 20.0
	scroll_board.group_band = Rect2(24.0, 100.0, 363.0, 44.0)
	scroll_board.tab_max = 0.0
	host.sheets.book.table = scroll_board
	host.drag_from = Vector2(100.0, 120.0)
	var input := LeagueScreenInput.new(host)
	assert_true(input._table_strip_scroll(0.0, 40.0),
		"a swipe on the group strip was not taken")
	assert_eq(scroll_board.group_scroll, 60.0, "the swipe did not scroll the group strip")
	assert_eq(host.refresh_count, 1, "the swipe did not refresh the table")
	scroll_board.group_scroll = 120.0
	assert_true(input._table_strip_scroll(0.0, 40.0), "a capped swipe was dropped")
	assert_eq(scroll_board.group_scroll, 120.0, "the group strip scrolled past its end")
	host.free()
	board.board.free()


func test_the_italian_u23_bands_markers_and_reason() -> void:
	var current = _fresh()
	PLDatabase.execute(
		"UPDATE league_table SET points = 0 WHERE competition_id = 'SC3';")
	PLDatabase.execute(
		"UPDATE league_table SET points = 100, gf = 30, ga = 5 "
		+ "WHERE club_id = 'ITA-ATU1' AND competition_id = 'SC3';")
	PLDatabase.invalidate_caches()
	EntitySearch.invalidate()
	var rows: Array = current.record.standings.table("SC3")
	var u23 := _by_club(rows, "ITA-ATU1")
	assert_true(bool(u23.get("filial", false)), "the U23 row lost its filial flag")
	assert_eq(str(u23.get("club_reserve_of", "")), "ITA-ATA1", "the U23 lost its parent")
	assert_eq(LeagueColumns.club_label(u23), str(u23["club_name"]) + " · U23",
		"the Italian reserve row lost its U23 tag")
	assert_eq(LeagueColumns.club_label({"club_name": "Reserve", "filial": true,
		"competition_id": "LL3"}), "Reserve · FILIAL",
		"a Spanish filial lost its FILIAL tag")
	var rules: Dictionary = current.save.rules_for("SC3")
	var screen := StubScreen.new()
	screen.season = current
	screen.sheets.book.table.league_tab = "SC3"
	var state := {"tables": {"SC3": rows}, "rules_by": {"SC3": rules},
		"competitions": [{"id": "SA"}, {"id": "SB"}, {"id": "SC3"}, {"id": "SD"}],
		"name": "Italian UX", "date": "2026-09-12", "interests": []}
	var view := LeagueTableViewBuilder.build(screen, state, rules)
	assert_eq(str((view["zones"] as Dictionary).get("ITA-ATU1", "")), "promotion",
		"the table view lost the eligible U23 band")
	assert_eq(str((view.get("notice", ""))), "", "an eligible U23 raised a block notice")
	var board := LeagueTableView.new()
	board.mode = LeagueTableView.COMPACT
	var items: Array = board.layout(Vector2(1280, 760), view)
	var found := _item(items, "club:ITA-ATU1")
	assert_false(found.is_empty(), "the table lost the Serie C U23 row")
	assert_eq(str(found.get("zone", "")), "promotion", "the U23 row lost its band")
	assert_eq(str(found.get("marker", "")), "", "an eligible U23 row carried a block marker")
	board.board.free()
	PLDatabase.execute("UPDATE club SET competition_id = 'SB' WHERE id = 'ITA-ATA1';")
	PLDatabase.invalidate_caches()
	rows = current.record.standings.table("SC3")
	state["tables"] = {"SC3": rows}
	var reason := ("U23 · ATALANTA U23 CANNOT PROMOTE WHILE ITS PARENT ATALANTA IS IN "
		+ "SERIE B · THE PLACE PASSES TO THE NEXT ELIGIBLE CLUB")
	view = LeagueTableViewBuilder.build(screen, state, rules)
	assert_eq(str((view["zones"] as Dictionary).get("ITA-ATU1", "")), "",
		"a blocked U23 kept its promotion band")
	assert_eq(str((view["markers"] as Dictionary).get("ITA-ATU1", "")), "NO PROMOTION",
		"a blocked U23 lost its promotion-block marker")
	assert_true(str(view.get("notice", "")).contains(reason),
		"the table view lost the full block reason: %s" % str(view.get("notice", "")))
	board = LeagueTableView.new()
	board.mode = LeagueTableView.COMPACT
	items = board.layout(Vector2(1280, 760), view)
	found = _item(items, "club:ITA-ATU1")
	assert_eq(str(found.get("zone", "")), "", "the blocked U23 row kept a band")
	assert_eq(str(found.get("marker", "")), "NO PROMOTION",
		"the blocked U23 row lost its marker")
	board.board.free()
	screen.state.rules = {"target": "SC3", "club_id": "ITA-ATU1", "rank": 1, "cups": {},
		"playoff": ""}
	var sheet := LeagueRulesSheet.new()
	var rules_view := sheet.view(screen)
	var projected: Array = (rules_view.get("projected", {}) as Dictionary).get("rows", [])
	var projected_u23 := _by_club(projected, "ITA-ATU1")
	assert_eq(str(projected_u23.get("band", "")), "filial",
		"the blocked U23 projection lost its filial band")
	assert_eq(str(projected_u23.get("label", "")), "U23 · NO PROMOTION",
		"the blocked U23 projection lost its U23 label")
	assert_true(str(projected_u23.get("reason", "")).contains(reason),
		"the blocked U23 projection lost its full reason")
	for touch in [false, true]:
		screen.touch = touch
		var vp: Vector2 = Vector2(411, 914) if touch else Vector2(1280, 760)
		var laid: Array = sheet.layout(vp, sheet.view(screen))
		var notes: Array = []
		for raw in laid:
			var item: Dictionary = raw
			if str(item.get("kind", "")) == "note":
				notes.append(str(item.get("label", "")))
		assert_true(" ".join(PackedStringArray(notes)).contains(reason),
			"the rules sheet lost the full U23 reason at %s" % vp)
	sheet.board.free()
	screen.free()


func test_the_italian_rules_sheet_lists_every_rule_desktop_and_phone() -> void:
	_fresh()
	var screen := StubScreen.new()
	screen.season = season
	for target in ["SC3", "SD"]:
		screen.state.rules = {"target": target, "club_id": "", "rank": 0, "cups": {},
			"playoff": ""}
		for touch in [false, true]:
			screen.touch = touch
			var vp: Vector2 = Vector2(411, 914) if touch else Vector2(1280, 760)
			var sheet := LeagueRulesSheet.new()
			var view := sheet.view(screen)
			var items: Array = sheet.layout(vp, view)
			var labels: Array = []
			for raw in items:
				var item: Dictionary = raw
				var rect: Rect2 = item["rect"]
				if bool(item.get("pinned", false)):
					continue
				assert_lte(rect.end.x, vp.x + 0.01,
					"%s rules item runs past %s: %s" % [target, vp,
						str(item.get("label", ""))])
				if str(item.get("kind", "")) == "note" \
						or str(item.get("kind", "")) == "caption":
					labels.append(str(item.get("label", "")))
			var joined := "\n".join(PackedStringArray(labels))
			if target == "SC3":
				assert_true(joined.contains("WIN 3 · DRAW 1 · 20 CLUBS · 38 MATCHDAYS · 3 GROUPS"),
					"the Serie C rules lost its structure")
				assert_true(joined.contains("1ST OF EACH GROUP PROMOTED TO SERIE B · 3 UP"),
					"the Serie C rules lost its group promotion note")
				assert_true(joined.contains("2ND–5TH OF EACH GROUP · 12-CLUB PLAY-OFF"),
					"the Serie C rules lost its play-off note")
				assert_true(joined.contains("SEEDS 1–4 BYE TO QUARTER-FINALS"),
					"the Serie C rules lost its seeding note")
				assert_true(joined.contains("16TH V 19TH"),
					"the Serie C rules lost its play-out note")
				assert_true(joined.contains("U23 SIDES · NEVER SERIE A · NEVER THEIR PARENT'S TIER"),
					"the Serie C rules lost the U23 law")
				assert_true(joined.contains("COPPA ITALIA PRELIMINARY · 4 LIVE SERIE C QUALIFIERS"),
					"the Serie C rules lost its Coppa Italia note")
				assert_true(joined.contains("TIEBREAK · POINTS › GOAL DIFFERENCE › GOALS FOR"),
					"the Serie C rules lost its tiebreak chain")
			else:
				assert_true(joined.contains("WIN 3 · DRAW 1 · 18 CLUBS · 34 MATCHDAYS · 9 GROUPS"),
					"the Serie D rules lost its structure")
				assert_true(joined.contains("1ST OF EACH GROUP PROMOTED TO SERIE C · 9 UP"),
					"the Serie D rules lost its group promotion note")
				assert_true(joined.contains("CLOSED FLOOR · BOTTOM TWO OF EACH GROUP"),
					"the Serie D rules lost its closed-floor note")
				assert_true(joined.contains("U23 SIDES · NEVER SERIE A · NEVER THEIR PARENT'S TIER"),
					"the Serie D rules lost the U23 law")
			sheet.board.free()
	screen.free()


func test_the_italian_podium_shows_groups_playoffs_and_playouts() -> void:
	var current = _fresh(FINISHED)
	var built := LeagueSeasonState.build(current)
	var sections: Array = (built.get("summary", {}) as Dictionary).get("competitions", [])
	assert_eq(sections.size(), 4, "the Italian podium lost a tier")
	var sc3_section := {}
	var sd_section := {}
	for raw in sections:
		var section: Dictionary = raw
		if str(section.get("id", "")) == "SC3":
			sc3_section = section
		elif str(section.get("id", "")) == "SD":
			sd_section = section
	assert_false(sc3_section.is_empty(), "the podium lost Serie C")
	assert_false(sd_section.is_empty(), "the podium lost Serie D")
	assert_eq((sc3_section.get("groups", []) as Array).size(), 3,
		"Serie C did not show three groups")
	assert_eq((sd_section.get("groups", []) as Array).size(), 9,
		"Serie D did not show nine groups")
	for raw in (sc3_section.get("groups", []) as Array):
		var group: Dictionary = raw
		assert_false((group.get("champion", {}) as Dictionary).is_empty(),
			"a Serie C group lost its champion")
		assert_false((group.get("promoted", {}) as Dictionary).is_empty(),
			"a Serie C group lost its promoted club")
		assert_eq((group.get("relegated", []) as Array).size(), 3,
			"a Serie C group lost its relegated places")
	for raw in (sd_section.get("groups", []) as Array):
		var group: Dictionary = raw
		assert_false((group.get("champion", {}) as Dictionary).is_empty(),
			"a Serie D group lost its champion")
		assert_false((group.get("promoted", {}) as Dictionary).is_empty(),
			"a Serie D group lost its promoted club")
		assert_eq((group.get("relegated", []) as Array).size(), 2,
			"a Serie D group lost its closed floor")
	assert_eq((sc3_section.get("relegated", []) as Array).size(), 9,
		"Serie C did not list nine relegated clubs")
	assert_eq((sd_section.get("relegated", []) as Array).size(), 18,
		"Serie D did not list its closed floor clubs")
	assert_true((sc3_section.get("europe", []) as Array).is_empty(),
		"Serie C was given a European band")
	assert_true((sd_section.get("europe", []) as Array).is_empty(),
		"Serie D was given a European band")
	var playoffs: Dictionary = (built.get("summary", {}) as Dictionary).get("playoffs", {})
	var sc3_bracket: Dictionary = playoffs.get("SC3", {})
	assert_eq(str(sc3_bracket.get("format", "")), "serie_c_twelve",
		"the podium lost the Serie C play-off format")
	var playouts: Variant = (built.get("summary", {}) as Dictionary).get(
		"serie_c_playouts", [])
	assert_eq((playouts as Array).size(), 6, "the podium lost the Serie C play-outs")
	var lines := LeaguePodiumModel.playoff_lines(sc3_bracket, current.save.rules_for("SC3"))
	var joined_lines := "\n".join(PackedStringArray(lines))
	assert_true(joined_lines.contains("ROUND 1 → QUARTER-FINALS → SEMI-FINALS → FINAL"),
		"the play-off lines lost the ladder path")
	assert_true(joined_lines.contains("WINNER"), "the play-off lines lost the winner")
	var sheet := LeaguePodiumSheet.new()
	for touch in [false, true]:
		var vp: Vector2 = Vector2(411, 914) if touch else Vector2(1280, 760)
		var pod_view := {"summary": built.get("summary", {}), "touch": touch,
			"continental": [], "player_interests": []}
		var items: Array = sheet.layout(vp, pod_view)
		var extent: Dictionary = items[0]
		assert_almost_eq(sheet.frame_height(pod_view),
			(extent["rect"] as Rect2).size.y, 0.31,
			"the podium frame height disagreed with its layout at %s" % vp)
		var texts: Array = []
		_collect_texts(sheet.body, texts)
		var joined := "\n".join(PackedStringArray(texts))
		assert_true(joined.contains("SERIE C"), "the podium lost Serie C at %s" % vp)
		assert_true(joined.contains("SERIE D"), "the podium lost Serie D at %s" % vp)
		assert_true(joined.contains("GIRONE A"), "the podium lost Girone A at %s" % vp)
		assert_true(joined.contains("GIRONE C"), "Serie C lost its third group at %s" % vp)
		assert_true(joined.contains("GIRONE I"), "Serie D lost its ninth group at %s" % vp)
		assert_true(joined.contains("CHAMPION"), "the podium lost a group champion at %s" % vp)
		assert_true(joined.contains("PLAY-OFFS"), "the podium lost the play-offs at %s" % vp)
		assert_true(joined.contains("ROUND 1"), "the podium lost round 1 at %s" % vp)
		assert_true(joined.contains("QUARTER-FINALS"),
			"the podium lost the quarter-finals at %s" % vp)
		assert_true(joined.contains("SEMI-FINALS"), "the podium lost the semi-finals at %s" % vp)
		assert_true(joined.contains("FINAL"), "the podium lost the final at %s" % vp)
		assert_true(joined.contains("PLAY-OUTS"), "the podium lost the play-outs at %s" % vp)
		assert_true(joined.contains("RELEGATED"), "the podium lost its relegated list at %s" % vp)
		assert_true(joined.contains("CLOSED FLOOR"),
			"the podium lost the Serie D closed floor at %s" % vp)
	sheet.body.free()
