extends GdToolsTest


var wiki: WikiScreen = null


func before_all() -> void:
	PLDatabase.cache_dir = TestScratch.dir("cache_wiki_stat_cues")
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	StatCohortIndex.shared().invalidate()
	wiki = WikiScreen.new()
	wiki.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(wiki)
	await get_tree().process_frame
	wiki.ui_scale = 1.0
	wiki.touch = false


func after_all() -> void:
	if is_instance_valid(wiki):
		wiki.queue_free()
	StatCohortIndex.shared().invalidate()
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _cell_for(rows: Array, metric: String) -> Dictionary:
	for ri in range(rows.size()):
		var row: Dictionary = rows[ri]
		for raw in row.get("stat_cells", []):
			var cell: Dictionary = raw
			var stat: Dictionary = cell.get("stat", {})
			if str(stat.get("metric", "")) == metric:
				return {"index": ri, "row": row, "cell": cell}
	return {}


func _door_id(prefix: String) -> String:
	for raw in wiki.body.rows():
		var row: Dictionary = raw
		if str(row.get("k", "")) != "door":
			continue
		var found := str(row.get("id", ""))
		if found.begins_with(prefix):
			return found
	return ""


func _tap_metric(metric: String) -> bool:
	var found := _cell_for(wiki.body.rows(), metric)
	if found.is_empty():
		return false
	var row: Dictionary = found["row"]
	wiki.body.scroll_to(clampf((row["rect"] as Rect2).position.y - 40.0, 0.0,
		wiki.body.max_scroll()))
	await get_tree().process_frame
	found = _cell_for(wiki.body.rows(), metric)
	if found.is_empty():
		return false
	row = found["row"]
	var cell: Dictionary = found["cell"]
	var local: Rect2 = cell["rect"]
	var content := (row["rect"] as Rect2).position + local.position + local.size * 0.5
	var p: Vector2 = wiki.body.position + content - Vector2(0.0, wiki.body.scroll)
	return wiki.tap(p)


func test_the_catalog_covers_every_metric_with_copy_and_routing() -> void:
	var ids := StatMetrics.all_ids()
	assert_eq(ids.size(), 91, "the metric catalogue lost a metric")
	var units := ["money", "count", "coefficient", "grade", "attribute", "axis", "rating", "rank"]
	var formats := ["money", "int", "decimal2", "decimal1", "grade", "percent", "axis", "rank"]
	for raw in ids:
		var metric := str(raw)
		var found := StatMetricCatalog.entry(metric)
		assert_false(found.is_empty(), "%s has no catalogue entry" % metric)
		assert_eq(str(found.get("label", "")), StatMetrics.label(metric),
			"%s label drifted from the metric table" % metric)
		for field in ["meaning", "drives", "unit", "format", "short", "family_label",
				"hub_tab", "hub_family", "hub_label", "default_scope", "direction"]:
			assert_true(str(found.get(field, "")) != "",
				"%s has no %s" % [metric, field])
		assert_true(units.has(str(found.get("unit", ""))), "%s unit is unknown" % metric)
		assert_true(formats.has(str(found.get("format", ""))), "%s format is unknown" % metric)
		var kind := str(found.get("kind", ""))
		assert_eq(str(found.get("hub_tab", "")),
			"clubs" if kind == StatMetrics.CLUB else "players",
			"%s hub tab drifted" % metric)
	assert_eq(StatMetricCatalog.all_for(StatMetrics.CLUB).size(), 31,
		"the club catalogue lost an entry")
	assert_eq(StatMetricCatalog.all_for(StatMetrics.PLAYER).size(), 60,
		"the player catalogue lost an entry")


func test_the_catalog_copy_and_formatting_match_the_accepted_design() -> void:
	var meanings := {
		"club.cash": "Money the club has in the bank right now.",
		"club.wage_bill": "The total weekly wages of every active player contract, shown for a whole season.",
		"club.ffp_headroom": "How much room the club has before it breaks the financial fair-play loss limit over the measured seasons.",
		"club.reputation": "How well the club is regarded in the world.",
		"club.capacity": "How many spectators the club's stadium can hold.",
		"club.uefa_five_year": "The club's UEFA coefficient total over the last five completed European seasons.",
		"club.uefa_seeding": "The coefficient UEFA actually seeds the club with: the higher of its five-season total and 20% of its association's five-season total.",
		"club.uefa_association": "The five-season UEFA coefficient of the club's national association.",
		"club.conmebol_rank": "The club's place in the frozen 2026 CONMEBOL club ranking.",
		"club.afc_rank": "The club's place in the AFC club order used for Asian competition seeding.",
		"club.style_possession": "How much the side tries to keep the ball.",
		"club.academy_facilities": "Training ground quality.",
		"player.overall": "The player's current overall rating.",
		"player.pac": "How quickly the player accelerates and runs.",
		"player.market_value": "What the market would pay for the player now.",
		"player.wage": "What the club pays him each week.",
		"player.wage_ask": "The weekly wage he would ask for on a new deal.",
		"player.form": "His recent match rating average over the last matches.",
		"player.season_goals": "Goals scored in the open season.",
	}
	for metric in meanings.keys():
		assert_eq(str(StatMetricCatalog.entry(str(metric)).get("meaning", "")),
			str(meanings[metric]), "%s meaning drifted" % str(metric))
	var ricardo := StatMetricCatalog.entry("player.crossing")
	assert_eq(str(ricardo.get("label", "")), "CROSSING", "a detailed attribute lost its name")
	assert_eq(str(ricardo.get("meaning", "")), "How strong the player is at crossing.",
		"a detailed attribute lost its standard copy")
	assert_eq(str(ricardo.get("drives", "")),
		"It feeds his match performance and market value.", "a detailed attribute lost its drive")
	assert_eq(StatMetricCatalog.format("club.cash", 125000000),
		MarketCurrency.format(125000000), "money did not format through the currency helper")
	assert_eq(StatMetricCatalog.format("club.uefa_five_year", 20.5), "20.50",
		"a coefficient did not format to two decimals")
	assert_eq(StatMetricCatalog.format("club.academy_facilities", 4), "4 / 5 · GOOD",
		"an academy grade did not format as n / 5 · WORD")
	assert_eq(StatMetricCatalog.format("club.conmebol_rank", 12), "#12",
		"a rank metric lost its hash")
	assert_eq(StatMetricCatalog.format("club.style_possession", 0.57), "57",
		"a tactical axis did not format as a percentage")
	assert_eq(StatMetricCatalog.format("player.form", 7.24), "7.2",
		"a form rating lost one decimal")
	assert_eq(StatMetricCatalog.format("player.overall", 91.0), "91",
		"an attribute is not an integer string")
	assert_eq(StatMetricCatalog.cue("club.cash", 94), "P94", "a percentile cue drifted")
	assert_eq(StatMetricCatalog.cue("club.cash", -1), "—",
		"a one-club cohort did not draw a dash")
	assert_eq(StatMetricCatalog.scope_label("club.capacity", "league", "PL"),
		"PREMIER LEAGUE", "the scope label did not name the league")


func test_club_pages_attach_cues_and_stat_cells() -> void:
	var page := WikiModel.page(WikiModel.TEAM, "ENG-MUN1")
	var built := WikiBodyLayout.build(page["blocks"], 1112.0, false, false)
	var capacity := _cell_for(built["rows"], "club.capacity")
	assert_false(capacity.is_empty(), "the club capacity stat was not attached")
	var point: Vector2 = (capacity["row"]["rect"] as Rect2).position \
		+ (capacity["cell"]["rect"] as Rect2).position + Vector2(4.0, 4.0)
	var hit := WikiStatBlock.stat_at(built["rows"], point)
	assert_eq(str(hit.get("metric", "")), "club.capacity", "stat_at missed the capacity cell")
	assert_eq(str(hit.get("kind", "")), "club", "stat_at lost the entity kind")
	assert_eq(str(hit.get("id", "")), "ENG-MUN1", "stat_at lost the entity id")
	var press := _cell_for(built["rows"], "club.style_press")
	assert_false(press.is_empty(), "the tactical press bar lost its stat")
	var bar_row: Dictionary = press["row"]
	assert_true(str(bar_row.get("k", "")) == "bar", "the tactical stat was not a bar row")
	assert_true(str((bar_row.get("meta", {}) as Dictionary).get("cue", "")) != "",
		"the tactical bar did not build its cue")
	var summary_metrics: Array = []
	for raw in page["blocks"]:
		var block: Dictionary = raw
		if str(block.get("k", "")) == "kv" and bool(block.get("card", false)):
			for item in block["items"]:
				var stat := WikiStatCues.kv_stat(item)
				if not stat.is_empty():
					summary_metrics.append(str(stat.get("metric", "")))
	assert_in("club.season_position", summary_metrics, "the summary lost position")
	assert_in("club.capacity", summary_metrics, "the summary lost capacity")


func test_player_pages_attach_cues_to_bars_value_and_full_grid() -> void:
	var player_id := TestSquad.id_of("ENG-MUN1", "B. Fernandes")
	var simple := WikiModel.page(WikiModel.PLAYER, player_id, "SIMPLIFIED")
	var bars: Dictionary = {}
	var grid: Dictionary = {}
	for raw in simple["blocks"]:
		var block: Dictionary = raw
		if str(block.get("k", "")) == "bars":
			bars = block
		elif str(block.get("k", "")) == "grid":
			grid = block
	assert_false(bars.is_empty(), "the simplified player page lost its bars")
	var first_bar: Array = (bars["items"] as Array)[0]
	var meta: Dictionary = first_bar[2]
	assert_eq(str((meta.get("stat", {}) as Dictionary).get("metric", "")), "player.pac",
		"the pace bar lost its metric")
	var built := WikiBodyLayout.build([bars], 800.0, false, false)
	var bar_row: Dictionary = built["rows"][0]
	assert_true(str(((bar_row.get("meta", {}) as Dictionary).get("cue", ""))).begins_with("P"),
		"the pace bar did not paint a percentile cue")
	assert_false((bar_row.get("stat_cells", []) as Array).is_empty(),
		"the pace bar lost its stat tap cell")
	var deals := WikiPlayerDeals.value_blocks(WikiModel.repo().player(player_id), player_id)
	var value_kv := {}
	for raw in deals:
		if str((raw as Dictionary).get("k", "")) == "kv":
			value_kv = raw
	var value_items: Array = value_kv.get("items", [])
	assert_eq(str(WikiStatCues.kv_stat(value_items[0]).get("metric", "")),
		"player.market_value", "the VALUE row lost its metric")
	assert_eq(str(WikiStatCues.kv_stat(value_items[1]).get("metric", "")),
		"player.wage_ask", "the WAGE ASK row lost its metric")
	var full := WikiModel.page(WikiModel.PLAYER, player_id, "FULL")
	var full_grid: Dictionary = {}
	for raw in full["blocks"]:
		var block: Dictionary = raw
		if str(block.get("k", "")) == "grid":
			full_grid = block
	assert_false(full_grid.is_empty(), "the FULL player page lost its grid")
	var full_built := WikiBodyLayout.build([full_grid], 1112.0, false, false)
	var cross := _cell_for(full_built["rows"], "player.crossing")
	assert_false(cross.is_empty(), "a FULL attribute cell lost its cue")
	var cross_row: Dictionary = cross["row"]
	var first_meta: Dictionary = ((cross_row["groups"] as Array)[0]["cells"][0] as Array)[3]
	assert_true(str(first_meta.get("cue", "")).begins_with("P"),
		"the FULL grid did not build a percentile cue")


func test_kv_cues_sit_beside_values_and_drop_to_their_own_line_when_narrow() -> void:
	var stat := WikiStatCues.stat_for("club.capacity", "ENG-MUN1")
	assert_false(stat.is_empty(), "the capacity stat fixture is unavailable")
	var block := {"k": "kv", "items": [["CAPACITY", "60,704", false, "", stat]]}
	var wide := WikiBodyLayout.build([block], 400.0, false, false)
	var wide_row: Dictionary = wide["rows"][0]
	assert_almost_eq((wide_row["rect"] as Rect2).size.y, 48.0, 0.01,
		"a wide kv cue changed the row height")
	var node := WikiRow.new()
	add_child(node)
	node.size = Vector2(400.0, 48.0)
	node.show_row(wide_row, false)
	var key := node.get_node("Key0") as Label
	var val := node.get_node("Val0") as Label
	var cue := node.get_node_or_null("Cue0") as Label
	assert_not_null(cue, "a wide kv stat drew no cue")
	assert_eq(val.text, "60,704", "the kv value text drifted")
	assert_eq(key.text, "CAPACITY", "the kv key text drifted")
	assert_eq(cue.text, stat_text(stat, ""), "the kv cue text drifted")
	assert_eq(cue.get_theme_font_size("font_size"), 10, "the kv cue size drifted")
	assert_true(cue.get_theme_color("font_color").is_equal_approx(UiTheme.color(&"dim")),
		"a closed kv cue is not dim")
	assert_lte(val.position.x + val.size.x, cue.position.x - 8.0 + 0.5,
		"the kv value ran into its cue")
	node.queue_free()
	var narrow := WikiBodyLayout.build([block], 100.0, false, false)
	var narrow_row: Dictionary = narrow["rows"][0]
	assert_almost_eq((narrow_row["rect"] as Rect2).size.y, 62.0, 0.01,
		"a narrow kv cue did not add its 14-unit line")
	var narrow_node := WikiRow.new()
	add_child(narrow_node)
	narrow_node.size = Vector2(100.0, 62.0)
	narrow_node.show_row(narrow_row, false)
	var narrow_val := narrow_node.get_node("Val0") as Label
	var narrow_cue := narrow_node.get_node_or_null("Cue0") as Label
	assert_not_null(narrow_cue, "a narrow kv stat drew no cue")
	assert_gt(narrow_cue.position.y, narrow_val.position.y, "the narrow cue stayed beside the value")
	narrow_node.queue_free()
	var opened := WikiBodyLayout.build([block], 400.0, false, false, "", "club.capacity")
	var open_node := WikiRow.new()
	add_child(open_node)
	open_node.size = Vector2(400.0, 48.0)
	open_node.show_row(opened["rows"][0], false)
	var open_cue := open_node.get_node("Cue0") as Label
	assert_true(open_cue.text.ends_with("▲"), "an open stat cue lost its up mark")
	assert_true(open_cue.get_theme_color("font_color").is_equal_approx(UiTheme.color(&"gold")),
		"an open stat cue is not gold")
	open_node.queue_free()
	assert_eq(WikiStatCues.cue_text({"metric": "club.capacity", "percentile": -1}, ""),
		"—", "a one-club cohort did not draw a dash")


func stat_text(stat: Dictionary, open_metric: String) -> String:
	return WikiStatCues.cue_text(stat, open_metric)


func test_tapping_a_stat_opens_one_card_and_switching_scope_updates_it() -> void:
	wiki.stat_hub_available = false
	wiki.open(WikiModel.TEAM, "ENG-MUN1")
	await get_tree().process_frame
	assert_true(await _tap_metric("club.capacity"), "the capacity stat did not answer a tap")
	assert_eq(str(wiki.state.stat_expanded.get("metric", "")), "club.capacity",
		"the tapped stat was not remembered")
	var cards := 0
	var card: Dictionary = {}
	for row in wiki.body.rows():
		if str((row as Dictionary).get("k", "")) == "statcard":
			cards += 1
			card = row
	assert_eq(cards, 1, "tapping a stat did not insert exactly one card")
	assert_eq(str(card.get("label", "")), "CAPACITY", "the card header lost its label")
	assert_true(str(card.get("meaning", "")).contains("How many spectators"),
		"the card lost its meaning copy")
	assert_true(str(card.get("compare", "")).contains("RANK #"),
		"the card lost its rank line")
	assert_true(str(card.get("distribution", "")).contains("MEDIAN"),
		"the card lost its median and average line")
	var rendered := WikiRow.new()
	add_child(rendered)
	rendered.size = (card["rect"] as Rect2).size
	rendered.show_row(card, false)
	assert_not_null(rendered.get_node_or_null("Meaning"), "the card painted no meaning")
	assert_not_null(rendered.get_node_or_null("Compare"), "the card painted no comparison")
	assert_not_null(rendered.get_node_or_null("Distribution"), "the card painted no distribution")
	rendered.queue_free()
	assert_eq(_door_id("stathub:"), "", "a leaderboard door appeared without the hub")
	var scope_door := _door_id("statscope:club.capacity:country")
	assert_true(scope_door != "", "the card lost its country scope chip")
	var before: float = wiki.body.scroll
	wiki.click(scope_door)
	assert_eq(str(wiki.state.stat_expanded.get("scope", "")), "country",
		"the scope chip did not switch the card scope")
	assert_true(str(wiki.state.stat_expanded.get("metric", "")) == "club.capacity",
		"the scope chip changed the stat")
	var after_card: Dictionary = {}
	for row in wiki.body.rows():
		if str((row as Dictionary).get("k", "")) == "statcard":
			after_card = row
	assert_true(str(after_card.get("compare", "")).contains("ENGLAND"),
		"the scope switch did not read the country cohort")
	assert_almost_eq(wiki.body.scroll, before, 0.5, "switching scope moved the scroll")
	assert_true(await _tap_metric("club.capacity"), "the same stat did not answer the second tap")
	assert_true(wiki.state.stat_expanded.is_empty(), "a second tap did not close the card")
	for row in wiki.body.rows():
		assert_ne(str((row as Dictionary).get("k", "")), "statcard",
			"the closed card stayed laid out")
	wiki.open(WikiModel.TEAM, "ENG-MUN1")
	await get_tree().process_frame
	assert_true(await _tap_metric("club.season_points"), "another stat did not open")
	var point: Dictionary = _cell_for(wiki.body.rows(), "club.season_points")
	assert_false(point.is_empty(), "the second stat cell vanished")
	wiki.open(WikiModel.PLAYER, TestSquad.id_of("ENG-MUN1", "B. Fernandes"))
	await get_tree().process_frame
	assert_true(wiki.state.stat_expanded.is_empty(), "a page change kept the open card")


func test_view_leaderboard_shows_only_with_the_hub_and_emits_the_request() -> void:
	var player_id := TestSquad.id_of("ENG-MUN1", "B. Fernandes")
	wiki.stat_hub_available = false
	wiki.open(WikiModel.PLAYER, player_id)
	await get_tree().process_frame
	assert_true(await _tap_metric("player.overall"), "the overall stat did not answer a tap")
	assert_eq(_door_id("stathub:"), "", "the hub door showed when unavailable")
	assert_true(await _tap_metric("player.overall"), "the open stat did not close")
	wiki.stat_hub_available = true
	assert_true(await _tap_metric("player.overall"), "the stat did not reopen for the hub")
	var door := _door_id("stathub:")
	assert_true(door != "", "the reachable hub drew no VIEW LEADERBOARD door")
	assert_true(str(wiki.state.stat_expanded.get("scope", "")) == "position_league",
		"the player card did not default to the position league")
	var position := str(wiki.state.stat_expanded.get("position", ""))
	assert_true(position != "", "the player card lost its position family")
	var sent: Array = []
	wiki.stat_hub_requested.connect(func(metric: String, scope: String, pos: String) -> void:
		sent.append([metric, scope, pos]))
	wiki.click(door)
	assert_eq(sent.size(), 1, "VIEW LEADERBOARD did not emit exactly one request")
	assert_eq(str(sent[0][0]), "player.overall", "the request lost its metric")
	assert_eq(str(sent[0][1]), "position_league", "the request lost its scope")
	assert_eq(str(sent[0][2]), position, "the request lost its position")
	wiki.stat_hub_available = false
	wiki.open(WikiModel.LEAGUE, "")


func test_touch_cue_cells_meet_the_finger_floor() -> void:
	var player_id := TestSquad.id_of("ENG-MUN1", "B. Fernandes")
	var simple := WikiModel.page(WikiModel.PLAYER, player_id, "SIMPLIFIED")
	var bars: Dictionary = {}
	for raw in simple["blocks"]:
		var block: Dictionary = raw
		if str(block.get("k", "")) == "bars":
			bars = block
	var built := WikiBodyLayout.build([bars], 360.0, false, true)
	for raw in built["rows"]:
		var row: Dictionary = raw
		if str(row.get("k", "")) != "bar":
			continue
		for raw_cell in row.get("stat_cells", []):
			var rect: Rect2 = (raw_cell as Dictionary)["rect"]
			assert_gte(rect.size.y, 44.0, "a touch bar cell is under a finger")
	var full := WikiModel.page(WikiModel.PLAYER, player_id, "FULL")
	var grid: Dictionary = {}
	for raw in full["blocks"]:
		var block: Dictionary = raw
		if str(block.get("k", "")) == "grid":
			grid = block
	var grid_built := WikiBodyLayout.build([grid], 360.0, false, true)
	var cells := 0
	for raw in grid_built["rows"]:
		var row: Dictionary = raw
		if str(row.get("k", "")) != "gridrow":
			continue
		for raw_cell in row.get("stat_cells", []):
			var rect: Rect2 = (raw_cell as Dictionary)["rect"]
			assert_gte(rect.size.y, 44.0, "a touch grid cell is under a finger")
			cells += 1
	assert_gt(cells, 10, "the touch grid laid out no stat cells")


func test_a_data_refresh_keeps_the_card_and_a_tab_change_clears_it() -> void:
	wiki.stat_hub_available = false
	wiki.open(WikiModel.TEAM, "ENG-MUN1")
	await get_tree().process_frame
	assert_true(await _tap_metric("club.capacity"), "the capacity stat did not open")
	wiki.state.changed.emit("data")
	await get_tree().process_frame
	assert_eq(str(wiki.state.stat_expanded.get("metric", "")), "club.capacity",
		"a data refresh dropped the open stat")
	var cards := 0
	for row in wiki.body.rows():
		if str((row as Dictionary).get("k", "")) == "statcard":
			cards += 1
	assert_eq(cards, 1, "a data refresh dropped or duplicated the card")
	if wiki.sync.set_tab("SQUAD"):
		assert_true(wiki.state.stat_expanded.is_empty(),
			"a tab change kept the open stat card")
	wiki.open(WikiModel.LEAGUE, "")


func test_ranking_sections_stay_hidden_without_an_active_continental_save() -> void:
	assert_eq(WikiTabs.section_tab("team", "CONMEBOL RANKING", "SQUAD"), "OVERVIEW",
		"CONMEBOL RANKING is not mapped to OVERVIEW")
	assert_eq(WikiTabs.section_tab("team", "AFC ORDER", "SQUAD"), "OVERVIEW",
		"AFC ORDER is not mapped to OVERVIEW")
	var out := {"blocks": []}
	WikiTeam._append_conmebol_ranking(out, "ENG-MUN1")
	WikiTeam._append_afc_order(out, "ENG-MUN1")
	assert_eq((out["blocks"] as Array).size(), 0,
		"a continental ranking section appeared without a save")
	var page := WikiModel.page(WikiModel.TEAM, "ENG-MUN1")
	for raw in page["blocks"]:
		var text := str((raw as Dictionary).get("text", ""))
		assert_false(text == "CONMEBOL RANKING" or text == "AFC ORDER",
			"a snapshot club page drew a continental ranking section")
