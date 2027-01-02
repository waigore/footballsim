extends GdToolsTest


const DESKTOP := Vector2(1600, 900)
const PHONE := Vector2(913, 411)
const VIEWPORTS := [DESKTOP, PHONE]

var sheet := LeagueReportSheet.new()
var chrome := LeagueChromeView.new()


func before_all() -> void:
	sheet.board.names = sheet.names
	sheet.board.hints = sheet.hints
	add_child(sheet.report_layer())
	add_child(chrome)


func after_all() -> void:
	if is_instance_valid(sheet.board):
		sheet.board.queue_free()
	if is_instance_valid(chrome):
		chrome.queue_free()


func _fixture(played: bool = true) -> Dictionary:
	var fx := {
		"id": "gw01-ARS-CFC", "matchday": 1, "kickoff": "2026-08-15",
		"kickoff_time": "15:00", "home_club_id": "ARS", "away_club_id": "CFC",
		"home_name": "Arsenal", "away_name": "Chelsea",
		"home_goals": 0, "away_goals": 0, "status": "pending",
	}
	if played:
		fx["status"] = "played"
		fx["home_goals"] = 2
		fx["events"] = [
			{"minute": 12, "kind": "goal", "club_id": "ARS", "player_name": "A. Striker"},
			{"minute": 30, "kind": "yellow", "club_id": "CFC", "player_name": "C. Pivot"},
		]
	return fx


func _single_view(played: bool = true) -> Dictionary:
	var fx := _fixture(played)
	return {"fixture": fx, "events": fx.get("events", []), "highlights": [],
		"interests": [], "roundup": [], "day": "2026-08-15", "touch": false}


func _roundup_view() -> Dictionary:
	var first := _fixture(true)
	return {"roundup": [{"fixture": first, "events": first.get("events", []),
		"score": [2, 0], "played": true}], "interests": [], "day": "2026-08-15",
		"touch": false}


func _summary_view(caption: String = "CHAMPIONSHIP · FAST SIM") -> Dictionary:
	var fx := _fixture(true)
	fx["summary_only"] = 1
	fx["competition_id"] = "CH"
	fx["events"] = []
	return {"fixture": fx, "events": [], "highlights": [], "interests": [],
		"player_interests": [], "roundup": [], "day": "2026-08-15", "touch": false,
		"summary_only": true, "summary_caption": caption,
		"summary_note": LeagueReportView.SUMMARY_NOTE, "match_story": {},
		"clip_loading": false}


func _rich_roundup_view() -> Dictionary:
	var first := _fixture(true)
	first["competition_id"] = "premier_league"
	(first["events"] as Array).append(
		{"minute": 80, "kind": "goal", "club_id": "CFC", "player_name": "D. Winger"})
	first["home_goals"] = 2
	first["away_goals"] = 1
	first["pens_home"] = 4
	first["pens_away"] = 3
	var second := _fixture(true)
	second["id"] = "gw01-LIV-MCI"
	second["competition_id"] = "efl_cup"
	second["home_club_id"] = "LIV"
	second["away_club_id"] = "MCI"
	second["home_name"] = "Liverpool"
	second["away_name"] = "Manchester City"
	second["home_goals"] = 0
	second["away_goals"] = 0
	return {"roundup": [
		{"fixture": first, "events": first.get("events", []), "score": [2, 1], "played": true},
		{"fixture": second, "events": [], "score": [0, 0], "played": false},
	], "interests": ["ARS", "CFC"], "day": "2026-08-15", "touch": false}


func _open(vp: Vector2, view: Dictionary) -> Array:
	var items: Array = sheet.layout(vp, view)
	sheet.board.size = vp
	return items


func _chrome_labels(view: Dictionary, vp: Vector2 = DESKTOP) -> Array:
	sheet.hints.clear()
	chrome.size = vp
	chrome.begin()
	chrome.rect(Rect2(Vector2.ZERO, vp), Color(0.008, 0.014, 0.018, 0.94))
	sheet.draw_chrome(chrome, vp, {"bold": UiTheme.bold()}, view, sheet.hints)
	chrome.end()
	var out: Array = []
	for child in chrome.get_children():
		var node := child as Control
		if node != null and node.visible and node is Label:
			out.append((node as Label).text)
	return out


func _pool(kind: String) -> Array:
	return sheet.board._pools[kind] as Array


func _shown(pool: Array) -> Array:
	var out: Array = []
	for node in pool:
		if (node as Control).visible:
			out.append(node)
	return out


func test_the_header_reads_the_scoreline_and_names_both_clubs() -> void:
	for vp in VIEWPORTS:
		_open(vp, _single_view())
		assert_true(sheet.board._home.visible, "the report lost its home name at %s" % vp)
		assert_true(sheet.board._away.visible, "the report lost its away name at %s" % vp)
		assert_eq(sheet.board._home.text, "Arsenal", "the home name moved at %s" % vp)
		assert_eq(sheet.board._away.text, "Chelsea", "the away name moved at %s" % vp)
		assert_eq(sheet.board._score.text, "2 – 0", "the scoreline read wrong at %s" % vp)
		var clubs: Array = []
		for zone in sheet.names.zones:
			clubs.append(str(zone["club_id"]))
		assert_true(clubs.has("ARS"), "the home club has no name zone at %s" % vp)
		assert_true(clubs.has("CFC"), "the away club has no name zone at %s" % vp)


func test_each_event_lands_one_line_on_its_layout_rect() -> void:
	for vp in VIEWPORTS:
		var items := _open(vp, _single_view())
		var events: Array = []
		for item in items:
			if str(item.get("kind", "")) == "event":
				events.append(item)
		var lines := _shown(sheet.board.strip._lines)
		assert_eq(lines.size(), events.size(), "an event lost its line at %s" % vp)
		for i in range(events.size()):
			var rect: Rect2 = (events[i] as Dictionary)["rect"]
			var line := lines[i] as Control
			assert_eq(line.position.x, rect.position.x, "line %d left its rect at %s" % [i, vp])
			assert_true(line.position.y >= rect.position.y and line.get_rect().end.y <= rect.end.y,
				"line %d left its row at %s" % [i, vp])


func test_a_roundup_row_lands_on_its_layout_rect() -> void:
	for vp in VIEWPORTS:
		var items := _open(vp, _roundup_view())
		var rows: Array = []
		for item in items:
			if str(item.get("kind", "")) == "result":
				rows.append(item)
		var shown := _shown(_pool("result"))
		assert_eq(shown.size(), rows.size(), "a roundup row lost its Control at %s" % vp)
		for i in range(rows.size()):
			var rect: Rect2 = (rows[i] as Dictionary)["rect"]
			var panel := shown[i] as Control
			assert_eq(panel.position, rect.position, "row %d left its rect at %s" % [i, vp])
			assert_eq(panel.size, rect.size, "row %d lost its size at %s" % [i, vp])


func test_a_roundup_row_names_both_clubs() -> void:
	_open(DESKTOP, _roundup_view())
	var clubs: Array = []
	for zone in sheet.names.zones:
		clubs.append(str(zone["club_id"]))
	for item in sheet.board.view.get("roundup", []):
		var fx: Dictionary = (item as Dictionary).get("fixture", {})
		assert_true(clubs.has(str(fx.get("home_club_id", ""))),
			"the roundup home club has no name zone")
		assert_true(clubs.has(str(fx.get("away_club_id", ""))),
			"the roundup away club has no name zone")


func test_a_roundup_has_no_transfer_news_pool_to_draw_from() -> void:
	_open(DESKTOP, _roundup_view())
	assert_false(sheet.board._pools.has("news"),
		"RESULTS still keeps a news pool for transfer news to land in")
	for item in sheet.board.view.get("roundup", []):
		assert_true((item as Dictionary).has("fixture"), "a roundup row lost its fixture")


func test_a_goal_clip_adds_a_play_door_on_its_corner() -> void:
	var view := _single_view()
	view["highlights"] = [{"goal_index": 0, "commentary": "A. Striker scores"}]
	var items := _open(DESKTOP, view)
	var doors: Array = []
	for item in items:
		if str(item.get("kind", "")) == "play":
			doors.append(item)
	assert_eq(doors.size(), 1, "the report lost its play door")
	var shown := _shown(_pool("play"))
	assert_eq(shown.size(), 1, "the play door has no Control")
	var rect: Rect2 = (doors[0] as Dictionary)["rect"]
	assert_eq((shown[0] as Control).position, rect.position, "the play door left its rect")


func test_the_board_hides_the_header_when_a_roundup_opens() -> void:
	_open(DESKTOP, _roundup_view())
	assert_false(sheet.board._home.visible, "a roundup drew a scoreline header")
	assert_false(sheet.board._score.visible, "a roundup drew a scoreline")
	assert_false(sheet.board._date.visible, "a roundup drew a match date")


func test_the_pools_are_reused_across_frames() -> void:
	_open(DESKTOP, _roundup_view())
	var pooled_results := _pool("result").size()
	_open(DESKTOP, _single_view())
	_open(DESKTOP, _roundup_view())
	assert_eq(_pool("result").size(), pooled_results, "the result pool was rebuilt")


func test_a_competition_head_clears_the_first_card_below_it() -> void:
	var bold: Font = UiTheme.bold()
	for case in [[DESKTOP, 1.0], [DESKTOP, 2.625], [PHONE, 2.625], [PHONE, 4.0]]:
		var vp: Vector2 = case[0]
		var density := float(case[1])
		ChromeDensity.sync(ChromeDensity.scale_for(vp), null, density)
		var painted := ChromeRhythm.ascent(bold, ReportBoard.HEAD_LABEL_SIZE) + 2.0 \
			+ ChromeRhythm.descent(bold, ReportBoard.HEAD_LABEL_SIZE) + 3.0
		var items := _open(vp, _rich_roundup_view())
		var heads: Array = []
		for item in items:
			if str(item.get("kind", "")) == "league_head":
				heads.append(item)
		assert_eq(heads.size(), 2, "the mixed day lost a head at %s x%.3f" % [vp, density])
		for head_item in heads:
			var head: Rect2 = (head_item as Dictionary)["rect"]
			assert_gte(head.size.y, painted,
				"a head band is shorter than the ink it paints at %s x%.3f" % [vp, density])
			assert_almost_eq(head.size.y, ReportBoard.head_band_h(), 0.01,
				"the head band and the painter disagree at %s x%.3f" % [vp, density])
			var card := _first_card_below(items, head)
			assert_gt(card.size.y, 0.0, "a head had no card under it at %s x%.3f" % [vp, density])
			assert_gte(card.position.y, head.position.y + painted + 4.0,
				"a card border crowds its head at %s x%.3f: %.1f vs ink end %.1f" % [
					vp, density, card.position.y, head.position.y + painted])
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)


func _flagged_roundup_view() -> Dictionary:
	var first := _fixture(true)
	first["home_club_id"] = "ENG-ARS1"
	first["away_club_id"] = "ENG-CHE1"
	first["home_name"] = "Arsenal"
	first["away_name"] = "Chelsea"
	return {"roundup": [{"fixture": first, "events": first.get("events", []),
		"score": [2, 0], "played": true}], "interests": [], "day": "2026-08-15",
		"touch": false}


func test_a_flagged_roundup_row_keeps_the_away_flag_gap_on_home() -> void:
	_open(DESKTOP, _flagged_roundup_view())
	var shown := _shown(_pool("result"))
	assert_eq(shown.size(), 1, "the flagged roundup lost its result row")
	var panel := shown[0] as Panel
	var home := panel.get_node("Home") as Label
	var away := panel.get_node("Away") as Label
	var home_flag := panel.get_node_or_null("Flag0") as TextureRect
	var away_flag := panel.get_node_or_null("Flag1") as TextureRect
	assert_not_null(home_flag, "the roundup row has no home flag")
	assert_not_null(away_flag, "the roundup row has no away flag")
	if home_flag == null or away_flag == null:
		return
	assert_true(home_flag.visible and away_flag.visible, "a roundup flag is hidden")
	var home_gap: float = home.position.x - (home_flag.position.x + home_flag.size.x)
	var away_gap: float = away.position.x - (away_flag.position.x + away_flag.size.x)
	assert_almost_eq(home_gap, 4.0, 0.01, "the roundup home flag lost its gap")
	assert_almost_eq(home_gap, away_gap, 0.01,
		"the roundup home flag gap differs from the away side")


func _first_card_below(items: Array, head: Rect2) -> Rect2:
	var best := Rect2()
	for item in items:
		if str(item.get("kind", "")) != "result":
			continue
		var rect: Rect2 = item["rect"]
		if rect.position.y < head.position.y:
			continue
		if best.size.y == 0.0 or rect.position.y < best.position.y:
			best = rect
	return best


func test_a_rich_roundup_paints_pens_interests_and_both_league_heads() -> void:
	for vp in VIEWPORTS:
		var items := _open(vp, _rich_roundup_view())
		var heads: Array = []
		var rows: Array = []
		for item in items:
			if str(item.get("kind", "")) == "league_head":
				heads.append(item)
			if str(item.get("kind", "")) == "result":
				rows.append(item)
		assert_eq(heads.size(), 2, "the mixed day lost a competition head at %s" % vp)
		assert_eq(_shown(_pool("head_rule")).size(), 2, "a head lost its rule at %s" % vp)
		assert_eq(_shown(_pool("result")).size(), 2, "the rich day lost a result row at %s" % vp)
		var scores: Array = []
		for node in _shown(_pool("result")):
			var score := (node as Panel).get_node("Score") as Label
			scores.append(score.text)
			var home := (node as Panel).get_node("Home") as Label
			var away := (node as Panel).get_node("Away") as Label
			assert_true(home.text.length() > 0, "a home name went blank at %s" % vp)
			assert_true(away.text.length() > 0, "an away name went blank at %s" % vp)
			assert_true(home.position.x >= 0.0 and away.position.x >= 0.0,
				"a club name left its row at %s" % vp)
		assert_true(scores.has("2  –  1"), "the roundup scoreline left the board at %s" % vp)
		var followed: Array = []
		for node in _shown(_pool("result")):
			var home := (node as Panel).get_node("Home") as Label
			if home.get_theme_color("font_color") != UiTheme.color(&"text"):
				followed.append(home)
		assert_gte(followed.size(), 1, "no interest row was marked at %s" % vp)


func test_a_filtered_to_nothing_roundup_names_the_reason() -> void:
	for vp in VIEWPORTS:
		var view := _rich_roundup_view()
		view["interests"] = ["LIV"]
		view["filters"] = {"league": "premier_league", "interest": true}
		var items := _open(vp, view)
		var notes: Array = []
		for item in items:
			if str(item.get("kind", "")) == "note":
				notes.append(item)
		assert_eq(notes.size(), 1, "a hidden day did not say why at %s" % vp)
		assert_eq(str((notes[0] as Dictionary).get("label", "")), "No results match these filters.",
			"the note lost its copy at %s" % vp)


func test_a_forfeit_report_names_the_reason() -> void:
	for vp in VIEWPORTS:
		var view := _single_view()
		(view["fixture"] as Dictionary)["result_kind"] = "forfeit"
		_open(vp, view)
		assert_eq(sheet.board._date.text, "FORFEIT · TOO FEW PLAYERS",
			"the header did not name the forfeit at %s" % vp)


func test_a_void_report_names_both_sides_short() -> void:
	for vp in VIEWPORTS:
		var view := _single_view()
		(view["fixture"] as Dictionary)["result_kind"] = "void"
		_open(vp, view)
		assert_eq(sheet.board._date.text, "VOID · BOTH SIDES SHORT",
			"the header did not name the void at %s" % vp)


func test_a_summary_only_report_renders_cleanly_on_desktop_and_phone() -> void:
	for vp in VIEWPORTS:
		var view := _summary_view()
		view["touch"] = vp == PHONE
		var items := _open(vp, view)
		var notes: Array = []
		for item in items:
			var kind := str((item as Dictionary).get("kind", ""))
			assert_ne(kind, "event", "a summary report laid out an event row at %s" % vp)
			assert_ne(kind, "play", "a summary report laid out a clip button at %s" % vp)
			if kind == "summary":
				notes.append(item)
		assert_eq(notes.size(), 1, "a summary report laid out no note at %s" % vp)
		var rect: Rect2 = (notes[0] as Dictionary)["rect"]
		assert_almost_eq(rect.position.x, 24.0, 0.01, "the summary note left the gutter at %s" % vp)
		assert_almost_eq(rect.end.x, vp.x - 24.0, 0.01, "the summary note ran wide at %s" % vp)
		var lines: Array = MatchStoryBlock.wrap_lines(LeagueReportView.SUMMARY_NOTE,
			vp.x - 48.0)
		assert_almost_eq(rect.size.y,
			float(maxi(lines.size(), 1)) * MatchStoryBlock.line_height(), 0.01,
			"the summary note rect did not fit its wrapped lines at %s" % vp)
		assert_true(sheet.board._summary.visible, "the summary note was not painted at %s" % vp)
		assert_eq(sheet.board._summary.text, LeagueReportView.SUMMARY_NOTE,
			"the summary note lost its copy at %s" % vp)
		assert_eq(sheet.board._summary.position, rect.position,
			"the summary note moved off its rect at %s" % vp)
		assert_eq(sheet.board._summary.size, rect.size,
			"the summary note lost its size at %s" % vp)
		assert_true(sheet.board._home.visible and sheet.board._away.visible
			and sheet.board._score.visible, "the summary report lost its header at %s" % vp)
		assert_true(sheet.board._date.visible, "the summary report lost its date at %s" % vp)
		assert_eq(sheet.board._date.text, "15/AUG/2026", "the summary date changed at %s" % vp)
		for cap in sheet.board._captions:
			assert_false((cap as Control).visible,
				"a summary report drew an event column caption at %s" % vp)
		assert_eq(_shown(_pool("play")).size(), 0,
			"a summary report drew a clip button at %s" % vp)
		assert_eq(_shown(sheet.board.strip._lines).size(), 0,
			"a summary report drew an event line at %s" % vp)


func test_a_summary_report_header_names_the_fast_sim_caption() -> void:
	for vp in VIEWPORTS:
		var view := _summary_view()
		view["touch"] = vp == PHONE
		var labels := _chrome_labels(view, vp)
		assert_true(labels.has("MATCH REPORT"), "the summary header lost its kicker at %s" % vp)
		assert_true(labels.has("CHAMPIONSHIP · FAST SIM"),
			"the summary header lost its FAST SIM caption at %s: %s" % [vp, labels])
		var normal := _single_view()
		normal["touch"] = vp == PHONE
		var plain := _chrome_labels(normal, vp)
		assert_false(plain.has("CHAMPIONSHIP · FAST SIM"),
			"a full report showed a summary caption at %s" % vp)


func test_a_summary_scoreline_names_extra_time_and_penalties() -> void:
	var fx := _fixture(true)
	fx["home_goals"] = 1
	fx["away_goals"] = 1
	fx["extra_time"] = 1
	var view := _summary_view()
	view["fixture"] = fx
	_open(DESKTOP, view)
	assert_eq(sheet.board._score.text, "1 – 1  AET", "an extra-time summary lost its AET tag")
	fx["pens_home"] = 4
	fx["pens_away"] = 3
	_open(DESKTOP, view)
	assert_eq(sheet.board._score.text, "1 – 1  (4–3 PENS)",
		"a penalty summary lost its shootout score")


func _named_fixture() -> Dictionary:
	var fx := _fixture(true)
	fx["home_club_id"] = "ENG-MUN1"
	fx["away_club_id"] = "ENG-BRE1"
	fx["home_name"] = "Manchester City"
	fx["away_name"] = "Brentford"
	fx["home_abbr"] = "MCI"
	fx["away_abbr"] = "BRE"
	return fx


func _zones_of(club: String) -> Array:
	var out: Array = []
	for zone in sheet.names.zones:
		if str(zone.get("club_id", "")) == club:
			out.append(zone["rect"])
	return out


func test_the_report_header_leads_with_full_names_muted_codes_and_spaced_flags() -> void:
	var fx := _named_fixture()
	var view := _single_view()
	view["fixture"] = fx
	_open(DESKTOP, view)
	var board := sheet.board
	assert_eq(board._home.text, "Manchester City", "the header lost the full home name")
	assert_eq(board._away.text, "Brentford", "the header lost the full away name")
	assert_true(board._home_code.visible, "the wide header lost its muted home code")
	assert_eq(board._home_code.text, "MCI", "the muted home code read wrong")
	assert_true(board._away_code.visible, "the wide header lost its muted away code")
	assert_eq(board._away_code.text, "BRE", "the muted away code read wrong")
	assert_eq(board._home_code.get_meta(&"typography_role"), &"label",
		"the muted home code left the closed label role")
	var bold: Font = UiTheme.bold()
	var px: int = board._home.get_theme_font_size("font_size")
	assert_eq(px, UiTypography.pair(ReportChrome.HEAD_SIZE, &"label").x,
		"the header heading ignored the title role pair")
	var home_name_end: float = board._home.position.x \
		+ bold.get_string_size(board._home.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	assert_almost_eq(board._home_code.position.x, home_name_end + 8.0, 0.01,
		"the muted home code lost its 8-unit gap after the name")
	var home_flag := board.get_node_or_null("Flag0") as TextureRect
	var away_flag := board.get_node_or_null("Flag1") as TextureRect
	assert_not_null(home_flag, "the header lost its home country flag")
	assert_not_null(away_flag, "the header lost its away country flag")
	assert_almost_eq(home_flag.size.y, EntityLabel.heading_flag_size(float(px)).y, 0.01,
		"the home flag ignored the shared heading flag sizing")
	assert_almost_eq(home_flag.position.x + home_flag.size.x + 8.0, board._home.position.x,
		0.01, "the home flag left an 8-unit gap before the name")
	var head_y: float = ReportChrome.head_y()
	assert_almost_eq(home_flag.position.y + home_flag.size.y * 0.5,
		head_y - bold.get_ascent(px) * 0.5, 0.01,
		"the home flag left the heading cap box centre")
	var score_x: float = board._score.position.x
	var code_end: float = board._home_code.position.x \
		+ bold.get_string_size(board._home_code.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			board._home_code.get_theme_font_size("font_size")).x
	assert_almost_eq(score_x, code_end + 12.0, 0.01,
		"the scoreline lost its 12-unit air after the home block")
	var score_w: float = bold.get_string_size(board._score.text, HORIZONTAL_ALIGNMENT_LEFT,
		-1, px).x
	assert_almost_eq(away_flag.position.x, score_x + score_w + 12.0, 0.01,
		"the away flag lost its 12-unit air after the scoreline")
	var home_zones := _zones_of("ENG-MUN1")
	assert_true(not home_zones.is_empty(), "the home club lost its follow hit strip")
	var strip: Rect2 = home_zones[0]
	assert_almost_eq(strip.position.x, board._home.position.x, 0.01,
		"the home hit strip missed the post-gap text")
	var code_px: int = board._home_code.get_theme_font_size("font_size")
	var code_w: float = bold.get_string_size(board._home_code.text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, code_px).x
	assert_almost_eq(strip.end.x, board._home_code.position.x + code_w, 0.51,
		"the home hit strip did not span the inline muted code")


func test_the_report_header_drops_codes_together_and_never_duplicates_them() -> void:
	var bold: Font = UiTheme.bold()
	var fx := {"home_club_id": "", "away_club_id": "",
		"home_name": "Wolverhampton Wanderers", "away_name": "Nottingham Forest",
		"home_abbr": "WOL", "away_abbr": "NFO", "home_goals": 1, "away_goals": 1,
		"pens_home": 4, "pens_away": 3}
	var seen: Array = []
	for i in range(130):
		var width: float = 1600.0 - float(i) * 10.0
		var plan: Dictionary = ReportChrome.head_plan(fx, width, bold)
		var step: int = int(plan["step"])
		if seen.is_empty() or int(seen[seen.size() - 1]) != step:
			seen.append(step)
		var lane: float = width - 48.0
		var px: int = int(plan["px"])
		var total: float = float(plan["score_w"]) + ReportChrome.SCORE_AIR * 2.0 \
			+ float(plan["home_w"]) + float(plan["away_w"]) \
			+ EntityLabel.heading_flag_advance(float(px), plan["home_flag"]) \
			+ EntityLabel.heading_flag_advance(float(px), plan["away_flag"])
		if step == 1:
			total += ReportChrome.CODE_GAP * 2.0 + float(plan["home_muted_w"]) \
				+ float(plan["away_muted_w"])
			assert_eq(str(plan["home_muted"]), "WOL", "step 1 dropped a muted code")
			assert_eq(str(plan["away_muted"]), "NFO", "step 1 dropped a muted code")
		elif step == 2:
			assert_eq(str(plan["home_muted"]), "", "step 2 kept a muted code")
			assert_eq(str(plan["away_muted"]), "", "step 2 kept a muted code")
			assert_eq(str(plan["home_text"]), "Wolverhampton Wanderers",
				"step 2 lost the full home name")
		else:
			assert_eq(str(plan["home_muted"]), "", "step 3 kept a muted code")
			assert_eq(str(plan["away_muted"]), "", "step 3 kept a muted code")
			assert_eq(str(plan["home_text"]), "WOL",
				"step 3 did not switch both sides to codes")
			assert_eq(str(plan["away_text"]), "NFO",
				"step 3 mixed a full name with a 3-letter code")
		assert_lte(total, lane + 0.5,
			"the header plan clipped its lane at width %s" % width)
	assert_true(seen.has(1), "the report header never showed full names with codes")
	assert_true(seen.has(2), "the report header never dropped muted codes")
	assert_true(seen.has(3), "the report header never stepped to codes")
	assert_eq(seen[0], 1, "the wide header did not start at step 1")
	assert_eq(seen[seen.size() - 1], 3, "the narrow header did not settle on codes")


func test_a_density_switch_refreshes_the_report_header_and_pooled_roles() -> void:
	for step in [[ChromeDensity.BASE, 2.0], [1.0, 1.0]]:
		ChromeDensity.sync(float(step[0]), null, float(step[1]))
		_open(DESKTOP, _single_view())
		assert_eq((sheet.board._date as Label).get_theme_font_size("font_size"),
			UiTypography.size(ReportChrome.DATE_SIZE),
			"the date kept a stale size at density %s" % [step])
		assert_eq((sheet.board._captions[0] as Label).get_theme_font_size("font_size"),
			UiTypography.size(ReportChrome.CAPTION_SIZE),
			"the caption kept a stale size at density %s" % [step])
		var clip_view := _single_view()
		clip_view["highlights"] = [{"goal_index": 0, "commentary": "A. Striker scores"}]
		_open(DESKTOP, clip_view)
		for panel in _shown(_pool("play")):
			var play := (panel as Panel).get_node("Text") as Label
			assert_eq(play.get_theme_font_size("font_size"),
				UiTypography.size(ReportChrome.PLAY_SIZE),
				"the play door kept a stale size at density %s" % [step])
		_open(DESKTOP, _rich_roundup_view())
		for label in _shown(_pool("head_label")):
			assert_eq((label as Label).get_theme_font_size("font_size"),
				UiTypography.size(ReportBoard.HEAD_LABEL_SIZE),
				"a competition head kept a stale size at density %s" % [step])
		var filtered := _rich_roundup_view()
		filtered["interests"] = ["LIV"]
		filtered["filters"] = {"league": "premier_league", "interest": true}
		_open(DESKTOP, filtered)
		assert_eq(sheet.board.strip._note.get_theme_font_size("font_size"),
			UiTypography.size(ResultEventList.NOTE_SIZE),
			"the note kept a stale size at density %s" % [step])
		_open(DESKTOP, _summary_view())
		assert_eq(sheet.board._summary.get_theme_font_size("font_size"),
			UiTypography.size(MatchStoryBlock.TEXT_SIZE),
			"the summary kept a stale size at density %s" % [step])
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)


func test_event_caption_flags_use_a_six_unit_gap_and_the_cap_box() -> void:
	var fx := _named_fixture()
	var view := _single_view()
	view["fixture"] = fx
	_open(DESKTOP, view)
	var board := sheet.board
	var cap_px := float(UiTypography.size(ReportChrome.CAPTION_SIZE))
	var box: Vector2 = EntityLabel.flag_box(clampf(cap_px, 10.0, 13.0))
	var caption_y: float = ReportChrome.caption_y()
	for i in range(2):
		var flag := board.get_node_or_null("Flag%d" % (2 + i)) as TextureRect
		var cap := board._captions[i] as Label
		assert_not_null(flag, "the caption %d lost its club flag" % i)
		assert_almost_eq(flag.size.y, box.y, 0.01, "the caption flag ignored caption text")
		assert_almost_eq(flag.position.x + flag.size.x + 6.0, cap.position.x, 0.01,
			"the caption flag lost its 6-unit gap")
		assert_almost_eq(flag.position.y + flag.size.y * 0.5,
			caption_y - UiTheme.bold().get_ascent(cap_px) * 0.5, 0.01,
			"the caption flag left the caption cap box")
	var cap_strips := _zones_of("ENG-MUN1")
	var caption_strip := false
	for rect in cap_strips:
		if (rect as Rect2).position.y > caption_y - 24.0:
			caption_strip = true
			assert_almost_eq((rect as Rect2).position.x,
				(board._captions[0] as Label).position.x, 0.01,
				"the caption hit strip missed the post-gap text")
	assert_true(caption_strip, "the home caption lost its follow hit strip")
