extends GdToolsTest


const DESKTOP := Vector2(1280, 900)

var sheet: LeaguePodiumSheet = null


func before_all() -> void:
	sheet = LeaguePodiumSheet.new()


func _view() -> Dictionary:
	return {"summary": _summary(), "name": "Test League", "season": "2026/27",
		"continental": _continental(), "touch": false}


func _summary() -> Dictionary:
	return {
		"competitions": [{
			"id": "PL", "name": "Premier League", "short": "PL",
			"champion": {"club": "Arsenal", "points": 88},
			"runner_up": {"club": "Chelsea", "points": 84},
			"europe": [{"position": 1, "club": "Arsenal", "zone": "Arsenal"},
				{"position": 5, "club": "Tottenham", "zone": "Tottenham"},
				{"position": 9, "club": "Unlisted", "zone": "Not in the table"}],
			"table": [{"club_id": "Arsenal", "points": 88}, {"club_id": "Tottenham", "points": 66}],
			"relegated": [{"position": 18, "club": "Burnley"}],
			"top_scorers": [{"name": "Haaland", "goals": 31}],
			"rules": {"ucl_places": 4, "uel_places": 1, "uecl_places": 1, "clubs": 20},
			"prize": 5000000,
		}],
		"playoffs": {"PL": {"text": "third plays sixth"}},
		"playout": {"PL": {"text": "fourth bottom plays fifth"}},
		"relegation": {"text": "Arsenal 2 – 1 Chelsea"},
		"cups": [{"id": "FAC", "name": "FA Cup", "short": "FA CUP", "winner_name": "Leeds",
			"runner_up_name": "Hull", "home_goals": 2, "away_goals": 1, "pens_home": -1,
			"pens_away": -1, "extra_time": false}],
	}


func _continental() -> Array:
	return [{"id": "UCL", "winner_name": "Real Madrid", "runner_up_name": "Inter",
		"home_goals": 2, "away_goals": 0, "prize": 12000000}]


func _promotion_view() -> Dictionary:
	return {"summary": {
		"competitions": [{
			"id": "CH", "name": "Championship", "short": "CH",
			"champion": {"club": "Leeds", "points": 92},
			"runner_up": {"club": "Burnley", "points": 90},
			"europe": [], "relegated": [],
			"promotion": {"automatic": [{"position": 1, "club_name": "Leeds", "points": 92},
				{"position": 2, "club_name": "Burnley", "points": 90}],
				"playoff": [{"position": 3, "club_name": "Sunderland", "points": 84}]},
			"rules": {"promotion_places": 2, "promotion_playoff_places": 1},
			"table": [],
		}]}, "name": "Pyramid", "season": "", "continental": [], "touch": true}


func _all(node: Node, out: Array) -> void:
	for child in node.get_children():
		out.append(child)
		_all(child, out)
	return


func _texts(node: Node) -> Array:
	var nodes: Array = []
	_all(node, nodes)
	var out: Array = []
	for child in nodes:
		if child is Label:
			out.append((child as Label).text)
	return out


func test_the_podium_body_builds_one_section_per_league() -> void:
	var view := _view()
	var items: Array = sheet.layout(DESKTOP, view)
	var extent: Dictionary = items[0]
	assert_eq(str(extent["kind"]), "extent", "the podium drew no scroll extent")
	assert_gt(float((extent["rect"] as Rect2).size.y), 0.0, "the podium frame took no height")
	assert_eq(sheet.body.get_child_count(), 1, "the podium body is not one stack")
	var stack := sheet.body.get_child(0)
	assert_true(stack is VBoxContainer, "the podium body is not a container")
	assert_true(stack.get_child_count() > 6, "the podium dropped its section lines")


func test_the_frame_height_reads_the_same_tree_as_the_layout() -> void:
	var view := _view()
	var items: Array = sheet.layout(DESKTOP, view)
	var framed: float = sheet.frame_height(view)
	var extent: Rect2 = items[0]["rect"]
	assert_almost_eq(framed, extent.size.y, 0.01, "frame_height and the layout disagree")


func test_the_podium_names_its_honours() -> void:
	sheet.layout(DESKTOP, _view())
	var texts := _texts(sheet.body)
	var joined := "\n".join(PackedStringArray(texts))
	assert_true(joined.contains("Arsenal"), "the podium lost the champion")
	assert_true(joined.contains("CHELSEA") or joined.contains("Chelsea"),
		"the podium lost the runner-up")
	assert_true(joined.contains("Tottenham"), "the podium lost a European place")
	assert_true(joined.contains("Burnley"), "the podium lost a relegated club")
	assert_true(joined.contains("Haaland"), "the podium lost the top scorer")
	assert_true(joined.contains("FA CUP"), "the podium lost a domestic honour")
	assert_true(joined.contains("Real Madrid"), "the podium lost a continental honour")
	assert_true(joined.contains("PLAY-OFFS"), "the podium lost the play-off note")
	assert_true(joined.contains("PLAY-OUT"), "the podium lost the play-out note")
	assert_true(joined.contains("RELEGATION"), "the podium lost the relegation tie")


func test_the_podium_rows_carry_zone_bars() -> void:
	sheet.layout(DESKTOP, _view())
	var nodes: Array = []
	_all(sheet.body, nodes)
	var bars: Array = []
	for node in nodes:
		if node is ColorRect and (node as ColorRect).custom_minimum_size == Vector2(3.0, 12.0):
			bars.append(node)
	assert_eq(bars.size(), 4, "the podium drew no band for a Europe or relegated row")
	assert_eq((bars[0] as ColorRect).color, LeagueChrome.zone_color("ucl"),
		"the top row lost its Champions League band")
	assert_eq((bars[bars.size() - 1] as ColorRect).color, LeagueChrome.zone_color("relegation"),
		"the drop row lost its relegation band")


func test_a_promoting_tier_lists_its_ladder() -> void:
	var view := _promotion_view()
	sheet.layout(DESKTOP, view)
	var joined := "\n".join(PackedStringArray(_texts(sheet.body)))
	assert_true(joined.contains("PROMOTION"), "the promoting tier lost its heading")
	assert_true(joined.contains("Sunderland"), "the promoting tier lost its play-off place")
	assert_false(joined.contains("EUROPEAN PLACES"), "a promoting tier drew European places")


func test_a_ladder_keeps_a_row_for_every_named_place() -> void:
	var base := {"id": "CH", "name": "Championship", "champion": {"club": "Leeds", "points": 92},
		"runner_up": {"club": "Burnley", "points": 90}, "europe": [], "relegated": [],
		"table": [], "rules": {}}
	var named: Dictionary = base.duplicate()
	named["rules"] = {"promotion_places": 3}
	var plain := sheet.frame_height({"summary": {"competitions": [base]}})
	var ladder := sheet.frame_height({"summary": {"competitions": [named]}})
	assert_almost_eq(ladder - plain, 3.0 * 16.0, 0.01,
		"the ladder did not keep a row per named place")


func test_an_empty_podium_takes_no_height() -> void:
	assert_eq(sheet.frame_height({}), 0.0, "an empty podium reserved height")
	assert_eq(sheet.frame_height({"summary": {}}), 0.0, "an empty summary reserved height")


func test_the_hints_are_cleared_with_the_body() -> void:
	sheet.hints.add(Rect2(0.0, 0.0, 20.0, 20.0), "2026-08-01")
	sheet.layout(DESKTOP, _view())
	assert_eq(sheet.hints.zones.size(), 0, "the podium kept another page's date hints")


func test_the_podium_names_the_dutch_periods_and_european_playoff() -> void:
	var view := {"summary": {
		"competitions": [{
			"id": "ED", "name": "Eerste Divisie", "short": "ED",
			"champion": {"club": "Heracles", "points": 80},
			"runner_up": {"club": "NAC Breda", "points": 78},
			"europe": [], "relegated": [{"position": 20, "club": "Dordrecht"}],
			"periods": [{"period": 1, "club": "Emmen"}, {"period": 2, "club": "Graafschap"},
				{"period": 3, "club": "Volendam"}, {"period": 4, "club": "Vitesse"}],
			"rules": {"promotion_places": 2, "promotion_playoff_places": 6, "clubs": 20},
			"table": [],
		}, {
			"id": "ER", "name": "Eredivisie", "short": "ER",
			"champion": {"club": "PSV", "points": 82},
			"runner_up": {"club": "Ajax", "points": 80},
			"europe": [{"position": 1, "club": "PSV", "zone": "PSV"}],
			"relegated": [{"position": 17, "club": "Willem II"}],
			"rules": {"ucl_places": 3, "uel_places": 1, "uecl_places": 0,
				"europe_playoff_places": 4, "clubs": 18},
			"table": [],
		}],
		"europe_playoff": {"competition": "ER", "text": "AZ won the European play-off"},
	}, "name": "Netherlands", "season": "2026/27", "continental": [], "touch": false}
	sheet.layout(DESKTOP, view)
	var texts := _texts(sheet.body)
	var joined := "\n".join(PackedStringArray(texts))
	assert_true(joined.contains("PERIOD TITLES"), "the podium lost the period titles header")
	assert_true(joined.contains("Emmen"), "the podium lost a period champion")
	assert_true(joined.contains("EUROPEAN PLAY-OFF"), "the podium lost the European play-off line")
	assert_true(joined.contains("AZ won the European play-off"),
		"the podium lost the European play-off result")


func test_a_finals_league_names_champions_premiers_and_asian_places() -> void:
	var view := {"summary": {"competitions": [{
		"id": "ALM", "name": "A-League Men", "short": "ALM",
		"champion": {"club": "Auckland", "points": 52},
		"premiers": {"club": "Auckland", "points": 52},
		"champions": {"club": "Sydney FC"},
		"finalist": {"club": "Melbourne Victory"},
		"runner_up": {"club": "Wellington", "points": 49},
		"finals": [{"id": "FINALS_GF", "name": "GRAND FINAL", "legs": 1, "ties": [{
			"home_name": "Melbourne Victory", "away_name": "Sydney FC", "home_goals": 1,
			"away_goals": 1, "pens_home": 3, "pens_away": 4, "extra_time": true,
			"played": true}]}, {"id": "FINALS_SF", "name": "SEMI-FINAL", "legs": 2,
			"ties": []}],
		"asia": [{"position": 2, "club": "Sydney FC", "club_id": "", "reason": "ACLE LS"}],
		"europe": [], "relegated": [], "table": [],
		"rules": {"closed": true, "clubs": 13},
	}]}, "name": "Australia", "season": "2026/27", "continental": [], "touch": false}
	sheet.layout(DESKTOP, view)
	var joined := "\n".join(PackedStringArray(_texts(sheet.body)))
	assert_true(joined.contains("CHAMPIONS · GRAND FINAL"), "the Champions lost their Grand Final tag")
	assert_true(joined.contains("PREMIERS · LADDER 1ST  Auckland · 52 PTS"),
		"the Premiers are missing")
	assert_true(joined.contains("RUNNER-UP · GRAND FINAL  Melbourne Victory"),
		"the runner-up is not the losing finalist")
	assert_true(joined.contains("GRAND FINAL  Melbourne Victory 1-1 Sydney FC · 3-4 PENS"),
		"the Grand Final result is missing")
	assert_true(joined.contains("SEMI-FINAL  TO BE DECIDED"), "an open round is not marked")
	assert_true(joined.contains("ASIAN PLACES · DISPLAY ONLY"), "the Asian places are missing")
	assert_true(joined.contains("ACLE LS"), "the Asian place lost its round")
	assert_false(joined.contains("RELEGATED"), "a closed league drew a relegation block")
	assert_false(joined.contains("EUROPEAN PLACES"), "a closed league drew European places")


func test_the_podium_heading_starts_below_the_header_bar() -> void:
	var view := _view()
	((view["summary"]["competitions"] as Array)[0] as Dictionary)["champion"] = {
		"club": "Arsenal", "club_id": "ENG-ARS1", "points": 88}
	var items: Array = sheet.layout(DESKTOP, view)
	var stack := sheet.body.get_child(0) as VBoxContainer
	var top: float = LeagueChrome.HEADER + LeaguePodiumBody.TOP_PAD
	assert_almost_eq(stack.position.y, top, 0.01, "the podium heading sits under the header bar")
	assert_gte(sheet.body.size.y, top + stack.size.y, "the podium body is shorter than its stack")
	var y := top
	var hero_y := -1.0
	for child in stack.get_children():
		if (child as Control).custom_minimum_size.y == LeaguePodiumBody.HERO_H:
			hero_y = y
			break
		y += (child as Control).custom_minimum_size.y
	assert_gt(hero_y, LeagueChrome.HEADER + 20.0, "the champion strip has no room for its heading")
	var door_y := -1.0
	for item in items:
		if str((item as Dictionary).get("id", "")).ends_with("ENG-ARS1"):
			door_y = ((item as Dictionary)["rect"] as Rect2).position.y
			break
	assert_almost_eq(door_y, hero_y, 0.01, "the champion door is off its drawn row")


func test_a_j2_podium_lists_each_play_off_tie_and_the_level_rule() -> void:
	var tie := {"label": "SEMI-FINAL 1", "home_name": "Shonan", "home_position": 3,
		"home_goals": 1, "away_goals": 1, "away_name": "Albirex", "away_position": 6,
		"decided_by": JapanPlayoff.LEVEL, "winner_club": "Shonan"}
	var view := {"summary": {"competitions": [{
		"id": "J2L", "name": "J2 League", "short": "J2L",
		"champion": {"club": "Sendai", "points": 80},
		"runner_up": {"club": "Kofu", "points": 76},
		"europe": [], "relegated": [], "table": [],
		"rules": {"promotion_places": 2, "promotion_playoff_places": 4,
			"playoff": {"level_after_90": "higher"}},
	}], "playoffs": {"J2L": {"text": "Shonan promoted",
		"rounds": [{"name": "SEMI-FINALS", "ties": [tie]}]}}},
		"name": "Japan", "season": "2026", "continental": [], "touch": false}
	var items: Array = sheet.layout(DESKTOP, view)
	var joined := "\n".join(PackedStringArray(_texts(sheet.body)))
	assert_true(joined.contains("NO EXTRA TIME OR PENALTIES"), "the J2 play-off rule is missing")
	assert_true(joined.contains("SEMI-FINAL 1  Shonan (3) 1 – 1 Albirex (6)"),
		"the J2 play-off tie is missing")
	assert_true(joined.contains("LEVEL → HIGHER SEED Shonan THROUGH"),
		"the level tie does not name the higher seed")
	assert_almost_eq(sheet.frame_height(view), (items[0]["rect"] as Rect2).size.y, 0.01,
		"the play-off lines broke the frame height")
	assert_eq(LeaguePodiumModel.playoff_lines({"rounds": [{"ties": [tie]}]}, {}), [],
		"a league without the level rule listed ties")


func _honours_view(cup_count: int, cont_count: int) -> Dictionary:
	var cups: Array = []
	for i in range(cup_count):
		cups.append({"id": "C%d" % i, "name": "Cup %d" % i, "short": "CUP %d" % i,
			"winner": "W%d" % i, "winner_name": "Winner %d" % i,
			"runner_up": "R%d" % i, "runner_up_name": "Runner %d" % i,
			"home_goals": 2, "away_goals": 1, "pens_home": -1, "pens_away": -1,
			"extra_time": false})
	var continental: Array = []
	for i in range(cont_count):
		continental.append({"id": "U%d" % i, "winner": "CW%d" % i,
			"winner_name": "Cont %d" % i, "runner_up_name": "Rival %d" % i,
			"home_goals": 2, "away_goals": 0, "pens_home": -1, "pens_away": -1,
			"extra_time": false})
	return {"summary": {"competitions": [{
		"id": "PL", "name": "Premier League", "short": "PL",
		"champion": {"club": "Arsenal"}, "runner_up": {"club": "Chelsea"},
		"europe": [], "relegated": [], "table": [], "rules": {}}], "cups": cups},
		"name": "Test", "season": "2026/27", "continental": continental, "touch": false}


func test_the_honours_grid_uses_responsive_columns_at_both_densities() -> void:
	var view := _honours_view(5, 4)
	var viewports := [Vector2(1600, 900), Vector2(1649, 900), Vector2(1280, 720),
		Vector2(1024, 600), Vector2(913, 411), Vector2(411, 914)]
	var expected := [3, 3, 2, 2, 1, 1]
	var seen: Array = []
	for density in [1.0, 2.0]:
		TestUiGridProbe.sync(density)
		var row: Array = []
		for i in range(viewports.size()):
			var vp: Vector2 = viewports[i]
			var items: Array = sheet.layout(vp, view)
			var extent: Rect2 = items[0]["rect"]
			assert_almost_eq(sheet.frame_height(view, vp), extent.size.y, 0.51,
				"frame_height disagreed with the layout at %s density %s" % [vp, density])
			var grid := TestUiGridProbe.layout(vp)
			var cols := int(grid["cols"])
			var cell_w := float(grid["cell_w"])
			assert_eq(cols, expected[i], "honours chose the wrong columns at %s" % vp)
			var zones: Array = sheet.body.club_zones
			assert_eq(zones.size(), 9, "the honours dropped a club zone at %s" % vp)
			for z in range(zones.size()):
				var rect: Rect2 = (zones[z] as Dictionary)["rect"]
				var local := z if z < 5 else z - 5
				assert_almost_eq(rect.size.x, cell_w, 0.01,
					"an honour cell width drifted at %s" % vp)
				assert_almost_eq(rect.position.x, LeaguePodiumBody.EDGE
					+ TestUiGridProbe.cell_x(local % cols, cols, cell_w,
						TestUiGridProbe.GUTTER, 0.0), 0.01,
					"an honour cell left its column at %s" % vp)
				assert_gte(rect.position.x, TestUiGridProbe.MARGIN - 0.01,
					"an honour cell crossed the left margin at %s" % vp)
				assert_lte(rect.end.x, vp.x - TestUiGridProbe.MARGIN + 0.01,
					"an honour cell crossed the right margin at %s" % vp)
			for a in range(zones.size()):
				for b in range(a + 1, zones.size()):
					assert_false(((zones[a] as Dictionary)["rect"] as Rect2).intersects(
						(zones[b] as Dictionary)["rect"] as Rect2),
						"two honour cells overlap at %s density %s" % [vp, density])
			row.append([cols, cell_w, (zones[0] as Dictionary)["rect"].size.x,
				(zones[0] as Dictionary)["rect"].position.x])
		seen.append(row)
	TestUiGridProbe.sync(1.0)
	assert_eq(seen[0], seen[1], "the honour columns moved with display density")


func test_the_podium_extent_ends_at_its_last_row_and_the_body_adds_one_gap() -> void:
	var view := _view()
	var items: Array = sheet.layout(DESKTOP, view)
	var extent: Rect2 = items[0]["rect"]
	var top: float = LeagueChrome.HEADER + LeaguePodiumBody.TOP_PAD
	assert_almost_eq(extent.position.y, top, 0.01,
		"the podium extent ignored its top padding")
	var stack := sheet.body.get_child(0) as VBoxContainer
	var bottom := top
	for child in stack.get_children():
		bottom += (child as Control).custom_minimum_size.y
	assert_almost_eq(extent.end.y, bottom, 0.01,
		"the podium extent does not end at the last real row")
	var raw := bottom - LeagueChrome.HEADER
	var body := LeagueBody.new()
	body.set_sheet(items, Vector2(DESKTOP.x, LeagueChrome.HEADER + raw - 40.0), true, 0.0)
	assert_gt(body.max_scroll(), 0.0, "the podium body did not overflow the short window")
	assert_almost_eq(body.content_height - raw, 56.0 + 24.0, 0.01,
		"the podium body did not leave exactly one trailing gap")
	body.free()


func test_the_champion_hero_flag_scales_with_the_headline_role() -> void:
	var view := _view()
	((view["summary"]["competitions"] as Array)[0] as Dictionary)["champion"] = {
		"club": "Arsenal", "club_id": "ENG-ARS1", "points": 88}
	sheet.layout(DESKTOP, view)
	var stack := sheet.body.get_child(0) as VBoxContainer
	var hero: Control = null
	for child in stack.get_children():
		if absf((child as Control).custom_minimum_size.y - LeaguePodiumBody.HERO_H) < 0.01:
			hero = child as Control
			break
	assert_not_null(hero, "the podium lost its champion hero strip")
	var icons: Array = []
	var boxes: Array = []
	_all(hero, icons)
	for node in icons:
		if node is TextureRect:
			icons = [node]
			break
		if node is HBoxContainer:
			boxes.append(node)
	assert_eq(icons.size(), 1, "the champion hero lost its club flag")
	var icon := icons[0] as TextureRect
	var want: Vector2 = EntityLabel.heading_flag_size(30.0)
	assert_almost_eq(icon.custom_minimum_size.y, want.y, 0.01,
		"the champion hero flag ignored the heading flag helper")
	var row := icon.get_parent() as HBoxContainer
	assert_eq(row.get_theme_constant("separation"), 8,
		"the champion hero flag lost its 8-unit heading gap")
	assert_eq(icon.size_flags_vertical, Control.SIZE_SHRINK_CENTER,
		"the champion hero flag is not vertically centred")
	var plain := _view()
	sheet.layout(DESKTOP, plain)
	var plain_hero: Control = null
	for child in (sheet.body.get_child(0) as VBoxContainer).get_children():
		if absf((child as Control).custom_minimum_size.y - LeaguePodiumBody.HERO_H) < 0.01:
			plain_hero = child as Control
			break
	var plain_nodes: Array = []
	_all(plain_hero, plain_nodes)
	for node in plain_nodes:
		assert_false(node is TextureRect,
			"a champion without a club id reserved blank flag space")


func _zone_view() -> Dictionary:
	return {"summary": {"competitions": [{
		"id": "KL1", "name": "K League 1", "short": "KL1",
		"champion": {"club": "Ulsan", "points": 70},
		"runner_up": {"club": "Jeonbuk", "points": 68},
		"asia": [
			{"position": 1, "club_name": "Ulsan", "reason": "ACLE LS", "points": 70},
			{"position": 2, "club_name": "Jeonbuk", "reason": "ACLE LS", "points": 68},
			{"position": 3, "club_name": "Pohang", "reason": "ACLE PS", "points": 60},
		],
		"relegated": [], "rules": {"clubs": 12},
	}]}, "name": "K League", "season": "2026/27", "continental": [], "touch": false}


func _has_text(node: Node, text: String) -> bool:
	if node is Label and (node as Label).text == text:
		return true
	for child in node.get_children():
		if _has_text(child, text):
			return true
	return false


func _zone_row_height(text: String) -> float:
	var stack := sheet.body.get_child(0) as VBoxContainer
	for child in stack.get_children():
		if _has_text(child, text):
			return (child as Control).custom_minimum_size.y
	return -1.0


func test_zone_rows_grow_with_display_density() -> void:
	var view := _zone_view()
	TestUiGridProbe.sync(1.0)
	sheet.layout(DESKTOP, view)
	var one_x := _zone_row_height("ACLE PS")
	assert_almost_eq(one_x, LeaguePodiumBody.ROW_H, 0.01,
		"a zone row did not keep its design height at 1x")
	TestUiGridProbe.sync(2.0)
	sheet.layout(DESKTOP, view)
	var two_x := _zone_row_height("ACLE PS")
	var need := ChromeRhythm.box_h(UiTypography.font(&"body"), &"body")
	assert_almost_eq(two_x, maxf(LeaguePodiumBody.ROW_H, need), 0.01,
		"a zone row did not grow with its text at 2x density")
	assert_gte(two_x, need - 0.01,
		"a zone row was shorter than its body text at 2x density")
	TestUiGridProbe.sync(1.0)


func test_the_honours_headings_grow_with_display_density() -> void:
	var view := _honours_view(2, 1)
	TestUiGridProbe.sync(1.0)
	sheet.layout(DESKTOP, view)
	assert_almost_eq(_zone_row_height("DOMESTIC HONOURS"), LeaguePodiumBody.ROW_H, 0.01,
		"the domestic honours heading did not keep its design height at 1x")
	assert_almost_eq(_zone_row_height("CONTINENTAL HONOURS"), 20.0, 0.01,
		"the continental honours heading did not keep its design height at 1x")
	TestUiGridProbe.sync(2.0)
	sheet.layout(DESKTOP, view)
	var need := ChromeRhythm.box_h(UiTypography.font(&"caption"), &"caption")
	var domestic := _zone_row_height("DOMESTIC HONOURS")
	var continental := _zone_row_height("CONTINENTAL HONOURS")
	assert_almost_eq(domestic, maxf(LeaguePodiumBody.ROW_H, need), 0.01,
		"the domestic honours heading did not grow with its text at 2x density")
	assert_almost_eq(continental, maxf(20.0, need), 0.01,
		"the continental honours heading did not grow with its text at 2x density")
	assert_gte(domestic, need - 0.01,
		"the domestic honours heading was shorter than its caption at 2x density")
	assert_gte(continental, need - 0.01,
		"the continental honours heading was shorter than its caption at 2x density")
	TestUiGridProbe.sync(1.0)
