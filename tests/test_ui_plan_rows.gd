extends GdToolsTest


const DESKTOP := Vector2(1600, 900)
const PHONE := Vector2(913, 411)
const VIEWPORTS := [DESKTOP, PHONE]

var strip: PlanRowStrip = null


func before_all() -> void:
	strip = PlanRowStrip.new()
	add_child(strip)

func after_all() -> void:
	if is_instance_valid(strip):
		strip.queue_free()


func _fixture(i: int, played: bool = false) -> Dictionary:
	var fx := {
		"id": "gw01-A%d-B%d" % [i, i], "matchday": 1, "kickoff": "2026-08-15",
		"kickoff_time": "15:00", "home_club_id": "A%d" % i, "away_club_id": "B%d" % i,
		"home_name": "Home %d" % i, "away_name": "Away %d" % i,
		"home_goals": 0, "away_goals": 0, "status": "pending",
		"watched": 0, "suggested": 0,
	}
	if played:
		fx["status"] = "played"
		fx["home_goals"] = 2
		fx["away_goals"] = 1
	return fx


func _items(plan: Array, touch: bool = false) -> Array:
	var items: Array = LeaguePlanSheet.layout(plan, {}, 24.0, 600.0, 72.0, touch)
	items.append({"id": "back", "kind": "button", "pinned": true,
		"rect": LeagueExtra.back_rect(touch)})
	return items


func _grid_items(plan: Array, vp: Vector2, touch: bool = false) -> Array:
	return LeaguePlanSheet.layout(plan, {}, 24.0, vp.x - 24.0, 72.0, touch, vp)


func _cells(items: Array) -> Array:
	var out: Array = []
	for item in items:
		if str(item.get("kind", "")) == "row":
			out.append(item)
	return out


func _open(vp: Vector2, plan: Array, touch: bool = false) -> Array:
	strip.position = Vector2.ZERO
	strip.size = vp
	var items := _items(plan, touch)
	strip.settle(items)
	return items


func _glyph_right(label: Label) -> float:
	var font: Font = label.get_theme_font("font")
	var px: int = label.get_theme_font_size("font_size")
	return label.position.x + font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x


func test_a_fixture_row_shows_a_card_per_pending_game() -> void:
	for vp in VIEWPORTS:
		_open(vp, [_fixture(1), _fixture(2)])
		assert_eq(strip._rows.size(), 2, "a pending game lost its row at %s" % vp)
		for row in strip._rows:
			var node := row as PlanRow
			assert_true(node.visible, "a row was left hidden at %s" % vp)
			assert_eq(node.kind, PlanRow.FIXTURE, "a pending game drew as a result at %s" % vp)
			assert_eq(node._kick.text, "15:00", "a pending row lost its kick-off time at %s" % vp)
			assert_true(node._home.visible and node._away.visible,
				"a pending row lost a club at %s" % vp)


func test_a_played_game_reads_as_a_result_with_its_score() -> void:
	_open(DESKTOP, [_fixture(1, true)])
	var row := strip._rows[0] as PlanRow
	assert_eq(row.kind, PlanRow.RESULT, "a played game drew as a fixture")
	assert_eq(row._kick.text, "FT", "a played game does not read FT")
	assert_true(row._score.visible, "a played game lost its score")
	assert_true(row._score.text.contains("2") and row._score.text.contains("1"),
		"the score is wrong: %s" % row._score.text)
	assert_false(row._home.visible, "a result kept the pending club line")
	assert_true(row._home_head.visible and row._away_head.visible,
		"a result lost its club headings")


func test_a_played_game_lists_its_events_under_the_right_club() -> void:
	var fx := _fixture(1, true)
	fx["events"] = [
		{"minute": 12, "kind": "goal", "club_id": "A1", "player_name": "A. Striker"},
		{"minute": 30, "kind": "yellow", "club_id": "B1", "player_name": "C. Pivot"},
		{"minute": 61, "kind": "goal", "club_id": "A1", "player_name": "B. Winger"},
	]
	_open(DESKTOP, [fx])
	var row := strip._rows[0] as PlanRow
	var marks := 0
	var home_marks := 0
	var away_marks := 0
	var places := row.bands()
	var away_x: float = float(places["away_r"]) - float(places["away_w"])
	for child in row.get_children():
		if child is ResultMark:
			marks += 1
			if (child as Control).position.x == float(places["home_x"]):
				home_marks += 1
			elif (child as Control).position.x == away_x:
				away_marks += 1
	assert_eq(marks, 3, "the result lost an event mark")
	assert_eq(home_marks, 2, "the home goals left their column")
	assert_eq(away_marks, 1, "the away card left its column")


func test_a_goal_mark_is_gold_and_a_card_is_not() -> void:
	var goal := ResultMark.new()
	add_child(goal)
	goal.show_event({"kind": "goal"})
	var gold := UiTheme.color(&"gold")
	var found_gold := false
	for shape in goal._shapes:
		if shape is Panel:
			var box := (shape as Panel).get_theme_stylebox("panel") as StyleBoxFlat
			if box != null and box.bg_color.is_equal_approx(gold):
				found_gold = true
	assert_true(found_gold, "a goal lost its gold dot")
	goal.show_event({"kind": "yellow"})
	var found_gold_after := false
	for shape in goal._shapes:
		if shape is Panel:
			var box := (shape as Panel).get_theme_stylebox("panel") as StyleBoxFlat
			if box != null and box.bg_color.is_equal_approx(gold):
				found_gold_after = true
	assert_false(found_gold_after, "a yellow card drew as a goal")
	goal.queue_free()


func test_the_toggle_chip_reads_auto_or_watch() -> void:
	_open(DESKTOP, [_fixture(1)])
	var chip := strip._chips[0] as PlanChip
	assert_true(chip.visible, "a pending game lost its toggle")
	assert_eq(chip.text, PlanChip.AUTO, "an unwatched game does not read AUTO")
	assert_false(chip.watching, "an unwatched game claims WATCH")
	var fx := _fixture(2)
	fx["watched"] = 1
	_open(DESKTOP, [_fixture(1), fx])
	assert_eq((strip._chips[1] as PlanChip).text, PlanChip.WATCH,
		"a watched game does not read WATCH")
	assert_true((strip._chips[1] as PlanChip).watching, "a watched game lost its state")


func test_a_followed_game_offers_the_watch_door_and_reads_watch() -> void:
	var fx := _fixture(1)
	fx["watched"] = 1
	var items: Array = LeaguePlanSheet.layout([fx], {"A1": true}, 24.0, 600.0, 72.0)
	for item in items:
		if str(item.get("kind")) == "chip":
			assert_eq(str(item["id"]), "toggle:" + str(fx["id"]),
				"a followed game lost its watch door")
			strip.settle(items)
			assert_eq((strip._chips[0] as PlanChip).text, PlanChip.WATCH,
				"a followed game on Watch does not read WATCH")
			assert_true((strip._chips[0] as PlanChip).watching,
				"a followed game on Watch lost its state")
			return
	assert_true(false, "a followed game laid out no chip at all")


func test_a_played_game_offers_no_toggle() -> void:
	_open(DESKTOP, [_fixture(1, true)])
	assert_true(strip._chips.is_empty() or not (strip._chips[0] as PlanChip).visible,
		"a played game still offers AUTO/WATCH")


func test_every_row_sits_inside_its_own_rect() -> void:
	for vp in VIEWPORTS:
		var items := _open(vp, [_fixture(1), _fixture(2, true)])
		var rows: Array = []
		for item in items:
			if str(item.get("kind")) == "row":
				rows.append(item)
		assert_eq(rows.size(), 2, "the plan lost a row at %s" % vp)
		for i in range(rows.size()):
			var rect: Rect2 = rows[i]["rect"]
			var node := strip._rows[i] as PlanRow
			assert_eq(node.position, rect.position, "row %d left its rect at %s" % [i, vp])
			assert_eq(node.size, rect.size, "row %d changed size at %s" % [i, vp])
			assert_lte(rect.size.y, vp.y, "a row is taller than the sheet at %s" % vp)


func test_the_chip_sits_inside_its_row() -> void:
	for vp in VIEWPORTS:
		var items := _open(vp, [_fixture(1)], vp == PHONE)
		var row := Rect2()
		var chip := Rect2()
		for item in items:
			if str(item.get("kind")) == "row":
				row = item["rect"]
			elif str(item.get("kind")) == "chip":
				chip = item["rect"]
		assert_true(row.encloses(chip),
			"the toggle left its row at %s" % vp)


func test_a_phone_row_and_toggle_meet_the_tap_floor() -> void:
	var items := _open(PHONE, [_fixture(1)], true)
	for item in items:
		var kind := str(item.get("kind"))
		if kind != "row" and kind != "chip":
			continue
		assert_gte((item["rect"] as Rect2).size.y, UiChrome.TAP_H,
			"a phone %s is under a finger" % kind)


func test_the_league_heading_names_its_competition_and_round() -> void:
	var plan: Array = [_fixture(1)]
	plan[0]["competition_id"] = "PL"
	plan[0]["matchday"] = 4
	_open(DESKTOP, plan)
	assert_eq(strip._heads.size(), 1, "the plan drew no league heading")
	var head := strip._heads[0] as Label
	assert_true(head.visible, "the league heading was left hidden")
	assert_true(head.text.contains("GW 4"), "the heading lost its gameweek: %s" % head.text)
	assert_gte(head.size.y, 16.0, "the heading has no height")


func test_a_second_league_opens_its_own_heading() -> void:
	var plan: Array = [_fixture(1), _fixture(2)]
	plan[0]["competition_id"] = "PL"
	plan[1]["competition_id"] = "LL"
	_open(DESKTOP, plan)
	assert_eq(strip._heads.size(), 2, "a two-league day drew one heading")
	var texts: Array = []
	for head in strip._heads:
		if (head as Label).visible:
			texts.append((head as Label).text)
	assert_eq(texts.size(), 2, "a second league lost its heading")


func test_a_shorter_day_hides_the_rows_it_no_longer_needs() -> void:
	_open(DESKTOP, [_fixture(1), _fixture(2), _fixture(3)])
	assert_eq(strip._rows.size(), 3, "three games drew three rows")
	_open(DESKTOP, [_fixture(1)])
	for i in range(1, 3):
		assert_false((strip._rows[i] as PlanRow).visible,
			"row %d stayed visible after the day shrank" % i)


func test_the_club_name_zones_follow_the_rows() -> void:
	var plan: Array = [_fixture(1), _fixture(2)]
	_open(DESKTOP, plan)
	var zones := strip.name_zones()
	assert_eq(zones.size(), 4, "two fixtures should name four clubs")
	for zone in zones:
		var rect: Rect2 = zone["rect"]
		assert_gt(rect.size.x, 0.0, "a club name zone has no width")
		assert_eq(str(zone["club_id"]).length() > 0, true, "a zone lost its club")


func test_a_result_zone_covers_the_club_heading() -> void:
	_open(DESKTOP, [_fixture(1, true)])
	var zones := strip.name_zones()
	assert_eq(zones.size(), 2, "a result should name both clubs")
	var row := strip._rows[0] as PlanRow
	var places := row.bands()
	var away_x: float = float(places["away_r"]) - float(places["away_w"])
	assert_almost_eq((zones[0]["rect"] as Rect2).position.x,
		row.position.x + float(places["home_x"]), 0.01,
		"the home heading zone left its column")
	assert_almost_eq((zones[1]["rect"] as Rect2).position.x,
		row.position.x + away_x, 0.01,
		"the away heading zone left its column")


func test_the_interest_ink_marks_the_followed_club() -> void:
	var gold := UiTheme.color(&"gold")
	var plan: Array = [_fixture(1)]
	var items: Array = LeaguePlanSheet.layout(plan, {"A1": true}, 24.0, 600.0, 72.0)
	strip.settle(items)
	var row := strip._rows[0] as PlanRow
	var home_ink: Color = row._home.get_theme_color("font_color")
	var away_ink: Color = row._away.get_theme_color("font_color")
	assert_true(home_ink.is_equal_approx(gold), "the followed club lost its gold ink")
	assert_false(away_ink.is_equal_approx(gold), "the unfollowed club picked up the gold ink")


func test_a_wide_hub_fills_three_columns_left_to_right() -> void:
	var cells := _cells(_grid_items([_fixture(1), _fixture(2), _fixture(3), _fixture(4)], DESKTOP))
	assert_eq(cells.size(), 4, "four fixtures lost a hub row")
	var first: Rect2 = cells[0]["rect"]
	var second: Rect2 = cells[1]["rect"]
	var third: Rect2 = cells[2]["rect"]
	var fourth: Rect2 = cells[3]["rect"]
	assert_eq(first.position.x, LeagueReportCompact.GRID_EDGE,
		"the first hub cell left the sheet margin")
	assert_gt(second.position.x, first.position.x,
		"the second fixture did not take the middle column")
	assert_gt(third.position.x, second.position.x,
		"the third fixture did not take the right column")
	assert_eq(second.position.y, first.position.y, "the first two fixtures are not on one line")
	assert_eq(third.position.y, first.position.y, "the third fixture is not on the first line")
	assert_eq(fourth.position.x, first.position.x, "the fourth fixture did not return to the left")
	assert_gt(fourth.position.y, first.position.y, "the fourth fixture sits on the first line")
	assert_almost_eq(first.size.x, second.size.x, 0.01, "the hub columns are not equal")
	assert_almost_eq(second.size.x, third.size.x, 0.01, "the hub columns are not equal")
	assert_lte(third.end.x, DESKTOP.x - LeagueReportCompact.GRID_EDGE + 0.01,
		"the right hub column runs off the sheet")


func test_the_hub_grid_matches_the_responsive_grid_at_both_densities() -> void:
	var viewports := [Vector2(1600, 900), Vector2(1649, 900), Vector2(1280, 720),
		Vector2(1024, 600), Vector2(913, 411), Vector2(411, 914)]
	var plan: Array = [_fixture(1), _fixture(2), _fixture(3), _fixture(4)]
	var seen: Array = []
	for density in [1.0, 2.0]:
		TestUiGridProbe.sync(density)
		var row: Array = []
		for vp in viewports:
			var grid := TestUiGridProbe.layout(vp)
			var cols := int(grid["cols"])
			var cell_w := float(grid["cell_w"])
			var cells := _cells(_grid_items(plan, vp))
			assert_eq(cells.size(), 4, "a hub lost a fixture at %s density %s" % [vp, density])
			for i in range(cells.size()):
				var rect: Rect2 = cells[i]["rect"]
				assert_almost_eq(rect.position.x,
					TestUiGridProbe.cell_x(i % cols, cols, cell_w), 0.01,
					"a hub cell left its column at %s density %s" % [vp, density])
				assert_almost_eq(rect.size.x, cell_w, 0.01,
					"a hub cell width drifted at %s density %s" % [vp, density])
				assert_lte(rect.end.x, vp.x - TestUiGridProbe.MARGIN + 0.01,
					"a hub cell runs off the sheet at %s density %s" % [vp, density])
			for i in range(cells.size()):
				for j in range(i + 1, cells.size()):
					assert_false((cells[i]["rect"] as Rect2).intersects(cells[j]["rect"]),
						"two hub cells overlap at %s density %s" % [vp, density])
			row.append([cols, cell_w, cells[0]["rect"].position.x])
		seen.append(row)
	TestUiGridProbe.sync(1.0)
	assert_eq(seen[0], seen[1], "the hub column choice moved with display density")


func test_fixture_rows_fit_scaled_type_at_every_density() -> void:
	var profiles := [
		{"name": "desktop", "vp": Vector2(1600, 900), "density": 1.0, "touch": false},
		{"name": "touch", "vp": Vector2(913, 411), "density": 1.0, "touch": true},
		{"name": "high-dpi", "vp": Vector2(1600, 900), "density": 2.0, "touch": false},
		{"name": "touch-high-dpi", "vp": Vector2(913, 411), "density": 2.0, "touch": true},
		{"name": "readable-20", "vp": Vector2(1649, 900), "density": 2.5, "touch": false},
		{"name": "touch-readable-20", "vp": Vector2(913, 411), "density": 2.5, "touch": true},
	]
	var local_strip := PlanRowStrip.new()
	add_child(local_strip)
	for profile in profiles:
		var vp: Vector2 = profile["vp"]
		var density := float(profile["density"])
		var touch := bool(profile["touch"])
		var where := str(profile["name"])
		TestUiGridProbe.sync(density)
		var pending := _fixture(1)
		pending["competition_id"] = "PL"
		pending["matchday"] = 3
		var tagged := _fixture(2)
		tagged["competition_id"] = "PL"
		tagged["storyline_tag"] = "LATE WINNER"
		var played := _fixture(3, true)
		played["competition_id"] = "PL"
		var played_tagged := _fixture(4, true)
		played_tagged["competition_id"] = "PL"
		played_tagged["storyline_tag"] = "LATE WINNER"
		var plan: Array = [pending, tagged, played, played_tagged]
		var items := _grid_items(plan, vp, touch)
		var heads: Array = []
		var rows: Array = []
		for item in items:
			if str(item.get("kind", "")) == "league_head":
				heads.append(item)
			elif str(item.get("kind", "")) == "row":
				rows.append(item)
		assert_eq(heads.size(), 1, "%s lost its league header" % where)
		assert_eq(rows.size(), 4, "%s lost a fixture row" % where)
		var head: Dictionary = heads[0]
		var head_rect: Rect2 = head["rect"]
		var head_box: float = ChromeRhythm.box_h(UiTheme.bold(), LeaguePlanSheet.HEAD_SIZE)
		assert_gte(head_rect.size.y + 0.5, head_box,
			"the league header band clips its scaled ink at %s" % where)
		assert_gte(head_rect.size.y, LeaguePlanSheet.HEAD_H - 0.01,
			"the league header fell under its floor at %s" % where)
		assert_gte((rows[0]["rect"] as Rect2).position.y,
			head_rect.end.y + LeagueChrome.plan_row_gap(touch) - 0.5,
			"a fixture row sits on the league header at %s" % where)
		local_strip.position = Vector2.ZERO
		local_strip.size = vp
		local_strip.settle(items)
		var head_label := local_strip._heads[0] as Label
		assert_eq(head_label.get_theme_font_size("font_size"),
			UiTypography.size(LeaguePlanSheet.HEAD_SIZE),
			"the league header kept an unscaled font at %s" % where)
		var row_name_font := UiTypography.font(PlanRow.NAME_SIZE)
		var row_kick_font := UiTypography.font(PlanRow.KICK_SIZE)
		for i in [0, 1]:
			var row := local_strip._rows[i] as PlanRow
			assert_true(row.visible, "a pending fixture row hid at %s" % where)
			var base_h := float(rows[i]["base_h"])
			var item_rect: Rect2 = rows[i]["rect"]
			assert_almost_eq(row.size.y, item_rect.size.y, 0.01,
				"the settled row left its cell at %s" % where)
			assert_eq(row._kick.get_theme_font_size("font_size"),
				UiTypography.size(PlanRow.KICK_SIZE),
				"a kick-off time kept an unscaled size at %s" % where)
			for label in [row._home, row._away]:
				assert_eq((label as Label).get_theme_font_size("font_size"),
					UiTypography.size(PlanRow.NAME_SIZE),
					"a fixture club kept an unscaled size at %s" % where)
			assert_eq(row._between.get_theme_font_size("font_size"),
				UiTypography.size(PlanRow.KICK_SIZE),
				"the versus mark kept an unscaled size at %s" % where)
			var base := ChromeRhythm.row_baseline(base_h, row_name_font, PlanRow.NAME_SIZE)
			var glyph_top := row._home.position.y
			var glyph_bottom := glyph_top + ChromeRhythm.box_h(row_name_font, PlanRow.NAME_SIZE)
			assert_gte(glyph_top, ChromeRhythm.INSET_Y - 0.5,
				"scaled club names crowd the top border at %s" % where)
			assert_almost_eq(glyph_top, base_h - glyph_bottom, 0.5,
				"fixture row inset is asymmetric at %s" % where)
			assert_almost_eq(glyph_top,
				base - ChromeRhythm.ascent(row_name_font, PlanRow.NAME_SIZE), 0.5,
				"a fixture baseline ignored the row metrics at %s" % where)
			assert_gte(row._kick.position.y, ChromeRhythm.INSET_Y - 0.5,
				"kick-off time crowds the top border at %s" % where)
			assert_lte(row._kick.position.y
				+ ChromeRhythm.box_h(row_kick_font, PlanRow.KICK_SIZE),
				base_h - ChromeRhythm.INSET_Y + 0.5,
				"kick-off time crowds the bottom border at %s" % where)
			_assert_children_inside(row, "pending fixture row at %s" % where)
			if i == 1:
				var pill := row.get_node_or_null("StoryTag") as StoryPill
				assert_not_null(pill, "a tagged fixture row created no pill at %s" % where)
				if pill != null:
					assert_true(pill.visible, "a tagged fixture row hid its pill at %s" % where)
					assert_gte(pill.position.y,
						base + ChromeRhythm.descent(row_name_font, PlanRow.NAME_SIZE) + 8.0 - 0.5,
						"the story pill crowds line one at %s" % where)
					assert_lte(pill.position.y + pill.size.y,
						row.size.y - ChromeRhythm.INSET_Y + 0.5,
						"the story pill crowds the bottom border at %s" % where)
		var card_name_font := UiTypography.font(PlanCompactCard.NAME_SIZE)
		var card_kick_font := UiTypography.font(PlanCompactCard.KICK_SIZE)
		for i in [0, 1]:
			var card := local_strip._cards[i] as PlanCompactCard
			assert_true(card.visible, "a played hub row hid at %s" % where)
			var base_h := float(rows[2 + i]["base_h"])
			var item_rect: Rect2 = rows[2 + i]["rect"]
			assert_almost_eq(card.size.y, item_rect.size.y, 0.01,
				"the compact card left its cell at %s" % where)
			assert_eq(card._kick.get_theme_font_size("font_size"),
				UiTypography.size(PlanCompactCard.KICK_SIZE),
				"a status token kept an unscaled size at %s" % where)
			for label in [card._home, card._away, card._score]:
				assert_eq((label as Label).get_theme_font_size("font_size"),
					UiTypography.size(PlanCompactCard.NAME_SIZE),
					"a compact club label kept an unscaled size at %s" % where)
			var base := ChromeRhythm.row_baseline(base_h, card_name_font,
				PlanCompactCard.NAME_SIZE)
			var glyph_top := card._home.position.y
			var glyph_bottom := glyph_top \
				+ ChromeRhythm.box_h(card_name_font, PlanCompactCard.NAME_SIZE)
			assert_gte(glyph_top, ChromeRhythm.INSET_Y - 0.5,
				"compact club names crowd the top border at %s" % where)
			assert_almost_eq(glyph_top, base_h - glyph_bottom, 0.5,
				"compact row inset is asymmetric at %s" % where)
			assert_almost_eq(glyph_top,
				base - ChromeRhythm.ascent(card_name_font, PlanCompactCard.NAME_SIZE), 0.5,
				"a compact baseline ignored the row metrics at %s" % where)
			assert_gte(card._kick.position.y, ChromeRhythm.INSET_Y - 0.5,
				"the status token crowds the top border at %s" % where)
			assert_lte(card._kick.position.y
				+ ChromeRhythm.box_h(card_kick_font, PlanCompactCard.KICK_SIZE),
				base_h - ChromeRhythm.INSET_Y + 0.5,
				"the status token crowds the bottom border at %s" % where)
			_assert_children_inside(card, "compact result card at %s" % where)
			if i == 1:
				assert_true(card._pill.visible,
					"a tagged compact row hid its pill at %s" % where)
				assert_gte(card._pill.position.y,
					base + ChromeRhythm.descent(card_name_font,
						PlanCompactCard.NAME_SIZE) + 8.0 - 0.5,
					"the compact pill crowds line one at %s" % where)
				assert_lte(card._pill.position.y + card._pill.size.y,
					card.size.y - ChromeRhythm.INSET_Y + 0.5,
					"the compact pill crowds the bottom border at %s" % where)
		var played_row := PlanRow.new()
		add_child(played_row)
		played_row.size = Vector2(700.0, LeagueBlock.BASE)
		var result_fx := _fixture(9, true)
		played_row.show_result(result_fx, [], LeaguePlanRows.gutter([result_fx]))
		var played_base := ChromeRhythm.row_baseline(LeagueBlock.BASE, row_name_font,
			PlanRow.NAME_SIZE)
		for label in [played_row._home_head, played_row._away_head]:
			var node := label as Label
			assert_eq(node.get_theme_font_size("font_size"),
				UiTypography.size(PlanRow.NAME_SIZE),
				"a played row club kept an unscaled size at %s" % where)
			assert_almost_eq(node.position.y
				+ ChromeRhythm.ascent(row_name_font, PlanRow.NAME_SIZE),
				played_base, 0.5,
				"a played row baseline ignored its scaled metrics at %s" % where)
			assert_gte(node.position.y, ChromeRhythm.INSET_Y - 0.5,
				"scaled played-row names clip the top border at %s" % where)
			_assert_children_inside(played_row, "non-compact result row at %s" % where)
		played_row.queue_free()
	TestUiGridProbe.sync(1.0)
	local_strip.queue_free()


func _assert_children_inside(owner: Control, where: String) -> void:
	for child in owner.get_children():
		if not (child is Label):
			continue
		var label := child as Label
		if not label.visible:
			continue
		assert_gte(label.position.x, -0.01,
			"a label hangs off the left border of %s" % where)
		assert_lte(label.position.x + label.size.x, owner.size.x + 0.01,
			"a label hangs off the right border of %s" % where)
		assert_gte(label.position.y, -0.01,
			"a label hangs off the top border of %s" % where)
		assert_lte(label.position.y + label.size.y, owner.size.y + 0.01,
			"a label hangs off the bottom border of %s" % where)


func test_a_narrow_hub_keeps_one_column() -> void:
	for vp in [PHONE, Vector2(730.0, 411.0)]:
		var cells := _cells(_grid_items([_fixture(1), _fixture(2), _fixture(3)], vp))
		assert_eq(cells.size(), 3, "a narrow hub lost a fixture at %s" % vp)
		for i in range(cells.size()):
			var rect: Rect2 = cells[i]["rect"]
			assert_eq(rect.position.x, LeagueReportCompact.GRID_EDGE,
				"a narrow hub cell left the single column at %s" % vp)
			if i > 0:
				assert_gt(rect.position.y, (cells[i - 1]["rect"] as Rect2).position.y,
					"two narrow hub cells share a line at %s" % vp)


func test_a_played_hub_row_is_a_compact_score_line() -> void:
	var items := _grid_items([_fixture(1, true)], DESKTOP)
	var cells := _cells(items)
	assert_eq(cells.size(), 1, "the played fixture lost its hub row")
	assert_true(bool(cells[0].get("compact", false)), "a played hub row still asks for event columns")
	assert_eq((cells[0]["rect"] as Rect2).size.y, LeagueReportCompact.row_h(false),
		"a played hub row is taller than one score line")
	strip.position = Vector2.ZERO
	strip.size = DESKTOP
	strip.settle(items)
	assert_eq(strip._cards.size(), 1, "the played row drew no compact card")
	var card := strip._cards[0] as PlanCompactCard
	assert_true(card.visible, "the compact score card was left hidden")
	assert_eq(card._home.text, "Home 1", "the compact row lost the home club")
	assert_eq(card._away.text, "Away 1", "the compact row lost the away club")
	assert_true(card._score.text.contains("2") and card._score.text.contains("1"),
		"the compact row lost its score: %s" % card._score.text)
	for child in card.get_children():
		assert_false(child is ResultMark, "a compact hub row still carries an event mark")
	var zones := strip.name_zones()
	assert_eq(zones.size(), 2, "the compact row lost its club name zones")
	for zone in zones:
		assert_gt((zone["rect"] as Rect2).size.x, 0.0, "a compact name zone has no width")


func test_a_played_hub_row_keeps_its_match_door() -> void:
	var played := _fixture(1, true)
	var cells := _cells(_grid_items([played], DESKTOP))
	assert_eq(str(cells[0]["id"]), "fixture:" + str(played["id"]),
		"a compact hub row lost its match door")


func test_a_phone_compact_hub_row_meets_the_tap_floor() -> void:
	var cells := _cells(_grid_items([_fixture(1, true)], PHONE, true))
	assert_gte((cells[0]["rect"] as Rect2).size.y, UiChrome.TAP_H,
		"a phone compact score line is under a finger")


func test_a_wide_hub_keeps_each_toggle_inside_its_cell() -> void:
	var items := _grid_items([_fixture(1), _fixture(2)], DESKTOP)
	var cells := _cells(items)
	var chip_at := 0
	for item in items:
		if str(item.get("kind", "")) != "chip":
			continue
		var cell: Rect2 = cells[chip_at]["rect"]
		var chip: Rect2 = item["rect"]
		assert_true(cell.encloses(chip), "a wide AUTO/WATCH toggle left its own cell")
		chip_at += 1
	assert_eq(chip_at, 2, "a wide cell lost its AUTO/WATCH toggle")


func test_a_competition_head_restarts_the_hub_grid() -> void:
	var plan: Array = [_fixture(1), _fixture(2)]
	plan[0]["competition_id"] = "PL"
	plan[1]["competition_id"] = "LL"
	var items := _grid_items(plan, DESKTOP)
	var head := Rect2()
	for item in items:
		if str(item.get("kind", "")) == "league_head":
			head = item["rect"]
	assert_eq(head.position.x, 24.0, "the hub head left the sheet margin")
	assert_almost_eq(head.size.x, DESKTOP.x - 48.0, 0.01, "the hub head is not full width")
	var cells := _cells(items)
	assert_eq((cells[1]["rect"] as Rect2).position.x, LeagueReportCompact.GRID_EDGE,
		"the second league did not restart the hub grid")
	assert_gte((cells[1]["rect"] as Rect2).position.y, head.end.y,
		"a hub fixture climbed over its competition head")


func test_pending_rows_share_one_home_and_away_edge() -> void:
	var long_home := _fixture(1)
	long_home["home_name"] = "Wolverhampton Wanderers"
	long_home["away_name"] = "Žilina"
	var long_away := _fixture(2)
	long_away["away_name"] = "Universitatea Cluj"
	var plan: Array = [long_home, long_away]
	_open(DESKTOP, plan)
	var first := strip._rows[0] as PlanRow
	var second := strip._rows[1] as PlanRow
	assert_almost_eq(first._home.position.x, second._home.position.x, 0.01,
		"the pending home names do not share an edge")
	var first_r := _glyph_right(first._away)
	var second_r := _glyph_right(second._away)
	assert_almost_eq(first_r, second_r, 0.01,
		"the pending away names do not share a painted right edge")
	assert_almost_eq(first_r, float(first.bands()["away_r"]), 0.01,
		"the away glyphs do not end on the shared away band")


func test_fixture_and_result_cards_share_frame_bands() -> void:
	var cell := Rect2(24.0, 100.0, 700.0, LeagueReportCompact.COMPACT_H)
	var plan_bands := LeaguePlanRows.band(cell)
	var result_bands := LeagueReportSheet.compact_bands(cell)
	assert_almost_eq(float(plan_bands["home_x"]), float(result_bands["home_x"]), 0.01,
		"fixtures and results home bands drifted apart")
	assert_almost_eq(float(plan_bands["away_r"]), float(result_bands["away_r"]), 0.01,
		"fixtures and results away bands drifted apart")
	assert_almost_eq(float(plan_bands["score_x"]), float(result_bands["score_x"]), 0.01,
		"fixtures and results midlines drifted apart")


func test_a_pending_row_puts_the_v_on_the_row_midline() -> void:
	var plan: Array = [_fixture(1), _fixture(2)]
	_open(DESKTOP, plan)
	for row in strip._rows:
		var node := row as PlanRow
		var mid: float = node.size.x * 0.5
		assert_almost_eq(node._between.position.x + node._between.size.x * 0.5 - 1.0, mid, 1.0,
			"the v left the row midline")


func test_the_whistle_keeps_both_names_on_their_bands() -> void:
	var pending := _fixture(1)
	pending["home_name"] = "Brighton & Hove Albion"
	pending["away_name"] = "Nottingham Forest"
	strip.position = Vector2.ZERO
	strip.size = DESKTOP
	strip.settle(_grid_items([pending], DESKTOP))
	var before := strip._rows[0] as PlanRow
	var home_x: float = before._home.position.x
	var away_r: float = before._away.position.x + before._away.size.x
	var played := pending.duplicate(true)
	played["status"] = "played"
	played["home_goals"] = 1
	played["away_goals"] = 0
	strip.settle(_grid_items([played], DESKTOP))
	assert_eq(strip._cards.size(), 1, "the played hub row drew no compact card")
	var after := strip._cards[0] as PlanCompactCard
	assert_true(after.visible, "the compact card was left hidden")
	assert_almost_eq(after._home.position.x, home_x, 0.01,
		"the home name moved sideways at the whistle")
	assert_almost_eq(after._away.position.x + after._away.size.x, away_r, 0.01,
		"the away name moved sideways at the whistle")


func test_a_played_plan_row_keeps_the_same_bands() -> void:
	var pending := _fixture(1)
	pending["home_name"] = "Brighton & Hove Albion"
	pending["away_name"] = "Nottingham Forest"
	_open(DESKTOP, [pending])
	var before := strip._rows[0] as PlanRow
	var home_x: float = before._home.position.x
	var away_r: float = before._away.position.x + before._away.size.x
	var played := pending.duplicate(true)
	played["status"] = "played"
	played["home_goals"] = 1
	played["away_goals"] = 0
	_open(DESKTOP, [played])
	var after := strip._rows[0] as PlanRow
	assert_eq(after.kind, PlanRow.RESULT, "the played row did not become a result")
	assert_almost_eq(after._home_head.position.x, home_x, 0.01,
		"the home name moved sideways at the whistle")
	assert_almost_eq(after._away_head.position.x + after._away_head.size.x, away_r, 0.01,
		"the away name moved sideways at the whistle")


func test_the_away_band_reserves_the_toggle_chip() -> void:
	var plan: Array = [_fixture(1)]
	var items := _open(DESKTOP, plan)
	var row := strip._rows[0] as PlanRow
	var chip := Rect2()
	for item in items:
		if str(item.get("kind", "")) == "chip":
			chip = item["rect"]
	assert_gt(chip.size.x, 0.0, "the pending row lost its toggle chip")
	assert_lte(_glyph_right(row._away), row.position.x + chip.position.x,
		"the away name runs under the AUTO/WATCH chip")


func test_a_wide_europe_tonight_fills_three_equal_columns() -> void:
	var sheet := LeagueEuropeSheet.new()
	var view := {"cards": [], "tonight": [_fixture(1), _fixture(2), _fixture(3), _fixture(4)],
		"touch": false, "day": "", "interests": []}
	var items: Array = sheet.layout(DESKTOP, view)
	var cells: Array = []
	for item in items:
		if str(item.get("kind", "")) == "row":
			cells.append(item["rect"] as Rect2)
	assert_eq(cells.size(), 4, "a UEFA night lost a fixture")
	assert_gt(cells[1].position.x, cells[0].position.x,
		"Europe Tonight kept one full-width column on a wide sheet")
	assert_gt(cells[2].position.x, cells[1].position.x,
		"Europe Tonight kept two columns on a wide sheet")
	assert_eq(cells[1].position.y, cells[0].position.y,
		"the first two UEFA fixtures are not on one line")
	assert_eq(cells[2].position.y, cells[0].position.y,
		"the third UEFA fixture is not on the first line")
	assert_almost_eq(cells[0].size.x, cells[1].size.x, 0.01,
		"the Europe Tonight columns are not equal")
	assert_almost_eq(cells[1].size.x, cells[2].size.x, 0.01,
		"the Europe Tonight columns are not equal")
	assert_eq(cells[3].position.x, cells[0].position.x,
		"the fourth UEFA fixture did not return to the left column")
	assert_gt(cells[3].position.y, cells[0].position.y,
		"the fourth UEFA fixture sits on the first line")


func test_a_narrow_europe_tonight_keeps_one_column() -> void:
	var sheet := LeagueEuropeSheet.new()
	var view := {"cards": [], "tonight": [_fixture(1), _fixture(2)],
		"touch": false, "day": "", "interests": []}
	var items: Array = sheet.layout(PHONE, view)
	var cells: Array = []
	for item in items:
		if str(item.get("kind", "")) == "row":
			cells.append(item["rect"] as Rect2)
	assert_eq(cells.size(), 2, "a narrow UEFA night lost a fixture")
	for i in range(cells.size()):
		assert_eq(cells[i].position.x, LeagueReportCompact.GRID_EDGE,
			"a narrow UEFA night cell left the single column")
		if i > 0:
			assert_gt(cells[i].position.y, cells[i - 1].position.y,
				"two narrow UEFA cells share a line")


func test_the_cup_draw_pair_columns_ignore_the_pot_label() -> void:
	var view := {"name": "FA CUP", "date": "2026-11-01", "touch": false, "regional": true,
		"shown": 3, "round_name": "First round", "pairs": [
			{"pot": "N", "home_name": "Arsenal", "away_name": "Chelsea"},
			{"pot": "NORTHERN SECTION", "home_name": "Everton", "away_name": "Fulham"},
			{"pot": "SOUTH", "home_name": "Leeds United", "away_name": "Millwall"},
		]}
	var sheet := LeagueCupDrawSheet.new()
	var items: Array = sheet.draw_layout(DESKTOP, view)
	var board := sheet.body_board()
	add_child(board)
	sheet.settle(items, DESKTOP)
	var rows: Array = []
	for row in board._pairs:
		if (row as Control).visible:
			rows.append(row as SheetRow)
	assert_eq(rows.size(), 3, "the draw body lost a pair row")
	var home_x: float = (rows[0].get_node("Home") as Label).position.x
	var away_label := rows[0].get_node("Away") as Label
	var away_r: float = away_label.position.x + away_label.size.x
	for row in rows:
		assert_almost_eq((row.get_node("Home") as Label).position.x, home_x, 0.01,
			"a pair's home column moved with its pot label")
		var away := row.get_node("Away") as Label
		assert_almost_eq(away.position.x + away.size.x, away_r, 0.01,
			"a pair's away column moved with its pot label")
	board.queue_free()


func test_a_played_row_prints_its_status_in_the_kick_off_gutter() -> void:
	var played := _fixture(1, true)
	_open(DESKTOP, [played])
	var card := strip._cards[0] as PlanCompactCard
	assert_true(card._kick.visible, "a played hub row left its gutter blank")
	assert_eq(card._kick.text, "FT", "a played hub row does not read FT")
	assert_almost_eq(card._kick.position.x, LeagueReportCompact.KICK_INSET, 0.01,
		"the FT token left the gutter inset")
	assert_gt(card._kick.size.x, 0.0, "the FT token was placed with no width and clipped")
	assert_lt(card._kick.size.x, card._home.position.x,
		"the FT token runs into the home club name")


func test_a_played_row_never_prints_a_kick_off_time() -> void:
	var played := _fixture(1, true)
	assert_eq(played["kickoff_time"], "15:00", "the fixture lost its stored time")
	assert_eq(LeaguePlanRows.status_text(played), "FT", "a played row does not read FT")
	assert_eq(LeaguePlanRows.token(played), "FT",
		"a played row whose save still holds a time printed that time instead of FT")


func test_a_forfeit_row_names_the_forfeit_in_the_gutter() -> void:
	var played := _fixture(1, true)
	played["result_kind"] = MatchFloor.REASON_SIDE
	assert_eq(LeaguePlanRows.status_text(played), "FORFEIT",
		"a forfeit row lost its name")
	assert_eq(LeaguePlanRows.status_ink(played), &"soft",
		"a forfeit took the full-time gold")
	var voided := _fixture(2, true)
	voided["result_kind"] = MatchFloor.REASON_BOTH
	assert_eq(LeaguePlanRows.status_text(voided), "VOID", "a void row lost its name")


func test_the_gutter_holds_its_width_when_a_row_settles() -> void:
	var pending := _fixture(1)
	pending["kickoff_time"] = "17:30"
	var played := pending.duplicate(true)
	played["status"] = "played"
	played["home_goals"] = 1
	played["away_goals"] = 0
	var before := LeaguePlanRows.gutter([pending])
	var after := LeaguePlanRows.gutter([played])
	assert_gte(before, after,
		"the gutter shrank at the whistle, so a settled list indents its clubs differently")
	assert_gt(before, 0.0, "a timed list reserved no kick-off gutter")


func test_a_gutter_wide_enough_for_every_token_the_list_prints() -> void:
	var plan: Array = [_fixture(1), _fixture(2), _fixture(3, true)]
	var lead := LeaguePlanRows.gutter(plan)
	var bold := UiTheme.bold()
	for fx in plan:
		var text := LeaguePlanRows.token(fx as Dictionary)
		if text == "":
			continue
		var ink: float = LeagueReportCompact.KICK_INSET * 2.0 + InterestNames.width(bold, text, 10)
		assert_gte(lead, ink - LeagueReportCompact.NAME_INSET - 0.01,
			"the %s token would be clipped by the gutter" % text)


func test_the_europe_tonight_gutter_matches_the_hub() -> void:
	var plan: Array = [_fixture(1), _fixture(2, true)]
	var sheet := LeagueEuropeSheet.new()
	var view := {"cards": [], "tonight": plan, "touch": false, "day": "", "interests": []}
	sheet.layout(DESKTOP, view)
	var strip_eu: PlanRowStrip = sheet.body.strip
	strip_eu.settle(sheet.layout(DESKTOP, view))
	assert_almost_eq(strip_eu._lead, LeaguePlanRows.list_lead(plan), 0.01,
		"Europe Tonight sized its gutter apart from the shared helper")


func test_a_calendar_played_card_prints_ft_in_its_gutter() -> void:
	var card := ResultCard.new()
	add_child(card)
	card.size = Vector2(460.0, 30.0)
	card.show_result(_fixture(1, true), [])
	assert_true((card._kick as Label).visible, "a played calendar card left its gutter blank")
	assert_eq((card._kick as Label).text, "FT", "a played calendar card does not read FT")
	assert_gt((card._kick as Label).size.x, 0.0, "the calendar FT was clipped away")
	var voided := _fixture(1, true)
	voided["result_kind"] = MatchFloor.REASON_BOTH
	card.show_result(voided, [])
	assert_eq((card._kick as Label).text, "VOID",
		"a void calendar card took the forfeit label")
	card.queue_free()


func test_a_revealed_result_row_prints_ft_with_its_own_width() -> void:
	var fx := _fixture(1, true)
	var lead := LeaguePlanRows.gutter([fx])
	var row := PlanRow.new()
	add_child(row)
	row.size = Vector2(700.0, LeagueBlock.BASE)
	row.show_result(fx, [], lead)
	assert_true(row._kick.visible, "a revealed result row left its gutter blank")
	assert_eq(row._kick.text, "FT", "a revealed result row does not read FT")
	assert_gt(row._kick.size.x, 0.0,
		"the FT token was placed with no width, so clip_text erased it")
	assert_lt(row._kick.position.x + row._kick.size.x, row._home_head.position.x,
		"the FT token runs into the home club heading")
	row.queue_free()


func test_a_revealed_forfeit_row_names_it_in_the_gutter() -> void:
	var fx := _fixture(1, true)
	fx["result_kind"] = MatchFloor.REASON_SIDE
	var lead := LeaguePlanRows.gutter([fx])
	var row := PlanRow.new()
	add_child(row)
	row.size = Vector2(700.0, LeagueBlock.BASE)
	row.show_result(fx, [], lead)
	assert_eq(row._kick.text, "FORFEIT", "a revealed forfeit row lost its name")
	assert_gt(row._kick.size.x, 0.0, "the FORFEIT token was clipped away")
	assert_lt(row._kick.position.x + row._kick.size.x, row._home_head.position.x,
		"the FORFEIT token runs into the home club heading")
	row.queue_free()


func _flagged_fixture(played: bool = false) -> Dictionary:
	var fx := _fixture(1, played)
	fx["home_club_id"] = "ENG-ARS1"
	fx["away_club_id"] = "ENG-CHE1"
	fx["home_name"] = "Arsenal"
	fx["away_name"] = "Chelsea"
	return fx


func _flag_gap(owner: Control, label: Label, index: int) -> float:
	var flag := owner.get_node("Flag%d" % index) as TextureRect
	assert_not_null(flag, "the row has no Flag%d" % index)
	assert_true(flag != null and flag.visible, "Flag%d is hidden" % index)
	if flag == null:
		return 0.0
	return label.position.x - (flag.position.x + flag.size.x)


func _assert_home_matches_away_flag_gap(owner: Control, home: Label, away: Label,
		where: String) -> void:
	var home_gap := _flag_gap(owner, home, 0)
	var away_gap := _flag_gap(owner, away, 1)
	assert_almost_eq(home_gap, 4.0, 0.01, "%s home flag lost its gap" % where)
	assert_almost_eq(home_gap, away_gap, 0.01,
		"%s home flag gap differs from the away side" % where)


func test_a_flagged_fixture_row_keeps_the_away_flag_gap_on_home() -> void:
	_open(DESKTOP, [_flagged_fixture()])
	var row := strip._rows[0] as PlanRow
	assert_eq(row.kind, PlanRow.FIXTURE, "the flagged fixture did not draw as a fixture")
	_assert_home_matches_away_flag_gap(row, row._home, row._away, "fixture row")


func test_a_flagged_result_row_keeps_the_away_flag_gap_on_home() -> void:
	_open(DESKTOP, [_flagged_fixture(true)])
	var row := strip._rows[0] as PlanRow
	assert_eq(row.kind, PlanRow.RESULT, "the flagged result did not draw as a result")
	_assert_home_matches_away_flag_gap(row, row._home_head, row._away_head, "result row")


func test_a_flagged_compact_result_card_keeps_the_away_flag_gap_on_home() -> void:
	strip.position = Vector2.ZERO
	strip.size = DESKTOP
	strip.settle(_grid_items([_flagged_fixture(true)], DESKTOP))
	var card := strip._cards[0] as PlanCompactCard
	assert_true(card.visible, "the flagged compact result card was left hidden")
	_assert_home_matches_away_flag_gap(card, card._home, card._away, "compact result card")


func test_a_flagged_calendar_fixture_card_keeps_the_away_flag_gap_on_home() -> void:
	var card := ResultCard.new()
	add_child(card)
	card.size = Vector2(460.0, 30.0)
	card.show_fixture(_flagged_fixture())
	assert_eq(card.kind, "fixture", "the flagged calendar fixture drew as a result")
	_assert_home_matches_away_flag_gap(card, card._home, card._away, "calendar fixture card")
	card.queue_free()


func test_a_flagged_calendar_result_card_keeps_the_away_flag_gap_on_home() -> void:
	var card := ResultCard.new()
	add_child(card)
	card.size = Vector2(460.0, 30.0)
	var fx := _flagged_fixture(true)
	card.show_result(fx, fx.get("events", []))
	var home := card._heads[0] as Label
	var away := card._heads[1] as Label
	_assert_home_matches_away_flag_gap(card, home, away, "calendar result card")
	card.queue_free()


func test_the_strip_paints_nothing_by_hand() -> void:
	for path in ["res://ui/components/plan_row.gd", "res://ui/components/plan_chip.gd",
			"res://ui/components/result_mark.gd", "res://scripts/ui/plan_row_strip.gd",
			"res://scripts/ui/plan_compact_card.gd"]:
		var text := FileAccess.get_file_as_string(path)
		assert_false(text.is_empty(), "%s did not load" % path)
		assert_eq(text.find("func _draw("), -1, "%s still owns a _draw" % path)
		assert_eq(text.find("draw_rect"), -1, "%s still draws rectangles" % path)
