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
			"top_scorers": [{"player_id": "P-9", "name": "Haaland", "goals": 31}],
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


func test_the_top_scorer_line_publishes_a_player_name_zone() -> void:
	sheet.names = InterestNames.new()
	sheet.layout(DESKTOP, _view())
	var zones: Array = []
	for zone in sheet.names.zones:
		if str(zone["kind"]) == InterestNames.PLAYER:
			zones.append(zone)
	assert_eq(zones.size(), 1, "the top scorer published no name zone")
	assert_eq(str((zones[0] as Dictionary)["id"]), "P-9", "the scorer zone lost its player")
	var rect: Rect2 = (zones[0] as Dictionary)["rect"]
	assert_true(rect.position.y >= LeaguePodiumSheet.HEADER, "the scorer zone sits under the header")
	assert_gt(rect.size.x, 0.0, "the scorer zone collapsed")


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
