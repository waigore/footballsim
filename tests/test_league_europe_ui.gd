extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_league_europe_ui_speed")
var CACHE_DIR := TestScratch.dir("cache_league_europe_ui_speed")
const SEED := 515151

var opened: Array = []
var open_ready := false


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var built := TestUefaMint.create("_europe_ui_pristine", "generated", "fixture_days", SEED,
		["PL"], false, [], true)
	assert_not_null(built, "the Europe UI pristine was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR)
	built.close()
	open_ready = true


func after_all() -> void:
	for season in opened:
		season.close()
	opened.clear()
	open_ready = false
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _tap_h(base: float, touch: bool) -> float:
	return maxf(base, 44.0) if touch else base


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _europe(name: String):
	assert_true(open_ready, "the Europe UI pristine was never minted")
	var previous = TestUefaMint.active()
	var season := TestSeasonMint.restore(SAVE_DIR, name, TestSeasonMint.PRISTINE, previous)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


class PanelStub extends RefCounted:
	func close() -> void:
		pass


class Fake extends RefCounted:
	var season = null
	var touch := false
	var mode := LeagueModes.MODE_HUB
	var panel := PanelStub.new()
	var state := LeagueUiState.new()
	var pages = null
	var refreshes := 0

	func _init() -> void:
		pages = self
		state.europe = {"comp": "UCL", "tab": "", "round": ""}
		state.europe_draw = {"competition": "UCL", "round": "Q1", "revealed": 0, "done": false,
			"t": 0.0}

	func refresh() -> void:
		refreshes += 1

	func push_page() -> void:
		pass

	func close() -> void:
		pass

	func show_report(_fixture_id: String) -> void:
		pass


func _screen(touch: bool = false, name: String = "Europe UI") -> Fake:
	var fake := Fake.new()
	fake.season = _europe(name)
	fake.touch = touch
	return fake


func _settle(season, competition_id: String, round_id: String) -> void:
	PLDatabase.execute(
		"UPDATE league_fixture SET status = 'played', home_goals = 2, away_goals = 1 "
		+ "WHERE competition_id = ? AND stage = ?;", [competition_id, round_id])
	if round_id == LeagueUefa.LEAGUE_STAGE:
		season.record.standings.recompute()
	else:
		PLDatabase.execute(
			"UPDATE cup_tie SET home_goals = 2, away_goals = 1, winner_club_id = home_club_id "
			+ "WHERE competition_id = ? AND round_id = ?;", [competition_id, round_id])
		if LeagueEurope.KO_ROUNDS.has(round_id):
			LeagueUefaKnockout.after_round(season, competition_id, round_id)
	LeagueUefaState.advance(season, competition_id, round_id)


func _run_to(season, competition_id: String, last: String) -> void:
	for rid in LeagueUefa.round_ids(competition_id):
		var round_id := str(rid)
		if not LeagueUefa.has_stage(competition_id, round_id):
			continue
		_settle(season, competition_id, round_id)
		if round_id == last:
			return


func _ids(items: Array) -> Array:
	var out: Array = []
	for item in items:
		out.append(str(item.get("id", "")))
	return out


func _kinds(items: Array) -> Dictionary:
	var out := {}
	for item in items:
		out[str(item.get("kind", ""))] = true
	return out


func test_the_stage_cold_open_batches_its_queries() -> void:
	var fake := _screen(false, "Europe Stage Queries")
	PLDatabase.invalidate_caches()
	PLDatabase.query_count = 0
	var view: Dictionary = LeagueEuropeView.stage(fake)
	var used := PLDatabase.query_count
	assert_gte((view["entrants"] as Array).size(), 36, "the stage lost its entrants")
	assert_gte((view["rankings"] as Array).size(), 50, "the stage lost its rankings")
	assert_lte(used, 90, "the stage opened %d queries; the batched read should stay small" % used)
	fake.season.close()


func test_the_club_page_reads_its_coefficient() -> void:
	var fake := _screen(false)
	var save = fake.season.save
	var entrant := ""
	for row in PLDatabase.rows(
			"SELECT member_id FROM competition_member WHERE competition_id = 'UCL' "
			+ "AND member_kind = 'club' AND role NOT LIKE 'drop:%' LIMIT 1;"):
		entrant = str(row["member_id"])
	assert_true(entrant != "", "the UCL carries no entrant to read")
	var page := WikiTeam.page(entrant)
	var found := false
	for block in page["blocks"]:
		if str((block as Dictionary).get("text", "")) == "UEFA COEFFICIENT":
			found = true
	assert_true(found, "a continental club's page has no coefficient reading")
	var values := LeagueUefaCoefficients.seeding_values(save, save.season_index())
	assert_true(values.has(entrant), "the club has no seeding value to read")
	fake.season.close()


func test_the_hub_and_draw_lay_out_on_desktop_and_phone() -> void:
	var fake := _screen(false)
	var view: Dictionary = LeagueEuropeView.hub(fake)
	assert_eq((view["cards"] as Array).size(), 3, "the hub does not read three cards")
	assert_gte((view["tonight"] as Array).size(), 1, "the hub has no UEFA night on its opening day")
	assert_eq((view["draws"] as Array).size(), 1, "the hub does not show one pending draw door")
	assert_gte(int(view["draws_more"]), 2, "the hub does not count the other pending draws")
	var sheet := LeagueEuropeSheet.new()
	for touch in [false, true]:
		fake.touch = touch
		view["touch"] = touch
		var vp := Vector2(1600, 900) if not touch else Vector2(913, 411)
		var items: Array = sheet.layout(vp, view)
		var ids := _ids(items)
		var kinds := _kinds(items)
		assert_true(kinds.has("europe_card"), "the hub laid out no competition cards")
		assert_true(ids.has("europe:comp:UCL"), "the UCL card has no door")
		assert_true(ids.has("europe:comp:UEL"), "the UEL card has no door")
		assert_true(ids.has("rules:qualification"), "the hub has no QUALIFICATION door")
		assert_true(ids.has("continue"), "the hub lost CONTINUE")
		assert_true(ids.has("back"), "the hub lost BACK")
		for item in items:
			var rect: Rect2 = item["rect"]
			assert_lte(rect.end.x, vp.x + 0.5, "a hub item runs off the right at %s" % vp)
	var draw_view: Dictionary = LeagueEuropeView.draw(fake)
	var draw := LeagueEuropeDraw.new()
	var empty: Array = draw.layout(Vector2(1600, 900), draw_view)
	var empty_kinds := _kinds(empty)
	assert_true(empty_kinds.has("draw_pot"), "the draw laid out no pot")
	assert_false(empty_kinds.has("draw_row"), "an unopened draw already shows fixtures")
	assert_true(_ids(empty).has("europe:draw:skip"), "the draw has no SKIP")
	fake.state.europe_draw["revealed"] = 3
	var opened: Array = draw.layout(Vector2(1600, 900), LeagueEuropeView.draw(fake))
	var rows := 0
	for item in opened:
		if str(item["kind"]) == "draw_row":
			rows += 1
	assert_eq(rows, 3, "the ceremony does not reveal one pair at a time")
	fake.state.europe_draw["done"] = true
	var settled: Array = draw.layout(Vector2(913, 411), LeagueEuropeView.draw(fake))
	assert_true(_ids(settled).has("europe:draw:open"), "a settled draw has no stage door")
	assert_false(_ids(settled).has("europe:draw:skip"), "a settled draw still offers SKIP")
	var stage := LeagueEuropeStage.new()
	fake.state.europe["tab"] = "entrants"
	var stage_view: Dictionary = LeagueEuropeView.stage(fake)
	for touch in [false, true]:
		fake.touch = touch
		stage_view["touch"] = touch
		var vp := Vector2(1600, 900) if not touch else Vector2(913, 411)
		var stage_items: Array = stage.layout(vp, stage_view)
		assert_true(_ids(stage_items).has("europe:tab:entrants"), "the stage has no ENTRANTS tab")
		assert_true(_ids(stage_items).has("rules:competition:UCL"),
			"the stage has no QUALIFICATION door")
		var named := 0
		for item in stage_items:
			if str(item.get("kind", "")) != "eu_entrant":
				continue
			named += 1
			assert_true(str((item["row"] as Dictionary).get("source", "")) != "",
				"an entrant is not named with its source")
			assert_lte(float((item["rect"] as Rect2).end.x), vp.x + 0.5,
				"an entrant row runs off the screen at %s" % vp)
		assert_gte(named, 36, "the entrants tab does not name the field")
	assert_true(str(((view["cards"] as Array)[0] as Dictionary).get("entry", "")) != "",
		"the hub card does not say where its entrants came from")
	fake.season.close()


func test_the_rankings_tab_names_both_horizons() -> void:
	var fake := _screen(false)
	fake.state.europe = {"comp": "UCL", "tab": "rankings", "round": ""}
	var view: Dictionary = LeagueEuropeView.stage(fake)
	var rows: Array = view["rankings"]
	assert_gte(rows.size(), 50, "the rankings tab lost associations")
	var first: Dictionary = rows[0]
	assert_eq(int(first["rank"]), 1, "the rankings do not start at rank one")
	assert_true(str(first["association"]) != "", "a ranking row has no association")
	assert_true(float(first["five_year"]) > 0.0, "a ranking row has no five-season total")
	var lie := false
	var rus := false
	for row in rows:
		if str((row as Dictionary)["association"]) == "LIE":
			lie = str((row as Dictionary)["special"]) == "CUP ONLY"
		if str((row as Dictionary)["association"]) == "RUS":
			rus = true
	assert_true(lie, "Liechtenstein does not read CUP ONLY")
	assert_false(rus, "Russia should not appear in the ranking")
	var devices := {"europe:tab:rankings": "the stage has no RANKINGS tab",
		"statjump:club.uefa_five_year:continent": "the rankings tab lost its leaderboard door"}
	for touch in [false, true]:
		fake.touch = touch
		view["touch"] = touch
		var vp := Vector2(1600, 900) if not touch else Vector2(913, 411)
		var items: Array = LeagueEuropeStage.new().layout(vp, view)
		var ids := _ids(items)
		for door in devices.keys():
			assert_true(ids.has(str(door)), str(devices[door]))
		for item in items:
			if str((item as Dictionary).get("id", "")) != "statjump:club.uefa_five_year:continent":
				continue
			var rect: Rect2 = (item as Dictionary)["rect"]
			assert_lte(rect.end.x, vp.x - 24.0 + 0.01,
				"the leaderboard door ran off the sheet at %s" % vp)
			assert_gte(rect.size.y, 44.0, "the leaderboard door is under a finger at %s" % vp)
		var ranked := 0
		for item in items:
			if str(item.get("kind", "")) != "eu_rank":
				continue
			ranked += 1
			assert_lte(float((item["rect"] as Rect2).end.x), vp.x + 0.5,
				"a ranking row runs off the screen at %s" % vp)
		assert_gte(ranked, 50, "the rankings tab lays out no rows")
	fake.season.close()


func test_the_entrants_list_captions_a_rebuilt_champions_path() -> void:
	var fake := _screen(false)
	var save = fake.season.save
	fake.state.europe = {"comp": "UCL", "tab": "entrants", "round": ""}
	var view: Dictionary = LeagueEuropeView.stage(fake)
	assert_eq(str(view["entrants_caption"]), "",
		"a listing with no recorded holder already captions a rebuild")
	var entrant := str(((view["entrants"] as Array)[0] as Dictionary).get("club", ""))
	assert_true(entrant != "", "the UCL names no entrant to hold a title")
	PLDatabase.execute(
		"INSERT OR REPLACE INTO uefa_honours (season_index, competition_id, winner_club_id, "
		+ "runner_up_club_id) VALUES (?, 'UCL', ?, '');",
		[save.season_index() - 1, entrant])
	view = LeagueEuropeView.stage(fake)
	for touch in [false, true]:
		fake.touch = touch
		view["touch"] = touch
		var vp := Vector2(1600, 900) if not touch else Vector2(913, 411)
		assert_eq(str(view["entrants_caption"]), LeagueEuropeEntries.REBUILT_CAPTION,
			"a holder already qualified does not caption the rebuilt path")
		var items: Array = LeagueEuropeStage.new().layout(vp, view)
		var captions := 0
		var caption_at := -1
		var group_at := -1
		for i in range(items.size()):
			var kind := str((items[i] as Dictionary).get("kind", ""))
			if kind == "eu_caption":
				captions += 1
				caption_at = i
				assert_eq(str((items[i] as Dictionary)["label"]),
					LeagueEuropeEntries.REBUILT_CAPTION, "the caption misnames the rebuilt path")
				assert_lte(float(((items[i] as Dictionary)["rect"] as Rect2).end.x), vp.x + 0.5,
					"the caption runs off the screen at %s" % vp)
			elif kind == "eu_group" and group_at < 0:
				group_at = i
		assert_eq(captions, 1, "the entrants list captions the rebuilt path %d times" % captions)
		assert_true(caption_at >= 0 and caption_at < group_at,
			"the caption does not sit at the top of the entrants list")
		assert_eq(LeagueEuropeEntries.caption(save, "UEL"), "",
			"the Europa League list borrows the Champions League caption")
	var parsed: Dictionary = JSON.parse_string(str(save.meta.get("uefa_entries", "{}")))
	if parsed.is_empty():
		parsed = {"season": save.season_index(), "effective": save.season_index() + 1,
			"carried": [], "entries": {}}
	var entries: Dictionary = parsed.get("entries", {})
	entries["UCL"] = {entrant: {"round": "LP", "source": "UCL TITLE HOLDER", "kind": "holder",
		"association": LeagueUefa.association_of(entrant)}}
	parsed["entries"] = entries
	save.put_meta("uefa_entries", JSON.stringify(parsed))
	save.reload()
	assert_eq(LeagueEuropeEntries.caption(save, "UCL"), "",
		"a holder that took its own slot still captions a rebuild")
	fake.season.close()


func test_the_wizard_offers_europe_and_the_panel_fits_a_phone() -> void:
	var start := LeagueStartSheet.new()
	var view := {"name": "", "competitions": ["PL"], "calendar_mode": "generated",
		"advance_mode": "fixture_days", "uefa": true, "touch": true}
	var items: Array = start.wizard_layout(Vector2(913, 411), view)
	var found: Dictionary = {}
	for item in items:
		if str(item.get("id", "")) == "wuefa":
			found = item
	assert_false(found.is_empty(), "the wizard has no UEFA toggle")
	assert_true(bool(found.get("selected", false)), "the UEFA toggle does not default on")
	var phone := Vector2(913, 411)
	var fit: Dictionary = LeaguePanel.metrics(phone, LeaguePanel.ITEMS.size())
	var lines: int = int(ceil(float(LeaguePanel.ITEMS.size()) / float(fit["cols"])))
	assert_lte(float(fit["head"]) + float(lines) * (float(fit["row"]) + float(fit["gap"])) - float(fit["gap"]),
		phone.y - LeaguePanel.FOOT, "the drawer's items do not fit a phone")
	assert_gte(float(fit["row"]), LeaguePanel.TAP_FLOOR, "a phone row fell under the tap floor")
	var panel := LeaguePanel.new()
	var total := LeaguePanel.ITEMS.size()
	panel.cups = true
	panel.europe_on = true
	panel.conmebol_on = true
	assert_eq(panel.items().size(), total, "the drawer lost a door")
	panel.europe_on = false
	assert_eq(panel.items().size(), total - 1,
		"the drawer still offers EUROPE on a domestic-only save")
	panel.conmebol_on = false
	assert_eq(panel.items().size(), total - 2,
		"the drawer still offers CONMEBOL on a save without it")
	panel.cups = false
	assert_eq(panel.items().size(), total - 3,
		"the drawer still offers CUPS on a save without them")


func test_every_panel_row_fits_a_phone_and_keeps_its_tap() -> void:
	var panel := LeaguePanel.new()
	panel.touch = true
	panel.cups = true
	panel.europe_on = true
	panel.open()
	panel.settle()
	var rows: Array = panel.items()
	for vp in [Vector2(913, 411), Vector2(411, 914), Vector2(1024, 600)]:
		for i in range(rows.size()):
			var row: Dictionary = rows[i]
			var rect: Rect2 = panel.item_rect(vp, i)
			assert_gte(rect.size.y, LeaguePanel.TAP_FLOOR,
				"%s is below the tap floor at %s" % [row["id"], vp])
			assert_lte(rect.end.y, vp.y - 12.0, "%s falls off the panel at %s" % [row["id"], vp])
			assert_eq(panel.hit(rect.get_center(), vp), str(row["id"]),
				"%s is not hittable at %s" % [row["id"], vp])


func test_the_stage_reads_its_table_qualifying_and_bracket() -> void:
	var fake := _screen(false)
	_run_to(fake.season, "UCL", "LP")
	assert_true(LeagueUefa.has_stage("UCL", "KOPO"), "the knockout play-off never opened")
	LeagueEuropeDraws.mark_seen(fake.season.save, "UCL", "KOPO")
	var stage := LeagueEuropeStage.new()
	var settled: Dictionary = LeagueEuropeView.stage(fake)
	assert_eq(str(settled["draw_round"]), "KOPO", "a shown draw has no re-read door")
	assert_true(_ids(stage.layout(Vector2(1600, 900), settled)).has("europe:draw:UCL:KOPO"),
		"the stage has no door to the settled draw")
	fake.state.europe["tab"] = "table"
	var view: Dictionary = settled
	view["tab"] = "table"
	assert_eq((view["table"] as Array).size(), 36, "the league phase table lost a club")
	var items: Array = stage.layout(Vector2(1600, 900), view)
	var rows: Array = []
	for item in items:
		if str(item["kind"]) == "eu_row":
			rows.append(item)
	assert_eq(rows.size(), 36, "the table laid out %d rows" % rows.size())
	var legend := ""
	for item in items:
		if str(item["kind"]) == "eu_legend":
			legend = str(item.get("label", ""))
	assert_true(legend.contains("AWAY WINS") and legend.contains("COEFFICIENT"),
		"the table caption does not name the full tiebreak chain")
	var head_w := 0.0
	for item in items:
		if str(item["kind"]) == "eu_head":
			head_w = (item["rect"] as Rect2).size.x
	assert_gt(head_w, 0.0, "the league phase table has no header rig")
	for row in rows:
		assert_eq((row["rect"] as Rect2).size.x, head_w,
			"a table row does not share the header's column rig")
	for i in range(rows.size()):
		var zone := str(rows[i]["zone"])
		var want := "r16" if i < 8 else ("kopo" if i < 24 else "out")
		assert_eq(zone, want, "row %d paints the wrong band" % (i + 1))
	fake.state.europe["tab"] = "bracket"
	var bracket: Dictionary = LeagueEuropeView.stage(fake)
	var cols: Array = stage.layout(Vector2(1600, 900), bracket)
	var ties := 0
	var heads := 0
	for item in cols:
		if str(item["kind"]) == "eu_tie":
			ties += 1
		if str(item["kind"]) == "eu_col":
			heads += 1
	assert_eq(heads, 1, "the bracket does not open on one round")
	assert_eq(ties, 8, "the bracket does not show eight play-off ties")
	fake.touch = true
	fake.state.europe["tab"] = "qualifying"
	fake.state.europe["round"] = "Q1"
	var phone: Array = stage.layout(Vector2(913, 411), LeagueEuropeView.stage(fake))
	var phone_cols := 0
	for item in phone:
		if str(item["kind"]) == "eu_col":
			phone_cols += 1
			assert_eq(str(item["round"]["id"]), "Q1", "the phone shows the wrong round")
		if str(item["kind"]) == "eu_badge":
			assert_true(str(item["id"]).begins_with("europe:comp:"),
				"a drop badge is not a door")
	assert_eq(phone_cols, 1, "the phone stacks every qualifying round at once")
	fake.state.europe["tab"] = "table"
	view["touch"] = true
	view["round"] = "Q1"
	var touch_rows: Array = stage.layout(Vector2(913, 411), view)
	var widest := 0.0
	for item in touch_rows:
		if str(item["kind"]) == "eu_row":
			widest = maxf(widest, (item["rect"] as Rect2).size.x)
	assert_gte(widest, 380.0, "the phone table truncates instead of scrolling sideways")
	fake.season.close()


func test_the_continental_table_head_sticks_when_the_rows_scroll() -> void:
	var fake := _screen(false)
	_run_to(fake.season, "UCL", "LP")
	fake.state.europe["tab"] = "table"
	var view: Dictionary = LeagueEuropeView.stage(fake)
	view["tab"] = "table"
	view["touch"] = true
	fake.touch = true
	var stage := LeagueEuropeStage.new()
	var vp := Vector2(913, 411)
	var items: Array = stage.layout(vp, view)
	var head: Dictionary = {}
	for item in items:
		if str(item["kind"]) == "eu_head":
			head = item
	assert_false(head.is_empty(), "the stage table lost its head")
	assert_true(bool(head.get("sticky", false)), "the stage head is not sticky")
	assert_gt(float(head.get("table_end", 0.0)), (head["rect"] as Rect2).end.y,
		"the stage head names no table end")
	var body := LeagueBody.new()
	body.position = Vector2(0.0, LeagueChrome.HEADER)
	body.size = Vector2(vp.x, vp.y - LeagueChrome.HEADER)
	body.attach_layer(stage.board)
	body.set_sheet(items, vp, true)
	assert_gt(body.max_scroll(), 400.0, "the phone stage table never overflowed")
	body.scroll_to(400.0)
	var heads: Array = stage.board.sticky_rects()
	assert_gte(heads.size(), 1, "no sticky head survived the settle")
	assert_almost_eq((heads[0] as Rect2).position.y - body.scroll, LeagueChrome.HEADER, 0.5,
		"the table head did not stick at the clip top")
	body.scroll_to(body.max_scroll())
	heads = stage.board.sticky_rects()
	assert_lte((heads[0] as Rect2).end.y - body.scroll, float(head["table_end"]) - body.scroll + 0.5,
		"the head outlived its table")
	body.free()
	fake.season.close()


func test_the_draw_action_keeps_the_header_and_never_covers_a_tie() -> void:
	var fake := _screen(false)
	fake.state.europe_draw["revealed"] = 9
	var draw := LeagueEuropeDraw.new()
	for touch in [false, true]:
		fake.touch = touch
		var vp := Vector2(1600, 900) if not touch else Vector2(913, 411)
		fake.state.europe_draw["done"] = false
		var items: Array = draw.layout(vp, LeagueEuropeView.draw(fake))
		var action: Dictionary = {}
		var rows: Array = []
		for item in items:
			if str(item["id"]) == "europe:draw:skip":
				action = item
			elif str(item["kind"]) == "draw_row":
				rows.append(item["rect"])
		assert_false(action.is_empty(), "the draw lost SKIP at %s" % vp)
		assert_eq(action["rect"], LeagueExtra.primary_rect(vp, LeagueEuropeDraw.ACTION_W, touch),
			"SKIP is not in the header primary slot at %s" % vp)
		assert_lte((action["rect"] as Rect2).end.y, LeagueChrome.HEADER,
			"SKIP left the header band at %s" % vp)
		assert_gt(rows.size(), 0, "the draw laid out no ties at %s" % vp)
		for row in rows:
			assert_false((action["rect"] as Rect2).intersects(row),
				"SKIP still covers a tie at %s" % vp)
		fake.state.europe_draw["done"] = true
		var settled: Array = draw.layout(vp, LeagueEuropeView.draw(fake))
		var open: Dictionary = {}
		for item in settled:
			if str(item["id"]) == "europe:draw:open":
				open = item
		assert_false(open.is_empty(), "a settled draw lost OPEN at %s" % vp)
		assert_eq(open["rect"], LeagueExtra.primary_rect(vp, LeagueEuropeDraw.ACTION_W, touch),
			"OPEN is not in the header primary slot at %s" % vp)
	fake.season.close()


func test_the_phone_europe_hub_says_more_lies_below() -> void:
	var fake := _screen(false)
	fake.touch = true
	var view: Dictionary = LeagueEuropeView.hub(fake)
	view["touch"] = true
	var vp := Vector2(913, 411)
	var items: Array = LeagueEuropeSheet.new().layout(vp, view)
	var body := LeagueBody.new()
	body.set_sheet(items, vp, true, 0.0)
	body.cue = LeagueView.scroll_cue(LeagueModes.MODE_EUROPE)
	assert_true(body.can_scroll(), "the phone Europe hub fits without scrolling")
	assert_true(body.more_below(), "the phone Europe hub drew no MORE BELOW cue")
	assert_true(LeagueView.scroll_cue(LeagueModes.MODE_WIZARD),
		"the wizard lost its scroll cue")
	assert_false(LeagueView.scroll_cue(LeagueModes.MODE_HUB),
		"the day board claimed a scroll cue")
	body.free()
	fake.season.close()


func test_europe_actions_open_stage_draw_and_tick() -> void:
	var fake := _screen(false)
	LeagueEuropeActions.open(fake)
	assert_eq(fake.mode, LeagueModes.MODE_EUROPE, "EUROPE did not open the hub")
	assert_eq(str(fake.state.europe["comp"]), "UCL", "the hub did not pick the first competition")
	assert_true(LeagueEuropeActions.press(fake, "europe:comp:UEL"), "a card press was ignored")
	assert_eq(fake.mode, LeagueModes.MODE_EUROPE_STAGE, "a card did not open its stage")
	assert_eq(str(fake.state.europe["comp"]), "UEL", "the stage kept the wrong competition")
	assert_eq(str(fake.state.europe["tab"]), "qualifying", "qualifying did not open for UEL")
	assert_true(LeagueEuropeActions.press(fake, "europe:tab:bracket"), "a tab press was ignored")
	assert_eq(str(fake.state.europe["tab"]), "bracket", "BRACKET did not stick")
	assert_true(LeagueEuropeActions.press(fake, "europe:round:Q1"), "a round press was ignored")
	assert_eq(str(fake.state.europe["round"]), "Q1", "the phone round did not stick")
	assert_true(LeagueEuropeActions.press(fake, "europe:draw:UEL:Q1"), "DRAW did not open")
	assert_eq(fake.mode, LeagueModes.MODE_EUROPE_DRAW, "DRAW did not open the ceremony")
	assert_eq(str(fake.state.europe_draw["competition"]), "UEL", "the draw kept the wrong competition")
	assert_eq(int(fake.state.europe_draw["revealed"]), 0, "an unseen draw starts revealed")
	assert_false(bool(fake.state.europe_draw["done"]), "an unseen draw starts settled")
	assert_true(LeagueEuropeActions.tick(fake, LeagueEuropeActions.STEP), "the first tick did nothing")
	assert_eq(int(fake.state.europe_draw["revealed"]), 1, "the ceremony did not reveal a pair")
	assert_true(LeagueEuropeActions.press(fake, "europe:draw:skip"), "SKIP was ignored")
	assert_true(bool(fake.state.europe_draw["done"]), "SKIP did not settle the draw")
	assert_true(LeagueEuropeDraws.seen(fake.season.save, "UEL", "Q1"), "SKIP did not mark the draw")
	assert_false(LeagueEuropeActions.tick(fake, 1.0), "a settled draw still ticks")
	assert_true(LeagueEuropeActions.press(fake, "europe:draw:open"), "OPEN was ignored")
	assert_eq(fake.mode, LeagueModes.MODE_EUROPE_STAGE, "OPEN did not return to the stage")
	_run_to(fake.season, "UCL", "POLP")
	var after_po := LeagueEurope.stage_of("UCL")
	LeagueEuropeActions.open_stage(fake, "UCL")
	var want_po := "bracket" if LeagueEurope.KO_ROUNDS.has(after_po) \
		else ("table" if after_po == LeagueUefa.LEAGUE_STAGE else "qualifying")
	assert_eq(str(fake.state.europe["tab"]), want_po, "open_stage misread the post-play-off stage")
	_run_to(fake.season, "UCL", "KOPO")
	LeagueEuropeActions.open_stage(fake, "UCL")
	assert_eq(str(fake.state.europe["tab"]), "bracket", "a knockout stage did not open as a bracket")
	assert_false(LeagueEuropeActions.press(fake, "other"), "an unknown id was claimed")
	fake.mode = LeagueModes.MODE_HUB
	LeaguePanelDoors.nav(fake, "europe")
	assert_eq(fake.mode, LeagueModes.MODE_EUROPE, "the drawer EUROPE pose did not open the hub")
	LeagueEuropeActions.open_draw(fake, "UEL", "Q1")
	assert_true(bool(fake.state.europe_draw["done"]), "a seen draw did not open settled")
	assert_gt(int(fake.state.europe_draw["revealed"]), 0, "a seen draw opened with no pairs")
	fake.season.close()
	var bare := Fake.new()
	LeagueEuropeActions.open(bare)
	assert_eq(bare.mode, LeagueModes.MODE_HUB, "an empty save still opened Europe")


class CalFake extends RefCounted:
	var season = null
	var state := LeagueUiState.new()
	var pages = null
	var touch := false

	func _init() -> void:
		pages = self
		state.month = "2026-07"

	func refresh() -> void:
		pass

	func push_page() -> void:
		pass


func test_calendar_filter_keeps_only_one_competition() -> void:
	var fake := CalFake.new()
	fake.season = _europe("Europe Cal")
	LeagueCalendar.open(fake)
	assert_gt(fake.state.days_cache.size(), 0, "the calendar has no UEFA nights")
	var before := fake.state.days_cache.size()
	LeagueCalendar.set_filter(fake, "UCL")
	assert_eq(str(fake.state.calendar_filter), "UCL", "the UCL chip did not stick")
	assert_lte(fake.state.days_cache.size(), before, "filtering UCL grew the calendar")
	assert_gt(fake.state.days_cache.size(), 0, "UCL nights vanished from the calendar")
	LeagueCalendar.set_filter(fake, "UCL")
	assert_eq(str(fake.state.calendar_filter), "UCL", "toggling the same chip cleared the filter")
	LeagueCalendar.set_filter(fake, "")
	assert_eq(str(fake.state.calendar_filter), "", "ALL did not clear the filter")
	fake.season.close()


class DoorFake extends RefCounted:
	var state := LeagueUiState.new()
	var mode := LeagueModes.MODE_WIZARD
	var season = null
	var panel := PanelStub.new()
	var focus := _Focus.new()
	var delete := _Delete.new()
	var pages = null
	var nav := LeagueNavStack.new()
	var touch := false

	class _Focus extends RefCounted:
		func blur() -> void:
			pass

	class _Delete extends RefCounted:
		pass

	func _init() -> void:
		pages = self
		state.wizard = {"uefa": true, "competitions": ["PL"], "name": "Door",
			"calendar_mode": "generated", "advance_mode": "fixture_days"}
		state.month = "2026-07"

	func refresh() -> void:
		pass

	func push_page() -> void:
		pass

	func close() -> void:
		pass

	func show_report(_fixture_id: String) -> void:
		pass

	func delete_confirm_open() -> bool:
		return false


func _grid_stage_view(touch: bool) -> Dictionary:
	var rounds: Array = []
	for rid in ["Q1", "Q2", "Q3", "Q4"]:
		rounds.append({"id": rid, "title": rid, "date": "2026-09-01", "ties": [
			{"home": "A%s" % rid, "away": "B%s" % rid,
				"home_name": "Alpha %s" % rid, "away_name": "Beta %s" % rid,
				"agg": "1–0", "played": false, "watched": 0, "legs": []},
			{"home": "C%s" % rid, "away": "D%s" % rid,
				"home_name": "Gamma %s" % rid, "away_name": "Delta %s" % rid,
				"agg": "0–0", "played": false, "watched": 0, "legs": []}]})
	var entrants: Array = []
	for i in range(5):
		entrants.append({"club": "ENG-C%d" % i, "name": "Club %d" % i,
			"association": "ENG", "band": 1, "source": "League", "kind": "cup",
			"round": "LP" if i < 3 else "KOPO"})
	return {"touch": touch, "comp": "UCL", "short": "UCL", "stage": "Qualifying",
		"comps": [{"id": "UCL", "short": "UCL"}],
		"tabs": [{"id": "qualifying", "label": "QUALIFYING"},
			{"id": "bracket", "label": "BRACKET"},
			{"id": "entrants", "label": "ENTRANTS"}],
		"tab": "qualifying", "qualifying": rounds, "bracket": [],
		"entrants": entrants, "entrants_caption": "ALL ENTRANTS",
		"entrants_notes": ["ENTRANT NOTE"], "rankings": [], "draw_round": "",
		"interests": []}


func test_the_stage_rounds_entrants_and_tables_follow_the_grid() -> void:
	var viewports := [Vector2(1600, 900), Vector2(1649, 900), Vector2(1280, 720),
		Vector2(1024, 600), Vector2(913, 411), Vector2(411, 914)]
	var expected := [3, 3, 2, 2, 1, 1]
	var seen: Array = []
	for density in [1.0, 2.0]:
		TestPanelGrid.sync(density)
		var row: Array = []
		for vi in range(viewports.size()):
			var vp: Vector2 = viewports[vi]
			var touch := vp.x < 1000.0
			var layout := _grid_stage_view(touch)
			var items: Array = LeagueEuropeStage.new().layout(vp, layout)
			var grid := TestPanelGrid.layout(vp)
			var cols := int(grid["cols"])
			var cell_w := float(grid["cell_w"])
			assert_eq(cols, int(expected[vi]), "stage columns drifted at %s" % vp)
			var cols_seen: Array = []
			var ties_seen: Array = []
			var comp_rect := Rect2()
			var tab_rect := Rect2()
			for raw in items:
				var item: Dictionary = raw
				var kind := str(item.get("kind", ""))
				if kind == "eu_col":
					cols_seen.append(item["rect"])
				elif kind == "eu_tie":
					ties_seen.append(item["rect"])
				if str(item.get("id", "")) == "europe:comp:UCL":
					comp_rect = item["rect"]
				if str(item.get("id", "")) == "europe:tab:qualifying":
					tab_rect = item["rect"]
			if touch:
				assert_eq(cols_seen.size(), 1, "the phone showed every round at %s" % vp)
				var col_rect: Rect2 = cols_seen[0]
				assert_almost_eq(col_rect.position.x, 24.0, 0.01,
					"the phone round column left the margin at %s" % vp)
				assert_almost_eq(col_rect.size.x, cell_w, 0.01,
					"the phone round column did not fill cell_w at %s" % vp)
				if vp.x >= 900.0:
					assert_gt(col_rect.size.x, 380.0,
						"the phone round column kept the 380 cap at %s" % vp)
			else:
				assert_eq(cols_seen.size(), 4, "the stage lost a round at %s" % vp)
				for i in range(cols_seen.size()):
					var rect: Rect2 = cols_seen[i]
					assert_almost_eq(rect.position.x,
						TestPanelGrid.cell_x(i % cols, cols, cell_w), 0.01,
						"a round column left its column at %s" % vp)
					assert_almost_eq(rect.size.x, cell_w, 0.01,
						"a round column width drifted at %s" % vp)
					if i % cols > 0:
						assert_almost_eq(rect.position.y,
							(cols_seen[i - 1] as Rect2).position.y, 0.01,
							"a round column row split at %s" % vp)
					elif i > 0:
						assert_gt(rect.position.y,
							(cols_seen[i - cols] as Rect2).position.y,
							"the second round row sits level with the first at %s" % vp)
			assert_eq(ties_seen.size(), 2 if touch else 8,
				"the stage lost a tie at %s" % vp)
			for rect_ref in ties_seen:
				var rect: Rect2 = rect_ref
				assert_almost_eq(rect.size.x, cell_w, 0.01,
					"a tie width drifted at %s" % vp)
				if touch:
					assert_almost_eq(rect.position.x, (cols_seen[0] as Rect2).position.x,
						0.01, "a tie left its round column at %s" % vp)
					assert_gte(rect.size.y, 44.0,
						"a touch tie is under 44 tall at %s" % vp)
				else:
					assert_true(rect.position.x >= 24.0 - 0.01
						and rect.end.x <= vp.x - 24.0 + 0.01,
						"a tie ran past the margins at %s" % vp)
			assert_gte(tab_rect.position.y, comp_rect.end.y + 6.0 - 0.01,
				"the stage tab strip overlaps its competition strip at %s" % vp)
			assert_gte((cols_seen[0] as Rect2).position.y, tab_rect.end.y + 8.0 - 0.01,
				"the stage rounds overlap the tab strip at %s" % vp)
			for raw in items:
				var item: Dictionary = raw
				if str(item.get("kind", "")) != "eu_name":
					continue
				var zrect: Rect2 = item["rect"]
				var host := Rect2()
				for rect_ref in ties_seen:
					var trect: Rect2 = rect_ref
					if trect.position.x <= zrect.position.x + 0.01 \
							and trect.end.x >= zrect.end.x - 0.01 \
							and trect.position.y <= zrect.position.y + 0.01 \
							and trect.end.y >= zrect.end.y - 0.01:
						host = trect
				assert_ne(host, Rect2(), "a stage club door left its tie at %s" % vp)
				assert_lte(zrect.end.x, host.end.x - 72.0 + 0.01,
					"a stage club door passed its name band at %s" % vp)
			var first_tie: Rect2 = ties_seen[0]
			row.append([cols, cell_w, first_tie.position.x])
			layout["tab"] = "entrants"
			var entrant_items: Array = LeagueEuropeStage.new().layout(vp, layout)
			var entrants: Array = []
			for raw in entrant_items:
				var item: Dictionary = raw
				if str(item.get("kind", "")) == "eu_entrant":
					entrants.append(item)
			assert_eq(entrants.size(), 5, "the entrants tab lost a club at %s" % vp)
			var row_h: float = _tap_h(LeagueEuropeStage.row_height(false), touch)
			for i in range(entrants.size()):
				var rect: Rect2 = (entrants[i] as Dictionary)["rect"]
				assert_almost_eq(rect.size.x, cell_w, 0.01,
					"an entrant row width drifted at %s" % vp)
				assert_almost_eq(rect.size.y, row_h, 0.01,
					"an entrant row height drifted at %s" % vp)
			var col := 0
			for raw in entrant_items:
				var item: Dictionary = raw
				var kind := str(item.get("kind", ""))
				if kind != "eu_entrant":
					if kind == "eu_group" or kind == "eu_caption" or kind == "note":
						col = 0
						var band: Rect2 = item["rect"]
						assert_almost_eq(band.position.x, 24.0, 0.01,
							"an entrant band left the margin at %s" % vp)
						assert_almost_eq(band.size.x, vp.x - 48.0, 0.01,
							"an entrant band lost its width at %s" % vp)
					continue
				var rect: Rect2 = item["rect"]
				assert_almost_eq(rect.position.x,
					TestPanelGrid.cell_x(col, cols, cell_w), 0.01,
					"an entrant row left its column at %s" % vp)
				col += 1
				if col >= cols:
					col = 0
			layout["tab"] = "rankings"
			layout["rankings"] = [{"rank": 1, "association": "ENG", "five_year": 100.0,
				"this_season": 20.0, "places_now": 4, "places_next": 3}]
			var rank_items: Array = LeagueEuropeStage.new().layout(vp, layout)
			var ranks := 0
			for raw in rank_items:
				var item: Dictionary = raw
				if str(item.get("kind", "")) != "eu_rank":
					continue
				var rect: Rect2 = item["rect"]
				assert_almost_eq(rect.position.x, 24.0, 0.01,
					"a coefficient row left the margin at %s" % vp)
				assert_almost_eq(rect.size.x, vp.x - 48.0, 0.01,
					"a coefficient row lost its width at %s" % vp)
				ranks += 1
			assert_eq(ranks, 1, "the rankings tab lost its row at %s" % vp)
			layout["tab"] = "table"
			layout["table"] = [{"club_id": "ENG-ARS1", "position": 1}]
			var table_items: Array = LeagueEuropeStage.new().layout(vp, layout)
			var table_want: float = maxf(vp.x - 48.0, LeagueEuropeTable.MIN_ROW_W)
			for raw in table_items:
				var item: Dictionary = raw
				var kind := str(item.get("kind", ""))
				if kind != "eu_head" and kind != "eu_row":
					continue
				var rect: Rect2 = item["rect"]
				assert_almost_eq(rect.position.x, 24.0, 0.01,
					"a league-phase table band left the margin at %s" % vp)
				assert_almost_eq(rect.size.x, table_want, 0.01,
					"a league-phase table band lost its width at %s" % vp)
		seen.append(row)
	TestPanelGrid.sync(1.0)
	assert_eq(seen[0], seen[1], "the stage grid moved with display density")


func test_wizard_uefa_toggle_and_europe_press_route() -> void:
	var fake := DoorFake.new()
	LeagueDoors.press(fake, "wuefa")
	assert_eq(bool(fake.state.wizard["uefa"]), false, "wuefa did not flip the UEFA switch")
	LeagueDoors.press(fake, "wuefa")
	assert_eq(bool(fake.state.wizard["uefa"]), true, "wuefa did not flip UEFA back on")
	fake.season = _europe("Europe Door")
	fake.mode = LeagueModes.MODE_HUB
	LeagueDoors.press(fake, "europe:comp:UCL")
	assert_eq(fake.mode, LeagueModes.MODE_EUROPE_STAGE, "doors did not route a Europe card")
	LeagueDoors.press(fake, "cal:UEL")
	assert_eq(str(fake.state.calendar_filter), "UEL", "cal: did not set the calendar filter")
	fake.season.close()



func test_every_europe_mode_builds_through_the_mode_table() -> void:
	var fake := _screen(false, "Europe Builders")
	for mode in [LeagueModes.MODE_EUROPE, LeagueModes.MODE_EUROPE_STAGE,
			LeagueModes.MODE_EUROPE_DRAW]:
		fake.mode = mode
		var view: Dictionary = LeagueView.build(fake)
		assert_false(view.is_empty(), "%s built no view" % mode)
		assert_eq(str(view.get("screen", "")), mode, "%s view named another mode" % mode)
	fake.season.close()
