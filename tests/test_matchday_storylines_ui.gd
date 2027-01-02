extends GdToolsTest


const DESKTOP := Vector2(1600, 900)
const LANDSCAPE := Vector2(730, 411)
const PORTRAIT := Vector2(360, 640)
const VIEWPORTS := [DESKTOP, LANDSCAPE, PORTRAIT]
const DENSITY_CASES := [
	[Vector2(1600, 900), 1.0, false],
	[Vector2(1649, 900), 2.0, false],
	[Vector2(1649, 900), 2.5, false],
	[Vector2(360, 640), 1.0, true],
	[Vector2(360, 640), 2.0, true],
	[Vector2(360, 640), 2.5, true],
]

var sheet := LeagueReportSheet.new()
var strip := PlanRowStrip.new()
var STORY_CACHE := TestScratch.dir("cache_test_matchday_storylines_ui")


func before_all() -> void:
	PLDatabase.cache_dir = STORY_CACHE
	TestScratch.clear(STORY_CACHE)
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	add_child(sheet.report_layer())
	add_child(strip)


func after_all() -> void:
	if is_instance_valid(sheet.board):
		sheet.board.queue_free()
	if is_instance_valid(strip):
		strip.queue_free()
	PLDatabase.reset()
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	TestScratch.clear(STORY_CACHE)


func after_each() -> void:
	TestTypographyProbe.sync(1.0)


func _fixture(id: String, tag: String = "") -> Dictionary:
	var fx := {
		"id": id, "competition_id": "PL", "stage": "", "status": "pending",
		"kickoff": "2026-09-01", "kickoff_time": "15:00", "matchday": 1,
		"home_club_id": "ENG-ARS1", "away_club_id": "ENG-CHE1",
		"home_name": "Arsenal", "away_name": "Chelsea", "home_goals": 0,
		"away_goals": 0, "watched": 0, "suggested": 0,
	}
	if tag != "":
		fx["storyline_tag"] = tag
	return fx


func _entry(id: String, tag: String = "DERBY", played: bool = false) -> Dictionary:
	var fx := _fixture(id, tag)
	if played:
		fx["status"] = "played"
		fx["home_goals"] = 2
		fx["away_goals"] = 1
	return {"tag": tag, "phase": "post" if played else "pre", "rank": 0, "weight": 10.0,
		"fixture": fx, "home_name": "Arsenal", "away_name": "Chelsea",
		"competition_short": "PREMIER LEAGUE", "hook": "Derby day", "facts": {}}


func _stories(count: int = 3) -> Dictionary:
	var headlines: Array = []
	for i in range(count):
		headlines.append(_entry("head-%d" % i))
	return {"title": "TODAY'S HEADLINES", "headlines": headlines, "entries": {}}


func test_the_headline_strip_responds_three_two_and_one_column() -> void:
	var wide := HeadlineStrip.layout(DESKTOP, _stories(), 80.0, false, true)
	var medium := HeadlineStrip.layout(LANDSCAPE, _stories(), 80.0, false, true)
	var narrow := HeadlineStrip.layout(PORTRAIT, _stories(), 80.0, true, true)
	var wide_cards := _count(wide["items"], "headline")
	var medium_cards := _count(medium["items"], "headline")
	var narrow_cards := _count(narrow["items"], "headline")
	assert_eq(wide_cards, 3, "the wide strip lost a card")
	assert_eq(medium_cards, 3, "the landscape strip lost a card")
	assert_eq(narrow_cards, 3, "the portrait strip lost a card")
	var wide_rects := _rects(wide["items"], "headline")
	var medium_rects := _rects(medium["items"], "headline")
	var narrow_rects := _rects(narrow["items"], "headline")
	assert_eq(wide_rects[0].position.y, wide_rects[1].position.y, "wide cards stacked")
	assert_gt(wide_rects[1].position.x, wide_rects[0].position.x, "wide cards shared a column")
	assert_eq(medium_rects[0].position.y, medium_rects[1].position.y, "medium cards stacked")
	assert_gt(medium_rects[2].position.y, medium_rects[0].position.y,
		"the third medium card did not wrap")
	assert_gt(narrow_rects[1].position.y, narrow_rects[0].position.y,
		"portrait cards shared a row")


func test_the_headline_strip_collapses_when_nothing_qualifies() -> void:
	var empty := HeadlineStrip.layout(DESKTOP, {"headlines": [], "title": ""}, 80.0,
		false, true)
	assert_eq(empty["height"], 0.0, "an empty strip kept height")
	assert_eq((empty["items"] as Array).size(), 0, "an empty strip painted items")
	assert_eq(float(empty["next_y"]), 80.0, "an empty strip pushed the rows down")


func test_one_wide_card_is_capped_at_half_the_row() -> void:
	var one := HeadlineStrip.layout(DESKTOP, _stories(1), 80.0, false, true)
	var rects := _rects(one["items"], "headline")
	assert_eq(rects.size(), 1, "one headline drew more than one card")
	assert_almost_eq(rects[0].size.x, (DESKTOP.x - 48.0 - HeadlineStrip.CARD_GAP) * 0.5, 0.5,
		"a single wide card grew past half the row")


func test_hub_cards_offer_the_watch_door_and_results_open_the_report() -> void:
	var hub := HeadlineStrip.layout(DESKTOP, _stories(1), 80.0, false, true)
	var results := HeadlineStrip.layout(DESKTOP, _stories(1), 80.0, false, false)
	var hub_ids := _ids(hub["items"])
	var result_ids := _ids(results["items"])
	assert_true(hub_ids.has("fixture:head-0"), "a hub headline lost its fixture press")
	assert_true(hub_ids.has("toggle:head-0"), "a hub headline lost its watch chip")
	assert_false(hub_ids.has("match:head-0"), "a hub headline opened the report directly")
	assert_true(result_ids.has("match:head-0"), "a result headline lost its report door")
	assert_false(result_ids.has("toggle:head-0"), "a result headline offered a watch chip")


func test_the_hub_settles_headlines_above_its_rows() -> void:
	var state := {
		"date": "2026-09-01", "day": "01/SEP/2026", "played": 0, "total": 1,
		"plan": [_fixture("row-0", "DERBY")], "table": [], "rules": {},
		"storylines": _stories(2), "can_suggest": true, "interests": [], "touch": false,
	}
	var items: Array = LeagueSheet.new().hub_layout(DESKTOP, state)
	strip.position = Vector2.ZERO
	strip.size = DESKTOP
	strip.settle(items)
	var visible := 0
	for card in strip._headlines:
		if (card as Control).visible:
			visible += 1
	assert_eq(visible, 2, "the hub settled %d headline cards" % visible)
	assert_true(strip._headlines[0]._tag.visible, "a headline card lost its tag pill")
	assert_gt(strip._headlines[0]._tag.size.x, 0.0, "the tag pill has no size")
	assert_true(strip._headlines[0]._comp.text != "",
		"a headline card lost its competition short code")
	var rows := _rects(items, "row")
	var heads := _rects(items, "headline")
	assert_gt(rows.size(), 0, "the hub lost its fixture row")
	assert_lte(heads[heads.size() - 1].end.y, rows[0].position.y,
		"a headline card sits on the fixture rows")


func test_a_tagged_row_grows_below_the_midline_and_keeps_its_chip() -> void:
	var tagged := _fixture("tagged", "DERBY")
	var plain := _fixture("plain")
	var tagged_items := LeaguePlanSheet.layout([tagged], {}, 24.0, 600.0, 72.0, false)
	var plain_items := LeaguePlanSheet.layout([plain], {}, 24.0, 600.0, 72.0, false)
	var tagged_row: Rect2 = _rects(tagged_items, "row")[0]
	var plain_row: Rect2 = _rects(plain_items, "row")[0]
	assert_gt(tagged_row.size.y, plain_row.size.y, "a tagged row did not grow")
	var chip: Rect2 = _rects(tagged_items, "chip")[0]
	assert_true(tagged_row.encloses(chip), "the tag growth pushed the toggle out")
	assert_eq(chip.size.y, LeaguePlanRows.chip_rect(plain_row).size.y,
		"the toggle hitbox changed on a tagged row")
	strip.position = Vector2.ZERO
	strip.size = DESKTOP
	strip.settle(tagged_items)
	var row := strip._rows[0] as PlanRow
	var pill := row.get_node_or_null("StoryTag") as StoryPill
	assert_not_null(pill, "a tagged PlanRow created no pill")
	assert_true(pill.visible, "a tagged PlanRow hid its pill")
	var name_font := UiTypography.font(PlanRow.NAME_SIZE)
	var line_h: float = LeagueChrome.plan_row_h(false)
	var baseline: float = ChromeRhythm.row_baseline(line_h, name_font, PlanRow.NAME_SIZE)
	assert_gte(pill.position.y,
		baseline + ChromeRhythm.descent(name_font, PlanRow.NAME_SIZE) + 8.0 - 0.1,
		"the row pill crowds line one")


func test_story_cues_follow_pills_fit_progressively_and_clear_pooled_rows() -> void:
	var tagged := _cue_fixture("cue-row", false)
	var tagged_items := LeaguePlanSheet.layout([tagged], {}, 24.0, 600.0, 72.0, false)
	strip.position = Vector2.ZERO
	strip.size = Vector2(600.0, 300.0)
	strip.settle(tagged_items)
	var row := strip._rows[0] as PlanRow
	var pill := row.get_node_or_null("StoryTag") as StoryPill
	var cue := row.get_node_or_null("StoryCue") as StoryCue
	assert_not_null(pill, "a cue row lost its pill")
	assert_not_null(cue, "a cue row lost its StoryCue")
	if pill == null or cue == null:
		return
	assert_true(cue.visible, "a cue row hid its StoryCue")
	assert_eq(cue.text, "◈ Wrexham · Tier 3 vs Tier 1", "the wide cue text drifted")
	assert_gte(cue.position.x, pill.position.x + pill.size.x + StoryCue.GAP - 0.1,
		"the cue crowds its pill")
	assert_lte(cue.position.x + cue.size.x,
		row.size.x - LeagueReportCompact.NAME_INSET + 0.5,
		"the cue crosses the row right border")
	assert_gte(row.size.y, pill.position.y + pill.size.y + StoryCue.BOTTOM_PAD - 0.1,
		"the row border crowds the sub-line")
	var plain := _fixture("cue-row-clear")
	var plain_items := LeaguePlanSheet.layout([plain], {}, 24.0, 600.0, 72.0, false)
	strip.settle(plain_items)
	var reused := strip._rows[0] as PlanRow
	assert_eq(reused, row, "the row pool did not reuse the row")
	assert_false(cue.visible, "a pooled row kept a stale cue")
	var fx := {"storyline_cue": "Wrexham · Tier 3 vs Tier 1",
		"storyline_cue_compact": "Wrexham · T3vT1"}
	assert_eq(StoryCue.fit_cue(fx, 500.0), "Wrexham · Tier 3 vs Tier 1",
		"the full cue lost its first choice")
	var compact_room := StoryCue.width_for("Wrexham · T3vT1") + 1.0
	assert_eq(StoryCue.fit_cue(fx, compact_room), "Wrexham · T3vT1",
		"the compact cue did not step in")
	var narrow := StoryCue.fit_cue(fx, 90.0)
	assert_true(narrow.begins_with("Wrexham"), "the narrow cue lost the underdog name")
	assert_lte(StoryCue.width_for(narrow), 90.0 + 0.01, "the narrow cue overran its room")
	assert_eq(StoryCue.fit_cue(fx, 10.0), "", "an impossible room printed a cue")
	var card := PlanCompactCard.new()
	add_child(card)
	var card_h := LeagueReportCompact.row_h(false)
	card.size = Vector2(280.0, card_h)
	var played := _cue_fixture("cue-card", true)
	card.show_result(played, 0.0, 0.0, card_h)
	var card_cue := card.get_node_or_null("StoryCue") as StoryCue
	var card_pill := card.get_node("StoryTag") as StoryPill
	assert_not_null(card_cue, "a compact card lost its StoryCue")
	if card_cue != null:
		assert_true(card_cue.visible, "a compact card hid its cue")
		assert_gte(card_cue.position.x, card_pill.position.x + card_pill.size.x
			+ StoryCue.GAP - 0.1, "the compact cue crowds its pill")
		assert_lte(card_cue.position.x + card_cue.size.x,
			card.size.x - LeagueReportCompact.NAME_INSET + 0.5,
			"the compact cue crosses the card")
	card.queue_free()
	var panel := Panel.new()
	add_child(panel)
	ReportRows.build_result(panel)
	var plain_played := _fixture("cue-result-plain")
	plain_played["status"] = "played"
	plain_played["home_goals"] = 2
	plain_played["away_goals"] = 1
	ReportRows.result(panel, Rect2(24.0, 24.0, 460.0, 60.0),
		{"report": {"fixture": played, "events": []}}, {}, null)
	var result_cue := panel.get_node_or_null("StoryCue") as StoryCue
	assert_not_null(result_cue, "a results row lost its StoryCue")
	if result_cue != null:
		assert_true(result_cue.visible, "a results row hid its cue")
		ReportRows.result(panel, Rect2(24.0, 24.0, 460.0, 60.0),
			{"report": {"fixture": plain_played, "events": []}}, {}, null)
		assert_false(result_cue.visible, "a pooled results row kept its cue")
	panel.queue_free()


func _cue_fixture(id: String, played: bool) -> Dictionary:
	var fx := _fixture(id, "GIANT-KILLING")
	fx["storyline_cue"] = "Wrexham · Tier 3 vs Tier 1"
	fx["storyline_cue_compact"] = "Wrexham · T3vT1"
	if played:
		fx["status"] = "played"
		fx["home_goals"] = 1
		fx["away_goals"] = 0
	return fx


func test_the_match_story_block_wraps_and_shifts_the_event_columns() -> void:
	var story := {"tag": "LATE WINNER", "text":
		"Saka struck in the 92nd minute to complete a 2-1 North London derby comeback."}
	var tall := MatchStoryBlock.content_height(PORTRAIT, story)
	assert_gt(tall, 0.0, "a story measured no height")
	assert_eq(MatchStoryBlock.content_height(PORTRAIT, {}), 0.0, "an empty story measured air")
	var fx := _fixture("report-0")
	fx["status"] = "played"
	fx["home_goals"] = 2
	fx["away_goals"] = 1
	fx["events"] = [{"minute": 12, "kind": "goal", "club_id": "ENG-ARS1",
		"player_name": "A. Striker"}]
	var view := {"fixture": fx, "events": fx["events"], "roundup": [], "interests": [],
		"day": "2026-09-01", "touch": false, "match_story": story}
	var items: Array = sheet.layout(DESKTOP, view)
	var story_items := _rects(items, "story")
	var events := _rects(items, "event")
	assert_eq(story_items.size(), 1, "the report lost its story panel")
	assert_gt(events.size(), 0, "the report lost its event columns")
	assert_gte(events[0].position.y, story_items[0].end.y + 10.0,
		"the event columns crowd the story panel")
	assert_eq(events[0].position.y, LeagueReportSheet.events_top(
		MatchStoryBlock.content_height(DESKTOP, story)), "the event columns ignored the story")


func test_the_results_board_paints_headline_cards() -> void:
	var fx := _fixture("res-0", "LATE WINNER")
	fx["status"] = "played"
	fx["home_goals"] = 2
	fx["away_goals"] = 1
	var headlines: Array = []
	for i in range(2):
		var entry := _entry("res-head-%d" % i, "DERBY", true)
		entry["competition_short"] = "PL"
		headlines.append(entry)
	var view := {"roundup": [{"fixture": fx, "events": []}],
		"storylines": {"title": "TODAY'S STORIES", "headlines": headlines, "entries": {}},
		"interests": [], "player_interests": [], "filters": {}, "day": "2026-09-01",
		"day_end": "2026-09-01", "touch": false}
	sheet.board.names = sheet.names
	var items: Array = sheet.layout(DESKTOP, view)
	assert_eq(_count(items, "headline_head"), 1, "the Results sheet lost its headline heading")
	assert_eq(_count(items, "headline"), 2, "the Results sheet lost its headline cards")
	var heads := 0
	for head in sheet.board._headline_heads:
		if (head as Control).visible:
			heads += 1
	assert_eq(heads, 1, "the board hid the headline heading")
	var cards := 0
	for card in sheet.board._headlines:
		if (card as Control).visible:
			cards += 1
	assert_eq(cards, 2, "the board dropped a headline card")
	assert_eq(sheet.board._headlines[0]._comp.text, "· PL",
		"a Results headline lost its competition short code")
	assert_gte(sheet.names.zones.size(), 4,
		"the Results board forgot the headline club zones")
	var head_rect: Rect2 = _rects(items, "headline_head")[0]
	var card_rect: Rect2 = _rects(items, "headline")[0]
	assert_gte(card_rect.position.y, head_rect.end.y + HeadlineStrip.HEAD_GAP - 0.1,
		"a Results headline card crowds its heading")


func test_a_portrait_report_clears_the_search_band() -> void:
	var fx := _fixture("p-0")
	fx["status"] = "played"
	fx["home_goals"] = 2
	fx["away_goals"] = 1
	fx["events"] = [{"minute": 12, "kind": "goal", "club_id": "ENG-ARS1",
		"player_name": "A. Striker"}]
	var view := {"fixture": fx, "events": fx["events"], "roundup": [], "interests": [],
		"player_interests": [], "day": "2026-09-01", "touch": true, "match_story": {
			"tag": "LATE WINNER", "text": "A late winner settled it."}}
	var items: Array = sheet.layout(PORTRAIT, view)
	var band: Rect2 = SearchBand.field_over_band(PORTRAIT)
	var stories := _rects(items, "story")
	assert_eq(stories.size(), 1, "the portrait report lost its story panel")
	assert_gte((stories[0] as Rect2).position.y, band.end.y,
		"the Match Story sits under the search band")
	var events := _rects(items, "event")
	assert_gt(events.size(), 0, "the portrait report lost its event columns")
	assert_gte((events[0] as Rect2).position.y, band.end.y,
		"the event columns sit under the search band")


func test_leaving_a_report_hides_its_header_flags() -> void:
	var fx := _fixture("flag-0")
	fx["status"] = "played"
	fx["home_goals"] = 2
	fx["away_goals"] = 1
	var report_view := {"fixture": fx, "events": [], "roundup": [], "interests": [],
		"player_interests": [], "day": "2026-09-01", "touch": false, "match_story": {
			"tag": "LATE WINNER", "text": "A late winner settled it."}}
	sheet.layout(DESKTOP, report_view)
	var flagged := 0
	for child in sheet.board.get_children():
		if child.has_meta(&"entity_flag") and (child as Control).visible:
			flagged += 1
	assert_gt(flagged, 0, "the report header painted no flags")
	var results_view := {"roundup": [{"fixture": fx, "events": []}],
		"storylines": _stories(1), "interests": [], "player_interests": [],
		"filters": {}, "day": "2026-09-01", "day_end": "2026-09-01", "touch": false}
	sheet.layout(DESKTOP, results_view)
	for child in sheet.board.get_children():
		if child.has_meta(&"entity_flag"):
			assert_false((child as Control).visible,
				"a report header flag stayed on the Results board")


func test_a_touch_headline_card_clears_its_watch_chip() -> void:
	var card := HeadlineCard.new()
	add_child(card)
	card.size = Vector2(280.0, HeadlineStrip.CARD_TOUCH_H)
	var entry := _entry("touch-0", "DERBY")
	entry["competition_short"] = "PL"
	card.show_entry(entry, true, UiTheme.color(&"text"), UiTheme.color(&"text"), true)
	assert_eq(card._comp.text, "· PL", "the competition short code stayed blank")
	var chip_bottom: float = HeadlineCard.PAD + UiChrome.tap_h(HeadlineCard.CHIP_H, true) \
		+ HeadlineCard.GAP
	assert_gte(card._away.position.y, chip_bottom - 0.1,
		"the away name sits under the touch watch chip")
	card.queue_free()


func test_a_flagged_headline_card_keeps_the_away_flag_gap_on_home() -> void:
	var card := HeadlineCard.new()
	add_child(card)
	card.size = Vector2(600.0, 120.0)
	card.show_entry(_entry("flagged-0", "DERBY"), true, UiTheme.color(&"text"),
		UiTheme.color(&"text"), false)
	var home_flag := card.get_node_or_null("Flag0") as TextureRect
	var away_flag := card.get_node_or_null("Flag1") as TextureRect
	assert_not_null(home_flag, "the headline card has no home flag")
	assert_not_null(away_flag, "the headline card has no away flag")
	if home_flag == null or away_flag == null:
		card.queue_free()
		return
	assert_true(home_flag.visible and away_flag.visible, "a headline flag is hidden")
	var home_gap: float = card._home.position.x - (home_flag.position.x + home_flag.size.x)
	var away_gap: float = card._away.position.x - (away_flag.position.x + away_flag.size.x)
	assert_almost_eq(home_gap, 4.0, 0.01, "the headline home flag lost its gap")
	assert_almost_eq(home_gap, away_gap, 0.01,
		"the headline home flag gap differs from the away side")
	card.queue_free()


func test_headline_cards_contain_their_stack_at_every_density() -> void:
	for case in DENSITY_CASES:
		var vp: Vector2 = case[0]
		var density := float(case[1])
		var touch := bool(case[2])
		TestTypographyProbe.sync_view(vp, density)
		for hub in [true, false]:
			var floor_h: float = HeadlineStrip.CARD_TOUCH_H if touch \
				else HeadlineStrip.CARD_H
			assert_gte(HeadlineStrip.card_height(hub, touch), floor_h,
				"the card shrank under its floor at %s x%.1f" % [vp, density])
			var layout := HeadlineStrip.layout(vp, _stories(1), 80.0, touch, hub)
			var rect: Rect2 = _rects(layout["items"], "headline")[0]
			var card := HeadlineCard.new()
			add_child(card)
			card.size = rect.size
			var entry := _entry("density-%s-%s-%s" % [vp, density, hub], "DERBY")
			entry["competition_short"] = "PL"
			card.show_entry(entry, hub, UiTheme.color(&"text"),
				UiTheme.color(&"text"), touch)
			var m := HeadlineCard.metrics(hub, touch)
			var tag_px := int(m["tag_px"])
			var name_px := LeagueReportCompact.name_px()
			assert_almost_eq(HeadlineStrip.card_height(hub, touch),
				maxf(floor_h, float(m["height"])), 0.01,
				"the card height left its measured stack at %s x%.1f hub=%s" \
					% [vp, density, hub])
			assert_almost_eq(rect.size.y, HeadlineStrip.card_height(hub, touch), 0.01,
				"the strip did not use the measured card height at %s x%.1f hub=%s" \
					% [vp, density, hub])
			for label in [card._comp, card._cue, card._between, card._hook]:
				assert_eq((label as Label).get_theme_font_size("font_size"), tag_px,
					"a secondary label kept an unscaled size at %s x%.1f hub=%s" \
						% [vp, density, hub])
			assert_eq(card._tag._text.get_theme_font_size("font_size"), tag_px,
				"the tag pill kept an unscaled size at %s x%.1f hub=%s" % [vp, density, hub])
			for label in [card._home, card._away, card._score]:
				assert_eq((label as Label).get_theme_font_size("font_size"), name_px,
					"a club label kept an unscaled size at %s x%.1f hub=%s" \
						% [vp, density, hub])
			var line1_bottom: float = HeadlineCard.PAD + float(m["tag_h"])
			if hub:
				line1_bottom = maxf(line1_bottom,
					HeadlineCard.PAD + UiChrome.tap_h(HeadlineCard.CHIP_H, touch))
			assert_almost_eq(float(m["line2_top"]), line1_bottom + HeadlineCard.GAP, 0.01,
				"line two did not clear the first line by the card gap at %s x%.1f hub=%s" \
					% [vp, density, hub])
			var hook_end: float = card._hook.position.y + card._hook.size.y
			assert_lte(hook_end, card.size.y - HeadlineCard.PAD + 0.5,
				"the hook left the card at %s x%.1f hub=%s" % [vp, density, hub])
			assert_gte(card._hook.position.y,
				float(m["line2_bottom"]) + HeadlineCard.GAP - 0.5,
				"the hook crowded the matchup at %s x%.1f hub=%s" % [vp, density, hub])
			assert_almost_eq(card._comp.position.y
				+ WikiText.ascent(card._comp, int(m["tag_px"])),
				float(m["tag_base"]), 0.5,
				"the short code left the pill baseline at %s x%.1f" % [vp, density])
			if hub:
				var chip_bottom: float = HeadlineCard.PAD \
					+ UiChrome.tap_h(HeadlineCard.CHIP_H, touch) + HeadlineCard.GAP
				assert_gte(card._away.position.y, chip_bottom - 0.5,
					"the matchup sits under the watch chip at %s x%.1f" % [vp, density])
			else:
				assert_almost_eq(card._cue.position.y
					+ WikiText.ascent(card._cue, int(m["tag_px"])),
					float(m["tag_base"]), 0.5,
					"the report cue left the pill baseline at %s x%.1f" % [vp, density])
			card.queue_free()


func test_headline_strip_measures_its_heading_at_every_density() -> void:
	for case in DENSITY_CASES:
		var vp: Vector2 = case[0]
		var density := float(case[1])
		var touch := bool(case[2])
		TestTypographyProbe.sync_view(vp, density)
		var layout := HeadlineStrip.layout(vp, _stories(2), 80.0, touch, true)
		var head_rect: Rect2 = _rects(layout["items"], "headline_head")[0]
		var head_box: float = ChromeRhythm.box_h(UiTheme.bold(), HeadlinePool.HEAD_PX)
		assert_gte(head_rect.size.y + 0.5, head_box,
			"the heading band clips its ink at %s x%.1f" % [vp, density])
		assert_gte(head_rect.size.y, HeadlineStrip.HEAD_H - 0.01,
			"the heading band fell under its floor at %s x%.1f" % [vp, density])
		strip.position = Vector2.ZERO
		strip.size = vp
		strip.settle(layout["items"])
		var head := strip._hl_heads[0] as Label
		assert_eq(head.get_theme_font_size("font_size"),
			UiTypography.resolve(HeadlinePool.HEAD_PX),
			"a pooled heading kept a stale font size at %s x%.1f" % [vp, density])


func test_the_first_competition_header_clears_the_headline_strip() -> void:
	for case in DENSITY_CASES:
		var vp: Vector2 = case[0]
		var density := float(case[1])
		var touch := bool(case[2])
		TestTypographyProbe.sync_view(vp, density)
		var state := {
			"date": "2026-09-01", "day": "01/SEP/2026", "played": 0, "total": 1,
			"plan": [_fixture("row-0", "DERBY")], "table": [], "rules": {},
			"storylines": _stories(2), "can_suggest": true, "interests": [],
			"touch": touch,
		}
		var hub_items: Array = LeagueSheet.new().hub_layout(vp, state)
		var hub_cards := _rects(hub_items, "headline")
		var hub_heads := _rects(hub_items, "league_head")
		assert_gt(hub_cards.size(), 0, "the hub lost its headline cards")
		assert_gt(hub_heads.size(), 0, "the hub lost its competition header")
		assert_gte(hub_heads[0].position.y,
			(hub_cards[hub_cards.size() - 1] as Rect2).end.y \
				+ HeadlineStrip.BOTTOM_GAP - 0.5,
			"a hub header sits on the headline cards at %s x%.1f" % [vp, density])
		var first := _fixture("res-0", "LATE WINNER")
		first["status"] = "played"
		first["home_goals"] = 2
		first["away_goals"] = 1
		var second := _fixture("res-1")
		second["competition_id"] = "FA_CUP"
		second["status"] = "played"
		second["home_goals"] = 1
		second["away_goals"] = 0
		var headlines: Array = []
		for i in range(2):
			var entry := _entry("res-head-%d" % i, "DERBY", true)
			entry["competition_short"] = "PL"
			headlines.append(entry)
		var view := {
			"roundup": [{"fixture": first, "events": []},
				{"fixture": second, "events": []}],
			"storylines": {"title": "TODAY'S STORIES", "headlines": headlines,
				"entries": {}},
			"interests": [], "player_interests": [], "filters": {},
			"day": "2026-09-01", "day_end": "2026-09-01", "touch": touch,
		}
		sheet.board.names = sheet.names
		var result_items: Array = sheet.layout(vp, view)
		var result_cards := _rects(result_items, "headline")
		var result_heads := _rects(result_items, "league_head")
		assert_gt(result_cards.size(), 0, "the Results sheet lost its cards")
		assert_gt(result_heads.size(), 0, "the Results sheet lost its competition header")
		assert_gte(result_heads[0].position.y,
			(result_cards[result_cards.size() - 1] as Rect2).end.y \
				+ HeadlineStrip.BOTTOM_GAP - 0.5,
			"a Results header sits on the headline cards at %s x%.1f" % [vp, density])


func test_story_cue_trims_edges_and_shows_row_entries() -> void:
	var cue := StoryCue.new()
	add_child(cue)
	assert_false(cue.show_cue(""), "an empty cue showed")
	assert_eq(cue.text, "", "an empty cue kept text")
	var long_cue := "Wrexham · Tier 3 vs Tier 1 with a long trailing phrase"
	assert_true(cue.show_cue(long_cue, 120.0), "a trimmed cue failed to show")
	assert_true(cue.visible, "a trimmed cue hid itself")
	assert_true(cue.text.begins_with(StoryCue.PREFIX), "a trimmed cue lost its prefix")
	assert_lte(cue.size.x, 120.0 + 0.01, "a trimmed cue overran its room")
	assert_false(cue.show_cue("x", 1.0), "an impossible cue showed")
	assert_false(cue.visible, "an impossible cue stayed visible")
	var entry := {"tag": "GIANT-KILLING", "facts": {"underdog_name": "Wrexham",
		"giant_name": "Arsenal", "reason": "tier_gap", "underdog_tier": 3,
		"giant_tier": 1, "gap": 2.0, "gap_basis": "tier"}}
	assert_true(cue.show_entry(entry), "a giant-killing entry showed no cue")
	assert_true(cue.text.contains("Wrexham"), "the entry cue lost the underdog")
	var full_only := {"storyline_cue": "Wrexham · Tier 3 vs Tier 1"}
	assert_eq(StoryCue.fit_cue(full_only, 500.0), "Wrexham · Tier 3 vs Tier 1",
		"a full-only fixture lost its cue")
	var narrow := StoryCue.fit_cue(full_only, 90.0)
	assert_true(narrow == "" or narrow.begins_with("Wrexham"),
		"a narrow full-only fixture printed stray text")
	assert_eq(StoryCue.fit_cue({"storyline_cue_compact": "Only compact"}, 500.0),
		"Only compact", "a compact-only fixture lost its cue")
	assert_eq(StoryCue.fit_cue({}, 500.0), "", "an empty fixture printed a cue")
	cue.queue_free()


func _count(items: Array, kind: String) -> int:
	var total := 0
	for item in items:
		if str((item as Dictionary).get("kind", "")) == kind:
			total += 1
	return total


func _rects(items: Array, kind: String) -> Array:
	var out: Array = []
	for item in items:
		if str((item as Dictionary).get("kind", "")) == kind:
			out.append(item["rect"])
	return out


func _ids(items: Array) -> Array:
	var out: Array = []
	for item in items:
		out.append(str((item as Dictionary).get("id", "")))
	return out
