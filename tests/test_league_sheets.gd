extends GdToolsTest


func before_all() -> void:
	PLDatabase.cache_dir = TestScratch.dir("cache_league_sheets")
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func after_all() -> void:
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _fixture(i: int, watched: int = 0, suggested: int = 0) -> Dictionary:
	return {
		"id": "gw01-A%d-B%d" % [i, i], "matchday": 1, "kickoff": "2026-08-15",
		"kickoff_time": "15:00", "home_club_id": "A%d" % i, "away_club_id": "B%d" % i,
		"home_abbr": "HOM", "away_abbr": "AWY", "home_name": "Home %d" % i,
		"away_name": "Away %d" % i, "home_goals": 0, "away_goals": 0,
		"status": "pending", "watched": watched, "suggested": suggested,
	}

func _table(rows: int = 20) -> Array:
	var out: Array = []
	for i in range(rows):
		out.append({
			"position": i + 1, "club_id": "C%d" % i, "club_abbr": "C%d" % i,
			"club_name": "Club %d" % i, "played": 0, "won": 0, "drawn": 0, "lost": 0,
			"gf": 0, "ga": 0, "points": 0,
			"home_played": 0, "home_won": 0, "home_drawn": 0, "home_lost": 0,
			"home_gf": 0, "home_ga": 0, "away_played": 0, "away_won": 0,
			"away_drawn": 0, "away_lost": 0, "away_gf": 0, "away_ga": 0,
		})
	return out

func _state(plan: Array, table: Array, complete: bool = false) -> Dictionary:
	return {
		"name": "Sheet Season", "day": "15/AUG/2026", "date": "2026-08-15", "matchday": 1,
		"played": 0, "total": 380, "plan": plan, "table": table, "rules": LeagueRules.defaults(),
		"can_suggest": true, "complete": complete, }

func test_the_hub_lays_out_a_full_plan_wide_and_compact() -> void:
	var sheet := LeagueSheet.new()
	var plan: Array = []
	for i in range(10):
		plan.append(_fixture(i, i % 2, 0))
	for vp in [Vector2(1600, 900), Vector2(913, 411)]:
		var items: Array = sheet.hub_layout(vp, _state(plan, _table()))
		var kinds := {}
		for item in items:
			kinds[str(item["kind"])] = true
			var rect: Rect2 = item["rect"]
			assert_lte(rect.end.y, vp.y + 0.5, "a hub item runs off the bottom at %s" % vp)
			assert_gte(rect.size.y, 16.0, "a hub item is too short at %s" % vp)
		assert_true(kinds.has("row"), "the plan laid out no rows")
		assert_true(kinds.has("chip"), "the plan laid out no AUTO/WATCH chips")
		assert_true(kinds.has("button"), "the hub laid out no doors")


func test_a_played_fixture_loses_its_watch_chip() -> void:
	var sheet := LeagueSheet.new()
	var played := _fixture(1, 1)
	played["status"] = "played"
	played["home_goals"] = 2
	played["away_goals"] = 1
	var pending := _fixture(2, 1, 0)
	var plan := [played, pending]
	for vp in [Vector2(1600, 900), Vector2(913, 411)]:
		var items: Array = sheet.hub_layout(vp, _state(plan, _table()))
		var chips: Array = []
		var rows := 0
		for item in items:
			if str(item["kind"]) == "row":
				rows += 1
			if str(item["kind"]) == "chip" and str(item["id"]).begins_with("toggle:"):
				chips.append(str(item["id"]))
		assert_eq(rows, 2, "a played row left the hub at %s" % vp)
		assert_false(chips.has("toggle:" + str(played["id"])), "a played row offers a watch chip at %s" % vp)
		assert_true(chips.has("toggle:" + str(pending["id"])), "a pending row lost its watch chip at %s" % vp)

	assert_false(LeagueChrome.watch_pending([played]), "a played watch still claims CONTINUE opens it")
	assert_true(LeagueChrome.watch_pending(plan), "an unplayed watch lost its CONTINUE caption")
	assert_false(LeagueChrome.watch_pending([]), "an empty day claims a pending watch")

func test_the_hub_lays_out_an_empty_day_and_no_table() -> void:
	var sheet := LeagueSheet.new()
	var items: Array = sheet.hub_layout(Vector2(1600, 900), _state([], _table()))
	var rows := 0
	var tables := 0
	for item in items:
		if str(item["kind"]) == "row":
			rows += 1
		if str(item["kind"]) == "table_row":
			tables += 1
	assert_eq(rows, 0, "an empty day laid out fixture rows")
	assert_eq(tables, 0, "the hub drew a side table")
	var compact: Array = sheet.hub_layout(Vector2(913, 411), _state([], _table()))
	for item in compact:
		assert_eq(str(item["kind"]) != "table_row", true, "a phone hub tried to draw the table")


func test_the_hub_has_no_side_table() -> void:
	var sheet := LeagueSheet.new()
	for vp in [Vector2(760, 640), Vector2(1280, 720), Vector2(1600, 900)]:
		for item in sheet.hub_layout(vp, _state([], _table())):
			assert_eq(str(item["kind"]) != "table_row", true,
				"the hub drew a side table at %s" % vp)


func test_the_hub_fixture_cells_follow_the_results_grid() -> void:
	var sheet := LeagueSheet.new()
	var plan: Array = []
	for i in range(4):
		plan.append(_fixture(i))
	var wide: Array = sheet.hub_layout(Vector2(1600, 900), _state(plan, _table()))
	var cells: Array = []
	for item in wide:
		if str(item["kind"]) == "row":
			cells.append(item)
	assert_eq(cells.size(), 4, "the wide hub lost a fixture")
	var first: Rect2 = cells[0]["rect"]
	var second: Rect2 = cells[1]["rect"]
	var third: Rect2 = cells[2]["rect"]
	var fourth: Rect2 = cells[3]["rect"]
	assert_eq(first.position.x, LeagueReportCompact.GRID_EDGE,
		"the hub left the results grid margin")
	assert_gt(second.position.x, first.position.x, "the hub did not fill a second column")
	assert_gt(third.position.x, second.position.x, "the hub did not fill a third column")
	assert_eq(second.position.y, first.position.y, "the first two hub cells are not on one line")
	assert_eq(third.position.y, first.position.y, "the third hub cell is not on the first line")
	assert_eq(fourth.position.x, first.position.x, "the hub did not wrap to its left column")
	assert_gt(fourth.position.y, first.position.y, "the second hub line sits on the first")
	assert_almost_eq(first.size.x, second.size.x, 0.01, "the hub columns are not equal")
	assert_almost_eq(second.size.x, third.size.x, 0.01, "the hub columns are not equal")
	assert_lte(third.end.x, 1600.0 - LeagueReportCompact.GRID_EDGE + 0.01,
		"the third hub column runs off the sheet")
	var medium: Array = sheet.hub_layout(Vector2(1280, 720), _state(plan, _table()))
	var medium_cells: Array = []
	for item in medium:
		if str(item["kind"]) == "row":
			medium_cells.append(item["rect"] as Rect2)
	assert_eq(medium_cells.size(), 4, "the medium hub lost a fixture")
	assert_eq(medium_cells[1].position.y, medium_cells[0].position.y,
		"the medium hub lost its two-column first line")
	assert_eq(medium_cells[2].position.x, medium_cells[0].position.x,
		"the medium hub did not wrap to its left column")
	assert_gt(medium_cells[2].position.y, medium_cells[0].position.y,
		"the medium hub kept three columns")
	var narrow: Array = sheet.hub_layout(Vector2(913, 411), _state(plan, _table()))
	var narrow_cells: Array = []
	for item in narrow:
		if str(item["kind"]) == "row":
			narrow_cells.append(item)
	assert_eq(narrow_cells.size(), 4, "the narrow hub lost a fixture")
	for i in range(narrow_cells.size()):
		var rect: Rect2 = narrow_cells[i]["rect"]
		assert_eq(rect.position.x, LeagueReportCompact.GRID_EDGE,
			"a narrow hub cell left the single column")
		if i > 0:
			assert_gt(rect.position.y, (narrow_cells[i - 1]["rect"] as Rect2).position.y,
				"two narrow hub cells share a line")


func test_the_hub_grid_columns_ignore_display_density() -> void:
	var sheet := LeagueSheet.new()
	var plan: Array = []
	for i in range(4):
		plan.append(_fixture(i))
	var vp := Vector2(1600, 900)
	var seen: Array = []
	for density in [1.0, 2.0]:
		ChromeDensity.sync(ChromeDensity.BASE, null, density)
		var cells: Array = []
		for item in sheet.hub_layout(vp, _state(plan, _table())):
			if str(item["kind"]) == "row":
				cells.append(item["rect"] as Rect2)
		assert_eq(cells.size(), 4, "the hub lost a fixture at density %s" % density)
		var grid := ResponsiveGrid.layout(vp)
		var cols := int(grid["cols"])
		var cell_w := float(grid["cell_w"])
		for i in range(cells.size()):
			assert_almost_eq(cells[i].position.x,
				ResponsiveGrid.cell_x(i % cols, cols, cell_w), 0.01,
				"a hub cell left its column at density %s" % density)
			assert_almost_eq(cells[i].size.x, cell_w, 0.01,
				"a hub cell width drifted at density %s" % density)
		seen.append([cells[0].position.x, cells[0].size.x, cells[1].position.x,
			cells[2].position.x])
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)
	assert_eq(seen[0], seen[1], "the hub columns moved with display density")


func _wizard_view(extra: Dictionary = {}) -> Dictionary:
	var floors := LeagueFloors.default_floors()
	var view := {"name": "Save", "competitions": LeagueFloors.floor_set(floors),
		"floors": floors, "floor_open": "", "cups_off": [], "calendar_mode": "generated",
		"uefa": LeagueEurope.available(), "error": ""}
	view.merge(extra, true)
	return view


func _ids_of(items: Array, prefix: String) -> Array:
	var out: Array = []
	for item in items:
		var id := str(item.get("id", ""))
		if id.begins_with(prefix):
			out.append(id)
	return out


func test_the_wizard_lays_out_every_group_and_the_doors() -> void:
	var sheet := LeagueStartSheet.new()
	for mode in ["real", "generated"]:
		var items: Array = sheet.wizard_layout(Vector2(1280, 720),
			_wizard_view({"calendar_mode": mode}))
		var chosen := 0
		for item in items:
			if str(item["kind"]) == "choice" and bool(item["selected"]):
				chosen += 1
		assert_eq(chosen, 2, "one choice per group should be selected")
		var continental := _body_item(items, "wuefa")
		assert_true(bool(continental.get("selected", false)),
			"Europe's continental control is not on by default")
		assert_eq(_ids_of(items, "wfloor:").size(), LeagueTiers.countries().size(),
			"the wizard lost a nation's floor select")
		assert_eq(_ids_of(items, "wcups:").size(), LeagueTiers.countries().size(),
			"a nation lost its cups tick")
		assert_eq(_ids_of(items, "wuefa").size(), 1, "the wizard lost the UEFA control")
		assert_eq(_ids_of(items, "create").size(), 1, "the wizard lost CREATE SEASON")

func test_europe_groups_its_nations_in_authored_order_with_floors_and_ticks() -> void:
	var sheet := LeagueStartSheet.new()
	var items: Array = sheet.wizard_layout(Vector2(1280, 720), _wizard_view())
	var countries: Array = []
	for item in items:
		if str(item.get("kind", "")) == "region_head":
			countries.append(str(item["label"]))
	assert_eq(countries, ["EUROPE", "SOUTH AMERICA", "ASIA-OCEANIA"], "the wizard's region headers changed")
	var nations: Array = []
	for item in items:
		if str(item.get("kind", "")) == "nation":
			nations.append(str(item["label"]))
	assert_eq(nations, ["ENGLAND", "SPAIN", "GERMANY", "ITALY", "NETHERLANDS", "FRANCE",
		"PORTUGAL", "BELGIUM", "SCOTLAND", "TURKEY", "GREECE", "CZECHIA", "NORWAY", "AUSTRIA",
		"POLAND", "SWEDEN", "DENMARK", "SWITZERLAND", "ISRAEL", "BRAZIL", "ARGENTINA", "COLOMBIA", "URUGUAY", "ECUADOR", "CHILE",
		"AUSTRALIA", "JAPAN", "SOUTH KOREA"],
		"the nations are not in the authored order")
	var floors := _ids_of(items, "wfloor:")
	assert_eq(floors, ["wfloor:England", "wfloor:Spain", "wfloor:Germany", "wfloor:Italy",
		"wfloor:Netherlands", "wfloor:France", "wfloor:Portugal", "wfloor:Belgium",
		"wfloor:Scotland", "wfloor:Turkey", "wfloor:Greece", "wfloor:Czechia", "wfloor:Norway",
		"wfloor:Austria", "wfloor:Poland", "wfloor:Sweden", "wfloor:Denmark", "wfloor:Switzerland", "wfloor:Israel", "wfloor:Brazil", "wfloor:Argentina",
		"wfloor:Colombia", "wfloor:Uruguay", "wfloor:Ecuador", "wfloor:Chile", "wfloor:Australia",
		"wfloor:Japan", "wfloor:South Korea"],
		"the floor selects do not follow the authored order")
	var select := _body_item(items, "wfloor:England")
	assert_eq(str(select.get("label", "")), "1 LEAGUE · PREMIER LEAGUE",
		"the closed control does not print what it buys")
	assert_eq((select.get("options", []) as Array).size(), 6,
		"England's option list lost an option")


func test_each_region_header_carries_a_tri_state_select_all_control() -> void:
	var sheet := LeagueStartSheet.new()
	for vp in [Vector2(1280, 720), Vector2(913, 411)]:
		var touch: bool = vp.x < 1000.0
		var items: Array = sheet.wizard_layout(vp, _wizard_view({"touch": touch}))
		var europe := _body_item(items, "wregion:europe")
		var south := _body_item(items, "wregion:south_america")
		assert_false(europe.is_empty(), "Europe's header lost its select all control at %s" % vp)
		assert_false(south.is_empty(), "South America's header lost its control at %s" % vp)
		assert_eq(str(europe["kind"]), "region", "the control is not its own kind")
		assert_false(bool(europe["selected"]), "a partly picked region read as full at %s" % vp)
		assert_true(bool(europe["partial"]), "a partly picked region drew no dash at %s" % vp)
		assert_false(bool(south["selected"]), "an empty region read as full at %s" % vp)
		assert_false(bool(south["partial"]), "an empty region drew a dash at %s" % vp)
		for door in [europe, south]:
			var rect: Rect2 = door["rect"]
			assert_lte(rect.end.x, vp.x - 24.0 + 0.01,
				"%s runs off the sheet at %s" % [str(door["id"]), vp])
			if touch:
				assert_gte(rect.size.y, UiChrome.TAP_H,
					"%s is under a finger at %s" % [str(door["id"]), vp])
		var header := {}
		for item in items:
			if str(item.get("kind", "")) == "region_head" and str(item["label"]) == "EUROPE":
				header = item
		assert_false(header.is_empty(), "Europe's header label left the wizard at %s" % vp)
		assert_lte((header["rect"] as Rect2).end.x, (europe["rect"] as Rect2).position.x,
			"the select all control covers Europe's name at %s" % vp)
		var full := LeagueFloors.default_floors()
		for country in LeagueRegions.countries_in("europe"):
			var chain := LeagueTiers.chain(str(country))
			full[country] = str(chain[chain.size() - 1])
		var filled: Array = sheet.wizard_layout(vp, _wizard_view({
			"touch": touch, "floors": full, "competitions": LeagueFloors.floor_set(full)}))
		var picked := _body_item(filled, "wregion:europe")
		assert_true(bool(picked["selected"]), "a full region lost its tick at %s" % vp)
		assert_false(bool(picked["partial"]), "a full region still drew a dash at %s" % vp)


func test_continental_controls_sit_under_their_region_headers_above_nations() -> void:
	var sheet := LeagueStartSheet.new()
	var vp := Vector2(1280, 720)
	var items: Array = sheet.wizard_layout(vp, _wizard_view({"regions_closed": []}))
	var keys := {"europe": "wuefa", "south_america": "wconmebol", "asia_oceania": "wafc"}
	for region_id in keys:
		var head := _body_item(items, "wfold:" + region_id)
		var cont := _body_item(items, str(keys[region_id]))
		var countries := LeagueRegions.countries_in(region_id)
		var first := _body_item(items, "wfloor:" + str(countries[0]))
		var last := _body_item(items, "wfloor:" + str(countries[countries.size() - 1]))
		assert_false(head.is_empty() or cont.is_empty(), "a region lost its header or continental row")
		var hrect: Rect2 = head["rect"]
		var crect: Rect2 = cont["rect"]
		assert_eq(str(cont["kind"]), "continental", "the continental control left its kind")
		assert_almost_eq(crect.position.x, 24.0, 0.01, "%s left its margin" % region_id)
		assert_almost_eq(crect.size.x, LeagueStartSheet.form_width(vp), 0.01,
			"%s did not fill the form" % region_id)
		assert_almost_eq(crect.position.y, hrect.end.y + 12.0, 0.01,
			"%s is not directly under its region header" % region_id)
		assert_almost_eq((first["rect"] as Rect2).position.y, crect.end.y + 12.0, 0.01,
			"%s nation rows do not clear the continental row" % region_id)
		assert_eq(_ids_of(items, str(keys[region_id])).size(), 1,
			"%s drew more than one continental control" % region_id)
		var cont_index := _index_of_id(items, str(keys[region_id]))
		var first_index := _index_of_id(items, "wfloor:" + str(countries[0]))
		var last_index := _index_of_id(items, "wfloor:" + str(countries[countries.size() - 1]))
		assert_lt(_index_of_id(items, "wfold:" + region_id), cont_index,
			"%s drew its continental row above its header" % region_id)
		assert_lt(cont_index, first_index, "%s drew its continental row below a nation" % region_id)
		for i in range(last_index + 1, items.size()):
			var item: Dictionary = items[i]
			if str(item.get("kind", "")) == "continental" and str(item.get("region", "")) == region_id:
				assert_true(false, "%s drew a continental control at its foot" % region_id)


func test_continental_rows_keep_their_sub_lines_at_scaled_density() -> void:
	var sheet := LeagueStartSheet.new()
	add_child(sheet.wizard_board)
	for density in [1.0, 2.0]:
		ChromeDensity.sync(ChromeDensity.BASE, null, density)
		var items: Array = sheet.wizard_layout(Vector2(1600, 900),
			_wizard_view({"regions_closed": []}))
		var uefa := _body_item(items, "wuefa")
		assert_false(uefa.is_empty(), "Europe lost its continental row at density %s" % density)
		assert_gte((uefa["rect"] as Rect2).size.y, TickButton.caption_height(),
			"the UEFA row cannot fit its caption at density %s" % density)
		var ticks := sheet.wizard_board.controls("continental")
		assert_eq(ticks.size(), 3, "the wizard lost a continental tick at density %s" % density)
		var live := ticks[0] as TickButton
		var live_sub := live.get_node("Reason") as Label
		assert_true(live_sub.visible, "the UEFA adds line was hidden at density %s" % density)
		assert_eq(live_sub.text, "FULL · UCL · UEL · UECL · untick for Fast Sim",
			"the UEFA adds line was wrong at density %s" % density)
		var dark := ticks[2] as TickButton
		assert_true(dark.disabled, "the AFC tick read live at density %s" % density)
		var dark_sub := dark.get_node("Reason") as Label
		assert_true(dark_sub.visible,
			"the disabled AFC reason was hidden at density %s" % density)
		assert_eq(dark_sub.text, "FAST SIM · PICK A FULL NATION FOR FULL",
			"the disabled AFC reason was wrong at density %s" % density)
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)
	sheet.wizard_board.queue_free()


func test_region_blocks_use_the_twelve_twelve_four_twentyfour_rhythm() -> void:
	var sheet := LeagueStartSheet.new()
	var vp := Vector2(1280, 720)
	var items: Array = sheet.wizard_layout(vp, _wizard_view({"regions_closed": []}))
	var toggle_h := LeagueStartSheet.nation_row_h(false)
	assert_eq(toggle_h, LeagueStartSheet.TOGGLE_H, "the desktop nation row pitch moved")
	assert_eq(LeagueWizardNationsMetrics.region_head_h(false), 34.0,
		"the desktop region header height moved")
	var order := ["europe", "south_america", "asia_oceania"]
	for i in range(order.size()):
		var region_id := str(order[i])
		var head := _body_item(items, "wfold:" + region_id)
		assert_eq((head["rect"] as Rect2).size.y, 34.0,
			"%s region header height moved" % region_id)
		var countries := LeagueRegions.countries_in(region_id)
		var first := _body_item(items, "wfloor:" + str(countries[0]))
		var third := _body_item(items, "wfloor:" + str(countries[2]))
		assert_almost_eq((third["rect"] as Rect2).position.y - (first["rect"] as Rect2).position.y,
			toggle_h + 4.0, 0.01, "%s nation rows left the 4-unit pitch" % region_id)
		var next_y := _region_bottom(items, region_id)
		if i < order.size() - 1:
			var next_head := _body_item(items, "wfold:" + str(order[i + 1]))
			next_y = (next_head["rect"] as Rect2).position.y
		else:
			var caption := {}
			for item in sheet.wizard_board.extras:
				if str((item as Dictionary).get("label", "")) == "SEASON START":
					caption = item
			assert_false(caption.is_empty(), "the SEASON START caption went missing")
			next_y = (caption["rect"] as Rect2).position.y
		var bottom := _region_bottom(items, region_id)
		assert_almost_eq(next_y - bottom, 24.0, 0.01,
			"%s did not end with the 24-unit section gap" % region_id)


func _index_of_id(items: Array, id: String) -> int:
	for i in range(items.size()):
		if str((items[i] as Dictionary).get("id", "")) == id:
			return i
	return -1


func _region_bottom(items: Array, region_id: String) -> float:
	var start := _index_of_id(items, "wfold:" + region_id)
	if start < 0:
		return -1.0
	var bottom: float = (items[start] as Dictionary)["rect"].end.y
	for i in range(start + 1, items.size()):
		var item: Dictionary = items[i]
		var kind := str(item.get("kind", ""))
		if kind == "region_head":
			break
		if kind == "country":
			break
		if kind == "custom" or kind == "cue":
			break
		var id := str(item.get("id", ""))
		if id == "create" or id == "back" or id == "wplace":
			break
		if kind in ["choice", "inline", "caption"]:
			break
		bottom = maxf(bottom, (item["rect"] as Rect2).end.y)
	return bottom


func test_a_collapsed_region_shows_only_its_header_then_the_section_gap() -> void:
	var sheet := LeagueStartSheet.new()
	var items: Array = sheet.wizard_layout(Vector2(1280, 720),
		_wizard_view({"regions_closed": ["europe"]}))
	var head := _body_item(items, "wfold:europe")
	var all := _body_item(items, "wregion:europe")
	assert_false(head.is_empty() or all.is_empty(), "a collapsed header lost its controls")
	assert_false(bool(head["expanded"]), "a collapsed header still reads expanded")
	assert_eq(str(head["summary"]), "1/19 FULL · UEFA FULL", "a collapsed summary lost its counts")
	assert_true(_body_item(items, "wuefa").is_empty(),
		"a collapsed region kept its continental row")
	assert_true(_body_item(items, "wfloor:England").is_empty(),
		"a collapsed region kept a floor select")
	assert_true(_body_item(items, "wcups:England").is_empty(),
		"a collapsed region kept a cups tick")
	var next := _body_item(items, "wfold:south_america")
	assert_almost_eq((next["rect"] as Rect2).position.y,
		(head["rect"] as Rect2).end.y + 24.0, 0.01,
		"a collapsed region did not end with the 24-unit section gap")


func test_opening_new_league_collapses_inactive_regions_with_live_summaries() -> void:
	var screen := FakeWizard.new()
	screen.state.open_wizard(true, true)
	assert_eq(screen.state.wizard["regions_closed"], ["south_america", "asia_oceania"],
		"inactive regions did not start collapsed")
	var sheet := LeagueStartSheet.new()
	var items: Array = sheet.wizard_layout(Vector2(1280, 720), screen.state.wizard)
	var europe := _body_item(items, "wfold:europe")
	var south := _body_item(items, "wfold:south_america")
	var asia := _body_item(items, "wfold:asia_oceania")
	assert_true(bool(europe["expanded"]), "the active region started collapsed")
	assert_false(bool(south["expanded"]), "the inactive South America started expanded")
	assert_false(bool(asia["expanded"]), "the inactive Asia-Oceania started expanded")
	assert_eq(str(europe["summary"]), "1/19 FULL · UEFA FULL", "Europe's live summary is wrong")
	assert_eq(str(south["summary"]), "0/6 FULL · CONMEBOL FAST", "South America's summary is wrong")
	assert_eq(str(asia["summary"]), "0/3 FULL · AFC FAST", "Asia-Oceania's summary is wrong")
	assert_false(_body_item(items, "wuefa").is_empty(), "Europe lost its continental row")
	assert_false(_body_item(items, "wfloor:England").is_empty(), "Europe lost its nation rows")
	assert_true(_body_item(items, "wconmebol").is_empty(),
		"a collapsed region drew its continental row")
	assert_true(_body_item(items, "wfloor:Brazil").is_empty(),
		"a collapsed region drew its nation rows")


func test_region_summaries_track_floors_and_the_continental_badge() -> void:
	var screen := FakeWizard.new()
	screen.state.open_wizard(true, true)
	var sheet := LeagueStartSheet.new()
	var vp := Vector2(1280, 720)
	var items: Array = sheet.wizard_layout(vp, screen.state.wizard)
	assert_eq(str(_body_item(items, "wfold:europe")["summary"]), "1/19 FULL · UEFA FULL",
		"Europe's default summary is wrong")
	assert_true(LeagueWizardActions.press(screen, "wuefa"), "the UEFA chip was not claimed")
	items = sheet.wizard_layout(vp, screen.state.wizard)
	assert_eq(str(_body_item(items, "wfold:europe")["summary"]), "1/19 FULL · UEFA FAST",
		"turning UEFA off kept the badge")
	assert_true(LeagueWizardActions.press(screen, "wuefa"), "the UEFA chip did not switch back on")
	assert_true(LeagueWizardActions.press(screen, "wregion:europe"), "Europe's fill was not claimed")
	items = sheet.wizard_layout(vp, screen.state.wizard)
	assert_eq(str(_body_item(items, "wfold:europe")["summary"]), "19/19 FULL · UEFA FULL",
		"Europe's filled summary is wrong")
	assert_true(LeagueWizardActions.press(screen, "wregion:europe"), "Europe's clear was not claimed")
	items = sheet.wizard_layout(vp, screen.state.wizard)
	assert_eq(str(_body_item(items, "wfold:europe")["summary"]),
		"0/19 FULL · UEFA FAST", "Europe's cleared summary is wrong")
	assert_true(LeagueWizardActions.press(screen, "wregion:south_america"),
		"South America's collapsed fill was not claimed")
	items = sheet.wizard_layout(vp, screen.state.wizard)
	assert_eq(str(_body_item(items, "wfold:south_america")["summary"]), "6/6 FULL · CONMEBOL FULL",
		"South America's filled summary is wrong")
	assert_true(LeagueWizardActions.press(screen, "wregion:asia_oceania"),
		"Asia-Oceania's collapsed fill was not claimed")
	items = sheet.wizard_layout(vp, screen.state.wizard)
	assert_eq(str(_body_item(items, "wfold:asia_oceania")["summary"]), "3/3 FULL · AFC FULL",
		"Asia-Oceania's filled summary is wrong")


func test_all_on_a_collapsed_region_updates_it_without_expanding() -> void:
	var screen := FakeWizard.new()
	screen.state.open_wizard(true, true)
	var sheet := LeagueStartSheet.new()
	var vp := Vector2(1280, 720)
	assert_true((screen.state.wizard["regions_closed"] as Array).has("south_america"),
		"South America did not start collapsed")
	assert_true(LeagueWizardActions.press(screen, "wregion:south_america"),
		"South America's ALL was not claimed")
	assert_true((screen.state.wizard["regions_closed"] as Array).has("south_america"),
		"ALL expanded a collapsed region")
	var floors: Dictionary = screen.state.wizard["floors"]
	for country in LeagueRegions.countries_in("south_america"):
		var chain := LeagueTiers.chain(str(country))
		assert_eq(str(floors.get(country, "")), str(chain[chain.size() - 1]),
			"%s did not fill from the collapsed region" % country)
	assert_true(bool(screen.state.wizard.get("conmebol", false)),
		"South America's continental toggle stayed off after the fill")
	var items: Array = sheet.wizard_layout(vp, screen.state.wizard)
	assert_true(_body_item(items, "wconmebol").is_empty(),
		"a collapsed region drew its continental row after ALL")
	assert_eq(str(_body_item(items, "wfold:south_america")["summary"]), "6/6 FULL · CONMEBOL FULL",
		"the collapsed summary did not update after ALL")
	assert_true(LeagueWizardActions.press(screen, "wregion:south_america"),
		"South America's clear was not claimed")
	assert_true((screen.state.wizard["regions_closed"] as Array).has("south_america"),
		"ALL off expanded the collapsed region")
	items = sheet.wizard_layout(vp, screen.state.wizard)
	assert_eq(str(_body_item(items, "wfold:south_america")["summary"]), "0/6 FULL · CONMEBOL FAST",
		"the collapsed summary did not clear")
	assert_eq(str(_body_item(items, "wfold:europe")["summary"]), "1/19 FULL · UEFA FULL",
		"clearing South America touched Europe")


func test_folding_toggles_one_region_and_clears_floor_open() -> void:
	var screen := FakeWizard.new()
	screen.state.open_wizard(true, true)
	var sheet := LeagueStartSheet.new()
	var vp := Vector2(1280, 720)
	assert_true(LeagueWizardActions.press(screen, "wfloor:England"), "the floor list did not open")
	assert_eq(LeagueWizardActions.floor_open(screen), "England", "the floor list lost its nation")
	assert_true(LeagueWizardActions.press(screen, "wfold:europe"), "the header fold was not claimed")
	assert_true((screen.state.wizard["regions_closed"] as Array).has("europe"),
		"the header press did not collapse Europe")
	assert_eq(LeagueWizardActions.floor_open(screen), "",
		"collapsing a region left a floor list open")
	var items: Array = sheet.wizard_layout(vp, screen.state.wizard)
	assert_true(_body_item(items, "wlist:England").is_empty(),
		"a floor list stayed anchored in a collapsed region")
	assert_true(_body_item(items, "wfloor:England").is_empty(),
		"a collapsed region kept its floor selects")
	assert_true(_body_item(items, "wuefa").is_empty(),
		"a collapsed region kept its continental row")
	assert_eq(str(_body_item(items, "wfold:europe")["summary"]), "1/19 FULL · UEFA FULL",
		"a collapsed header lost its live summary")
	assert_true(LeagueWizardActions.press(screen, "wfold:europe"), "the header did not reopen")
	assert_false((screen.state.wizard["regions_closed"] as Array).has("europe"),
		"the header press did not expand Europe")
	items = sheet.wizard_layout(vp, screen.state.wizard)
	assert_false(_body_item(items, "wfloor:England").is_empty(),
		"an expanded region lost its floor selects")
	assert_true(LeagueWizardActions.press(screen, "wfold:asia_oceania"),
		"the collapsed Asia-Oceania header was not claimed")
	assert_false((screen.state.wizard["regions_closed"] as Array).has("asia_oceania"),
		"the header press did not expand Asia-Oceania")
	assert_true((screen.state.wizard["regions_closed"] as Array).has("south_america"),
		"folding Asia-Oceania touched South America")
	items = sheet.wizard_layout(vp, screen.state.wizard)
	var afc := _body_item(items, "wafc")
	assert_false(afc.is_empty(), "an expanded inactive region lost its continental control")
	assert_true(bool(afc.get("disabled", false)),
		"an inactive region's continental control stayed live")
	assert_eq(str(afc.get("reason", "")), "FAST SIM · PICK A FULL NATION FOR FULL",
		"an inactive region's continental control lost its reason")
	assert_false(_body_item(items, "wfloor:Japan").is_empty(),
		"an expanded inactive region lost its nation rows")
	assert_eq(str(_body_item(items, "wfold:asia_oceania")["summary"]), "0/3 FULL · AFC FAST",
		"an expanded inactive region lost its summary")
	LeagueWizardActions.set_floor(screen, "England", LeagueFloors.OFF)
	assert_false((screen.state.wizard["regions_closed"] as Array).has("europe"),
		"turning off Europe's last nation collapsed it")
	LeagueWizardActions.press(screen, "wregion:europe")
	assert_false((screen.state.wizard["regions_closed"] as Array).has("europe"),
		"ALL on Europe collapsed it")
	LeagueWizardActions.press(screen, "wregion:europe")
	assert_false((screen.state.wizard["regions_closed"] as Array).has("europe"),
		"ALL off on Europe collapsed it")


func test_closing_an_open_floor_list_leaves_region_folds_alone() -> void:
	var screen := FakeWizard.new()
	screen.state.open_wizard(true, true)
	LeagueWizardActions.press(screen, "wfloor:England")
	var closed_before: Array = (screen.state.wizard["regions_closed"] as Array).duplicate()
	assert_true(LeagueWizardActions.press(screen, "wlist:close"), "the list close was not claimed")
	assert_eq(LeagueWizardActions.floor_open(screen), "", "the floor list stayed open")
	assert_eq(screen.state.wizard["regions_closed"], closed_before,
		"closing a floor list toggled a region fold")


func test_ungrouped_and_future_regions_follow_the_region_rules() -> void:
	var sheet := LeagueStartSheet.new()
	var vp := Vector2(1280, 720)
	var loose: Array = sheet.wizard_layout(vp, _wizard_view({
		"nations": ["Atlantis"], "regions_closed": ["UNGROUPED"]}))
	var loose_header := {}
	for item in loose:
		if str(item.get("kind", "")) == "country" and str(item.get("label", "")) == "UNGROUPED":
			loose_header = item
	assert_false(loose_header.is_empty(), "the UNGROUPED fallback section vanished")
	assert_false(loose_header.has("summary"), "UNGROUPED drew a collapse summary")
	assert_true(_body_item(loose, "wfold:UNGROUPED").is_empty(), "UNGROUPED gained a fold door")
	assert_true(_body_item(loose, "wregion:UNGROUPED").is_empty(), "UNGROUPED gained an ALL tick")
	assert_false(_body_item(loose, "wfloor:Atlantis").is_empty(),
		"UNGROUPED did not stay expanded")
	var original := LeagueRegions.regions()
	LeagueRegions.install([{"id": "pacific", "label": "Pacific", "order": 9, "cycle": "pacific",
		"countries": ["England"],
		"continental": {"id": "OFC", "label": "OFC CLUBS (2026)", "adds": "ADDS OCL",
			"default_on": true}}])
	var with_cup: Array = sheet.wizard_layout(vp, _wizard_view({
		"nations": ["England"], "floors": {"England": "PL"}, "uefa": true,
		"regions_closed": []}))
	var record := {"id": "pacific", "label": "Pacific", "order": 9, "cycle": "pacific",
		"countries": ["England"]}
	LeagueRegions.install([record])
	var bare: Array = sheet.wizard_layout(vp, _wizard_view({
		"nations": ["England"], "floors": {"England": "PL"}, "regions_closed": []}))
	LeagueRegions.install(original)
	var head := _body_item(with_cup, "wfold:pacific")
	assert_false(head.is_empty(), "a future region drew no header")
	assert_eq(str(head["summary"]), "1/1 FULL · OFC FULL",
		"a future region's summary lost its badge")
	var cont := {}
	for item in with_cup:
		if str(item.get("kind", "")) == "continental" and str(item.get("region", "")) == "pacific":
			cont = item
	assert_false(cont.is_empty(), "a future region lost its continental row")
	assert_eq(str(cont.get("label", "")), "OFC CLUBS (2026)", "a future region lost its label")
	assert_almost_eq((cont["rect"] as Rect2).position.y,
		(head["rect"] as Rect2).end.y + 12.0, 0.01,
		"a future region did not put its continental row under its header")
	assert_almost_eq((_body_item(with_cup, "wfloor:England")["rect"] as Rect2).position.y,
		(cont["rect"] as Rect2).end.y + 12.0, 0.01,
		"a future region did not clear its continental row before nations")
	var bare_head := _body_item(bare, "wfold:pacific")
	assert_false(bare_head.is_empty(), "a future region without a cup drew no header")
	assert_eq(str(bare_head["summary"]), "1/1 FULL",
		"a future region without a cup grew a badge")
	for item in bare:
		assert_ne(str(item.get("kind", "")), "continental",
			"a future region without a cup drew a continental row")
	assert_almost_eq((_body_item(bare, "wfloor:England")["rect"] as Rect2).position.y,
		(bare_head["rect"] as Rect2).end.y + 12.0, 0.01,
		"a region without a continental row did not clear its header by 12")


func test_region_summary_counts_only_playable_nations() -> void:
	var floors := LeagueFloors.default_floors()
	var countries := ["England", "Spain", "Atlantis"]
	floors["Spain"] = "LL"
	var counts := LeagueWizardRegions.active_counts(floors, countries)
	assert_eq(int(counts["active"]), 2, "the active count included an unplayable nation")
	assert_eq(int(counts["playable"]), 2, "the playable count included an unplayable nation")
	assert_eq(LeagueWizardRegions.summary(floors, countries, {
		"id": "UEFA", "default_on": true}, "asia_oceania", true),
		"2/2 FULL · UEFA FAST", "an unavailable continental badge still appended its id")


func test_a_floor_pick_buys_that_league_and_every_league_above_it() -> void:
	var screen := FakeWizard.new()
	screen.state.open_wizard(true)
	LeagueWizardActions.set_floor(screen, "England", "L2")
	assert_eq(LeagueWizardActions.competitions_of(screen), ["PL", "CH", "L1", "L2"],
		"League Two did not bring the tiers above it")
	assert_eq(str((screen.state.wizard["floors"] as Dictionary)["England"]), "L2",
		"the floor did not record the pick")
	LeagueWizardActions.set_floor(screen, "England", "NL")
	assert_eq(LeagueWizardActions.competitions_of(screen),
		["PL", "CH", "L1", "L2", "NL"], "the National League did not complete the pyramid")
	LeagueWizardActions.set_floor(screen, "England", LeagueFloors.OFF)
	assert_eq(LeagueWizardActions.competitions_of(screen), [],
		"NOT IN THIS SAVE kept a league")
	assert_eq(str(screen.state.wizard["floor_open"]), "", "a pick left its list open")


func test_several_floors_merge_into_one_published_order() -> void:
	var screen := FakeWizard.new()
	screen.state.open_wizard(true)
	LeagueWizardActions.set_floor(screen, "Germany", "BL2")
	LeagueWizardActions.set_floor(screen, "Italy", "SA")
	assert_eq(LeagueWizardActions.competitions_of(screen), ["PL", "BL", "BL2", "SA"],
		"the three floors did not merge into one cascade")
	LeagueWizardActions.set_floor(screen, "Italy", "SB")
	assert_eq(LeagueWizardActions.competitions_of(screen), ["PL", "BL", "BL2", "SA", "SB"],
		"Serie B did not buy Serie A and itself")
	assert_eq(LeagueWizardActions.cups_on(screen), ["England", "Germany", "Italy"],
		"cups did not follow the active nations")


func test_a_nation_that_is_off_disables_its_cups_and_remembers_the_choice() -> void:
	var screen := FakeWizard.new()
	screen.state.open_wizard(true)
	var sheet := LeagueStartSheet.new()
	var items: Array = sheet.wizard_layout(Vector2(1280, 720), _wizard_view())
	var spain := _body_item(items, "wcups:Spain")
	assert_true(bool(spain.get("disabled", false)), "a nation that is off kept its cups live")
	assert_eq(str(spain.get("reason", "")), "FAST SIM",
		"the disabled tick does not say why")
	LeagueWizardActions.set_floor(screen, "Spain", "LL2")
	LeagueWizardActions.toggle_cups(screen, "Spain")
	assert_eq(screen.state.wizard["cups_off"], ["Spain"], "the cups tick did not turn Spain off")
	LeagueWizardActions.set_floor(screen, "Spain", LeagueFloors.OFF)
	assert_eq(screen.state.wizard["cups_off"], ["Spain"],
		"the wizard forgot the cups choice when the nation left")
	LeagueWizardActions.set_floor(screen, "Spain", "LL")
	assert_false(LeagueWizardActions.cups_on(screen).has("Spain"),
		"re-picking a floor silently turned cups back on")
	assert_true((screen.state.wizard["floors"] as Dictionary).has("Spain"),
		"the remembered nation left the floor map")


func test_a_scaled_display_keeps_two_desktop_columns_and_the_row_pitch() -> void:
	ChromeDensity.sync(ChromeDensity.BASE, null, 2.0)
	var sheet := LeagueStartSheet.new()
	for vp in [Vector2(1280, 720), Vector2(1600, 900), Vector2(1649, 900)]:
		var items: Array = sheet.wizard_layout(vp, _wizard_view())
		assert_eq(_columns(items), 2,
			"a scaled desktop wizard dropped to one nation column at %s" % vp)
		var cell_w: float = (LeagueStartSheet.form_width(vp) - 12.0) * 0.5
		for item in items:
			if str(item.get("kind", "")) not in ["nation", "floor", "tick"]:
				continue
			var rect: Rect2 = item["rect"]
			assert_lte(rect.size.x, cell_w + 0.01,
				"%s outgrew its cell at %s" % [str(item.get("id", "")), vp])
		assert_eq((_body_item(items, "wcups:England")["rect"] as Rect2).size.y,
			LeagueStartSheet.TOGGLE_H, "a scaled desktop row grew to fit its text at %s" % vp)
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)


func test_scaled_text_refreshes_wizard_fonts_and_fits_names() -> void:
	var sheet := LeagueStartSheet.new()
	add_child(sheet.wizard_board)
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)
	sheet.wizard_layout(Vector2(1600, 900), _wizard_view())
	ChromeDensity.sync(ChromeDensity.BASE, null, 2.0)
	sheet.wizard_layout(Vector2(1600, 900), _wizard_view())
	var dense: int = UiTypography.resolve(LeagueWizardNationsMetrics.HEAD_SIZE)
	var nation := sheet.wizard_board.controls("nation")[0] as NationLabel
	assert_true(nation != null, "a nation name is not a NationLabel")
	assert_eq((nation.get_node("Text") as Label).get_theme_font_size("font_size"), dense,
		"a scaled nation name kept its old font size")
	var floor := sheet.wizard_board.controls("floor")[0] as FloorSelect
	assert_eq((floor.get_node("Row/Value") as Label).get_theme_font_size("font_size"), dense,
		"a scaled floor select kept its old font size")
	var tick := sheet.wizard_board.controls("region")[0] as LeagueRegionTick
	assert_eq((tick.get_node("Text") as Label).get_theme_font_size("font_size"), dense,
		"a scaled ALL tick kept its old font size")
	var head := sheet.wizard_board.controls("region_head")[0] as LeagueRegionHead
	assert_eq((head.get_node("Summary") as Label).get_theme_font_size("font_size"), dense,
		"a scaled region summary kept its old font size")
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)
	sheet.wizard_board.queue_free()
	var narrow: Array = LeagueStartSheet.new().wizard_layout(Vector2(170, 600),
		_wizard_view())
	var fitted := _body_item(narrow, "wname:Netherlands")
	assert_false(fitted.is_empty(), "the narrow wizard lost a nation row")
	assert_true(bool(fitted.get("compact", false)),
		"a nation row narrower than the breakpoint did not compact")
	var shown := str(fitted["label"])
	var row: Rect2 = fitted["rect"]
	var text_room := row.size.x - EntityLabel.icon_size(row.size.y).x - NationLabel.FLAG_GAP
	assert_eq(shown, "NED", "a compact nation row lost its code")
	assert_lte(UiChrome.text_width(UiTheme.bold(), shown,
		LeagueWizardNationsMetrics.HEAD_SIZE), text_room + 0.01,
		"a fitted nation name still runs wider than its text room")




func test_each_nation_cups_label_counts_its_seeded_cups() -> void:
	assert_eq(LeagueFloors.cups_label("England"), "3 CUPS", "England's count is wrong")
	assert_eq(LeagueFloors.cups_label("Spain"), "2 CUPS", "Spain's count is wrong")
	assert_eq(LeagueFloors.cups_label("Portugal"), "3 CUPS", "Portugal's count is wrong")
	assert_eq(LeagueFloors.cups_label("Japan"), "2 CUPS", "Japan's count is wrong")
	assert_eq(LeagueFloors.cups_label("Switzerland"), "1 CUP", "a single cup did not read 1 CUP")
	assert_eq(LeagueFloors.cups_label("Atlantis"), "CUPS",
		"a nation with no seeded cups lost the fallback")


func test_nation_cup_lists_name_cups_before_supercups() -> void:
	assert_eq(LeagueFloors.cup_ids("England"), ["FAC", "EFLC", "CS"],
		"England's cups do not list cups before supercups")
	assert_eq(LeagueFloors.cup_names("England"),
		["FA CUP", "CARABAO CUP", "COMMUNITY SHIELD"], "England's cup names are wrong")
	assert_eq(LeagueFloors.cup_names("Spain"), ["COPA DEL REY", "SUPERCOPA"],
		"Spain's cup names are wrong")
	assert_eq(LeagueFloors.cup_names("Portugal"),
		["TACA DE PORTUGAL", "TACA DA LIGA", "SUPERTACA"], "Portugal's cup names are wrong")
	assert_eq(LeagueFloors.cup_names("Switzerland"), ["SWISS CUP"],
		"Switzerland's cup name is wrong")
	assert_eq(LeagueFloors.cup_names("Atlantis"), [], "a cup-less nation gained a cup")


func test_the_wizard_carries_every_nations_cups_label_and_hint() -> void:
	var sheet := LeagueStartSheet.new()
	var view := _wizard_view({"cups_off": ["England"]})
	var items: Array = sheet.wizard_layout(Vector2(1280, 720), view)
	var england := _body_item(items, "wcups:England")
	assert_eq(str(england.get("label", "")), "3 CUPS",
		"switching England's cups off changed its label")
	assert_eq(str(england.get("hint", "")),
		"FA CUP · CARABAO CUP · COMMUNITY SHIELD", "England's cup list hint is wrong")
	var spain := _body_item(items, "wcups:Spain")
	assert_true(bool(spain.get("disabled", false)), "Spain is off but its cups tick is live")
	assert_eq(str(spain.get("label", "")), "2 CUPS", "a disabled row lost its cups count")
	assert_eq(str(spain.get("hint", "")), "COPA DEL REY · SUPERCOPA",
		"a disabled row lost its cup list hint")
	var portugal := _body_item(items, "wcups:Portugal")
	assert_eq(str(portugal.get("label", "")), "3 CUPS", "Portugal's count is wrong")
	assert_eq(str(portugal.get("hint", "")),
		"TACA DE PORTUGAL · TACA DA LIGA · SUPERTACA", "Portugal's cup list hint is wrong")
	var swiss := _body_item(items, "wcups:Switzerland")
	assert_eq(str(swiss.get("label", "")), "1 CUP", "Switzerland's count is wrong")
	assert_eq(str(swiss.get("hint", "")), "SWISS CUP", "Switzerland's cup list hint is wrong")


func test_the_cups_width_fits_the_widest_count_label() -> void:
	var bold: Font = UiTheme.bold()
	var need := LeagueWizardNationsMetrics.cups_need()
	for label in ["1 CUP", "2 CUPS", "3 CUPS", "FAST SIM"]:
		var size := LeagueWizardNationsMetrics.LABEL_SIZE
		if label == "FAST SIM":
			size = LeagueWizardNationsMetrics.REASON_SIZE
		var want := UiChrome.text_width(bold, label, size) + TickButton.BOX \
			+ TickButton.PAD * 2.0
		assert_gte(need, want - 0.01, "cups_need cannot hold %s" % label)
	var sheet := LeagueStartSheet.new()
	for vp in [Vector2(1600, 900), Vector2(1280, 720), Vector2(913, 411), Vector2(360, 780)]:
		var touch: bool = vp.y < 500.0 or vp.x < 500.0
		var items: Array = sheet.wizard_layout(vp, _wizard_view({"touch": touch}))
		for id in ["wcups:England", "wcups:Portugal"]:
			var item := _body_item(items, id)
			var rect: Rect2 = item["rect"]
			var label_w := UiChrome.text_width(bold, str(item["label"]),
				LeagueWizardNationsMetrics.LABEL_SIZE)
			assert_gte(rect.size.x,
				label_w + TickButton.BOX + TickButton.PAD * 2.0 + 8.0 - 0.01,
				"%s's label cannot fit at %s" % [id, vp])



func test_a_dense_nation_row_keeps_its_pitch_and_two_columns() -> void:
	ChromeDensity.sync(ChromeDensity.BASE, null, 2.0)
	var sheet := LeagueStartSheet.new()
	var items: Array = sheet.wizard_layout(Vector2(1600, 900), _wizard_view())
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)
	var spain := _body_item(items, "wcups:Spain")
	assert_false(spain.is_empty(), "the cups tick left the form")
	var rect: Rect2 = spain["rect"]
	assert_eq(rect.size.y, LeagueStartSheet.TOGGLE_H,
		"a dense nation row grew past its pitch")
	assert_eq(_columns(items), 2, "a dense wide wizard dropped a nation column")
	var floors: Array = _nation_items(items)
	for item in floors:
		var cell: Rect2 = item["rect"]
		assert_lte(cell.end.x, 1600.0 - 24.0 + 0.01,
			"a dense nation row ran past the right margin")
	assert_gt(_body_item(items, "wfloor:Spain")["rect"].size.x, 0.0,
		"a dense nation row gave the floor select no room")
	assert_gt(_body_item(items, "wcups:Spain")["rect"].size.x, 0.0,
		"a dense nation row gave the cups tick no room")


func test_uefa_is_europe_s_control_and_dies_with_europe() -> void:
	var screen := FakeWizard.new()
	screen.state.open_wizard(true)
	assert_true(LeagueWizardActions.uefa_live(screen), "a European nation is on but UEFA is dark")
	LeagueWizardActions.set_floor(screen, "England", LeagueFloors.OFF)
	assert_false(LeagueWizardActions.uefa_live(screen), "UEFA stayed live with no nation on")
	assert_false(bool(screen.state.wizard["uefa"]), "UEFA stayed on with no nation to enter")
	LeagueWizardActions.set_floor(screen, "England", "PL")
	screen.state.wizard["uefa"] = true
	LeagueWizardActions.set_floor(screen, "England", LeagueFloors.OFF)
	LeagueWizardActions.toggle_uefa(screen)
	assert_false(bool(screen.state.wizard["uefa"]), "a dark UEFA control still toggled")
	LeagueWizardActions.set_floor(screen, "England", "PL")
	assert_true(LeagueActionsProbe.uefa(screen), "a re-picked nation left UEFA dark")
	LeagueWizardActions.toggle_uefa(screen)
	assert_false(LeagueActionsProbe.uefa(screen), "a live UEFA control did not toggle")
	LeagueWizardActions.toggle_uefa(screen)
	assert_true(LeagueActionsProbe.uefa(screen), "UEFA did not toggle back on")


func test_wide_places_several_nations_side_by_side_and_narrow_stays_one_column() -> void:
	var sheet := LeagueStartSheet.new()
	var wide: Array = sheet.wizard_layout(Vector2(1600, 900), _wizard_view())
	var desk: Array = sheet.wizard_layout(Vector2(1280, 720), _wizard_view())
	var narrow: Array = sheet.wizard_layout(Vector2(913, 411),
		_wizard_view({"touch": true}))
	var wide_rows := _row_ys(wide)
	assert_gte(wide_rows.size(), 1, "the wide wizard holds no nation row")
	var shared := _sharing_a_line(wide)
	assert_gte(shared.size(), 2, "no two wide nations share a line")
	assert_true(shared.has("ENGLAND") and shared.has("SPAIN"),
		"the first wide nations do not share a line")
	assert_eq(_columns(wide), 2, "the wide wizard did not keep two columns")
	assert_eq(_columns(desk), 2, "the desktop wizard did not keep two columns")
	assert_eq(_sharing_a_line(narrow), [], "a narrow wizard put two nations on one line")
	assert_eq(_columns(narrow), 1, "the narrow wizard grew a column")
	for pair in [[wide, 1600.0], [desk, 1280.0], [narrow, 913.0]]:
		var sheet_items: Array = pair[0]
		var edge: float = float(pair[1]) - 24.0 + 0.01
		for item in _nation_items(sheet_items):
			var rect: Rect2 = item["rect"]
			assert_lte(rect.end.x, edge, "%s runs off the sheet" % str(item["id"]))


func test_the_new_league_columns_ignore_display_density() -> void:
	var sheet := LeagueStartSheet.new()
	var cases := [
		[Vector2(1600, 900), 2],
		[Vector2(1649, 900), 2],
		[Vector2(1280, 720), 2],
		[Vector2(1024, 600), 2],
		[Vector2(1000, 600), 2],
		[Vector2(999, 600), 1],
		[Vector2(913, 411), 1],
		[Vector2(411, 914), 1],
	]
	for density in [1.0, 2.0]:
		ChromeDensity.sync(ChromeDensity.BASE, null, density)
		for entry in cases:
			var vp: Vector2 = entry[0]
			var usable := LeagueStartSheet.form_width(vp)
			var cols: int = int(entry[1])
			assert_eq(LeagueWizardNationsMetrics.columns(usable), cols,
				"New League changed columns at %s density %s" % [vp, density])
			assert_eq(_columns(sheet.wizard_layout(vp, _wizard_view())), cols,
				"New League collapsed at %s density %s" % [vp, density])
			assert_almost_eq(LeagueWizardNationsMetrics.row_width(usable, cols),
				ResponsiveGrid.cell_width(usable, cols), 0.01,
				"the cell width drifted at %s density %s" % [vp, density])
		var dense: Array = sheet.wizard_layout(Vector2(1649, 900), _wizard_view())
		assert_eq(_columns(dense), 2,
			"scaled text collapsed the wide nation grid at density %s" % density)
		var spain := _body_item(dense, "wcups:Spain")
		assert_almost_eq((spain["rect"] as Rect2).size.x, LeagueWizardNationsMetrics.CUPS_W, 0.01,
			"the cups tick left its fixed budget at density %s" % density)
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)


func test_the_open_list_is_an_overlay_and_never_moves_a_row() -> void:
	var sheet := LeagueStartSheet.new()
	var closed: Array = sheet.wizard_layout(Vector2(1280, 720), _wizard_view())
	var opened: Array = sheet.wizard_layout(Vector2(1280, 720),
		_wizard_view({"floor_open": "England"}))
	for id in ["wfloor:England", "wcups:England", "wfloor:Spain", "mode:real", "create"]:
		assert_eq(_item_rect(opened, id), _item_rect(closed, id),
			"opening the list moved %s" % id)
	var list := _body_item(opened, "wlist:England")
	assert_false(list.is_empty(), "the open list laid out nothing")
	assert_true(bool(list.get("pinned", false)), "the list is not layered above the body")
	assert_true(bool(list.get("overlay", false)), "the list is not an overlay")
	var panel: Rect2 = list["rect"]
	assert_lte(panel.end.y, 720.0 - LeagueStartSheet.TAIL_LIP + 0.01,
		"the list paints under the pinned door")
	assert_true(_body_item(closed, "wlist:England").is_empty(),
		"a closed sheet still reserves the list")


func test_the_list_flips_up_when_the_fold_below_is_short() -> void:
	var sheet := LeagueStartSheet.new()
	var view := _wizard_view({"touch": true, "floor_open": "Italy"})
	var items: Array = sheet.wizard_layout(Vector2(913, 411), view)
	var list := _body_item(items, "wlist:Italy")
	var anchor := _item_rect(items, "wfloor:Italy")
	assert_false(list.is_empty(), "the last nation's list laid out nothing")
	assert_lte((list["rect"] as Rect2).position.y, anchor.end.y,
		"the list ran past the fold instead of flipping up")


func test_every_nation_off_dims_create_season_with_its_reason() -> void:
	var sheet := LeagueStartSheet.new()
	var view := _wizard_view({"floors": {}, "competitions": []})
	var items: Array = sheet.wizard_layout(Vector2(1280, 720), view)
	var door: Dictionary = _body_item(items, "create")
	assert_true(bool(door.get("disabled", false)), "an empty form kept CREATE SEASON live")
	assert_eq(LeagueStartSheet.empty_reason(items),
		"Pick at least one nation for Full Simulation.", "the empty form states no reason")


func _kind_items(items: Array, kind: String) -> Array:
	var out: Array = []
	for raw in items:
		if str((raw as Dictionary).get("kind", "")) == kind:
			out.append(raw)
	return out


func _cue_item(items: Array) -> Dictionary:
	var cues := _kind_items(items, "cue")
	return cues[0] if not cues.is_empty() else {}


func test_zero_custom_clubs_leave_new_league_unchanged() -> void:
	var sheet := LeagueStartSheet.new()
	var items: Array = sheet.wizard_layout(Vector2(1280, 720), _wizard_view())
	var door: Dictionary = _body_item(items, "create")
	assert_eq(str(door["label"]), "CREATE SEASON", "a fresh wizard renamed its primary door")
	assert_eq(door["rect"], LeagueExtra.primary_rect(Vector2(1280, 720),
		LeagueStartSheet.CREATE_W, false), "the fresh wizard widened its drawer")
	assert_true(_cue_item(items).is_empty(), "a wizard with no custom clubs drew a cue row")
	assert_true(_body_item(items, "wplace").is_empty(), "a wizard with no custom clubs offered placement")
	var field: Rect2 = _item_rect(items, "name")
	var comps := Rect2()
	for item in items:
		if str(item.get("label", "")) == "FULL SIMULATION":
			comps = item["rect"]
	assert_almost_eq(comps.position.y, field.end.y + 28.0, 0.01,
		"the fresh wizard moved FULL SIMULATION")


func test_saved_custom_clubs_relabel_and_raise_the_cue_row() -> void:
	var sheet := LeagueStartSheet.new()
	var desktop := Vector2(1280, 720)
	var view := _wizard_view({"custom_club_count": 3})
	var items: Array = sheet.wizard_layout(desktop, view)
	var door: Dictionary = _body_item(items, "create")
	assert_eq(str(door["label"]), "NEXT: PLACE CLUBS", "saved clubs did not relabel the primary door")
	assert_eq(door["rect"], LeagueExtra.primary_rect(desktop, LeagueStartSheet.PLACE_W, false),
		"the primary door did not widen for NEXT: PLACE CLUBS")
	var cue := _cue_item(items)
	assert_eq(str(cue.get("label", "")),
		"CUSTOM CLUBS · 3 SAVED · Custom clubs can only be placed in Full leagues.",
		"the cue row does not show the saved count")
	var panel: Rect2 = cue["rect"]
	var field := _item_rect(items, "name")
	var comps := Rect2()
	for item in items:
		if str(item.get("label", "")) == "FULL SIMULATION":
			comps = item["rect"]
	assert_gte(panel.position.y, field.end.y, "the cue sits on the name field")
	assert_lte(panel.end.y, comps.position.y, "the cue sits below FULL SIMULATION")
	var place: Dictionary = _body_item(items, "wplace")
	assert_eq(str(place["label"]), "PLACE CLUBS", "the cue action does not say PLACE CLUBS")
	assert_true(panel.encloses(place["rect"]), "the cue action spilled out of its row")
	assert_gte((place["rect"] as Rect2).size.y, 36.0, "the desktop cue action is too short")
	var swapped: Array = sheet.wizard_layout(desktop,
		_wizard_view({"custom_club_count": 3, "placement_count": 2}))
	assert_eq(str(_cue_item(swapped).get("label", "")),
		"CUSTOM CLUBS · 3 SAVED · 2 PLACED · Custom clubs can only be placed in Full leagues.",
		"the cue row lost its placed count")
	assert_eq(str(_body_item(swapped, "wplace")["label"]), "EDIT SWAPS",
		"a placed wizard did not offer EDIT SWAPS")
	for vp in [Vector2(1600, 900), Vector2(1280, 720), Vector2(913, 411)]:
		var placed: Array = sheet.wizard_layout(vp, view)
		var rect: Rect2 = _body_item(placed, "create")["rect"]
		var band := LeagueExtra.header_band(vp, UiTheme.bold(), "NEW LEAGUE",
			"GOD-MODE SEASON SETUP",
			LeagueExtra.primary_right(vp, LeagueStartSheet.create_width(view, vp), false),
			true, false, false)
		assert_lte((band["title_rect"] as Rect2).end.x, rect.position.x - 10.0,
			"the wide title runs under NEXT: PLACE CLUBS at %s" % vp)


func test_compact_new_league_stacks_the_cue_and_says_next() -> void:
	var sheet := LeagueStartSheet.new()
	for vp in [Vector2(400, 820), Vector2(559, 820)]:
		var view := _wizard_view({"custom_club_count": 3, "placement_count": 2,
			"touch": true})
		var items: Array = sheet.wizard_layout(vp, view)
		var door: Dictionary = _body_item(items, "create")
		assert_eq(str(door["label"]), "NEXT", "a compact wizard kept the long placement label at %s" % vp)
		assert_lte((door["rect"] as Rect2).end.x, vp.x - 24.0 + 0.01,
			"the compact primary door runs off the sheet at %s" % vp)
		var cue := _cue_item(items)
		assert_eq(str(cue.get("caption", "")), "CUSTOM CLUBS",
			"the compact cue lost its caption line at %s" % vp)
		assert_eq(str(cue.get("label", "")),
			"3 SAVED · 2 PLACED · Full leagues only.",
			"the compact cue lost its counts at %s" % vp)
		var panel: Rect2 = cue["rect"]
		var place: Dictionary = _body_item(items, "wplace")
		var action: Rect2 = place["rect"]
		assert_eq(str(place["label"]), "EDIT SWAPS", "the compact cue action lost its label")
		assert_true(panel.encloses(action), "the compact cue action spilled out at %s" % vp)
		assert_gte(action.size.y, UiChrome.TAP_H, "the compact cue action is under a finger at %s" % vp)
		assert_lte(action.end.x, vp.x - 24.0 + 0.01, "the compact action runs off at %s" % vp)
		assert_lte(LeagueStartSheet.CUE_TOP + LeagueStartSheet.CUE_CAPTION_H,
			action.position.y - panel.position.y,
			"the compact action shares the caption's line at %s" % vp)
	var boundary := sheet.wizard_layout(Vector2(560, 820),
		_wizard_view({"custom_club_count": 1, "touch": true}))
	assert_eq(str(_body_item(boundary, "create")["label"]), "NEXT: PLACE CLUBS",
		"560 units wide is still compact")


func test_an_empty_custom_wizard_keeps_both_custom_doors_disabled() -> void:
	var sheet := LeagueStartSheet.new()
	var view := _wizard_view({"custom_club_count": 2, "competitions": [], "floors": {}})
	var items: Array = sheet.wizard_layout(Vector2(1280, 720), view)
	var door: Dictionary = _body_item(items, "create")
	assert_eq(str(door["label"]), "NEXT: PLACE CLUBS", "the empty wizard lost its placement label")
	assert_true(bool(door.get("disabled", false)), "the empty wizard kept NEXT live")
	var place: Dictionary = _body_item(items, "wplace")
	assert_true(bool(place.get("disabled", false)), "the empty cue action stayed live")
	assert_false(_cue_item(items).is_empty(), "the cue row vanished on an empty form")
	assert_eq(LeagueStartSheet.empty_reason(items),
		"Pick at least one nation for Full Simulation.",
		"the empty custom wizard lost its reason line")


func _nation_items(items: Array) -> Array:
	var out: Array = []
	for item in items:
		if str(item.get("kind", "")) == "nation":
			out.append(item)
	return out


func _row_ys(items: Array) -> Array:
	var out: Array = []
	for item in _nation_items(items):
		var y: float = (item["rect"] as Rect2).position.y
		if not out.has(y):
			out.append(y)
	return out


func _columns(items: Array) -> int:
	var widest := 0
	for y in _row_ys(items):
		var count := 0
		for item in _nation_items(items):
			if (item["rect"] as Rect2).position.y == y:
				count += 1
		widest = maxi(widest, count)
	return widest


func _sharing_a_line(items: Array) -> Array:
	var out: Array = []
	for y in _row_ys(items):
		var names: Array = []
		for item in _nation_items(items):
			if (item["rect"] as Rect2).position.y == y:
				names.append(str(item["label"]))
		if names.size() > 1:
			out.append_array(names)
	return out


class LeagueActionsProbe extends RefCounted:
	static func uefa(screen) -> bool:
		return bool(screen.state.wizard.get("uefa", false))


func test_the_published_order_wins_over_the_wizard_pick_order() -> void:
	assert_eq(LeagueSeasonBoot.known_competitions(["BL2", "LL", "BL", "PL"]),
		["PL", "LL", "BL", "BL2"],
		"the save kept the wizard's pick order instead of the fixture order")


func test_season_start_buttons_name_their_covered_regions_and_compact_on_phones() -> void:
	var sheet := LeagueStartSheet.new()
	var world := ["PL", "LL", "BL", "SA", "ER", "ED", "BSA", "APD", "KL1", "ELS",
		"ASV", "J1L", "ALM"]
	var desktop_view := _wizard_view({"competitions": world, "season_start": "europe",
		"kickoff_note": SeasonStart.midseason_note("europe", world)})
	for vp in [Vector2(1600, 900), Vector2(1280, 720)]:
		var items: Array = sheet.wizard_layout(vp, desktop_view)
		var left := ""
		var right := ""
		for item in items:
			if str(item.get("id", "")) == "start:europe":
				left = str(item.get("label", ""))
			if str(item.get("id", "")) == "start:south_america":
				right = str(item.get("label", ""))
		assert_eq(left, "JUL 2026 · EUROPE / AUS / JPN", "the wide July label changed")
		assert_eq(right, "JAN 2026 · SOUTH AMERICA / KOR / NORDICS",
			"the wide January label changed")
	for vp in [Vector2(913, 411), Vector2(640, 360)]:
		var phone: Array = sheet.wizard_layout(vp, desktop_view)
		var left := ""
		var right := ""
		for item in phone:
			if str(item.get("id", "")) == "start:europe":
				left = str(item.get("label", ""))
			if str(item.get("id", "")) == "start:south_america":
				right = str(item.get("label", ""))
		assert_eq(left, "JUL 2026 · EU / AUS / JPN", "the compact July label changed")
		assert_eq(right, "JAN 2026 · SA / KOR / NORDICS", "the compact January label changed")
	assert_eq(LeagueStartSheet.start_label(0, true, 90.0),
		"JUL 2026 · EU / AUS / JPN", "a wide label that did not fit did not fall back")
	assert_eq(LeagueStartSheet.start_label(1, true, 2000.0),
		"JAN 2026 · SOUTH AMERICA / KOR / NORDICS", "a fitting wide label fell back")
	var font: Font = UiTheme.bold()
	for vp in [Vector2(1600, 900), Vector2(1280, 720), Vector2(913, 411), Vector2(640, 360)]:
		var items: Array = sheet.wizard_layout(vp, desktop_view)
		for item in items:
			if not str(item.get("id", "")).begins_with("start:"):
				continue
			var rect: Rect2 = item["rect"]
			var width := font.get_string_size(str(item["label"]), HORIZONTAL_ALIGNMENT_LEFT, -1,
				UiTypography.size(LeagueStartSheet.CHOICE_SIZE)).x
			assert_lte(width, rect.size.x - LeagueStartSheet.CHOICE_PAD * 2.0 + 0.01,
				"a Season Start label overflowed its button at %s" % vp)


func test_the_kickoff_note_is_live_and_fitted_between_the_buttons_and_fixtures() -> void:
	var sheet := LeagueStartSheet.new()
	var world := ["PL", "LL", "BL", "SA", "ER", "ED", "BSA", "APD", "KL1", "ELS",
		"ASV", "J1L", "ALM"]
	var july := SeasonStart.midseason_note("europe", world)
	var january := SeasonStart.midseason_note("south_america", world)
	assert_eq(july, "SOUTH AMERICA / KOR / NORDICS LAND MID-SEASON (2026)",
		"the July world note changed")
	assert_eq(january, "EUROPE / AUS / JPN LAND MID-SEASON (2025–26)",
		"the January world note changed")
	var view := _wizard_view({"competitions": world, "season_start": "europe",
		"kickoff_note": july})
	var items: Array = sheet.wizard_layout(Vector2(1280, 720), view)
	var note := {}
	var fixtures := {}
	var start_bottom := 0.0
	for item in items:
		if str(item.get("kind", "")) == "note":
			note = item
		if str(item.get("id", "")) == "start:south_america":
			start_bottom = (item["rect"] as Rect2).end.y
	for item in sheet.wizard_board.extras:
		if str(item.get("label", "")) == "FIXTURES":
			fixtures = item
	assert_false(note.is_empty(), "the live kickoff note row went missing")
	assert_eq(str(note.get("id", "")), "", "the kickoff note acted clickable on hover")
	assert_eq(str(note["label"]), july, "the kickoff note did not show the helper string")
	assert_gte((note["rect"] as Rect2).position.y, start_bottom,
		"the kickoff note did not sit below the Season Start buttons")
	assert_lte((note["rect"] as Rect2).end.y, (fixtures["rect"] as Rect2).position.y,
		"the kickoff note overlapped the FIXTURES caption")
	var no_note := _wizard_view({"competitions": ["PL"], "season_start": "europe",
		"kickoff_note": ""})
	var bare: Array = sheet.wizard_layout(Vector2(1280, 720), no_note)
	var has_note := false
	var bare_fixtures_y := 0.0
	for item in bare:
		if str(item.get("kind", "")) == "note":
			has_note = true
	for item in sheet.wizard_board.extras:
		if str(item.get("label", "")) == "FIXTURES":
			bare_fixtures_y = (item["rect"] as Rect2).position.y
	assert_false(has_note, "an empty kickoff note kept its row")
	assert_almost_eq((fixtures["rect"] as Rect2).position.y - bare_fixtures_y,
		LeagueStartSheet.NOTE_GAP + LeagueStartSheet.NOTE_H, 0.01,
		"the collapsed note did not move FIXTURES up by its height and gap")
	var screen := FakeWizard.new()
	screen.state.open_wizard(true, true)
	var default_items: Array = sheet.wizard_layout(Vector2(1280, 720), screen.state.wizard)
	var default_note := ""
	for item in default_items:
		if str(item.get("kind", "")) == "note":
			default_note = str(item.get("label", ""))
	assert_eq(default_note, "", "a one-nation wizard showed a mid-season note")
	assert_true(LeagueWizardActions.press(screen, "wfloor:Brazil"),
		"the Brazil floor did not open")
	LeagueWizardActions.set_floor(screen, "Brazil", "BSA")
	assert_eq(str(screen.state.wizard.get("kickoff_note", "")),
		"SOUTH AMERICA LANDS MID-SEASON (2026)", "changing a floor did not update the note")
	LeagueWizardActions.set_season_start(screen, "south_america")
	assert_eq(str(screen.state.wizard.get("kickoff_note", "")),
		"EUROPE LANDS MID-SEASON (2025–26)", "changing the start did not update the note")
	var before := PLDatabase.query_count
	for i in range(3):
		sheet.wizard_layout(Vector2(1280, 720), screen.state.wizard)
	assert_eq(PLDatabase.query_count, before, "a wizard refresh queried the database")
	assert_eq(LeagueStartSheet.new().wizard_status({"busy": "create", "busy_step":
		"Catching up mid-season competitions..."}), "Catching up mid-season competitions...",
		"the catch-up progress copy changed")
	assert_eq(LeagueStartSheet.new().wizard_status({"busy": "create", "busy_step":
		"Catching up mid-season competitions...", "error": "Bad pick"}),
		"Bad pick", "the busy step hid a wizard error")


func test_a_summary_only_report_renders_header_only_without_clips_or_story() -> void:
	var fx := _fixture(1)
	fx["status"] = "played"
	fx["summary_only"] = 1
	fx["competition_id"] = "PL"
	var screen := FakeReportScreen.new()
	screen.state["report"] = {"fixture": fx, "events": [],
		"highlights": [{"goal_index": 0, "fixture_id": str(fx["id"])}],
		"summary_caption": "CHAMPIONSHIP · FAST SIM"}
	var view := LeagueReportView._card(screen, screen.state)
	assert_eq((view.get("events", []) as Array).size(), 0, "a summary report grew events")
	assert_eq((view.get("highlights", []) as Array).size(), 0,
		"a summary report kept goal clips")
	assert_true((view.get("match_story", {}) as Dictionary).is_empty(),
		"a summary report grew a story block")
	assert_true(bool(view.get("summary_only", false)), "a summary report lost its summary flag")
	assert_eq(str(view.get("summary_caption", "")), "CHAMPIONSHIP · FAST SIM",
		"a summary report lost its competition caption")
	assert_eq(str(view.get("summary_note", "")), LeagueReportView.SUMMARY_NOTE,
		"a summary report lost its plain-English note")
	var items: Array = LeagueReportSheet.new().layout(Vector2(1280, 720), view)
	var notes: Array = []
	for item in items:
		var kind := str((item as Dictionary).get("kind", ""))
		assert_ne(kind, "event", "a summary report laid out an event row")
		assert_ne(kind, "play", "a summary report laid out a clip button")
		assert_ne(kind, "note", "a summary report laid out a warning row")
		if kind == "summary":
			notes.append(item)
	assert_eq(notes.size(), 1, "a summary report laid out no plain-English note")
	assert_eq(str((notes[0] as Dictionary).get("label", "")), LeagueReportView.SUMMARY_NOTE,
		"a summary report note lost its copy")


class FakeWizard extends RefCounted:
	var state := LeagueUiState.new()
	var focus := LeagueFieldFocus.new()
	func refresh() -> void:
		pass


class FakeReportScreen extends RefCounted:
	var state := {"report": {}, "report_filter": {}, "interests": [],
		"player_interests": [], "roundup": []}
	var touch := false
	var clip_loading := false

func test_the_load_list_lays_out_zero_and_many_saves() -> void:
	var sheet := LeagueLoadSheet.new()
	var empty: Array = sheet.load_layout(Vector2(1280, 720), {"saves": []})
	assert_eq(empty.size(), 1, "an empty load list should only have BACK")
	var saves: Array = []
	for i in range(9):
		saves.append({"slug": "s%d" % i, "name": "Save %d" % i, "status": "in_progress",
			"current_date": "2026-09-0%d" % (i + 1), "matchday": i + 1, "path": "",
			"modified": i})
	var items: Array = sheet.load_layout(Vector2(1280, 720), {"saves": saves})
	var open_doors := 0
	var delete_doors := 0
	var last_row := Rect2()
	var columns := {}
	for item in items:
		if str(item["kind"]) == "save_row":
			open_doors += 1
			last_row = item["rect"]
			columns[last_row.position.x] = true
		if str(item["kind"]) == "delete":
			delete_doors += 1
	assert_eq(open_doors, 9, "the load list dropped a save")
	assert_eq(delete_doors, 9, "every save needs a delete door")
	assert_eq(columns.size(), 2, "nine saves at 1280 did not split across two columns")
	var lines := int(ceil(9.0 / 2.0))
	var row_h := StartSaveRows.row_height(false)
	var base_y: float = LeagueChrome.HEADER + 26.0
	assert_almost_eq(last_row.end.y, base_y + float(lines) * (row_h + StartSaveRows.ROW_GAP)
		- StartSaveRows.ROW_GAP, 0.01, "the ninth save left the grid rhythm")


func test_a_phone_load_row_and_its_delete_door_are_finger_sized() -> void:
	var sheet := LeagueLoadSheet.new()
	var saves: Array = [{"slug": "s0", "name": "Save 0", "status": "in_progress",
		"current_date": "2026-09-01", "matchday": 1, "path": "", "modified": 0}]
	var desk: Array = sheet.load_layout(Vector2(913, 411), {"saves": saves})
	var phone: Array = sheet.load_layout(Vector2(913, 411), {"saves": saves, "touch": true})
	var desk_row: Rect2 = desk[0]["rect"]
	var desk_delete: Rect2 = desk[1]["rect"]
	var phone_row: Rect2 = phone[0]["rect"]
	var phone_delete: Rect2 = phone[1]["rect"]
	assert_eq(desk_row.size.y, StartSaveRows.row_height(false),
		"the desktop row left its content-driven pitch")
	assert_lt(desk_delete.size.y, UiChrome.TAP_H, "the desktop delete door grew to a finger's pitch")
	assert_gte(phone_row.size.y, UiChrome.TAP_H, "the save row is under a finger")
	assert_gte(phone_delete.size.y, UiChrome.TAP_H, "the delete door is under a finger")
	assert_true(phone_row.encloses(phone_delete), "the delete door left its row")
	assert_false(phone_row.intersects(_item_rect(phone, "back")),
		"a save row sits on the BACK door")
	assert_gte(_item_rect(phone, "back").size.y, UiChrome.TAP_H,
		"the load list's BACK is under a finger")


func test_the_load_sheet_spans_the_screen_and_pins_delete_all_with_saves() -> void:
	var sheet := LeagueLoadSheet.new()
	var saves: Array = [{"slug": "s0", "name": "Save 0", "status": "in_progress",
		"current_date": "2026-09-01", "matchday": 1, "path": "", "modified": 0}]
	for vp in [Vector2(1600, 900), Vector2(1280, 720), Vector2(913, 411), Vector2(400, 820)]:
		var touch: bool = vp.x < 1000.0
		var items: Array = sheet.load_layout(vp, {"saves": saves, "touch": touch})
		var grid := ResponsiveGrid.layout(vp)
		var row: Rect2 = _item_rect(items, "open:s0")
		assert_almost_eq(row.position.x, 24.0, 0.01, "a load row left its margin at %s" % vp)
		assert_almost_eq(row.size.x, float(grid["cell_w"]), 0.01,
			"a load row left its grid cell at %s" % vp)
		var button := _body_item(items, "delete:all")
		assert_false(button.is_empty(), "the load sheet lost DELETE ALL SAVES at %s" % vp)
		assert_true(bool(button.get("pinned", false)), "DELETE ALL SAVES scrolls at %s" % vp)
		assert_lte((button["rect"] as Rect2).end.y, LeagueChrome.HEADER,
			"DELETE ALL SAVES left the header at %s" % vp)
		var empty: Array = sheet.load_layout(vp, {"saves": [], "touch": touch})
		assert_true(_body_item(empty, "delete:all").is_empty(),
			"an empty list kept DELETE ALL SAVES at %s" % vp)


func test_the_load_grid_columns_ignore_display_density() -> void:
	var sheet := LeagueLoadSheet.new()
	var saves: Array = []
	for i in range(6):
		saves.append({"slug": "s%d" % i, "name": "Save %d" % i, "status": "in_progress",
			"current_date": "2026-09-0%d" % (i + 1), "matchday": i + 1, "path": "",
			"modified": i})
	var cases := [
		[Vector2(1600, 900), 3],
		[Vector2(1649, 900), 3],
		[Vector2(1280, 720), 2],
		[Vector2(913, 411), 1],
		[Vector2(411, 914), 1],
	]
	for density in [1.0, 2.0]:
		ChromeDensity.sync(ChromeDensity.BASE, null, density)
		for entry in cases:
			var vp: Vector2 = entry[0]
			var items: Array = sheet.load_layout(vp, {"saves": saves,
				"touch": vp.x < 1000.0})
			var xs := {}
			for item in items:
				if str(item["kind"]) == "save_row":
					xs[(item["rect"] as Rect2).position.x] = true
			assert_eq(xs.size(), int(entry[1]),
				"Load League chose %d columns at %s density %s" % [xs.size(), vp, density])
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)


func test_a_phone_hub_lays_every_row_and_door_for_a_finger() -> void:
	var sheet := LeagueSheet.new()
	var plan: Array = []
	for i in range(6):
		plan.append(_fixture(i, i % 2, 0))
	var vp := Vector2(913.0, 411.0)
	var wide: Array = sheet.hub_layout(vp, _state(plan, _table()))
	var state := _state(plan, _table())
	state["touch"] = true
	var narrow: Array = sheet.hub_layout(vp, state)
	assert_eq(_item_rect(wide, "fixture:gw01-A0-B0").size.y, LeagueChrome.plan_row_h(false),
		"the desktop row left its own pitch")
	for item in narrow:
		if str(item["kind"]) == "row" or str(item["kind"]) == "chip":
			assert_gte((item["rect"] as Rect2).size.y, UiChrome.TAP_H,
				"%s is under a finger at %s" % [item["id"], vp])
	var first := _item_rect(narrow, "fixture:gw01-A0-B0")
	var suggest := _item_rect(narrow, "suggest")
	assert_gte(suggest.size.y, UiChrome.TAP_H, "SUGGEST WATCHES is under a finger")
	assert_false(suggest.intersects(first), "the suggest door sits on the first fixture")
	var hint := Rect2()
	for item in narrow:
		if str(item["kind"]) == "hint":
			hint = item["rect"]
	assert_gt(hint.size.y, 0.0, "the phone hub lost its AUTO/WATCH hint")
	assert_false(suggest.intersects(hint), "the suggest door sits on the AUTO/WATCH hint")
	assert_gte(first.position.y, LeagueChrome.HEADER, "the first row rose into the header")
	assert_gte(_item_rect(narrow, "back").size.y, UiChrome.TAP_H, "the hub's BACK is under a finger")
	assert_gte(_item_rect(narrow, "continue").size.y, UiChrome.TAP_H, "CONTINUE is under a finger")
	assert_lte(_item_rect(narrow, "continue").end.x, vp.x, "CONTINUE ran off the sheet")
	assert_false(_item_rect(narrow, "continue").intersects(_item_rect(narrow, "back")),
		"the hub's header doors overlap")


func test_a_filtered_phone_hub_keeps_the_summary_off_suggest_watches() -> void:
	var sheet := LeagueSheet.new()
	var plan: Array = []
	for i in range(4):
		var fx := _fixture(i)
		fx["competition_id"] = "PL" if i < 2 else "LL"
		plan.append(fx)
	var state := _state(plan, _table())
	state["touch"] = true
	state["can_suggest"] = true
	state["filters"] = {"league": "LL", "interest": false}
	var items: Array = sheet.hub_layout(Vector2(913.0, 411.0), state)
	var suggest := _item_rect(items, "suggest")
	var summary := Rect2()
	var hint := Rect2()
	for item in items:
		if str(item["kind"]) != "hint":
			continue
		var label := str(item.get("label", ""))
		if label.begins_with("SHOWING"):
			summary = item["rect"]
		else:
			hint = item["rect"]
	assert_gt(summary.size.y, 0.0, "the filtered phone hub lost its summary line")
	assert_gt(hint.size.y, 0.0, "the filtered phone hub lost its hint line")
	assert_false(summary.intersects(suggest),
		"the filter summary line overlaps SUGGEST WATCHES")
	assert_false(hint.intersects(summary), "the hint overlaps the filter summary line")
	assert_lte(summary.end.y, suggest.position.y,
		"the filter summary line crowds the top of SUGGEST WATCHES")
	var first := INF
	for item in items:
		if str(item["kind"]) == "row":
			first = minf(first, (item["rect"] as Rect2).position.y)
	assert_gte(first, suggest.end.y, "the first fixture row sits on SUGGEST WATCHES")


func test_a_phone_plan_row_keeps_its_toggle_inside_the_row() -> void:
	var plan: Array = [_fixture(1), _fixture(2)]
	var items: Array = LeaguePlanSheet.layout(plan, {}, 24.0, 600.0, 72.0, true)
	var row: Rect2 = items[0]["rect"]
	var chip: Rect2 = items[1]["rect"]
	assert_gte(row.size.y, UiChrome.TAP_H, "the phone row is under a finger")
	assert_gte(chip.size.y, UiChrome.TAP_H, "the AUTO/WATCH door is under a finger")
	assert_true(row.encloses(chip), "the toggle left its row, so a press can sim the wrong game")
	assert_false(row.intersects(items[2]["rect"] as Rect2), "two phone rows share a band")


func test_the_table_columns_fit_a_phone_and_a_desktop_sheet() -> void:
	var cols := LeagueTableView.COMPACT_COLS
	for vp in [Vector2(1600, 900), Vector2(913, 411), Vector2(873, 393)]:
		var row := Rect2(24.0, 80.0, vp.x - 48.0, 18.0)
		var places: Dictionary = LeagueColumns.of(row, cols)
		assert_eq((places["cols"] as Array).size(), 8,
			"compact should paint every overall column at %s" % vp)
		assert_gt(float(places["club_x"]), float(places["pos_x"]), "# and CLUB overlap at %s" % vp)
		var previous := float(places["club_x"]) + float(places["club_w"])
		for col in places["cols"]:
			assert_gt(float(col["right"]) - float(col["w"]), previous - 0.01,
				"%s overlaps the club name at %s" % [col["label"], vp])
			previous = float(col["right"])
		assert_lte(float(places["club_w"]), row.size.x * 0.5,
			"the club column took more than half the row at %s" % vp)
		assert_lte(previous, row.end.x + 0.01, "PTS is drawn outside the row at %s" % vp)
		assert_gte(float(places["club_w"]), 100.0, "the club column is unreadable at %s" % vp)
		var first: Dictionary = (places["cols"] as Array)[0]
		var last: Dictionary = (places["cols"] as Array)[7]
		assert_gte(float(last["right"]) - float(first["right"]) + float(last["w"]), 400.0,
			"the record is still bunched in a corner at %s" % vp)


func test_the_compact_rail_tightens_on_a_portrait_phone() -> void:
	var cols := LeagueTableView.COMPACT_COLS
	var floor_w: float = LeagueColumns.min_row(cols)
	for vp in [Vector2(1280, 780), Vector2(360, 780), Vector2(320, 480)]:
		var row_w := maxf(vp.x - 48.0, floor_w)
		var places: Dictionary = LeagueColumns.of(Rect2(24.0, 80.0, row_w, 18.0), cols)
		var previous := float(places["club_x"]) + float(places["club_w"])
		for col in places["cols"]:
			assert_gt(float(col["right"]) - float(col["w"]), previous - 0.01,
				"%s overlaps the club name at %s" % [col["label"], vp])
			assert_gte(float(col["w"]), LeagueColumns.MIN_NUM_W - 0.01,
				"the %s box is too narrow to read at %s" % [col["label"], vp])
			previous = float(col["right"])
		assert_lte(previous, row_w + 24.0 + 0.01, "PTS is drawn outside the row at %s" % vp)
		assert_gte(float(places["club_w"]), LeagueColumns.MIN_CLUB_W,
			"the club column is unreadable at %s" % vp)
		if vp.x - 48.0 >= floor_w:
			assert_eq(row_w, vp.x - 48.0, "a sheet that fits was widened anyway at %s" % vp)
		else:
			assert_gt(row_w, vp.x - 48.0, "a sheet too narrow for the record did not pan at %s" % vp)


func test_the_number_rail_follows_the_row_width() -> void:
	var cols := LeagueTableView.COMPACT_COLS
	var wide: Dictionary = LeagueColumns.of(Rect2(24.0, 80.0, 1552.0, 20.0), cols)
	var phone: Dictionary = LeagueColumns.of(Rect2(24.0, 80.0, 825.0, 20.0), cols)
	var wide_last: float = float((wide["cols"] as Array)[7]["right"])
	var phone_last: float = float((phone["cols"] as Array)[7]["right"])
	assert_almost_eq(wide_last - phone_last, 727.0, 0.01, "PTS did not track the sheet width")
	var wide_first: float = float((wide["cols"] as Array)[0]["right"])
	var phone_first: float = float((phone["cols"] as Array)[0]["right"])
	assert_gt(wide_first, phone_first, "the whole rail did not move with the sheet")
	assert_lte(float(wide["club_w"]), 1552.0 * 0.5,
		"a wide sheet left the record in the corner")


func test_a_long_club_name_is_shortened_instead_of_overlapping() -> void:
	var font: Font = load("res://fonts/BarlowCondensed-SemiBold.ttf")
	var longest := "Wolverhampton Wanderers"
	assert_gt(font.get_string_size(longest, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x, 60.0,
		"the probe font measured every string as zero width")
	var shown := LeagueColumns.fit_name(longest, font, 12, 60.0)
	assert_ne(shown, longest, "a name wider than its column was drawn whole")
	assert_true(shown.ends_with("…"), "a shortened name needs an ellipsis")
	assert_lte(font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x, 60.0,
		"the shortened name still overflows its column")
	assert_eq(LeagueColumns.fit_name(longest, font, 12, 600.0), longest,
		"a name that fits was shortened anyway")
	assert_eq(LeagueColumns.fit_name(longest, null, 12, 60.0), longest,
		"a missing font must not drop the name")


func test_a_dense_window_shortens_by_the_size_it_paints_not_the_design_size() -> void:
	var font: Font = load("res://fonts/BarlowCondensed-SemiBold.ttf")
	var longest := "Hamburg-Eimsbütteler Ballspiel-Club"
	var room := 187.0
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)
	assert_eq(LeagueColumns.fit_name(longest, font, 12, room), longest,
		"a stock window shortened a name that fits at its painted size")
	ChromeDensity.sync(ChromeDensity.BASE, null, 2.0)
	var dense := LeagueColumns.fit_name(longest, font, 12, room)
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)
	assert_ne(dense, longest, "a retina window drew a name wider than its band")
	assert_true(dense.ends_with("…"), "a shortened name in a dense window needs an ellipsis")
	assert_lte(UiChrome.text_width(font, dense, 12), room,
		"the shortened name still overflows its band at the painted size")


func test_a_venue_caption_is_fitted_to_its_centre_column() -> void:
	var font: Font = load("res://fonts/BarlowCondensed-Medium.ttf")

	var room := 130.0 - 24.0
	assert_gt(font.get_string_size("COVENTRY BUILDING SOCIETY ARENA", HORIZONTAL_ALIGNMENT_LEFT,
		-1, 10).x, room, "the probe font measured every venue as zero width")
	assert_eq(LeagueColumns.fit_caption("OLD TRAFFORD", font, 10, room), "OLD TRAFFORD",
		"a venue that fits its column was altered")
	var shown := LeagueColumns.fit_caption("COVENTRY BUILDING SOCIETY ARENA", font, 10, room)
	assert_true(shown.ends_with("…"), "a venue wider than its column was not shortened")
	assert_lte(font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x, room,
		"the shortened venue still runs out of the centre column")
	assert_eq(LeagueColumns.fit_caption("COVENTRY BUILDING SOCIETY ARENA", font, 10, 196.0),
		"COVENTRY BUILDING SOCIETY ARENA", "a wide column shortened a venue that fits it")
	assert_eq(LeagueColumns.fit_caption("OLD TRAFFORD", font, 10, 0.0), "",
		"a column with no room still painted a venue")
	assert_eq(LeagueColumns.fit_caption("", font, 10, room), "",
		"a club with no ground name painted one anyway")

func test_the_table_and_calendar_lay_out_at_both_sizes() -> void:
	var book := LeagueBook.new()
	for vp in [Vector2(1600, 900), Vector2(913, 411)]:
		var table: Array = book.table_layout(vp, {"table": _table(), "rules": LeagueRules.defaults()})
		var rows := 0
		var bottom := 0.0
		for item in table:
			if str(item["kind"]) == "table_row":
				rows += 1
				var rect: Rect2 = item["rect"]
				bottom = maxf(bottom, rect.end.y)
				assert_gte(rect.size.y, 20.0, "a table row lost its readable height at %s" % vp)
			elif str(item["id"]) == "back":
				assert_true(bool(item.get("pinned", false)), "BACK must stay out of the scroll")
		assert_eq(rows, 20, "the table screen lost rows")
		var floor_y: float = ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp))
		if vp.y < 620.0:
			assert_gt(bottom, floor_y - LeagueChrome.BAR_H,
				"a phone table must overflow so the body scrolls")
		else:
			assert_lte(bottom, floor_y - LeagueChrome.BAR_H,
				"a desktop table should fit in one window")
		var calendar: Array = book.calendar_layout(vp, {
			"month": "2026-10", "day": "2026-10-17",
			"days": {"2026-10-17": {"n": 10, "played": 4}},
			"day_fixtures": [_fixture(1), _fixture(2)],
		})
		var cells := 0
		var matches := 0
		for item in calendar:
			if str(item["kind"]) == "cell":
				cells += 1
			if str(item["kind"]) == "fixture":
				matches += 1
		assert_eq(cells, 31, "October should have 31 cells")
		assert_eq(matches, 2, "the day lost its fixtures")


func test_the_calendar_names_what_its_day_counters_count() -> void:
	var fonts: Dictionary = UiChrome.fonts()
	var view := {"month": "2026-08", "days": {"2026-08-15": {"n": 10, "played": 0}}}
	for vp in [Vector2(1600, 900), Vector2(913, 411), Vector2(640, 360)]:
		for touch in [false, true]:
			view["touch"] = touch
			var legend: Dictionary = LeagueCalendarView.legend_rect(vp, view, fonts)
			assert_false(legend.is_empty(), "the day counters are unlabelled at %s (touch %s)" % [vp, touch])
			var rect: Rect2 = legend["rect"]
			var text := str(legend["text"])
			assert_true(text.contains("PLAYED") and text.contains("TOTAL"),
				"the legend does not name the pair it explains: " + text)
			assert_eq(text, LeagueCalendarView.LEGEND, "a roomy sheet shortened the legend at %s" % vp)
			assert_almost_eq(rect.position.x, 24.0 + UiChrome.text_width(fonts["bold"],
				LeagueMonth.label("2026-08"), LeagueCalendarView.MONTH_SIZE) + 12.0, 0.01,
				"the legend does not sit by the month")
			assert_almost_eq(rect.end.y, LeagueCalendarView.HEADER + 25.0, 0.01,
				"the legend left the month's line")
			assert_lt(rect.end.y, LeagueCalendarView.grid_top(touch), "the legend crowds the day grid")
			assert_lte(rect.end.x, LeagueCalendarView.month_door_rects(vp, touch)[0].position.x - 12.0,
				"the legend runs into the month doors at %s" % vp)
			assert_lte(rect.end.x, vp.x - 24.0, "the legend runs off the sheet at %s" % vp)
			var cut := LeagueCalendarView.body_top({"touch": touch})
			assert_gt(cut, rect.end.y, "the calendar body still starts inside the legend at %s" % vp)
			for door in LeagueCalendarView.month_door_rects(vp, touch):
				assert_lte((door as Rect2).end.y, cut,
					"a month door drops into the scrolling calendar body at %s" % vp)


func test_a_mixed_uefa_month_explains_its_day_marks() -> void:
	var fonts: Dictionary = UiChrome.fonts()
	var view := {"month": "2026-07", "days": {"2026-07-07": {"n": 40, "played": 0,
		"by_league": {"UCL": {"n": 14, "played": 0}, "UECL": {"n": 26, "played": 0}}}}}
	for vp in [Vector2(2560, 1440), Vector2(1600, 900), Vector2(913, 411)]:
		for touch in [false, true]:
			view["touch"] = touch
			var legend: Dictionary = LeagueCalendarView.legend_rect(vp, view, fonts)
			assert_false(legend.is_empty(), "the day marks are unexplained at %s (touch %s)" % [vp, touch])
			var text := str(legend["text"])
			assert_true(text.contains("UCL CHAMPIONS LEAGUE"),
				"the legend forgot the Champions mark: " + text)
			assert_true(text.contains("UECL CONFERENCE LEAGUE"),
				"the legend forgot the Conference mark: " + text)
			var rect: Rect2 = legend["rect"]
			assert_lte(rect.end.x,
				LeagueCalendarView.month_door_rects(vp, touch)[0].position.x - 12.0,
				"the mark legend runs into the month doors at %s (touch %s)" % [vp, touch])


func test_a_month_with_no_counters_carries_no_legend() -> void:
	var fonts: Dictionary = UiChrome.fonts()
	var vp := Vector2(1600, 900)
	assert_true(LeagueCalendarView.legend_rect(vp, {"month": "2026-07", "days": {}}, fonts).is_empty(),
		"an empty month explained a counter it does not draw")
	assert_true(LeagueCalendarView.legend_rect(vp,
		{"month": "2026-07", "days": {"2026-07-04": {"n": 0, "played": 0}}}, fonts).is_empty(),
		"a day with no fixtures raised a legend")
	var narrow: Dictionary = LeagueCalendarView.legend_rect(Vector2(240, 411),
		{"month": "2026-08", "touch": true, "days": {"2026-08-15": {"n": 10, "played": 0}}}, fonts)
	assert_true(narrow.is_empty(), "a sheet too narrow for the legend painted one anyway")


func test_the_sheet_chrome_keeps_back_top_left_and_the_primary_top_right() -> void:
	for vp in [Vector2(1600, 900), Vector2(913, 411)]:
		var book := LeagueBook.new()
		var sheets := {
			"table": book.table_layout(vp, {"table": _table(), "rules": LeagueRules.defaults()}),
			"calendar": book.calendar_layout(vp, {"month": "2026-10", "day": "", "days": {}, "day_fixtures": []}),
			"report": book.report_layout(vp, {"fixture": _fixture(1), "events": [], "day": "x"}),
			"podium": book.podium_layout(vp, {"summary": {}}),
			"system": LeagueSystemSheet.new().layout(vp, {"date": "2026-08-15", "name": "S"}),
			"stats": LeagueStatsSheet.new().layout(vp, {"name": "S", "reports": []}),
			"interest": LeagueInterestSheet.new().layout(vp, {"query": "", "results": [], "clubs": []}),
			"hub": LeagueSheet.new().hub_layout(vp, _state([_fixture(1)], _table())),
		}
		for label in sheets:
			assert_eq(_item_rect(sheets[label], "back"), LeagueExtra.back_rect(),
				"%s: BACK is not in the top-left corner at %s" % [label, vp])
		var cont := _item_rect(sheets["hub"], "continue")
		var kick := _item_rect(sheets["table"], "tbl:mode:full")
		assert_almost_eq(cont.end.x, vp.x - 24.0, 0.5, "CONTINUE is not top-right")
		assert_lte(cont.end.y, LeagueChrome.HEADER, "CONTINUE left the header")
		assert_gt(kick.position.y, LeagueChrome.HEADER, "the reading doors left the bottom bar")
		var floor_y: float = StatusBarLayout.content_bottom(vp, DisplayCaps.safe_bottom(vp),
			UiTheme.medium(), true)
		assert_almost_eq(_item_rect(sheets["table"], "tbl:mode:compact").end.y, floor_y, 0.5,
			"COMPACT left its gap above the bar")
		assert_almost_eq(kick.end.y, floor_y, 0.5, "FULL left its gap above the bar")
		var settings_sheet := SettingsScreen.new()
		add_child(settings_sheet)
		settings_sheet.open(0.7, true, Prefs.DEFAULT_MODE, Prefs.DEFAULT_CURRENCY, false, vp)
		assert_eq(settings_sheet.rect_for("back"), Rect2(24.0, 12.0, 116.0, 44.0),
			"settings BACK is not top-left")
		settings_sheet.queue_free()

func _item_rect(items: Array, id: String) -> Rect2:
	for item in items:
		if str(item["id"]) == id:
			return item["rect"]
	return Rect2()


func test_the_hub_hint_keeps_only_state_messages_and_its_line() -> void:
	for touch in [true, false]:
		var hint := LeagueSheet.body_hint({"touch": touch, "can_suggest": true,
			"plan": [_fixture(1)]})
		assert_false(hint.contains("CLICK") or hint.contains("TAP"),
			"the hub still tells the player to click or tap: %s" % hint)
		assert_false(hint.begins_with(" · ") or hint.contains("TODAY'S FIXTURES"),
			"the body line still carries a caption or the page's own title: %s" % hint)
	assert_eq(LeagueSheet.body_hint({"touch": false, "can_suggest": false,
		"plan": [_fixture(1)]}), "", "a plain hub kept an instruction line")
	assert_eq(LeagueSheet.body_hint({"touch": false, "can_suggest": false, "plan": []}), "",
		"a hub with no fixtures painted a hint")
	assert_eq(LeagueSheet.body_hint({"touch": false, "can_suggest": true, "plan": [_fixture(1, 1)]}),
		"CONTINUE OPENS THE NEXT WATCH", "a pending watch lost its CONTINUE line")
	assert_eq(LeagueSheet.body_hint({"touch": false, "plan": [_fixture(1)],
		"pending": [_fixture(2, 1)]}), "CONTINUE OPENS THE NEXT WATCH",
		"a watch left pending on an earlier day lost its CONTINUE line")
	var sheet := LeagueSheet.new()
	for vp in [Vector2(1600, 900), Vector2(913, 411)]:
		var quiet := _state([_fixture(1), _fixture(2)], _table())
		quiet["can_suggest"] = false
		quiet["touch"] = vp.x < 1000.0
		var watch := quiet.duplicate(true)
		watch["plan"] = [_fixture(1, 1)]
		var hint_rect := Rect2()
		var row_top := INF
		for item in sheet.hub_layout(vp, quiet):
			var rect: Rect2 = item["rect"]
			if str(item["kind"]) == "hint":
				hint_rect = rect
			elif str(item["kind"]) == "row":
				row_top = minf(row_top, rect.position.y)
		assert_gt(hint_rect.size.y, 0.0, "the hub did not reserve its state line at %s" % vp)
		assert_lte(hint_rect.end.y, row_top, "the state line sits on the first row at %s" % vp)
		var watch_top := INF
		var watch_rect := Rect2()
		for item in sheet.hub_layout(vp, watch):
			var rect: Rect2 = item["rect"]
			if str(item["kind"]) == "hint":
				watch_rect = rect
			elif str(item["kind"]) == "row":
				watch_top = minf(watch_top, rect.position.y)
		assert_eq(watch_rect, hint_rect, "switching a game moved the state line at %s" % vp)
		assert_eq(watch_top, row_top, "switching a game moved the list at %s" % vp)


func test_the_hub_drift_notice_scales_its_lines_with_density() -> void:
	var line_h: float = LeagueSheet.drift_line()
	assert_almost_eq(line_h, maxf(LeagueSheet.DRIFT_LINE,
		ChromeRhythm.box_h(UiTheme.bold(), &"label") + 2.0), 0.01,
		"the drift line height does not follow the label box")
	for touch in [true, false]:
		assert_almost_eq(LeagueSheet.drift_height(touch),
			maxf(line_h * 2.0, UiChrome.tap_h(28.0, touch)) + 14.0, 0.01,
			"the drift height does not reserve two scaled lines at touch=%s" % touch)
	for vp in [Vector2(1600, 900), Vector2(913, 411)]:
		var notice := "Old save notice. This save keeps its copy."
		var items: Array = LeagueSheet.new().drift_items(notice, vp, 100.0, vp.x < 1000.0)
		assert_eq(items.size(), 3, "the two-line drift notice did not lay out at %s" % vp)
		var first: Rect2 = (items[0] as Dictionary)["rect"]
		var second: Rect2 = (items[1] as Dictionary)["rect"]
		assert_almost_eq(first.size.y, line_h, 0.01,
			"the first drift line does not use the scaled height at %s" % vp)
		assert_almost_eq(second.position.y, first.position.y + line_h, 0.01,
			"the second drift line does not stack on the scaled height at %s" % vp)
		assert_eq(str((items[2] as Dictionary)["id"]), "drift:dismiss",
			"the drift notice lost its DISMISS chip at %s" % vp)
	var state := _state([_fixture(1)], _table())
	state["drift_notice"] = "Old save notice. This save keeps its copy."
	var hub: Array = LeagueSheet.new().hub_layout(Vector2(1600, 900), state)
	assert_gt(_item_rect(hub, "drift:dismiss").size.x, 0.0,
		"the hub layout dropped the drift notice's DISMISS chip")


func test_the_hub_names_today_and_its_ledger() -> void:
	var state := _state([_fixture(1)], _table())
	state["name"] = "LEAGUE 1"
	state["competitions"] = [{"id": "PL", "short": "PREMIER LEAGUE", "matchday": 7},
		{"id": "LL", "short": "LA LIGA", "matchday": 7},
		{"id": "BL", "short": "BUNDESLIGA", "matchday": 7},
		{"id": "BL2", "short": "2. BUNDESLIGA", "matchday": 7}]
	state["played"] = 120
	state["total"] = 760
	var caption := LeagueSheet.hub_caption(state)
	assert_eq(caption, "15/AUG/2026 · 120 OF 760 PLAYED",
		"the hub caption is not the day and the ledger: %s" % caption)
	assert_false(caption.contains("GW"), "the caption still lists a league's gameweek")
	for short in ["PREMIER LEAGUE", "LA LIGA", "BUNDESLIGA"]:
		assert_false(caption.contains(short), "the caption still lists %s's gameweek" % short)

	state["settling"] = true
	assert_true(LeagueSheet.hub_caption(state).ends_with(" · FINISHING THE WATCHED MATCH"),
		"the settling caption lost its suffix")

	var bold: Font = UiChrome.fonts()["bold"]
	for vp in [Vector2(1600, 900), Vector2(913, 411)]:
		var band := LeagueExtra.header_band(vp, bold, LeagueSheet.HUB_TITLE, caption,
			LeagueExtra.primary_rect(vp).size.x + 12.0, false)
		assert_eq(str(band["title"]), "Today's Fixtures",
			"the hub header does not read Today's Fixtures at %s" % vp)
		assert_false(str(band["title"]).contains("LEAGUE 1"), "the hub title is the save name")
	var caps := LeagueExtra.header_band(Vector2(1600, 900), bold, "TODAY'S FIXTURES", "", 152.0)
	assert_eq(str(caps["title"]), "TODAY'S FIXTURES", "a kicker lost its upper case")


func test_every_plan_group_opens_with_its_league_heading() -> void:
	var sheet := LeagueSheet.new()
	for count in [1, 2]:
		var plan: Array = []
		for i in range(count):
			var fx := _fixture(i + 1)
			fx["competition_id"] = "PL" if i == 0 else "LL"
			fx["matchday"] = 4 + i
			plan.append(fx)
		var heads: Array = []
		for item in sheet.hub_layout(Vector2(1280, 720), _state(plan, _table())):
			if str(item["kind"]) == "league_head":
				heads.append("%s/%d" % [str(item["competition"]), int(item["matchday"])])
		assert_eq(heads, ["PL/4"] if count == 1 else ["PL/4", "LL/5"],
			"a %d-league day is not headed by its league" % count)


func test_a_new_league_opens_on_a_blank_field_naming_my_league_sim() -> void:
	assert_eq(LeagueStartSheet.SAVE_NAME, "My League Sim", "the wizard's default name moved")
	assert_eq(str(LeagueUiState.new().wizard["name"]), "",
		"a fresh screen opens on a name instead of letting the player type one")
	var start := LeagueStartSheet.new()
	var field := {}
	for item in start.wizard_layout(Vector2(1280, 720),
			{"name": "", "calendar_mode": "generated"}):
		if str(item["id"]) == "name":
			field = item
	assert_true(not field.is_empty(), "the wizard laid out no name field")
	assert_eq(str(field["value"]), "", "an empty field paints its placeholder state")
	for vp in [Vector2(1280, 720), Vector2(913, 411)]:
		var rect := Rect2()
		for item in start.wizard_layout(vp,
				{"name": "", "calendar_mode": "generated"}):
			if str(item["id"]) == "name":
				rect = item["rect"]
		assert_gt(rect.size.y, 0.0, "the blank field lost its box at %s" % vp)


func test_an_untouched_name_falls_back_to_my_league_sim() -> void:
	assert_eq(LeagueStartSheet.save_name(""), LeagueStartSheet.SAVE_NAME,
		"a player who types nothing does not get the suggested name")
	assert_eq(LeagueStartSheet.save_name("   "), LeagueStartSheet.SAVE_NAME,
		"a field holding only spaces made a nameless save")
	assert_eq(LeagueStartSheet.save_name("  Winter League  "), "Winter League",
		"the typed name kept padding a table header would print")
	assert_eq(LeagueStartSheet.save_name("Q"), "Q", "a one-letter name was rewritten")


func test_the_load_row_status_reads_as_player_copy() -> void:
	assert_eq(LeagueLoadSheet.status_label("in_progress"), "IN PROGRESS",
		"an unfinished save still prints its stored token")
	assert_eq(LeagueLoadSheet.status_label("complete"), "COMPLETE",
		"a complete save prints its stored token")
	assert_eq(LeagueLoadSheet.status_label(""), "", "an empty status grew words")
	assert_eq(LeagueLoadSheet.status_label("paused_by_user"), "PAUSED BY USER",
		"an unknown token is not read as words")
	for token in ["in_progress", "complete", "paused_by_user"]:
		assert_false(LeagueLoadSheet.status_label(token).contains("_"),
			"a raw token reached the load row: %s" % token)


func test_the_month_stepper_binds_its_label_and_chevrons() -> void:
	for vp in [Vector2(1280, 720), Vector2(1600, 900), Vector2(913, 411), Vector2(360, 780)]:
		var items: Array = LeagueStatsSheet.new().layout(vp, {"name": "S", "reports": [],
			"filters": {"league": "", "month": "2026-09", "team": "", "stat": "goals"}})
		var prev := _item_rect(items, "statsmonth:-1")
		var next := _item_rect(items, "statsmonth:1")
		var read := _item_rect(items, "")
		var goals := _item_rect(items, "statsstat:goals")
		assert_true(read.size.x >= 72.0, "the readout has no width at %s" % vp)
		assert_almost_eq(read.position.x, prev.end.x + LeagueStatsSheet.STEP_GAP, 0.01,
			"the readout does not follow its back arrow at %s" % vp)
		assert_almost_eq(next.position.x, read.end.x + LeagueStatsSheet.STEP_GAP, 0.01,
			"the forward arrow does not hug its readout at %s" % vp)
		assert_almost_eq(prev.position.y, next.position.y, 0.01,
			"the stepper cells do not share a row at %s" % vp)
		assert_almost_eq(prev.size.y, read.size.y, 0.01,
			"the readout left the arrows' height at %s" % vp)
		if goals.position.y == next.position.y:
			assert_gte(goals.position.x - next.end.x, LeagueStatsSheet.STEP_AFTER,
				"the stat chips crowd the stepper at %s" % vp)
		else:
			assert_gte(goals.position.y, next.end.y,
				"the wrapped stat chips sit on the stepper at %s" % vp)
			assert_almost_eq(goals.position.x, 24.0, 0.01,
				"the wrapped stat chips left the sheet's inset at %s" % vp)
		assert_lte(_item_rect(items, "statsstat:assists").end.x, vp.x - 24.0 + 0.01,
			"the stat chips run off the sheet at %s" % vp)
		assert_lte(next.end.x, vp.x - 24.0, "the stepper runs off the sheet at %s" % vp)


func test_the_body_keeps_the_pinned_doors_outside_the_clipped_window() -> void:
	for vp in [Vector2(1600, 900), Vector2(913, 411)]:
		var hub: Array = LeagueSheet.new().hub_layout(vp, _state([_fixture(1)], _table()))
		var table: Array = LeagueBook.new().table_layout(vp, {
			"table": _table(), "rules": LeagueRules.defaults(), "bar_shown": false})
		var cont: Rect2 = _item_rect(hub, "continue")
		var reading: Rect2 = _item_rect(table, "tbl:mode:full")
		var body := _body(vp)
		body.set_sheet(hub, vp, true, 0.0)
		assert_lte(cont.end.y, LeagueChrome.HEADER, "CONTINUE left the header at %s" % vp)
		assert_true(cont.end.y <= body.position.y, "CONTINUE sits inside the body's band at %s" % vp)
		assert_eq(body.content.size(), hub.size() - body.pinned.size(),
			"a pinned door rode the scrolling rows at %s" % vp)
		body.set_sheet(table, vp, true, LeagueChrome.BAR_H)
		var window := Rect2(body.position, body.size)
		assert_eq(window.end.y,
			ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp)) - LeagueChrome.BAR_H,
			"the wrong band is clipped at %s" % vp)
		var sticky := 0
		for item in table:
			if bool(item.get("sticky", false)):
				sticky += 1
		assert_gt(sticky, 8, "the table laid out no sticky head at %s" % vp)
		var doors := 0
		for item in table:
			if bool(item.get("pinned", false)) and not bool(item.get("sticky", false)):
				doors += 1
		assert_eq(body.pinned.size(), doors + sticky,
			"the table did not pin its sticky stack and its %d doors at %s" % [doors, vp])
		assert_gte(reading.position.y, window.end.y, "FULL is inside the scrolling band at %s" % vp)
		var form: Rect2 = _item_rect(table, "tbl:mode:form")
		assert_gte(form.position.y, window.end.y, "FORM is inside the scrolling band at %s" % vp)
		assert_gte(form.position.x, reading.end.x, "the reading doors crowd each other at %s" % vp)
		assert_lte(form.end.x, vp.x - 24.0, "the form door runs off the sheet at %s" % vp)

		body.scroll_to(400.0)
		var door := _body_item(body.pinned, "back")
		var row := _body_item(body.doors(), "back")
		assert_eq(door["rect"], row["rect"], "the scroll carried BACK off its corner at %s" % vp)

		var calendar: Array = LeagueBook.new().calendar_layout(vp, {
			"month": "2026-10", "day": "", "days": {}, "day_fixtures": []})
		body.set_sheet(calendar, vp, true, 0.0)
		assert_false(_body_item(body.pinned, "month:1").is_empty(),
			"the calendar's month chips were not pinned at %s" % vp)
		body.free()


func _body(vp: Vector2) -> LeagueBody:
	var body := LeagueBody.new()
	body.position = Vector2(0.0, LeagueChrome.HEADER)
	body.size = Vector2(vp.x, vp.y - LeagueChrome.HEADER)
	return body

func _body_item(items: Array, id: String) -> Dictionary:
	for item in items:
		if str(item["id"]) == id:
			return item
	return {}


func test_a_frozen_body_answers_no_door() -> void:
	var vp := Vector2(1600, 900)
	var hub: Array = LeagueSheet.new().hub_layout(vp, _state([_fixture(1)], _table()))
	var body := _body(vp)
	body.set_sheet(hub, vp, true, 0.0)
	var at: Vector2 = _item_rect(hub, "continue").get_center() + Vector2(0.0, -6.0)
	assert_eq(body.hit(at), "continue", "an unfrozen body lost its pinned door")
	body.frozen = true
	assert_eq(body.hit(at), "", "a frozen body still answered its doors")
	body.free()


func test_a_scrolling_page_claims_its_rows_only_inside_the_window() -> void:
	var vp := Vector2(1600, 260)
	var body := _body(vp)
	var items: Array = LeagueBook.new().table_layout(vp,
		{"table": _table(), "rules": LeagueRules.defaults()})
	body.set_sheet(items, vp, true, LeagueChrome.BAR_H)
	assert_gt(body.max_scroll(), 0.0, "the page never needed a scroll")
	var row: Rect2 = _item_rect(items, "club:C10")
	assert_gte(row.position.y, LeagueChrome.HEADER, "the probe row starts on screen")
	body.scroll_to(row.position.y + 10.0 - LeagueChrome.HEADER)
	var at := Vector2(row.get_center().x, row.position.y + 10.0 - body.scroll)
	assert_eq(body.hit(at), "club:C10", "a row that scrolled into the window did not answer")
	assert_eq(body.hit(Vector2(at.x, vp.y - 8.0)), "",
		"a row under the bottom bar still answered")
	assert_eq(body.hit(Vector2(vp.x + 40.0, at.y)), "", "a point outside the body answered")
	body.free()


func test_the_shortest_captions_fit_after_the_floor() -> void:
	var bold: Font = UiChrome.fonts()["bold"]
	var sheet := LeagueSheet.new()
	var plan: Array = [_fixture(1, 0, 1)]
	var chip_w := -1.0
	for item in sheet.hub_layout(Vector2(1600, 900), _state(plan, _table())):
		if str(item["id"]).begins_with("toggle:"):
			chip_w = (item["rect"] as Rect2).size.x
	assert_gt(chip_w, 0.0, "the hub laid out no AUTO/WATCH chip")
	for label in ["AUTO", "WATCH"]:
		assert_lte(UiChrome.text_width(bold, label, ChromeDensity.MIN_READ), chip_w - 6.0,
			"the %s caption no longer fits its chip" % label)
	var book := LeagueBook.new()
	var counter := UiChrome.text_width(bold, "10/10", ChromeDensity.MIN_READ)
	for vp in [Vector2(1600, 900), Vector2(913, 411)]:
		var cells := 0
		for item in book.calendar_layout(vp, {
			"month": "2026-10", "day": "", "days": {}, "day_fixtures": [],
		}):
			if str(item["kind"]) != "cell":
				continue
			cells += 1
			var rect: Rect2 = item["rect"]

			assert_gte(rect.size.x, counter + 20.0,
				"the 10/10 counter overruns its cell at %s" % vp)
		assert_eq(cells, 31, "October should still have 31 cells at %s" % vp)

func test_every_phone_sheet_overflows_into_the_scroll_window() -> void:
	var sheet := LeagueSheet.new()
	var load := LeagueLoadSheet.new()
	var book := LeagueBook.new()
	var vp := Vector2(913, 411)
	var window := ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp)) - LeagueChrome.BAR_H
	var plan: Array = []
	for i in range(10):
		plan.append(_fixture(i))
	assert_gt(_bottom(sheet.hub_layout(vp, _state(plan, _table()))), window,
		"ten phone fixtures should scroll instead of being dropped")
	var saves: Array = []
	for i in range(7):
		saves.append({"slug": "s%d" % i, "name": "Save %d" % i, "status": "in_progress",
			"current_date": "2026-09-0%d" % (i + 1), "matchday": i + 1, "path": "", "modified": i})
	assert_gt(_bottom(load.load_layout(vp, {"saves": saves})), window,
		"a full load list should scroll on a phone")
	var events: Array = []
	for i in range(14):
		events.append({"minute": i, "kind": "goal", "player_name": "P%d" % i})
	assert_gt(_bottom(book.report_layout(vp, {"fixture": _fixture(1), "events": events, "day": "x"})),
		window, "a long report should scroll on a phone")
	var hub: Array = sheet.hub_layout(vp, _state(plan, _table()))
	for item in hub:
		if str(item["kind"]) == "button":
			assert_true(bool(item.get("pinned", false)), "a hub door was left to scroll away")

func test_a_goal_with_a_clip_gets_a_thumb_sized_play_door() -> void:
	var book := LeagueBook.new()
	var events := [
		{"minute": 12, "kind": "goal", "player_name": "A. Striker"},
		{"minute": 30, "kind": "yellow", "player_name": "C. Pivot"},
		{"minute": 61, "kind": "goal", "player_name": "B. Winger"},
	]
	var clips := [
		{"fixture_id": "gw01-A1-B1", "goal_index": 0, "minute": 12, "commentary": "GOAL! A. Striker scores."},
	]
	var vp := Vector2(1280, 720)
	var items: Array = book.report_layout(vp, {
		"fixture": _fixture(1), "events": events, "highlights": clips, "day": "2026-08-15",
	})
	var doors := {}
	var rows := {}
	for item in items:
		if str(item["kind"]) == "play":
			doors[str(item["id"])] = item["rect"]
		elif str(item["kind"]) == "event":
			rows[str(item["event"]["player_name"])] = item
	assert_eq(doors.size(), 1, "a goal without a clip was given a play door")
	assert_true(doors.has("goal:0"), "the play door is not on the first goal")
	var rect: Rect2 = doors["goal:0"]
	assert_gte(rect.size.x, 24.0, "the play door is too narrow for a thumb")
	assert_gte(rect.size.y, 24.0, "the play door is too short for a thumb")
	assert_true(rect.position.x + rect.size.x <= vp.x - 20.0, "the play door runs off the sheet")

	var goal_row: Dictionary = rows["A. Striker"]
	var other_row: Dictionary = rows["C. Pivot"]
	assert_gt((goal_row["rect"] as Rect2).size.y, (other_row["rect"] as Rect2).size.y,
		"the goal row is no taller than a plain event")
	assert_false(str(goal_row.get("clip", {}).get("commentary", "")) == "",
		"the goal row did not carry its commentary")
	assert_true((other_row.get("clip", {}) as Dictionary).is_empty(),
		"a card row was given a clip")
	assert_true((goal_row["rect"] as Rect2).encloses(rect), "the play door sits outside its goal row")

func test_a_roundup_offers_no_play_doors() -> void:
	var book := LeagueBook.new()
	var items: Array = book.report_layout(Vector2(1280, 720), {
		"roundup": [{"fixture": _fixture(1), "events": [
			{"minute": 12, "kind": "goal", "player_name": "A. Striker"}], "score": [1, 0], "played": true}],
	})
	for item in items:
		assert_ne(str(item["kind"]), "play", "a roundup row offered a play door")


func test_the_roundup_lays_out_compact_home_score_away_rows() -> void:
	var played := _fixture(1)
	played["status"] = "played"
	played["home_goals"] = 2
	played["away_goals"] = 1
	var played2 := _fixture(2)
	played2["status"] = "played"
	played2["home_name"] = "North End Wanderers Athletic"
	played2["away_name"] = "South"
	var book := LeagueBook.new()
	for vp in [Vector2(1600, 900), Vector2(1280, 720), Vector2(913, 411)]:
		var items: Array = book.report_layout(vp, {"roundup": [
			{"fixture": played, "events": []}, {"fixture": played2, "events": []}]})
		var cards: Array = []
		for item in items:
			if str(item["kind"]) == "result":
				cards.append(item)
		assert_eq(cards.size(), 2, "the roundup lost a card at %s" % vp)
		for card in cards:
			assert_false(card.has("centered_score"), "a RESULTS row kept the old card flag")
			var rect: Rect2 = card["rect"]
			assert_almost_eq(rect.size.y, LeagueReportCompact.row_h(false), 0.01,
				"a RESULTS row is not one compact line at %s" % vp)
			assert_gt(rect.size.x, LeagueReportSheet.MIN_COL,
				"a RESULTS row is narrower than a readable column at %s" % vp)

		var lead := LeaguePlanRows.frame_lead()
		var trail := LeaguePlanRows.chip_trail()
		for card in cards:
			var bands := LeagueReportSheet.compact_bands(card["rect"])
			var row: Rect2 = card["rect"]
			assert_almost_eq(float(bands["home_x"]) - row.position.x,
				LeagueReportSheet.NAME_INSET + lead, 0.01,
				"a RESULTS row moved its home band at %s" % vp)
			assert_almost_eq(row.end.x - float(bands["away_r"]),
				LeagueReportSheet.NAME_INSET + trail, 0.01,
				"a RESULTS row moved its away band at %s" % vp)


func test_a_roundup_row_holds_only_the_names_and_the_score() -> void:
	var bold: Font = UiChrome.fonts()["bold"]
	var rect := Rect2(24.0, 140.0, 900.0, LeagueReportSheet.COMPACT_H)
	var fixture := _fixture(1)
	fixture["status"] = "played"
	fixture["home_goals"] = 3
	fixture["away_goals"] = 0
	var cells := LeagueReportSheet.compact_cells(rect, fixture, bold)
	var lead := LeaguePlanRows.frame_lead()
	var trail := LeaguePlanRows.chip_trail()
	var name_px := LeagueReportCompact.NAME_SIZE
	assert_eq(str(cells["home"]["text"]), "Home 1", "the compact row lost its home name")
	assert_eq(str(cells["away"]["text"]), "Away 1", "the compact row lost its away name")
	assert_eq(str(cells["score"]["text"]), "3  –  0", "the compact row lost its scoreline")
	assert_eq(float(cells["home"]["x"]), rect.position.x + LeagueReportSheet.NAME_INSET + lead,
		"the home name does not start at its own inset")
	assert_eq(float(cells["score"]["x"]), rect.get_center().x,
		"the score is not on the row's midline")
	assert_eq(float(cells["away"]["right"]), rect.end.x - LeagueReportSheet.NAME_INSET - trail,
		"the away name does not end at its own inset")
	var home_w: float = UiChrome.text_width(bold, str(cells["home"]["text"]), name_px)
	assert_lte(float(cells["home"]["x"]) + home_w, float(cells["score"]["x"]) - 6.0,
		"the home name runs into the score")
	var away_w: float = UiChrome.text_width(bold, str(cells["away"]["text"]), name_px)
	assert_gte(float(cells["away"]["right"]) - away_w, float(cells["score"]["x"]) + 6.0,
		"the away name runs into the score")

	var long := _fixture(2)
	long["home_name"] = "North End Wanderers Athletic Association of the Midlands"
	var narrow := Rect2(24.0, 140.0, 460.0, LeagueReportSheet.COMPACT_H)
	var cut := LeagueReportSheet.compact_cells(narrow, long, bold)
	assert_true(str(cut["home"]["text"]).ends_with("…"),
		"a long club name did not shorten into its band")
	assert_lte(UiChrome.text_width(bold, str(cut["home"]["text"]), name_px),
		float(cut["home"]["w"]), "the shortened home name still overruns its band")
	assert_almost_eq(float(cut["away"]["right"]),
		narrow.end.x - LeagueReportSheet.NAME_INSET - trail, 0.01,
		"a long name moved the away band")


func test_a_wide_roundup_splits_into_two_columns_filled_left_to_right() -> void:
	var reports: Array = []
	for i in range(4):
		var fx := _fixture(i + 1)
		fx["status"] = "played"
		reports.append({"fixture": fx, "events": []})
	var wide := LeagueReportSheet.new().layout(Vector2(1600.0, 900.0), {"roundup": reports})
	var cards: Array = _result_cards(wide)
	assert_eq(cards.size(), 4, "the wide roundup lost a result")
	var left: float = cards[0]["rect"].position.x
	var right: float = cards[1]["rect"].position.x
	assert_gt(right, left, "the second result did not take the right column")
	assert_eq(cards[0]["rect"].position.y, cards[1]["rect"].position.y,
		"the first two results are not on one line")
	assert_eq(cards[2]["rect"].position.x, left, "the third result did not return to the left")
	assert_gt(cards[2]["rect"].position.y, cards[0]["rect"].position.y,
		"the second line sits on the first")
	assert_almost_eq(cards[0]["rect"].size.x, cards[1]["rect"].size.x, 0.01,
		"the two columns are not the same width")
	assert_gt(left, LeagueReportSheet.GRID_EDGE - 0.01, "the left column left the sheet margin")
	assert_lte(cards[1]["rect"].end.x, 1600.0 - LeagueReportSheet.GRID_EDGE + 0.01,
		"the right column runs off the sheet")


func test_a_roundup_over_several_days_heads_each_day_and_names_the_span() -> void:
	var reports: Array = []
	for pair in [["a", "2026-08-15"], ["b", "2026-08-16"]]:
		var fx := _fixture(1)
		fx["id"] = "span-" + str(pair[0])
		fx["competition_id"] = "PL"
		fx["kickoff"] = str(pair[1])
		fx["matchday"] = 2
		fx["status"] = "played"
		reports.append({"fixture": fx, "events": []})
	var items: Array = LeagueReportSheet.new().layout(Vector2(1600.0, 900.0),
		{"roundup": reports, "day": "2026-08-15", "day_end": "2026-08-16"})
	var days: Array = []
	for item in items:
		if str(item.get("kind", "")) == "league_head":
			days.append(str(item.get("day", "")))
	assert_eq(days.size(), 2, "a two-day roundup drew %d heads" % days.size())
	assert_eq(days[0], "2026-08-15", "the first head named another day")
	assert_eq(days[1], "2026-08-16", "the second head did not start the next day")
	assert_eq(LeagueReportView.day_caption("2026-08-15", "2026-08-16"), "15–16 AUG 2026",
		"the RESULTS header did not name the span")
	assert_eq(LeagueReportView.day_caption("2026-08-15", "2026-08-15"), "15/AUG/2026",
		"a one-day roundup lost its day caption")
	assert_eq(LeagueReportView.day_caption("2026-08-30", "2026-09-02"),
		"30/AUG/2026 – 2/SEP/2026", "a cross-month span lost its two dates")


func test_a_narrow_roundup_keeps_one_column_of_results() -> void:
	var reports: Array = []
	for i in range(3):
		var fx := _fixture(i + 1)
		fx["status"] = "played"
		reports.append({"fixture": fx, "events": []})
	for vp in [Vector2(913.0, 411.0), Vector2(730.0, 411.0)]:
		var cards: Array = _result_cards(LeagueReportSheet.new().layout(vp, {"roundup": reports}))
		assert_eq(cards.size(), 3, "the narrow roundup lost a result at %s" % vp)
		for i in range(cards.size()):
			assert_eq(cards[i]["rect"].position.x, LeagueReportSheet.GRID_EDGE,
				"a narrow result left the single column at %s" % vp)
			if i > 0:
				assert_gt(cards[i]["rect"].position.y, cards[i - 1]["rect"].position.y,
					"two narrow results share a line at %s" % vp)


func test_a_touch_roundup_row_stands_at_thumb_height() -> void:
	var played := _fixture(1)
	played["status"] = "played"
	var items: Array = LeagueReportSheet.new().layout(Vector2(1600.0, 900.0),
		{"roundup": [{"fixture": played, "events": []}], "touch": true})
	var cards: Array = _result_cards(items)
	assert_eq(cards.size(), 1, "the touch roundup lost its result")
	assert_gte(cards[0]["rect"].size.y, UiChrome.TAP_H, "a RESULTS row is shorter than a thumb")
	assert_lte(cards[0]["rect"].end.x, 1600.0 - LeagueReportSheet.GRID_EDGE,
		"the touch row runs off the sheet")


func test_each_league_block_starts_a_fresh_grid() -> void:
	var pl: Array = []
	var ll: Array = []
	for i in range(3):
		var fx := _fixture(i + 1)
		fx["status"] = "played"
		fx["competition_id"] = "PL"
		pl.append({"fixture": fx, "events": []})
	var other := _fixture(9)
	other["status"] = "played"
	other["competition_id"] = "LL"
	ll.append({"fixture": other, "events": []})
	var items: Array = LeagueReportSheet.new().layout(Vector2(1600.0, 900.0),
		{"roundup": pl + ll})
	var heads: Array = []
	var cards: Array = []
	for item in items:
		if str(item["kind"]) == "league_head":
			heads.append(item)
		elif str(item["kind"]) == "result":
			cards.append(item)
	assert_eq(heads.size(), 2, "a mixed day did not head each league")
	assert_eq(cards.size(), 4, "a mixed day dropped a result")
	var ll_head_y: float = heads[1]["rect"].position.y
	for card in cards.slice(0, 3):
		assert_lt(card["rect"].end.y, ll_head_y,
			"the first league's results run past the second league's head")
	var ll_card: Dictionary = cards[3]
	assert_gte(ll_card["rect"].position.y, ll_head_y,
		"a fixture left its own league's block")
	assert_eq(str((ll_card["report"]["fixture"] as Dictionary)["competition_id"]), "LL",
		"the last card is not the second league's fixture")
	assert_eq(ll_card["rect"].position.x, LeagueReportSheet.GRID_EDGE,
		"the second league did not restart at the left column")


func _result_cards(items: Array) -> Array:
	var out: Array = []
	for item in items:
		if str(item["kind"]) == "result":
			out.append(item)
	return out


func test_a_roundup_row_still_opens_its_own_report() -> void:
	var played := _fixture(1)
	played["status"] = "played"
	var other := _fixture(2)
	other["status"] = "played"
	var cards: Array = _result_cards(LeagueReportSheet.new().layout(Vector2(1600.0, 900.0),
		{"roundup": [{"fixture": played, "events": []}, {"fixture": other, "events": []}]}))
	assert_eq(str(cards[1]["id"]), "match:" + str(other["id"]),
		"a compact row does not carry its fixture's match door")
	assert_eq(str((cards[1]["report"]["fixture"] as Dictionary)["id"]), str(other["id"]),
		"a compact row carries another fixture's report")


func test_a_roundup_card_keeps_its_score_off_the_edges() -> void:
	var played := _fixture(1)
	played["status"] = "played"
	played["home_goals"] = 2
	played["away_goals"] = 1
	var sheet := LeagueSheet.new()
	var hub: Array = sheet.hub_layout(Vector2(913, 411),
		_state([played, _fixture(2)], _table()))
	var rows := 0
	for item in hub:
		if str(item["kind"]) == "row":
			rows += 1
			var row: Rect2 = item["rect"]
			assert_almost_eq(LeagueBlock.score_x(row), row.end.x - 12.0, 0.01,
				"a plan row stopped right-aligning its score at %s" % row)
	assert_eq(rows, 2, "the plan lost a row")


func test_a_pending_row_without_a_kickoff_starts_its_clubs_at_the_inset() -> void:
	var med: Font = UiChrome.fonts()["med"]
	for row in [Rect2(24.0, 72.0, 1552.0, LeagueChrome.ROW_H),
			Rect2(24.0, 72.0, 865.0, LeagueChrome.ROW_H)]:
		var bare := LeaguePlanRows.clubs_x(row, "", med)
		assert_almost_eq(bare, row.position.x + LeagueBlock.INSET, 0.01,
			"a row with no kick-off time left a blank gutter at %s" % row)

		assert_almost_eq(bare, float(LeagueBlock.columns(row)["home_x"]), 0.01,
			"the pending row and its result block disagree about the club column at %s" % row)
		for kick in ["12:30", "15:00", "17:30"]:
			var ink := InterestNames.width(med, kick, 10)
			assert_almost_eq(LeaguePlanRows.clubs_x(row, kick, med), row.position.x + 8.0 + ink + 8.0,
				0.01, "%s did not set its own gutter at %s" % [kick, row])
			assert_gt(LeaguePlanRows.clubs_x(row, kick, med), row.position.x + 8.0 + ink,
				"the home name sits on the %s kick-off at %s" % [kick, row])


func test_a_fixture_reads_as_two_event_columns() -> void:
	var fixture := _fixture(1)
	var report := {
		"fixture": fixture,
		"events": [
			{"id": 5, "minute": 23, "kind": "goal", "club_id": "B1", "player_name": "M. Cunha"},
			{"id": 6, "minute": 30, "kind": "yellow", "club_id": "B1", "player_name": "D. Back"},
			{"id": 2, "minute": 6, "kind": "goal", "club_id": "A1", "player_name": "Y. Pino"},
			{"id": 3, "minute": 7, "kind": "goal", "club_id": "A1", "player_name": "J. Mateta"},
			{"id": 9, "minute": 58, "kind": "goal", "club_id": "A1", "player_name": "J. Mateta"},
		],
	}
	var sides: Dictionary = LeagueRoundup.sides(report)
	var home: Array = sides["home"]
	var away: Array = sides["away"]
	assert_eq(home.map(func(e): return "%d' %s" % [int(e["minute"]), str(e["player_name"])]),
		["6' Y. Pino", "7' J. Mateta", "58' J. Mateta"], "the home column lost its minute order")
	assert_eq(away.map(func(e): return "%d' %s" % [int(e["minute"]), str(e["player_name"])]),
		["23' M. Cunha", "30' D. Back"], "the away column lost a row")

	assert_eq(LeagueRoundup.line(home[0]), "6' Y. Pino", "an entry repeated its club")
	assert_eq(LeagueRoundup.line(away[0]), "23' M. Cunha", "an away entry repeated its club")


func test_an_event_with_no_known_club_still_reads() -> void:
	var fixture := _fixture(1)
	var report := {"fixture": fixture, "events": [
		{"id": 1, "minute": 12, "kind": "goal", "player_name": "A. Striker"},
		{"id": 2, "minute": 40, "kind": "goal", "club_id": "ZZ", "detail": "B. Stranger"},
	]}
	var sides: Dictionary = LeagueRoundup.sides(report)
	assert_eq((sides["home"] as Array).size(), 2, "a clubless row vanished")
	assert_eq((sides["away"] as Array).size(), 0, "a stranger took the away column")
	assert_eq(LeagueRoundup.line((sides["home"] as Array)[0]), "12' A. Striker",
		"a clubless goal invented a club")


func test_an_assist_rides_the_goal_line_in_brackets() -> void:
	var report := {"fixture": _fixture(1), "events": [
		{"id": 2, "minute": 6, "kind": "goal", "club_id": "A1", "player_name": "Y. Pino"},
		{"id": 3, "minute": 6, "kind": "assist", "club_id": "A1", "player_name": "J. Eze"},
		{"id": 4, "minute": 23, "kind": "goal", "club_id": "B1", "player_name": "M. Cunha"},
		{"id": 5, "minute": 23, "kind": "assist", "club_id": "B1", "player_name": "B. Saka"},
	]}
	var lines: Array = LeagueRoundup.lines(report)
	assert_eq(lines.size(), 2, "an assist took a line of its own")
	assert_eq(LeagueRoundup.line(lines[0]), "6' Y. Pino (J. Eze)", "the home assist was lost")
	assert_eq(LeagueRoundup.line(lines[1]), "23' M. Cunha (B. Saka)", "the away assist was lost")

	var orphan := {"fixture": _fixture(1), "events": [
		{"id": 2, "minute": 6, "kind": "goal", "club_id": "A1", "player_name": "Y. Pino"},
		{"id": 3, "minute": 7, "kind": "assist", "club_id": "A1", "player_name": "J. Eze"},
	]}
	assert_eq(LeagueRoundup.line(LeagueRoundup.lines(orphan)[0]), "6' Y. Pino",
		"a mismatched assist was attached to a goal")


func test_an_own_goal_is_credited_to_the_side_that_gained_it() -> void:
	var fixture := _fixture(1)
	var report := {"fixture": fixture, "events": [
		{"id": 1, "minute": 12, "kind": "own_goal", "club_id": "A1", "player_name": "D. Back",
			"assist_name": "B. Saka"},
		{"id": 2, "minute": 30, "kind": "goal", "club_id": "A1", "player_name": "Y. Pino"},
	]}
	var sides: Dictionary = LeagueRoundup.sides(report)
	assert_eq((sides["home"] as Array).size(), 2, "the own goal left the gaining side")
	assert_eq((sides["away"] as Array).size(), 0, "the own goal was credited to the conceding side")
	assert_eq(LeagueRoundup.goals(report).size(), 2, "an own goal stopped counting as a goal")
	assert_eq(LeagueRoundup.line((sides["home"] as Array)[0]), "12' D. Back (OG) (B. Saka)",
		"the own goal lost its mark")
	assert_eq(LeagueRoundup.line((sides["home"] as Array)[1]), "30' Y. Pino",
		"a normal goal took an own-goal mark")


func test_a_flagged_own_goal_reads_as_an_own_goal_on_the_report() -> void:
	var fixture := _fixture(1)
	var report := {"fixture": fixture, "events": [
		{"id": 1, "minute": 12, "kind": "goal", "club_id": "A1", "player_name": "D. Back",
			"own_goal": true},
		{"id": 2, "minute": 30, "kind": "goal", "club_id": "A1", "player_name": "Y. Pino"},
	]}
	var sides: Dictionary = LeagueRoundup.sides(report)
	assert_eq((sides["home"] as Array).size(), 2, "the flagged own goal left the gaining side")
	assert_eq((sides["away"] as Array).size(), 0, "the flagged own goal took the conceding side")
	assert_eq(LeagueRoundup.line((sides["home"] as Array)[0]), "12' D. Back (OG)",
		"a flagged own goal lost its mark")
	assert_eq(LeagueRoundup.line((sides["home"] as Array)[1]), "30' Y. Pino",
		"a normal goal took an own-goal mark")
	assert_true(LeagueRoundup.is_own_goal({"kind": "goal", "own_goal": true}),
		"a flagged goal did not read as an own goal")
	assert_eq(LeagueRoundup.goals(report).size(), 2, "an own goal stopped counting as a goal")


func test_a_penalty_goal_is_marked_on_its_scorer() -> void:
	var fixture := _fixture(1)
	assert_eq(LeagueRoundup.line({"minute": 12, "club_id": "A1",
		"player_name": "A. Striker", "penalty": true}), "12' A. Striker (PEN)",
		"the report did not mark the penalty")

	assert_eq(LeagueRoundup.line({"minute": 12, "detail": "A. Striker", "penalty": 1}),
		"12' A. Striker (PEN)", "a stored penalty lost its mark")
	assert_eq(LeagueRoundup.line({"minute": 30, "player_name": "B. Winger",
		"assist_name": "C. Pivot"}), "30' B. Winger (C. Pivot)",
		"an open-play goal took a mark")
	assert_false(LeagueRoundup.is_penalty({"player_name": "A. Striker"}),
		"an open-play goal read as a penalty")

	for vp in [Vector2(1280, 720), Vector2(913, 411)]:
		var book := LeagueBook.new()
		var items: Array = book.report_layout(vp, {
			"fixture": fixture, "day": "2026-08-15", "events": [
				{"minute": 12, "kind": "goal", "player_name": "A. Striker", "penalty": true},
			],
		})
		var marked := false
		for item in items:
			if str(item["kind"]) == "event" and bool(item["event"].get("penalty", false)):
				marked = true
		assert_true(marked, "the report dropped the penalty flag at %s" % vp)

func _bottom(items: Array) -> float:
	var bottom := 0.0
	for item in items:
		if not bool(item.get("pinned", false)):
			bottom = maxf(bottom, (item["rect"] as Rect2).end.y)
	return bottom

func test_the_report_lays_out_events_and_a_roundup() -> void:
	var book := LeagueBook.new()
	var events := [
		{"minute": 12, "kind": "goal", "club_id": "A1", "player_name": "A. Striker"},
		{"minute": 12, "kind": "assist", "club_id": "A1", "player_name": "B. Winger"},
		{"minute": 30, "kind": "yellow", "club_id": "B1", "player_name": "C. Pivot"},
		{"minute": 77, "kind": "red", "club_id": "B1", "player_name": "D. Back"},
	]
	var single: Array = book.report_layout(Vector2(1280, 720), {
		"fixture": _fixture(1), "events": events, "day": "2026-08-15",
	})

	assert_eq(single.size(), 4, "the report lost an event or the back door")
	var places := LeagueReportSheet.columns(Vector2(1280, 720))
	var xs := {}
	for item in single:
		if str(item["kind"]) != "event":
			continue
		xs[str(item["side"])] = (item["rect"] as Rect2).position.x
		assert_ne(str(item["event"].get("kind", "")), "assist", "an assist took a row of its own")
	assert_eq(xs.get("home", -1.0), float(places["home_x"]), "the home column moved")
	assert_eq(xs.get("away", -1.0), float(places["away_x"]), "the away column moved")
	var roundup: Array = book.report_layout(Vector2(1280, 720), {
		"roundup": [{"fixture": _fixture(1), "events": events, "score": [1, 0], "played": true}],
	})

	assert_eq(roundup.size(), 3, "the roundup lost its row or a header door")


func test_the_results_sheet_adds_the_hubs_continue_beside_back() -> void:
	var book := LeagueBook.new()
	for vp in [Vector2(1600, 900), Vector2(913, 411), Vector2(730, 411)]:
		var items: Array = book.report_layout(vp, {
			"roundup": [{"fixture": _fixture(1), "events": [], "score": [1, 0], "played": true}],
			"day": "2026-08-15",
		})
		var cont := _item_rect(items, "continue")
		assert_eq(cont, LeagueExtra.primary_rect(vp), "RESULTS: CONTINUE is not in the hub's corner at %s" % vp)
		assert_almost_eq(cont.end.x, vp.x - 24.0, 0.5, "RESULTS: CONTINUE is not top-right at %s" % vp)
		assert_lte(cont.end.y, LeagueChrome.HEADER, "RESULTS: CONTINUE left the header at %s" % vp)
		assert_eq(_item_rect(items, "back"), LeagueExtra.back_rect(), "RESULTS: BACK moved at %s" % vp)
		assert_gt(cont.position.x, LeagueExtra.back_rect().end.x,
			"RESULTS: the two header doors sit on each other at %s" % vp)
		var pinned := 0
		for item in items:
			if str(item["id"]) in ["back", "continue"] and bool(item.get("pinned", false)):
				pinned += 1
		assert_eq(pinned, 2, "a RESULTS header door scrolls away at %s" % vp)
	var single: Array = book.report_layout(Vector2(1280, 720), {
		"fixture": _fixture(1), "events": [], "day": "2026-08-15",
	})
	assert_eq(_item_rect(single, "continue"), Rect2(), "a single match report gained CONTINUE")


func test_a_phone_header_hangs_the_drawer_door_beside_back() -> void:
	var bold: Font = UiChrome.fonts()["bold"]
	var sheet := LeagueSheet.new()
	for vp in [Vector2(913, 411), Vector2(640, 360), Vector2(1280, 720)]:
		var state := _state([_fixture(1)], _table())
		var cont := _item_rect(sheet.hub_layout(vp, state), "continue")
		var band := LeagueExtra.header_band(vp, bold, LeagueSheet.HUB_TITLE,
			LeagueSheet.hub_caption(state), cont.size.x + 12.0, false, true)
		var door := LeagueExtra.nav_rect(vp, true)
		assert_false(door == Rect2(), "no header lane for the drawer door at %s" % vp)
		assert_almost_eq(door.position.x, LeagueExtra.back_rect(true).end.x + LeagueExtra.NAV_GAP, 0.01,
			"the drawer door left BACK's shoulder at %s" % vp)
		assert_gte(door.size.x, 44.0, "the drawer door is narrower than a finger at %s" % vp)
		assert_lte(door.end.x, cont.position.x, "the drawer door sits under CONTINUE at %s" % vp)
		var title: Rect2 = band["title_rect"]
		assert_gte(title.position.x, door.end.x, "the title sits on the drawer door at %s" % vp)
		assert_lte(title.end.x, cont.position.x, "the title runs under CONTINUE at %s" % vp)
		assert_eq(str(band["title"]), LeagueSheet.HUB_TITLE,
			"a phone header with room for its title lost it at %s" % vp)
		var strip: Rect2 = band["caption_rect"]
		if strip != Rect2():
			assert_lte(strip.end.x, cont.position.x - 12.0, "the caption runs under CONTINUE at %s" % vp)
			assert_gte(strip.position.x, title.end.x, "the caption is painted through the title at %s" % vp)

	var desk_door := LeagueExtra.nav_rect(Vector2(1600, 900))
	assert_false(desk_door == Rect2(), "no header lane for the desktop drawer door")
	assert_almost_eq(desk_door.position.x, LeagueExtra.back_rect(false).end.x + LeagueExtra.NAV_GAP,
		0.01, "the desktop drawer door left BACK's shoulder")
	assert_almost_eq(desk_door.position.y, LeagueExtra.back_rect(false).position.y, 0.01,
		"the desktop drawer door left BACK's top edge")
	assert_almost_eq(desk_door.size, Vector2(76.0, 32.0), 0.01, "the desktop drawer door changed shape")
	var desk := LeagueExtra.header_band(Vector2(1600, 900), bold, LeagueSheet.HUB_TITLE, "", 152.0)
	assert_gte((desk["title_rect"] as Rect2).position.x, desk_door.end.x,
		"the desktop title lane sits on the drawer door")
	assert_almost_eq((desk["title_rect"] as Rect2).position.x, desk_door.end.x + 12.0, 0.01,
		"the desktop title lane did not clear the drawer door")
	var desk_plain := LeagueExtra.header_band(Vector2(1600, 900), bold, LeagueSheet.HUB_TITLE, "",
		152.0, false, false, false)
	assert_almost_eq((desk_plain["title_rect"] as Rect2).position.x, LeagueExtra.TITLE_X, 0.01,
		"a desktop header without a drawer moved its title lane")


func test_a_phone_header_starts_after_the_magnifier() -> void:
	var bold: Font = UiChrome.fonts()["bold"]
	for vp in [Vector2(913, 411), Vector2(730, 411), Vector2(640, 360)]:
		var door := LeagueExtra.search_door_rect(vp)
		assert_false(door == Rect2(), "the phone magnifier laid out no lane at %s" % vp)
		assert_gte(LeagueExtra.title_x(vp, true, true), door.end.x + 12.0,
			"the sheet title started on the magnifier at %s" % vp)
		assert_gte(LeagueExtra.title_x(vp, true, false), door.end.x + 12.0,
			"a wizard title started on the magnifier at %s" % vp)
		var cont := LeagueExtra.primary_rect(vp, LeagueStartSheet.CREATE_W, true)
		var band := LeagueExtra.header_band(vp, bold, "NEW LEAGUE", "", cont.size.x + 12.0,
			true, true, false)
		assert_eq(str(band["title"]), "NEW LEAGUE",
			"the wizard title was eaten by the magnifier at %s" % vp)
		assert_gte((band["title_rect"] as Rect2).position.x, door.end.x,
			"the wizard title painted under the magnifier at %s" % vp)


func test_a_phone_sheet_keeps_its_title_beside_the_magnifier() -> void:
	var bold: Font = UiChrome.fonts()["bold"]
	for vp in [Vector2(913, 411), Vector2(730, 411)]:
		var door := LeagueExtra.search_door_rect(vp)
		assert_false(door == Rect2(), "no magnifier lane at %s" % vp)
		var cont := LeagueExtra.primary_rect(vp, 140.0, true)
		LeagueExtra.band_door = door
		LeagueExtra.band_field = Rect2()
		var band := LeagueExtra.search_lanes(vp, bold, "TABLES", "", cont.size.x + 12.0, true, true)
		LeagueExtra.release()
		var title: Rect2 = band["title_rect"]
		assert_eq(str(band["title"]), "TABLES",
			"the phone sheet dropped its title at %s" % vp)
		assert_gte(title.position.x, door.end.x,
			"the sheet title started on the magnifier at %s" % vp)
		assert_lte(title.end.x, cont.position.x, "the title ran under CONTINUE at %s" % vp)


func test_a_phone_header_keeps_its_magnifier_beside_the_drawer_door() -> void:
	for vp in [Vector2(411, 914), Vector2(400, 890), Vector2(375, 812)]:
		var nav := LeagueExtra.nav_rect(vp, true)
		var magnifier := LeagueExtra.search_door_rect(vp, false)
		assert_false(nav == Rect2(), "the narrow header lost the drawer door at %s" % vp)
		assert_false(magnifier == Rect2(), "the narrow header lost the magnifier at %s" % vp)
		assert_lte(nav.end.x, magnifier.position.x, "the magnifier sits on the drawer at %s" % vp)
		assert_lte(magnifier.end.x, LeagueExtra.primary_rect(vp, 140.0, true).position.x,
			"the magnifier sits under the primary door at %s" % vp)


func test_a_header_that_cannot_hold_its_title_shortens_or_drops_it() -> void:
	var bold: Font = UiChrome.fonts()["bold"]
	for vp in [Vector2(411, 914), Vector2(375, 812), Vector2(320, 480)]:
		var door := LeagueExtra.nav_rect(vp, true)
		assert_false(door == Rect2(), "a narrow sheet lost the drawer door at %s" % vp)
		var cont := LeagueExtra.primary_rect(vp, 140.0, true)
		assert_lte(door.end.x, cont.position.x, "the drawer door sits under CONTINUE at %s" % vp)
		var band := LeagueExtra.header_band(vp, bold, LeagueSheet.HUB_TITLE,
			LeagueSheet.hub_caption(_state([_fixture(1)], _table())), cont.size.x + 12.0, false, true)
		var title: Rect2 = band["title_rect"]
		assert_gte(title.position.x, door.end.x, "the title starts on the drawer door at %s" % vp)
		assert_lte(title.end.x, cont.position.x, "the title runs under CONTINUE at %s" % vp)
		var drawn := str(band["title"])
		assert_true(drawn == "" or drawn == "…" or (drawn.ends_with("…")
			and LeagueSheet.HUB_TITLE.begins_with(drawn.trim_suffix("…"))),
			"a narrow header drew something other than its page name at %s: '%s'" % [vp, drawn])
		if drawn.length() > 1:
			assert_true(drawn == LeagueSheet.HUB_TITLE or drawn.ends_with("…"),
				"a narrow header lost its name instead of being shortened at %s" % vp)
		assert_eq(str(band["caption"]), "", "a caption was drawn without a title at %s" % vp)


func test_a_phone_header_never_lays_a_row_under_the_drawer_door() -> void:
	var panel := LeaguePanel.new()
	panel.touch = true
	var vp := Vector2(913, 411)
	var door := panel.tab_rect(vp)
	assert_almost_eq(door.end.y, LeagueExtra.nav_rect(vp, true).end.y, 0.01,
		"the painted door and the answer box disagree")
	assert_lte(door.end.y, LeagueChrome.HEADER, "the door reached into the body")
	assert_gte(LeagueBody.TOP, door.end.y, "the body starts above the drawer door")
	assert_eq(LeagueBody.TOP, LeagueChrome.HEADER, "the body top left the header band")


func test_the_header_title_and_caption_clear_the_header_doors() -> void:
	var bold: Font = UiChrome.fonts()["bold"]
	var long_name := "MANCHESTER DERBY LEAGUE"
	var caption := "15/AUG/2026 · GW 1 · 0 OF 380 PLAYED"
	var sheet := LeagueSheet.new()
	for vp in [Vector2(1600, 900), Vector2(913, 411), Vector2(730, 411), Vector2(460, 400)]:
		var state := _state([_fixture(1)], _table())
		state["name"] = long_name
		var cont := _item_rect(sheet.hub_layout(vp, state), "continue")
		var band := LeagueExtra.header_band(vp, bold, long_name, caption, cont.size.x + 12.0)
		var title: Rect2 = band["title_rect"]
		assert_gte(title.position.x, LeagueExtra.back_rect().end.x,
			"the title starts on BACK at %s" % vp)
		assert_lte(title.end.x, cont.position.x, "the title runs under CONTINUE at %s" % vp)
		assert_true(str(band["title"]) == long_name or str(band["title"]).ends_with("…"),
			"the title lost its name instead of being shortened at %s" % vp)
		if str(band["caption"]) != "":
			var strip: Rect2 = band["caption_rect"]
			assert_lte(strip.end.x, cont.position.x - 12.0,
				"the caption runs under CONTINUE at %s" % vp)
			assert_gte(strip.position.x, title.end.x,
				"the caption is painted through the title at %s" % vp)

	var wide := LeagueExtra.header_band(Vector2(1280, 720), bold, long_name, "", 152.0)
	assert_eq(str(wide["title"]), long_name, "a name that fits was shortened")


func test_the_report_keeps_back_in_the_top_left_chrome() -> void:
	var book := LeagueBook.new()
	var vp := Vector2(1280, 720)
	var events := [{"minute": 12, "kind": "goal", "player_name": "A. Striker"}]
	var items: Array = book.report_layout(vp, {
		"fixture": _fixture(1), "events": events, "day": "2026-08-15",
	})
	var backs: Array = []
	for item in items:
		if str(item["id"]) == "back":
			backs.append(item)
	assert_eq(backs.size(), 1, "the report offers more than one BACK")
	var back: Dictionary = backs[0]
	assert_true(bool(back.get("pinned", false)), "the report's BACK scrolls away")
	assert_eq(back["rect"], LeagueExtra.back_rect(), "the report's BACK left the header lane")
	assert_lt((back["rect"] as Rect2).end.y, LeagueChrome.HEADER,
		"the report's BACK sits below the header rule")
	assert_lt((back["rect"] as Rect2).position.y,
		ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp)) - LeagueChrome.BAR_H,
		"the report's BACK is still a bottom door")


func test_a_played_hub_row_settles_as_one_compact_line() -> void:
	var sheet := LeagueSheet.new()
	var played := _fixture(1)
	played["status"] = "played"
	played["home_goals"] = 1
	played["away_goals"] = 0
	played["events"] = [
		{"minute": 12, "kind": "goal", "club_id": "A1", "player_name": "A. Striker"},
		{"minute": 40, "kind": "yellow", "club_id": "B1", "player_name": "C. Pivot"},
		{"minute": 66, "kind": "injury", "club_id": "A1", "player_name": "D. Back"},
	]
	var pending := _fixture(2)
	var plan := [played, pending]
	var items: Array = sheet.hub_layout(Vector2(913, 411), _state(plan, _table()))
	var rows: Array = []
	for item in items:
		if str(item["kind"]) == "row":
			rows.append(item)
	assert_eq(rows.size(), 2, "the hub lost a row")
	var played_row: Rect2 = rows[0]["rect"]
	var pending_row: Rect2 = rows[1]["rect"]
	assert_true(bool(rows[0].get("compact", false)), "a played hub row kept its event block")
	assert_eq(played_row.size.y, LeagueReportCompact.row_h(false),
		"a played hub row is not one compact line")
	assert_eq(pending_row.size.y, LeagueChrome.plan_row_h(false),
		"a pending row left the planner's line")
	assert_gt(pending_row.position.y, played_row.position.y, "two hub rows share a band")
	assert_eq(str(rows[0]["id"]), "fixture:" + str(played["id"]),
		"the compact row lost its fixture door")

	var bare := _fixture(3)
	bare["status"] = "played"
	assert_eq(LeagueBlock.height(bare), LeagueBlock.BASE, "an empty result lost its block")
	assert_eq(LeagueRoundup.lines({"fixture": bare, "events": []}).size(), 0,
		"an empty result grew a placeholder row")


func test_the_table_reads_the_full_club_name_at_every_surface() -> void:
	var row: Dictionary = _table()[0]
	assert_eq(LeagueTableView.club_label(row), str(row["club_name"]),
		"the table dropped the full club name")
	assert_eq(LeagueTableView.club_label({"club_abbr": "ENG-MUN1"}), "ENG-MUN1",
		"a row with no name lost its short form")
	var fx := _fixture(1)
	assert_eq(str(fx["home_name"]), "Home 1", "the fixture row lost its full name")
	assert_ne(str(fx["home_name"]), str(fx["home_abbr"]),
		"a fixture row still reads only the abbreviation")


func test_no_table_surface_paints_a_short_code() -> void:
	for path in ["res://scripts/ui/league_table_view.gd", "res://scripts/ui/league_plan_rows.gd",
			"res://scripts/ui/league_side_table.gd", "res://scripts/ui/wiki_league.gd",
			"res://scripts/ui/wiki_ledger.gd", "res://scripts/ui/wiki_team.gd",
			"res://scripts/ui/wiki_team_fixtures.gd", "res://scripts/ui/wiki_team_roster.gd",
			"res://scripts/ui/wiki_team_wars.gd", "res://scripts/ui/wiki_player_log.gd"]:
		var text: String = FileAccess.get_file_as_string(path)
		assert_false(text.is_empty(), "%s did not load" % path)
		assert_eq(text.find("club_abbr"), -1,
			"%s paints a club's abbreviation on a table surface" % path)
		assert_eq(text.find("home_abbr"), -1,
			"%s paints a club's abbreviation on a table surface" % path)
		assert_eq(text.find("away_abbr"), -1,
			"%s paints a club's abbreviation on a table surface" % path)


func test_a_side_table_row_paints_the_full_name_inside_its_column() -> void:
	var font: Font = load("res://fonts/BarlowCondensed-SemiBold.ttf")
	var rail := LeagueSideTable.places(LeagueSideTable.box(Vector2(1280.0, 800.0), 600.0))
	var room := float(rail["club_w"])
	assert_gte(room, 100.0, "the side table's club column is too tight for a full name")
	var fits := 0
	for name in ["Arsenal", "Manchester United", "Coventry City", "Wolverhampton Wanderers"]:
		if font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x <= room:
			fits += 1
	assert_gte(fits, 3, "the side table's club column cuts most full names")
	var shown: String = LeagueColumns.fit_name("Wolverhampton Wanderers", font, 12, room)
	if font.get_string_size("Wolverhampton Wanderers", HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x > room:
		assert_true(shown.ends_with("…"), "a name too wide for the side table is not cut")
		assert_lte(font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x, room,
			"the cut side-table name still overflows its column")

func test_the_podium_lays_out_with_and_without_a_summary() -> void:
	var book := LeagueBook.new()
	var empty: Array = book.podium_layout(Vector2(1280, 720), {"summary": {}})
	var doors := 0
	var extent := 0
	for item in empty:
		if str(item["kind"]) == "button":
			doors += 1
		elif str(item["kind"]) == "extent":
			extent += 1
	assert_eq(doors, 4, "the podium lost a door (BACK, TABLE, MAIN MENU, NEW SEASON)")
	assert_eq(extent, 1, "the podium lost its measured summary height")
	var summary := {
		"champion": {"club": "Arsenal", "club_id": "ENG-ARS1", "points": 90},
		"runner_up": {"club": "Liverpool", "club_id": "ENG-LIV1", "points": 88},
		"europe": [], "relegated": [], "places": LeagueRules.places(LeagueRules.defaults()),
		"top_scorers": [{"name": "A. Striker", "goals": 24}],
	}
	assert_false(summary.is_empty(), "a podium summary should be usable")
	assert_gt(_bottom(book.podium_layout(Vector2(1280, 720), {"summary": summary})), 0.0,
		"a podium with a summary has no height for the scroll window")

func test_month_helpers_walk_the_year() -> void:
	assert_eq(LeagueMonth.shift("2026-01", -1), "2025-12", "January did not step back a year")
	assert_eq(LeagueMonth.shift("2026-12", 1), "2027-01", "December did not step forward a year")
	assert_eq(LeagueMonth.label("2026-08"), "AUGUST 2026", "the month label is wrong")
	assert_eq(LeagueMonth.days("2026-02"), 28, "February 2026 is not 28 days")
	assert_eq(LeagueMonth.days("2028-02"), 29, "February 2028 is not a leap month")
	assert_eq(LeagueMonth.days("2026-04"), 30, "April is not 30 days")
	assert_eq(LeagueMonth.parse("bad"), LeagueMonth.parse("bad"), "a bad month is unstable")
	assert_eq(LeagueMonth.parse_key("bad"), LeagueMonth.key(int(LeagueMonth.parse("bad")[0]),
		int(LeagueMonth.parse("bad")[1])), "a malformed month key does not round-trip")
	assert_eq(LeagueMonth.key(2026, 13), "2027-01", "December + 1 is not the next January")
	assert_eq(LeagueMonth.first_weekday("2026-08"), 6, "1 August 2026 is not a Saturday")

func test_zone_colours_cover_every_band() -> void:
	for band in ["ucl", "uel", "uecl", "relegation", ""]:
		var colour := LeagueChrome.zone_color(band)
		assert_true(colour.a > 0.0, "band %s has no colour" % band)
	assert_eq(LeagueRules.zone_label(""), "", "a neutral row has a label")


func test_the_plan_rows_and_side_table_carry_the_shortlist_mark() -> void:
	var plan: Array = [_fixture(1), _fixture(2)]
	var interest := LeagueInterestMark.set_of(["A1"])
	var rows: Array = LeaguePlanSheet.layout(plan, interest, 24.0, 600.0, 72.0)
	assert_eq(rows.size(), 4, "two pending rows lost a chip or a row")
	assert_eq(str(rows[0]["id"]), "fixture:gw01-A1-B1", "the first row is not the first fixture")
	var followed_ink: Color = LeagueInterestMark.ink(interest, "A1")
	assert_eq(rows[0]["home_ink"], followed_ink, "the followed club carries no interest ink")
	assert_eq(rows[0]["away_ink"], LeagueInterestMark.ink(interest, "B1"),
		"the unfollowed club picked up the mark")
	assert_eq(str(rows[1]["id"]), "toggle:gw01-A1-B1",
		"the followed game's chip is not a watch door")
	assert_false(rows[1].has("followed"), "the chip still reads FOLLOWED")
	assert_eq((rows[2]["rect"] as Rect2).position.x, 24.0, "the second row left the lane")
	var box := LeagueSideTable.box(Vector2(1280.0, 800.0), 600.0)
	var side: Array = LeagueSideTable.layout(_table(), LeagueRules.defaults(), interest, box, 72.0)
	assert_eq(side.size(), 20, "the side table lost a place")
	assert_eq((side[0]["rect"] as Rect2).size.y, LeagueSideTable.ROW_H, "a side row left the pitch")
	var rail := LeagueSideTable.places(box)
	assert_eq((side[0]["places"] as Dictionary), rail, "the rows disagree about the rail")


func test_the_calendar_body_is_a_control_tree_not_a_paint_band() -> void:
	var book := LeagueBook.new()
	assert_false(book.has_method("draw_calendar_body"),
		"the calendar body still paints on the league canvas")
	var view := {"month": "2026-08", "day": "2026-08-15", "touch": false, "filters": [],
		"days": {"2026-08-15": {"n": 1, "played": 0, "by_league": {}}},
		"day_fixtures": [], "interests": []}
	var sheet := LeagueCalendarView.new()
	var items := sheet.layout(Vector2(1280, 800), view)
	assert_true(not items.is_empty(), "the calendar laid out nothing")
	var layer := sheet.calendar_layer()
	assert_true(layer is LeagueCalendarBoard, "the calendar layer is not its Control board")
	layer.queue_free()


func test_the_wizard_paints_create_season_in_the_header_without_a_bar() -> void:
	var vp := Vector2(913, 411)
	var items: Array = LeagueStartSheet.new().wizard_layout(vp,
		{"name": "S", "competitions": ["PL"], "calendar_mode": "generated",
			"touch": true})
	var door: Dictionary = _body_item(items, "create")
	assert_true(bool(door.get("pinned", false)), "the wizard left CREATE SEASON to scroll away")
	assert_false(door.has("bar"), "the header door still asks for a bottom bar")
	var body := _body(vp)
	body.set_sheet(items, vp, true, 0.0)
	var strip := PinnedStrip.new()
	strip.size = vp
	add_child(strip)
	strip.settle(body.pinned, vp)
	await get_tree().process_frame
	assert_false(strip._ground.visible, "a pinned door with no bar drew a ground")
	var labelled := 0
	for node in strip._doors:
		var panel := node as Panel
		if not panel.visible:
			continue
		var text := panel.get_node("Text") as Label
		labelled += 1
		if text.text != "CREATE SEASON":
			continue
		var ink_w: float = UiTheme.bold().get_string_size(text.text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, text.get_theme_font_size("font_size")).x
		assert_gte(text.position.x, -1.0, "a pinned door's label started left of its box")
		assert_lte(text.position.x + ink_w, panel.size.x + 1.0,
			"a pinned door's label ran off its box")
	assert_gte(labelled, 2, "the header lost its pinned doors at %s" % vp)
	strip.queue_free()
	body.free()



func test_the_table_sheet_keeps_back_top_left_and_its_doors_on_the_bar() -> void:
	for vp in [Vector2(1600, 900), Vector2(913, 411)]:
		var table: Array = LeagueBook.new().table_layout(vp,
			{"table": _table(), "rules": LeagueRules.defaults()})
		assert_eq(_item_rect(table, "back"), LeagueExtra.back_rect(),
			"table BACK is not in the top-left corner at %s" % vp)
		assert_true(_item(table, "back").get("pinned", false), "table BACK is inside the scroll at %s" % vp)
		assert_gt(_item_rect(table, "tbl:mode:compact").position.y, LeagueChrome.HEADER,
			"the reading doors left the bottom bar at %s" % vp)
		assert_almost_eq(_item_rect(table, "tbl:mode:full").end.y,
			StatusBarLayout.content_bottom(vp, DisplayCaps.safe_bottom(vp), UiTheme.medium(),
				true), 0.5,
			"the readings left their gap above the bar at %s" % vp)


func test_a_portrait_phone_pans_to_the_last_table_column() -> void:
	var vp := Vector2(360.0, 780.0)
	var view := LeagueTableView.new()
	view.mode = LeagueTableView.FULL
	var body := LeagueBody.new()
	body.set_sheet(view.layout(vp, {"table": _table(), "rules": LeagueRules.defaults()}), vp, true)
	assert_gt(body.max_hscroll(), 0.0, "the full table does not offer a sideways pan")
	body.pan_by(Vector2(1000.0, 0.0))
	var last := _item(body.doors(), "tbl:sort:away_ga")
	assert_false(last.is_empty(), "the away goals column has no door")
	assert_lte((last["rect"] as Rect2).end.x, vp.x + 0.5, "the last column is still off the window")
	body.free()


func test_the_report_columns_start_below_their_club_captions() -> void:
	var book := LeagueBook.new()
	var events := [
		{"minute": 6, "kind": "goal", "club_id": "A1", "player_name": "A. Striker"},
		{"minute": 9, "kind": "yellow", "club_id": "B1", "player_name": "C. Pivot"},
		{"minute": 9, "kind": "red", "club_id": "B1", "player_name": "C. Pivot"},
		{"minute": 52, "kind": "injury", "club_id": "A1", "player_name": "D. Back"},
	]
	for vp in [Vector2(1600, 900), Vector2(913, 411)]:
		var items: Array = book.report_layout(vp, {
			"fixture": _fixture(1), "events": events, "day": "2026-08-15",
		})
		var rows := {"home": [], "away": []}
		for item in items:
			if str(item["kind"]) != "event":
				continue
			var rect: Rect2 = item["rect"]
			assert_gte(rect.position.y, LeagueReportSheet.caption_y() + 12.0,
				"a %s row shares the club caption's line at %s" % [item["side"], vp])
			(rows[str(item["side"])] as Array).append(rect.position.y)
		assert_eq(float((rows["home"] as Array)[0]), LeagueReportSheet.events_top(),
			"the home column did not start on its first row at %s" % vp)
		assert_eq(float((rows["away"] as Array)[0]), LeagueReportSheet.events_top(),
			"the away column did not start on its first row at %s" % vp)
		var away: Array = rows["away"]
		assert_eq(away.size(), 2, "a card row was lost at %s" % vp)
		assert_ne(float(away[0]), float(away[1]),
			"two cards at the same minute shared a row at %s" % vp)
		assert_gte(float(away[1]) - float(away[0]), LeagueReportSheet.row_h(),
			"two card rows crowd each other at %s" % vp)


func test_the_stats_empty_state_names_the_season_not_the_filters() -> void:
	var sheet := LeagueStatsSheet.new()
	var vp := Vector2(1280, 720)
	var unplayed: Array = sheet.layout(vp, {"name": "S", "reports": [],
		"played": 0, "leaders": [],
		"filters": {"league": "", "month": "", "team": "", "stat": "goals"}})
	assert_eq(_note(unplayed), "No matchday has been played yet.",
		"an unplayed season blamed the filters")
	assert_false(_has_caption(unplayed, "LEADERS"), "an empty LEADERS chart printed a bare heading")
	var filtered: Array = sheet.layout(vp, {"name": "S", "reports": [],
		"played": 20, "leaders": [],
		"filters": {"league": "PL", "month": "", "team": "mun", "stat": "goals"}})
	assert_eq(_note(filtered), "No matchdays match these filters.",
		"a played season emptied by its filters lost its note")
	var charted: Array = sheet.layout(vp, {"name": "S", "reports": [],
		"played": 20, "leaders": [{"name": "A. Scorer", "abbr": "ENG-MUN1", "stat_value": 3}],
		"filters": {"league": "", "month": "", "team": "", "stat": "goals"}})
	assert_true(_has_caption(charted, "LEADERS  ·  GOALS"), "a chart with rows lost its caption")

func _note(items: Array) -> String:
	for item in items:
		if str(item["kind"]) == "note":
			return str(item["label"])
	return ""

func _has_caption(items: Array, prefix: String) -> bool:
	for item in items:
		if str(item["kind"]) == "caption" and str(item["label"]).begins_with(prefix):
			return true
	return false

func _item(items: Array, id: String) -> Dictionary:
	for item in items:
		if str(item["id"]) == id:
			return item
	return {}


func test_a_phone_stats_sheet_lays_its_chips_and_stepper_for_a_finger() -> void:
	var sheet := LeagueStatsSheet.new()
	var vp := Vector2(913, 411)
	var filters := {"league": "", "month": "2026-09", "team": "", "stat": "goals"}
	var view := {"name": "S", "reports": [], "filters": filters,
		"competitions": [{"id": "PL", "short": "PL"}, {"id": "LL", "short": "LL"}]}
	var desk: Array = sheet.layout(vp, view)
	assert_almost_eq(_item_rect(desk, "statsleague:").size.y, 30.0, 0.01,
		"the desktop league chip left its dense pitch")
	assert_almost_eq(_item_rect(desk, "statsstat:goals").size.y, LeagueStatsSheet.STEP_H, 0.01,
		"the desktop stat chip left its dense pitch")
	assert_almost_eq(_item_rect(desk, "statsmonth:-1").size.y, LeagueStatsSheet.STEP_H, 0.01,
		"the desktop month arrow left its dense pitch")
	assert_almost_eq(_item_rect(desk, "statsmonth:-1").size.x, LeagueStatsSheet.STEP_W, 0.01,
		"the desktop month arrow left its dense width")

	var phone_view: Dictionary = view.duplicate()
	phone_view["touch"] = true
	var phone: Array = sheet.layout(vp, phone_view)
	var chips := 0
	for item in phone:
		var id := str(item["id"])
		var control: bool = id.begins_with("statsleague:") or id.begins_with("statsstat:") \
			or id.begins_with("statsmonth:")
		if not control:
			continue
		var rect: Rect2 = item["rect"]
		assert_gte(rect.size.y, UiChrome.TAP_H, "%s is under a finger at %s" % [id, vp])
		assert_lte(rect.end.x, vp.x - 24.0 + 0.01, "%s runs off the sheet" % id)
		chips += 1
	assert_gte(chips, 6, "the phone stats sheet lost a chip")
	var prev: Rect2 = _item_rect(phone, "statsmonth:-1")
	var next: Rect2 = _item_rect(phone, "statsmonth:1")
	var goals: Rect2 = _item_rect(phone, "statsstat:goals")
	assert_false(prev.intersects(next), "the month arrows share a band")
	assert_false(next.intersects(goals), "the stat chips sit on the month arrows")
	assert_gte(goals.position.y, prev.position.y, "the stat chips rose above their row")


func test_a_narrow_phone_wraps_the_stat_chips_under_the_month_stepper() -> void:
	var sheet := LeagueStatsSheet.new()
	var vp := Vector2(360, 780)
	var items: Array = sheet.layout(vp, {"name": "S", "reports": [], "touch": true,
		"filters": {"league": "", "month": "2026-09", "team": "", "stat": "goals"}})
	var step: Rect2 = _item_rect(items, "statsmonth:1")
	var goals: Rect2 = _item_rect(items, "statsstat:goals")
	var assists: Rect2 = _item_rect(items, "statsstat:assists")
	for rect in [step, goals, assists]:
		assert_lte(rect.end.x, vp.x - 24.0 + 0.01, "a stats control runs off a 360-wide phone")
	assert_gte(goals.position.y, step.end.y, "the stat chips still crowd the stepper")
	assert_false(goals.intersects(assists), "the wrapped stat chips overlap")
	assert_gte(goals.size.y, UiChrome.TAP_H, "the wrapped stat chip is under a finger")


func test_a_phone_calendar_lays_day_cells_and_month_doors_for_a_finger() -> void:
	var book := LeagueBook.new()
	var vp := Vector2(913, 411)
	var view := {"month": "2026-10", "day": "2026-10-17", "days": {}, "day_fixtures": [_fixture(1)]}
	var desk: Array = book.calendar_layout(vp, view)
	assert_almost_eq(_item_rect(desk, "day:2026-10-01").size.y, 32.0, 0.01,
		"the compact calendar cell left its role pitch")
	assert_almost_eq(_item_rect(desk, "month:1").size.y, 24.0, 0.01,
		"the desktop month door left its dense pitch")

	var phone_view: Dictionary = view.duplicate()
	phone_view["touch"] = true
	var phone: Array = book.calendar_layout(vp, phone_view)
	var back: Rect2 = _item_rect(phone, "back")
	var cells := 0
	var first := Rect2()
	for item in phone:
		if str(item["kind"]) != "cell":
			continue
		var rect: Rect2 = item["rect"]
		if cells == 0:
			first = rect
		cells += 1
		assert_gte(rect.size.y, UiChrome.TAP_H, "%s is under a finger at %s" % [item["id"], vp])
		assert_lte(rect.end.x, vp.x - 24.0 + 0.01, "%s runs off the sheet" % item["id"])
	assert_eq(cells, 31, "October should still have 31 cells")
	var prev: Rect2 = _item_rect(phone, "month:-1")
	var next: Rect2 = _item_rect(phone, "month:1")
	for door in [prev, next]:
		assert_gte((door as Rect2).size.y, UiChrome.TAP_H, "a month door is under a finger")
		assert_gte((door as Rect2).size.x, UiChrome.TAP_H, "a month door is narrower than a finger")
		assert_false((door as Rect2).intersects(back), "a month door sits on BACK")
		assert_lte((door as Rect2).end.x, vp.x - 24.0 + 0.01, "a month door runs off the sheet")
	assert_false(prev.intersects(next), "the month doors overlap")
	assert_lte(prev.end.y, first.position.y, "the grid rose under the month doors")


func test_a_phone_interest_sheet_lays_its_rows_and_remove_doors_for_a_finger() -> void:
	var sheet := LeagueInterestSheet.new()
	var vp := Vector2(913, 411)
	var club := {"id": "ENG-MUN1", "name": "Manchester United", "abbr": "ENG-MUN1"}
	var view := {"query": "man", "clubs": [club], "results": [club]}
	var desk: Array = sheet.layout(vp, view)
	assert_almost_eq(_item_rect(desk, "interest:add:ENG-MUN1").size.y, LeagueExtra.ROW_H, 0.01,
		"the desktop result row left its dense pitch")
	assert_almost_eq(_item_rect(desk, "club:ENG-MUN1").size.y,
		InterestRows.club_height(LeagueExtra.ROW_H), 0.01,
		"the desktop shortlist row left its two-line stack")
	assert_almost_eq(_item_rect(desk, "interest:remove:ENG-MUN1").size.y, LeagueExtra.ROW_H - 8.0, 0.01,
		"the desktop REMOVE door left its dense pitch")

	var phone_view: Dictionary = view.duplicate()
	phone_view["touch"] = true
	var phone: Array = sheet.layout(vp, phone_view)
	var result: Rect2 = _item_rect(phone, "interest:add:ENG-MUN1")
	var row: Rect2 = _item_rect(phone, "club:ENG-MUN1")
	var door: Rect2 = _item_rect(phone, "interest:remove:ENG-MUN1")
	var watch_all: Rect2 = _item_rect(phone, "interest:watchall:ENG-MUN1")
	assert_gte(result.size.y, UiChrome.TAP_H, "the result row is under a finger")
	assert_gte(row.size.y, UiChrome.TAP_H, "the shortlist row is under a finger")
	assert_gte(door.size.y, UiChrome.TAP_H, "REMOVE is under a finger")
	assert_gte(watch_all.size.y, UiChrome.TAP_H, "WATCH ALL is under a finger")
	assert_true(row.encloses(watch_all), "WATCH ALL left its row")
	assert_false(watch_all.intersects(door), "WATCH ALL sits on REMOVE")
	assert_true(row.encloses(door), "REMOVE left its row")
	assert_lte(door.end.x, row.end.x - 8.0 + 0.01, "REMOVE grew into the row's edge")
	assert_false(result.intersects(row), "the result row sits on the shortlist")


func _next_below(items: Array, rect: Rect2) -> Rect2:
	var best := Rect2()
	for raw in items:
		var other: Rect2 = (raw as Dictionary)["rect"]
		if is_equal_approx(other.position.x, rect.position.x) \
				and is_equal_approx(other.position.y, rect.position.y) \
				and is_equal_approx(other.size.x, rect.size.x) \
				and is_equal_approx(other.size.y, rect.size.y):
			continue
		if other.position.x >= rect.end.x - 0.01 or other.end.x <= rect.position.x + 0.01:
			continue
		if other.position.y < rect.end.y - 0.01:
			continue
		if best == Rect2() or other.position.y < best.position.y:
			best = other
	return best


func _assert_bands(items: Array, tag: String) -> Vector2i:
	var counts := Vector2i.ZERO
	for raw in items:
		var item: Dictionary = raw
		var kind := str(item.get("kind", ""))
		if kind != "caption" and kind != "note":
			continue
		var rect: Rect2 = item["rect"]
		var caption := kind == "caption"
		var design := InterestBoard.CAPTION_H if caption else InterestBoard.NOTE_H
		var role := InterestBoard.CAPTION_SIZE if caption else InterestBoard.NOTE_SIZE
		var font: Font = UiTypography.font(role)
		var size: int = UiTypography.size(role)
		assert_almost_eq(rect.size.y, InterestBoard.band_h(design, font, size), 0.01,
			"a %s band did not use its helper at %s" % [kind, tag])
		var baseline: float = rect.position.y + ChromeRhythm.row_baseline(rect.size.y, font, size)
		var glyph_bottom: float = ChromeRhythm.bottom(font, size, baseline)
		assert_gte(baseline - ChromeRhythm.ascent(font, size) - rect.position.y, 4.0 - 0.01,
			"a %s band clipped its top at %s" % [kind, tag])
		assert_lte(glyph_bottom, rect.end.y - 4.0 + 0.01,
			"a %s band clipped its bottom at %s" % [kind, tag])
		var next := _next_below(items, rect)
		if next != Rect2():
			assert_gte(next.position.y - glyph_bottom, 8.0 - 0.01,
				"a %s band crowded the next control at %s" % [kind, tag])
		if caption:
			counts.x += 1
		else:
			counts.y += 1
	return counts


func test_the_interest_caption_and_note_bands_clear_their_neighbours() -> void:
	var club := {"id": "ENG-MUN1", "name": "Manchester United", "abbr": "MUN"}
	var view := {"query": "man", "results": [club], "clubs": [club], "touch": false,
		"focus": "", "auto": false, "alerts": "ENG-MUN1", "mask": 0,
		"categories": LeagueInterestAlerts.CATEGORIES}
	var sheet := LeagueInterestSheet.new()
	for vp in [Vector2(1600, 900), Vector2(913, 411)]:
		for touch in [false, true]:
			var v: Dictionary = view.duplicate(true)
			v["touch"] = touch
			var items: Array = sheet.layout(vp, v)
			var counts := _assert_bands(items, "interest %s touch=%s" % [vp, touch])
			assert_eq(counts.x, 1, "the interest sheet drew the wrong caption count")
			for raw in items:
				var item: Dictionary = raw
				if str(item.get("kind", "")) == "caption":
					assert_almost_eq((item["rect"] as Rect2).size.y,
						InterestBoard.caption_h(), 0.01,
						"the YOUR CLUBS caption left its band at %s touch=%s" % [vp, touch])
			var empty: Dictionary = view.duplicate(true)
			empty["touch"] = touch
			empty["clubs"] = []
			empty["results"] = []
			empty["alerts"] = ""
			var empty_items: Array = sheet.layout(vp, empty)
			var empty_counts := _assert_bands(empty_items,
				"interest empty %s touch=%s" % [vp, touch])
			assert_eq(empty_counts.y, 1, "the empty interest note was not checked")
			for raw in empty_items:
				var item: Dictionary = raw
				if str(item.get("kind", "")) == "note":
					assert_almost_eq((item["rect"] as Rect2).size.y,
						InterestBoard.note_h(), 0.01,
						"the empty interest note left its band at %s touch=%s" % [vp, touch])


func test_the_interest_club_rows_use_the_stack_pitch_and_reserve_controls() -> void:
	var club := {"id": "ENG-MUN1", "name": "Manchester United", "abbr": "MUN"}
	for touch in [false, true]:
		var sheet := LeagueInterestSheet.new()
		var view := {"query": "", "results": [], "clubs": [club], "touch": touch,
			"focus": "", "auto": false, "alerts": "", "mask": 0}
		var items: Array = sheet.layout(Vector2(1600, 900), view)
		var rows := 0
		for raw in items:
			var item: Dictionary = raw
			if str(item.get("kind", "")) != "club":
				continue
			rows += 1
			var min_h: float = 48.0 if touch else LeagueExtra.ROW_H
			assert_almost_eq((item["rect"] as Rect2).size.y,
				UiChrome.tap_h(InterestRows.club_height(min_h), touch), 0.01,
				"a Teams of Interest row left its two-line stack (touch=%s)" % touch)
			assert_eq(float(item.get("right_reserve", 0.0)),
				LeagueInterestSheet.ROW_RESERVE,
				"a Teams of Interest row dropped its right-hand reserve (touch=%s)" % touch)
			var remove: Rect2 = _item_rect(items, "interest:remove:ENG-MUN1")
			assert_true((item["rect"] as Rect2).encloses(remove),
				"REMOVE left its taller row (touch=%s)" % touch)
			var chip: Rect2 = _item_rect(items, "interest:alerts:ENG-MUN1")
			assert_almost_eq(chip.get_center().y,
				(item["rect"] as Rect2).get_center().y, 0.01,
				"ALERTS left the row's centre (touch=%s)" % touch)
		assert_eq(rows, 1, "the Teams of Interest layout lost its club row")


func test_a_long_interest_list_still_scrolls_clear_of_the_bottom_band() -> void:
	var clubs: Array = []
	for i in range(30):
		clubs.append({"id": "ENG-C%d" % i, "name": "Club %d" % i, "abbr": "C%d" % i})
	var vp := Vector2(913, 411)
	var view := {"query": "", "results": [], "clubs": clubs, "touch": true, "focus": "",
		"auto": false, "alerts": "", "mask": 0}
	var items: Array = LeagueInterestSheet.new().layout(vp, view)
	var body := _body(vp)
	body.set_sheet(items, vp, true, 0.0)
	assert_gt(body.max_scroll(), 0.0, "a full interest list did not overflow a phone sheet")
	body.scroll_to(body.max_scroll())
	var bottom := 0.0
	for raw in body.content:
		bottom = maxf(bottom, ((raw as Dictionary)["rect"] as Rect2).end.y)
	assert_lte(bottom - body.scroll,
		ChromeRhythm.usable_bottom(vp) - ChromeRhythm.SCROLL_END_PAD + 0.01,
		"the last interest row scrolled into the reserved bottom band")
	assert_gte(bottom - body.scroll,
		ChromeRhythm.usable_bottom(vp) - ChromeRhythm.SCROLL_END_PAD - 0.01,
		"the interest list kept less than the scroll end pad")
	body.free()


func test_a_phone_new_league_lays_its_controls_for_a_finger() -> void:
	var sheet := LeagueStartSheet.new()
	var vp := Vector2(913, 411)
	var view := {"name": "S", "calendar_mode": "generated"}
	var desk: Array = sheet.wizard_layout(vp, view)
	assert_almost_eq(_item_rect(desk, "mode:real").size.y, LeagueStartSheet.TOGGLE_H, 0.01,
		"the desktop toggle left its dense pitch")
	assert_almost_eq(_item_rect(desk, "wfloor:England").size.y, LeagueStartSheet.TOGGLE_H, 0.01,
		"the desktop floor select left its dense pitch")

	var phone_view: Dictionary = view.duplicate()
	phone_view["touch"] = true
	var phone: Array = sheet.wizard_layout(vp, phone_view)
	var toggles := 0
	for item in phone:
		var id := str(item["id"])
		if not (id.begins_with("wfloor:") or id.begins_with("wcups:")
				or id.begins_with("mode:") or id == "wuefa"):
			continue
		var rect: Rect2 = item["rect"]
		assert_gte(rect.size.y, UiChrome.TAP_H, "%s is under a finger at %s" % [id, vp])
		assert_lte(rect.end.x, vp.x - 24.0 + 0.01, "%s runs off the sheet" % id)
		toggles += 1
	assert_gte(toggles, 8, "the phone wizard drew no nation controls")
	var floors: Rect2 = _item_rect(phone, "wfloor:England")
	var modes: Rect2 = _item_rect(phone, "mode:real")
	var cups: Rect2 = _item_rect(phone, "wcups:England")
	assert_lte(floors.end.y, modes.position.y, "the mode toggles sit on the nation rows")
	assert_false(floors.intersects(_item_rect(phone, "name")),
		"the floor select sits on the name field")
	assert_true(floors.intersects(cups) or floors.end.x <= cups.position.x,
		"the cups tick left the floor select")


func test_create_season_holds_the_header_corner_on_every_sheet() -> void:
	var sheet := LeagueStartSheet.new()
	for vp in [Vector2(1600, 900), Vector2(1280, 720), Vector2(913, 411), Vector2(640, 360)]:
		var touch: bool = vp.y < 500.0
		var items: Array = sheet.wizard_layout(vp,
			{"name": "S", "competitions": ["PL"], "calendar_mode": "generated", "touch": touch})
		var create: Dictionary = _body_item(items, "create")
		assert_false(create.is_empty(), "the wizard lost CREATE SEASON at %s" % vp)
		assert_true(bool(create.get("pinned", false)),
			"CREATE SEASON was left to scroll away at %s" % vp)
		var rect: Rect2 = create["rect"]
		assert_eq(rect, LeagueExtra.primary_rect(vp, LeagueStartSheet.CREATE_W, touch),
			"CREATE SEASON left the league's top-right door at %s" % vp)
		assert_lte(rect.end.y, LeagueChrome.HEADER,
			"CREATE SEASON sits inside the scrolling window at %s" % vp)
		assert_almost_eq(rect.end.x, vp.x - 24.0, 0.01,
			"CREATE SEASON does not end on the sheet's right margin at %s" % vp)
		var band := LeagueExtra.header_band(vp, UiTheme.bold(), "NEW LEAGUE", "",
			LeagueExtra.primary_right(vp, LeagueStartSheet.CREATE_W, touch), true, touch, false)
		assert_eq(str(band["title"]), "NEW LEAGUE",
			"the header lost its title to the door at %s" % vp)
		assert_lte((band["title_rect"] as Rect2).end.x, rect.position.x - 10.0,
			"the header title runs under CREATE SEASON at %s" % vp)
		var body := _body(vp)
		body.set_sheet(items, vp, true, 0.0)
		assert_eq(body.bottom_bar, 0.0, "the wizard reserved a bottom bar at %s" % vp)
		assert_lte(body.position.y + body.size.y, vp.y + 0.01,
			"the wizard's window runs off the sheet at %s" % vp)
		if vp.y < 600.0:
			assert_true(body.can_scroll(), "the clipped wizard does not scroll at %s" % vp)
		assert_eq(body.hit(rect.get_center()), "create",
			"a press on the header door reached nothing at %s" % vp)
		body.free()


func test_the_wizard_names_a_clipped_sheet_with_a_scroll_cue() -> void:
	var body := _body(Vector2(913, 411))
	var items: Array = LeagueStartSheet.new().wizard_layout(Vector2(913, 411),
		{"name": "S", "competitions": ["PL"], "calendar_mode": "generated"})
	body.set_sheet(items, Vector2(913, 411), true, 0.0)
	body.cue = true
	assert_true(body.can_scroll(), "the wizard does not overflow a 411-unit sheet")
	assert_true(body.more_below(), "a clipped wizard drew no cue that it continues")
	body.scroll_to(body.max_scroll())
	assert_false(body.more_below(), "the cue outlived the last row")

	var tall := _body(Vector2(1600, 1200))
	tall.set_sheet(LeagueStartSheet.new().wizard_layout(Vector2(1600, 1200),
		{"name": "S", "competitions": ["PL"], "calendar_mode": "generated",
			"regions_closed": ["south_america", "asia_oceania"]}),
		Vector2(1600, 1200), true, 0.0)
	tall.cue = true
	assert_false(tall.more_below(), "an unclipped desktop sheet drew a scroll cue")


func test_no_wizard_row_hides_under_the_create_bar() -> void:
	for vp in [Vector2(1280, 720), Vector2(1320.8, 720), Vector2(913, 411), Vector2(640, 360)]:
		var touch: bool = vp.y < 500.0
		var items: Array = LeagueStartSheet.new().wizard_layout(vp,
			{"name": "S", "calendar_mode": "generated",
				"touch": touch})
		var door: Rect2 = _item_rect(items, "create")
		var body := _body(vp)
		body.set_sheet(items, vp, true, 0.0)
		var window := Rect2(body.position, body.size)
		assert_false(window.intersects(door),
			"the scrolling window opens on the header door at %s" % vp)
		for item in items:
			var id := str(item["id"])
			if id == "" or id == "create" or id == "back":
				continue
			var rect: Rect2 = item["rect"]
			if rect.size.y <= 0.0:
				continue
			assert_false(rect.intersection(window).intersects(door),
				"the visible part of %s runs under CREATE SEASON at %s" % [id, vp])
			body.scroll_to(clampf(rect.get_center().y - window.get_center().y,
				0.0, body.max_scroll()))
			var at := Vector2(rect.get_center().x, rect.get_center().y - body.scroll)
			assert_eq(body.hit(at), id, "%s cannot be reached by scrolling at %s" % [id, vp])
		body.free()


func test_real_fixtures_answers_its_own_chip_on_a_desktop_wizard() -> void:
	var vp := Vector2(1280, 720)
	var items: Array = LeagueStartSheet.new().wizard_layout(vp,
		{"name": "S", "competitions": ["PL"], "calendar_mode": "generated"})
	var body := _body(vp)
	body.set_sheet(items, vp, true, 0.0)
	var chip := _item_rect(items, "mode:real")
	var window := Rect2(body.position, body.size)
	body.scroll_to(clampf(chip.get_center().y - window.get_center().y, 0.0, body.max_scroll()))
	var pressed: String = body.hit(Vector2(chip.get_center().x, chip.get_center().y - body.scroll))
	assert_eq(pressed, "mode:real", "a press on REAL FIXTURES answered CREATE SEASON")
	var screen := FakeWizard.new()
	screen.state.wizard = {"competitions": ["PL"], "calendar_mode": "generated"}
	LeagueDoors.press(screen, pressed)
	assert_eq(str(screen.state.wizard.get("calendar_mode", "")), "real",
		"REAL FIXTURES did not switch the calendar mode")
	body.free()


func _vp() -> Vector2:
	return Vector2(1600, 900)


func test_the_board_sheets_share_one_back_door_and_meta() -> void:
	var base := LeagueBoardSheet.new()
	assert_eq(base._chrome_meta({"date": "2026-08-15"}), "2026-08-15",
		"the shared chrome lost the date it paints")
	assert_eq(LeagueNewsSheet.new()._chrome_meta({"count": 4}), "4 ITEMS",
		"the news chrome lost its item count")
	var titles: Array = [
		[LeagueDealSheet.new(), "DEAL"],
		[LeagueJobPickSheet.new(), "APPOINT"],
		[LeagueJobSheet.new(), "JOB"],
		[LeagueJobsSheet.new(), "JOBS"],
		[LeagueNewsSheet.new(), "MARKET NEWS"],
		[LeagueTransferSheet.new(), "TRANSFERS"],
		[LeagueWarSheet.new(), "TRANSFER NEGOTIATIONS"],
	]
	for pair in titles:
		var sheet: LeagueBoardSheet = pair[0]
		assert_eq(sheet._chrome_title({}), pair[1], "a board sheet lost its chrome title")


func test_every_board_sheet_starts_on_its_back_door() -> void:
	var views: Array = [
		[LeagueDealSheet.new(), {"empty": true}],
		[LeagueJobSheet.new(), {"empty": true}],
		[LeagueJobsSheet.new(), {}],
		[LeagueJobPickSheet.new(), {"club_id": ""}],
		[LeagueNewsSheet.new(), {"feed": []}],
		[LeagueTransferSheet.new(), {"windows": [], "any_open": false}],
		[LeagueWarSheet.new(), {"empty": true}],
	]
	for pair in views:
		var sheet: LeagueBoardSheet = pair[0]
		var items: Array = sheet.layout(_vp(), pair[1])
		assert_eq(str(items[0]["id"]), "back", "a board sheet lost its back door")
		assert_true(items.size() > 1, "a board sheet laid out no body")


func test_a_deal_sheet_spells_out_its_refusal_and_free_agent_escape() -> void:
	var sheet := LeagueDealSheet.new()
	var view := {"touch": false, "empty": false, "deal": {"player_id": "P1"},
		"state": "refused", "reason": "wages", "date": "2026-08-15", "terms": [],
		"checks": [], "timeline": [], "can_act": true}
	var verdict := ""
	for item in sheet.layout(_vp(), view):
		if str((item as Dictionary).get("kind", "")) == "verdict":
			verdict = str((item as Dictionary).get("label", ""))
	assert_true(verdict.contains("WAGES"), "a deal sheet lost its refusal line")
	view["can_act"] = false
	view["free_agent"] = true
	assert_true(_has_note(sheet.layout(_vp(), view), "A FREE AGENT"),
		"a deal sheet hid the free-agent escape")


func test_a_job_sheet_lays_out_an_open_book() -> void:
	var view := {"touch": false, "empty": false, "title": "A job", "state": "open",
		"date": "2026-08-15", "terms": [], "searching": false, "timeline": [],
		"seated": false, "club_id": "C1"}
	var items: Array = LeagueJobSheet.new().layout(_vp(), view)
	assert_true(items.size() > 1, "an open job sheet laid out no body")


func _has_note(items: Array, needle: String) -> bool:
	for item in items:
		var row: Dictionary = item
		if str(row.get("kind", "")) != "note":
			continue
		if str(row.get("label", "")).find(needle) >= 0:
			return true
	return false


func test_the_lane_places_rows_inside_the_outer_margin() -> void:
	var lane := SheetLane.new(Vector2(400.0, 800.0), 10.0, 30.0, 5.0)
	var items: Array = []
	var box := lane.row(items, {"id": "a", "kind": "row"})
	assert_eq(box, Rect2(24.0, 10.0, 352.0, 30.0), "the lane lost its outer margin")
	var laid: Dictionary = items[0]
	assert_eq(laid["rect"], box, "the lane did not write the row rect")
	assert_almost_eq(lane.y, 45.0, 0.01, "the lane did not step a row and its gap")
	assert_eq(lane.width(), 352.0, "the lane measured the wrong body width")
	assert_eq(lane.rect(20.0).size.y, 20.0, "an explicit height was ignored")
	assert_eq(lane.at(100.0, 50.0), Rect2(100.0, 45.0, 50.0, 30.0),
		"the lane lost a partial-width row")


func test_captions_and_notes_step_their_shared_rhythm() -> void:
	var lane := SheetLane.new(Vector2(400.0, 800.0), 10.0, 30.0, 5.0)
	var items: Array = []
	lane.caption(items, "TERMS")
	assert_almost_eq(lane.y, 34.0, 0.01, "a caption did not step 20 plus 4")
	lane.note(items, "No rows")
	assert_almost_eq(lane.y, 60.0, 0.01, "a note did not step 22 plus 4")
	lane.caption(items, "BIDS", 18.0, 6.0)
	assert_almost_eq(lane.y, 84.0, 0.01, "a tight caption did not honour its gap")
	lane.note(items, "Closed", 20.0, 2.0)
	assert_almost_eq(lane.y, 106.0, 0.01, "a short note did not honour its gap")
	assert_eq(str(items[0]["kind"]), "caption", "a caption lost its kind")
	assert_eq(str(items[1]["kind"]), "note", "a note lost its kind")
	assert_eq(str(items[1]["id"]), "", "a note claimed a door")
	lane.skip(9.0)
	assert_almost_eq(lane.y, 115.0, 0.01, "the lane ignored a section gap")


func test_a_row_can_step_by_its_own_height_and_gap() -> void:
	var lane := SheetLane.new(Vector2(1600.0, 900.0), 20.0, 34.0)
	var items: Array = []
	var box := lane.row(items, {"id": "t", "kind": "term"}, 24.0, 2.0)
	assert_eq(box.size, Vector2(1552.0, 24.0), "the lane lost the tall row")
	assert_almost_eq(lane.y, 46.0, 0.01, "the lane lost a two-pixel row step")
	lane.row(items, {"id": "u", "kind": "term"}, -1.0, -1.0)
	assert_almost_eq(lane.y, 86.0, 0.01, "the lane lost its default row step")

func _chrome_table(rows: int = 20) -> Array:
	var out: Array = []
	for i in range(rows):
		out.append({
			"position": i + 1, "club_id": "C%d" % i, "club_abbr": "C%d" % i,
			"club_name": "Club %d" % i, "played": 0, "won": 0, "drawn": 0, "lost": 0,
			"gf": 0, "ga": 0, "points": 0,
			"home_played": 0, "home_won": 0, "home_drawn": 0, "home_lost": 0,
			"home_gf": 0, "home_ga": 0, "away_played": 0, "away_won": 0,
			"away_drawn": 0, "away_lost": 0, "away_gf": 0, "away_ga": 0,
		})
	return out


func test_the_full_table_shows_every_column_on_a_phone_landscape() -> void:
	for vp in [Vector2(913, 411), Vector2(873, 393)]:
		var view := LeagueTableView.new()
		view.mode = LeagueTableView.FULL
		var items: Array = view.layout(vp, {"table": _chrome_table(), "rules": LeagueRules.defaults()})
		var rows := 0
		var heads := []
		var widest := 0.0
		for item in items:
			if str(item["kind"]) == "table_row":
				rows += 1
				widest = maxf(widest, (item["rect"] as Rect2).end.x)
			elif str(item["kind"]) == "head":
				heads.append(str(item["id"]))
		assert_eq(rows, 20, "the full table lost rows at %s" % vp)
		assert_eq(heads.size(), 22, "the full header lost a column at %s" % vp)
		assert_true(heads.has("tbl:sort:points"), "PTS is not sortable at %s" % vp)
		assert_true(heads.has("tbl:sort:home_gf"), "the home goals are not sortable at %s" % vp)
		assert_true(heads.has("tbl:sort:away_ga"), "the away goals against are missing at %s" % vp)
		assert_lte(widest, vp.x - 24.0, "the full table runs off a phone landscape sheet at %s" % vp)

func test_the_full_header_names_its_three_groups() -> void:
	var view := LeagueTableView.new()
	view.mode = LeagueTableView.FULL
	var captions: Array = []
	for item in view.layout(Vector2(913, 411), {"table": _chrome_table(), "rules": LeagueRules.defaults()}):
		if str(item["kind"]) == "caption":
			captions.append(str(item["label"]))
	assert_eq(captions, ["OVERALL", "HOME", "AWAY"], "the full header lost a group caption")

func test_the_table_defaults_to_compact_on_a_phone_and_full_on_desktop() -> void:
	var phone := LeagueTableView.new()
	var heads: Array = []
	for item in phone.layout(Vector2(913, 411), {"table": _chrome_table(), "rules": LeagueRules.defaults()}):
		if str(item["kind"]) == "head":
			heads.append(str(item["id"]))
	assert_eq(phone.mode, LeagueTableView.COMPACT, "a phone did not open the compact table")
	assert_eq(heads.size(), 10, "the compact header should be #, club and the whole overall record")
	for key in ["played", "won", "drawn", "lost", "gf", "ga", "gd", "points"]:
		assert_true(heads.has("tbl:sort:" + key),
			"compact does not offer a %s column to sort by (#102)" % key)
	var desktop := LeagueTableView.new()
	desktop.layout(Vector2(1600, 900), {"table": _chrome_table(), "rules": LeagueRules.defaults()})
	assert_eq(desktop.mode, LeagueTableView.FULL, "a desktop did not open the full table")


func test_the_compact_strip_sorts_by_the_overall_columns_it_shows() -> void:
	var rows: Array = _chrome_table()
	rows[0]["gf"] = 3
	rows[1]["gf"] = 30
	rows[2]["gf"] = 10
	var view := LeagueTableView.new()
	view.mode = LeagueTableView.COMPACT
	for key in ["won", "drawn", "lost", "gf", "ga"]:
		assert_true(view.press("tbl:sort:" + key, null), "compact did not take a %s sort" % key)
	view.order.key = "gf"
	view.order.dir = -1
	var goals: Array = []
	for item in view.layout(Vector2(913, 411), {"table": rows, "rules": LeagueRules.defaults()}):
		if str(item["kind"]) == "table_row":
			goals.append(int((item["row"] as Dictionary)["gf"]))
	assert_eq(goals[0], 30, "the compact strip did not sort by goals scored")


func test_the_caption_and_the_legend_name_every_band() -> void:
	assert_eq(LeagueTableChrome.caption({}, ""), "", "an empty sheet grew a caption")
	assert_eq(LeagueTableChrome.caption({"name": "S"}, ""), "S", "the season name left the caption")
	assert_eq(LeagueTableChrome.caption({}, "15 AUG"), "15 AUG", "the day left the caption")
	assert_eq(LeagueTableChrome.caption({"name": "S"}, "15 AUG"), "S · 15 AUG",
		"the caption lost its separator")
	assert_eq(LeagueTableChrome.BANDS.size(), LeagueTableChrome.SHORT_LABELS.size(),
		"a legend band has no label")
	assert_eq(LeagueTableChrome.BANDS.size(), LeagueTableChrome.WIDE_LABELS.size(),
		"the wide legend lost a label")
	assert_eq(str(LeagueTableChrome.BANDS[LeagueTableChrome.BANDS.size() - 1]), "relegation",
		"the legend no longer ends on the drop")
	for band in LeagueTableChrome.BANDS:
		assert_true(LeagueChrome.zone_color(band).a > 0.0, "legend band %s paints nothing" % band)


func test_the_legend_paints_the_barrage_below_the_promotion_playoff() -> void:
	var barrage := {"relegation_places": 2, "relegation_playoff_places": 1, "clubs": 18,
		"ucl_places": 4, "uel_places": 1, "uecl_places": 1}
	assert_eq(LeagueTableChrome.bands_for(barrage),
		["ucl", "uel", "uecl", "barrage", "relegation"], "the barrage band is missing")
	assert_eq(LeagueTableChrome.labels_for(["barrage"], true), ["BARR"],
		"the barrage phone label is wrong")
	assert_eq(LeagueTableChrome.labels_for(["barrage"], false), ["BARRAGE"],
		"the barrage wide label is wrong")
	assert_eq(LeagueRules.zone_label("barrage"), "BARR", "the barrage zone label is wrong")
	assert_true(LeagueChrome.zone_color("barrage").a > 0.0, "the barrage band paints nothing")
	assert_ne(LeagueChrome.zone_color("barrage"), LeagueChrome.zone_color("playoff"),
		"the barrage band wears the promotion play-off colour")


func test_the_legend_has_its_own_line_above_the_view_buttons() -> void:
	assert_true(LeagueTableChrome.narrow(Vector2(360, 780)), "a portrait phone is not narrow")
	assert_false(LeagueTableChrome.narrow(Vector2(1600, 900)), "a desktop sheet was called narrow")
	var bold: Font = load("res://fonts/BarlowCondensed-SemiBold.ttf")
	for vp in [Vector2(360, 300), Vector2(300, 280), Vector2(411, 914), Vector2(619, 700)]:
		var phone := LeagueTableChrome.legend_rect(vp)
		assert_gt(phone.position.y, 0.0, "a phone legend left the sheet at %s" % vp)
		assert_lte(phone.end.x, vp.x - 24.0 + 0.01,
			"a phone legend runs off the sheet at %s" % vp)
		assert_gte(phone.size.y, LeagueTableChrome.legend_height() - 0.01,
			"the phone legend flattened its swatches at %s" % vp)
		assert_lte(phone.end.y, LeagueTableChrome.header_h(vp) - ChromeRhythm.CLEAR + 0.01,
			"the phone legend left its header line at %s" % vp)
		for touch in [false, true]:
			var back := LeagueExtra.back_rect(touch)
			var rules_box := LeagueExtra.primary_rect(vp, LeagueTableChrome.RULES_W, touch)
			var band := LeagueExtra.header_band(vp, bold, "LEAGUE TABLE",
				"PREMIER LEAGUE · 26 AUG", LeagueExtra.primary_right(vp,
					LeagueTableChrome.SEARCH_RIGHT_W, touch), true, touch)
			var controls: Array = [back, rules_box, band["title_rect"], band["caption_rect"]]
			for raw in controls:
				var rect: Rect2 = raw
				if rect.size.x <= 0.0:
					continue
				assert_false(phone.intersects(rect),
					"the phone legend sits over a header control at %s (touch %s)" % [vp, touch])
			assert_gte(phone.position.y,
				maxf(back.end.y, rules_box.end.y) + ChromeRhythm.CLEAR - 0.01,
				"the phone legend crowds the header controls at %s (touch %s)" % [vp, touch])
	for vp in [Vector2(620, 700), Vector2(700, 700), Vector2(759, 700),
			Vector2(760, 700), Vector2(1600, 900)]:
		var legend := LeagueTableChrome.legend_rect(vp, false, true)
		assert_lte(legend.end.y, vp.y - 0.01,
			"the wide legend left the window at %s" % vp)
		assert_true(legend.size.y > 6.0, "the wide legend did not get its own line at %s" % vp)
		assert_false(legend.intersects(LeagueExtra.back_rect(false)),
			"the colour legend overlaps the header at %s" % vp)
		var band := LeagueExtra.header_band(vp, bold, "LEAGUE TABLE", "PREMIER LEAGUE · 26 AUG",
			LeagueExtra.primary_right(vp, LeagueTableChrome.SEARCH_RIGHT_W, false), true, false)
		if band["caption_rect"] != Rect2():
			assert_false(legend.intersects(band["caption_rect"] as Rect2),
				"the colour legend overlaps the header caption at %s" % vp)
		var row := LeagueTableLayout.mode_bar(LeagueTableLayout.FULL, vp, false, true)
		var row_top: float = (row[0]["rect"] as Rect2).position.y
		assert_lte(legend.end.y, row_top + 0.01,
			"the legend overlaps the view buttons at %s" % vp)
		var notice := LeagueTableChrome.notice_rect(vp, 2, false, true)
		assert_lte(notice.end.y, legend.position.y + 0.01,
			"the notice overlaps the legend at %s" % vp)
	var short_w := LeagueTableChrome.legend_width(bold, LeagueTableChrome.SHORT_LABELS, 8)
	var wide_w := LeagueTableChrome.legend_width(bold, LeagueTableChrome.WIDE_LABELS, 9)
	assert_gt(short_w, 0.0, "the legend measured nothing")
	assert_gt(wide_w, short_w, "the wide legend is not wider than the phone one")
	assert_lte(short_w, 360.0 - 24.0, "the legend cannot fit beside a phone title")


func test_a_mode_press_flips_the_reading_and_a_header_press_sorts() -> void:
	var view := LeagueTableView.new()
	view.mode = LeagueTableView.FULL
	assert_true(view.press("tbl:mode:compact", null), "the compact door did nothing")
	assert_eq(view.mode, LeagueTableView.COMPACT, "the compact door did not take")
	assert_false(view.press("tbl:mode:compact", null), "the reading already on screen was taken again")
	assert_true(view.press("tbl:mode:full", null), "the full door did nothing")
	assert_eq(view.mode, LeagueTableView.FULL, "the full door did not take")
	assert_false(view.press("tbl:mode:sideways", null), "an unknown reading was taken")
	assert_true(view.press("tbl:sort:points", null), "a header press did nothing")
	assert_eq(view.order.key, "points", "the header press did not sort")
	assert_eq(view.order.dir, -1, "a numeric column should start on the high side")
	view.press("tbl:sort:points", null)
	assert_eq(view.order.dir, 1, "a second tap did not reverse")
	view.press("tbl:sort:club", null)
	assert_eq(view.order.dir, 1, "the club column should start A-Z")
	assert_false(view.press("tbl:sort:position", null), "the place column is not sortable")
	assert_false(view.press("nope", null), "an unknown door was taken")

func test_the_full_table_pans_sideways_on_a_portrait_phone() -> void:
	var view := LeagueTableView.new()
	view.mode = LeagueTableView.FULL
	var vp := Vector2(360.0, 780.0)
	var items: Array = view.layout(vp, {"table": _chrome_table(), "rules": LeagueRules.defaults()})
	var body := LeagueBody.new()
	body.set_sheet(items, vp, true)
	assert_gt(body.max_hscroll(), 0.0, "the full table does not offer a sideways pan")
	body.pan_by(Vector2(1000.0, 0.0))
	assert_almost_eq(body.hscroll, body.max_hscroll(), 0.5, "the pan did not reach the last column")
	var last: Dictionary = {}
	for item in body.doors():
		if str(item["id"]) == "tbl:sort:away_ga":
			last = item
	assert_false(last.is_empty(), "the away goals column has no door")
	var rect: Rect2 = last["rect"]
	assert_lte(rect.end.x, vp.x + 0.5, "the last column is still off the window after the pan")
	body.pan_by(Vector2(-1.0e7, 0.0))
	assert_eq(body.hscroll, 0.0, "the pan ran past the first column")
	body.free()


func test_the_place_number_clears_the_zone_band_in_the_full_reading() -> void:
	var med: Font = load("res://fonts/BarlowCondensed-Medium.ttf")
	var digit_w: float = med.get_string_size("20", HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
	for vp in [Vector2(1600, 900), Vector2(3024, 1648), Vector2(913, 411),
			Vector2(873, 393), Vector2(360, 780)]:
		var view := LeagueTableView.new()
		view.mode = LeagueTableView.FULL
		var banded := 0
		for item in view.layout(vp, {"table": _chrome_table(), "rules": LeagueRules.defaults()}):
			if str(item["kind"]) != "table_row":
				continue
			var rect: Rect2 = item["rect"]
			var places: Dictionary = item["places"]
			var band_w: float = LeagueTableView.ZONE_BAND_W


			assert_gte(float(places["pos_x"]), rect.position.x + band_w,
				"the place number lands on the zone band at %s" % vp)
			assert_lte(float(places["pos_x"]) + digit_w, float(places["club_x"]),
				"the place number runs into the club name at %s" % vp)
			if str(item["zone"]) != "":
				banded += 1
		assert_gte(banded, 6, "the zone bands left the full table at %s" % vp)


		var hash_cell := {}
		var club_cell := {}
		for item in view.layout(vp, {"table": _chrome_table(), "rules": LeagueRules.defaults()}):
			if str(item["kind"]) != "head":
				continue
			if str(item["label"]) == "#":
				hash_cell = item
			elif str(item["label"]) == "CLUB":
				club_cell = item
		assert_false(hash_cell.is_empty(), "the full table lost its place caption at %s" % vp)
		assert_lte((hash_cell["rect"] as Rect2).end.x, (club_cell["rect"] as Rect2).position.x,
			"the place caption runs over the club caption at %s" % vp)


func test_sorting_orders_the_rows_but_keeps_the_official_place() -> void:
	var rows: Array = _chrome_table()
	rows[0]["points"] = 10
	rows[1]["points"] = 30
	rows[2]["points"] = 20
	var view := LeagueTableView.new()
	view.mode = LeagueTableView.FULL
	view.order.key = "points"
	view.order.dir = -1
	var items: Array = view.layout(Vector2(1600, 900),
		{"table": rows, "rules": LeagueRules.defaults()})
	var points: Array = []
	var by_position := {}
	for item in items:
		if str(item["kind"]) == "table_row":
			var row: Dictionary = item["row"]
			points.append(int(row["points"]))
			by_position[int(row["position"])] = str(item["zone"])
	assert_eq(points[0], 30, "the high side did not come first")
	assert_eq(points[1], 20, "the rows are not sorted by points")
	assert_eq(points[2], 10, "the rows are not sorted by points")
	assert_eq(by_position[1], "ucl", "the champion's band left its place")
	assert_eq(by_position[20], "relegation", "the drop lost its band")
	view.order.dir = 1
	var ascending: Array = []
	for item in view.layout(Vector2(1600, 900), {"table": rows, "rules": LeagueRules.defaults()}):
		if str(item["kind"]) == "table_row":
			ascending.append(int((item["row"] as Dictionary)["points"]))
	assert_eq(ascending[0], 0, "the low side did not come first when reversed")


func test_a_hidden_sort_column_leaves_the_compact_strip_in_place() -> void:
	var rows: Array = _chrome_table()
	rows[0]["home_gf"] = 3
	rows[1]["home_gf"] = 30
	rows[2]["home_gf"] = 10
	var view := LeagueTableView.new()
	view.mode = LeagueTableView.COMPACT
	view.order.key = "home_gf"
	view.order.dir = -1
	var positions: Array = []
	for item in view.layout(Vector2(913, 411), {"table": rows, "rules": LeagueRules.defaults()}):
		if str(item["kind"]) == "table_row":
			positions.append(int((item["row"] as Dictionary)["position"]))
	assert_eq(positions[0], 1, "the compact strip sorted by a column it does not show")
	view.mode = LeagueTableView.FULL
	var by_home: Array = []
	for item in view.layout(Vector2(1600, 900), {"table": rows, "rules": LeagueRules.defaults()}):
		if str(item["kind"]) == "table_row":
			by_home.append(int((item["row"] as Dictionary)["home_gf"]))
	assert_eq(by_home[0], 30, "the full reading lost the sort it was given")

func test_attach_clears_a_reading_without_a_save() -> void:
	var view := LeagueTableView.new()
	view.mode = LeagueTableView.FULL
	view.order.key = "points"
	view.order.dir = 1
	view.attach(null)
	assert_eq(view.mode, "", "a table with no save kept a reading")
	assert_eq(view.order.key, "", "a table with no save kept a sort")
	assert_eq(view.order.dir, -1, "a table with no save kept a direction")

	var order := LeagueTableSort.new()
	order.attach(null)
	order.press("points", null)
	var one: Array = [{"position": 1, "points": 3}]
	assert_eq(order.ordered(one, LeagueTableView.COMPACT_COLS), one,
		"a one-row table was sorted")
	var two: Array = [{"position": 2, "points": 1, "club_name": "B"},
		{"position": 1, "points": 2, "club_name": "A"}]
	assert_eq(int(order.ordered(two, LeagueTableView.COMPACT_COLS)[0]["position"]), 1,
		"the higher points did not sort first")
	order.key = "club"
	order.dir = 1
	var names: Array = order.ordered(two, LeagueTableView.COMPACT_COLS)
	assert_eq(str(names[0]["club_name"]), "A", "the club column did not sort A-Z")
	assert_eq(LeagueTableSort.sortable("gd"), true, "goal difference cannot be sorted by")
	assert_false(LeagueTableSort.sortable(""), "the official order can be sorted by")
	assert_eq(LeagueTableSort.cell({"gf": 5, "ga": 2}, "gd"), 3, "goal difference is not derived")
	assert_eq(LeagueTableSort.cell({"points": 7}, "points"), 7, "a saved count was not read")
	assert_eq(LeagueTableView.columns(LeagueTableView.FULL), LeagueTableView.FULL_COLS,
		"the full reading lost its columns")
	assert_eq(LeagueTableLayout.columns(LeagueTableLayout.FORM), LeagueFormColumns.FORM_COLS,
		"the form reading lost its columns")
	assert_eq(LeagueTableView.FULL_COLS, LeagueColumns.FULL_COLS,
		"the full columns left the shared rail")


func test_full_places_keep_the_home_and_away_groups() -> void:
	var places := LeagueColumns.full_of(Rect2(24.0, 0.0, 900.0, 22.0), 150.0)
	var groups: Array = []
	for col in places["cols"]:
		var group := str(col.get("group", ""))
		if group != "" and (groups.is_empty() or groups[groups.size() - 1] != group):
			groups.append(group)
	assert_eq(groups, ["OVERALL", "HOME", "AWAY"],
		"the full rail lost its home and away groups")
	assert_gt(float(places["club_w"]), 0.0, "the club lane has no width")
	assert_eq(LeagueColumns.numeric(LeagueColumns.FULL_COLS), (places["cols"] as Array).size(),
		"the full rail dropped a numeric column")


func test_mode_bar_marks_the_active_reading() -> void:
	var items: Array = LeagueTableLayout.mode_bar(LeagueTableLayout.FORM, Vector2(800.0, 600.0),
		false)
	var labels: Array = []
	var primary := ""
	for item in items:
		labels.append(str(item["label"]))
		if bool(item.get("primary", false)):
			primary = str(item["label"])
	assert_eq(labels, ["COMPACT", "FULL", "FORM"], "the mode doors left the bar")
	assert_eq(primary, "FORM", "the form door is not the active reading")


func test_a_touch_table_lays_finger_sized_rows_and_headers() -> void:
	var view := LeagueTableView.new()
	view.mode = LeagueTableView.COMPACT
	var vp := Vector2(913, 411)
	var items: Array = view.layout(vp, {"table": _chrome_table(), "rules": LeagueRules.defaults(),
		"touch": true})
	var rows := 0
	var heads := 0
	for item in items:
		var rect: Rect2 = item["rect"]
		if str(item["kind"]) == "table_row":
			rows += 1
			assert_gte(rect.size.y, 48.0, "a touch table row is shorter than 48 units")
		elif str(item["kind"]) == "head" and str(item["id"]) != "":
			heads += 1
			assert_gte(rect.size.y, 48.0, "a touch sortable header is shorter than 48 units")
	assert_eq(rows, 20, "the touch table lost rows")
	assert_gt(heads, 8, "the touch table lost sortable headers")

	var previous := -1.0
	for item in items:
		if str(item["kind"]) == "table_row":
			var rect: Rect2 = item["rect"]
			assert_gt(rect.position.y, previous, "two touch rows share a pixel")
			previous = rect.end.y

	var body := LeagueBody.new()
	body.set_sheet(items, vp, true)
	assert_gt(body.max_scroll(), 0.0, "the touch table does not scroll its rows")
	body.free()

func test_the_season_table_head_stays_put_while_the_clubs_scroll() -> void:
	var view := LeagueTableView.new()
	view.mode = LeagueTableView.COMPACT
	var vp := Vector2(913, 411)
	var items: Array = view.layout(vp, {"table": _chrome_table(),
		"rules": LeagueRules.defaults(), "touch": true})
	var body := _body(vp)
	body.attach_layer(view.board)
	body.set_sheet(items, vp, true, LeagueChrome.BAR_H)
	assert_gt(body.max_scroll(), 0.0, "the phone table never overflowed")
	var heads: Array = view.board.sticky_rects()
	assert_gt(heads.size(), 8, "the table kept no sticky head")
	var at_rest: Array = heads.duplicate()
	body.scroll_to(body.max_scroll())
	var scrolled: Array = view.board.sticky_rects()
	for i in range(at_rest.size()):
		assert_almost_eq((scrolled[i] as Rect2).position.y - body.scroll,
			(at_rest[i] as Rect2).position.y, 0.01,
			"head %d scrolled away with the clubs" % i)
	var points := _item_rect(items, "tbl:sort:points")
	var at := Vector2(points.get_center().x, points.position.y + 6.0)
	assert_eq(body.hit(at), "tbl:sort:points", "a sort tap left the pinned head")
	assert_eq(body.pinned_hit(at), "",
		"a market-menu tap still hit a sticky head")
	body.free()


func test_a_touch_header_press_still_sorts_while_it_sits_above_its_rows() -> void:
	var view := LeagueTableView.new()
	view.mode = LeagueTableView.FULL
	var items: Array = view.layout(Vector2(913, 411), {"table": _chrome_table(),
		"rules": LeagueRules.defaults(), "touch": true})
	var head: Dictionary = {}
	var first_row: Dictionary = {}
	for item in items:
		if str(item["id"]) == "tbl:sort:points":
			head = item
		elif str(item["kind"]) == "table_row" and first_row.is_empty():
			first_row = item
	assert_false(head.is_empty(), "the touch table has no points header")
	assert_false(first_row.is_empty(), "the touch table has no rows")
	assert_lte((head["rect"] as Rect2).end.y, (first_row["rect"] as Rect2).position.y,
		"the touch header band overlaps the first row")
	assert_true(view.press("tbl:sort:points", null), "the touch header press did nothing")
	assert_eq(view.order.key, "points", "the touch header press did not sort")

func test_a_desktop_table_keeps_its_dense_pitch() -> void:
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)
	var view := LeagueTableView.new()
	view.mode = LeagueTableView.FULL
	var items: Array = view.layout(Vector2(1600, 900),
		{"table": _chrome_table(), "rules": LeagueRules.defaults()})
	var pitches: Array = []
	for item in items:
		if str(item["kind"]) == "table_row":
			pitches.append((item["rect"] as Rect2).position.y)
	assert_almost_eq(float(pitches[1]) - float(pitches[0]), 22.0, 0.01,
		"the desktop table pitch moved: it must stay the dense 22-unit reading")
	assert_almost_eq(LeagueTableHead.height(false), LeagueTableHead.line_h(TableBoard.HEAD_SIZE),
		0.01, "the desktop header band does not fit its column label line")

	assert_almost_eq(LeagueTableView.row_height({}), 22.0, 0.01,
		"a pose with no touch reading did not default to the desktop pitch")
	assert_gte(LeagueTableView.row_height({"touch": true}), 49.0,
		"a touch pose did not ask for a pitch that clears 48 units of hit area")
	assert_gte(LeagueTableHead.height(true), 48.0,
		"a touch pose did not ask for a finger-sized header band")

func test_a_retina_desktop_lifts_the_header_bands_to_its_type() -> void:
	ChromeDensity.sync(ChromeDensity.BASE, null, 2.0)
	var head_line: float = LeagueTableHead.line_h(TableBoard.HEAD_SIZE)
	var caption_line: float = LeagueTableHead.line_h(TableBoard.CAPTION_SIZE)
	var view := LeagueTableView.new()
	view.mode = LeagueTableView.FULL
	var items: Array = view.layout(Vector2(1600, 900),
		{"table": _chrome_table(), "rules": LeagueRules.defaults()})
	var caption_bottom := -1.0
	var caption_band := 0.0
	var head_top := 100000.0
	var head_band := 0.0
	var row_top := 100000.0
	for item in items:
		var rect: Rect2 = item["rect"]
		match str(item["kind"]):
			"caption":
				caption_bottom = maxf(caption_bottom, rect.end.y)
				caption_band = maxf(caption_band, rect.size.y)
			"head":
				head_top = minf(head_top, rect.position.y)
				head_band = maxf(head_band, rect.size.y)
			"table_row":
				row_top = minf(row_top, rect.position.y)
	assert_gte(caption_band, caption_line,
		"a group caption band is thinner than the type it paints")
	assert_gte(head_band, head_line,
		"a header band is thinner than the type it paints")
	assert_lte(caption_bottom, head_top + 0.01,
		"the group caption grew onto the header row")
	assert_gte(head_top - (caption_bottom - caption_band + caption_line), ChromeRhythm.CLEAR,
		"the group caption and the header heads stack tighter than the clear floor")
	assert_lte(head_top + head_band, row_top,
		"the header row grew onto the first club row")
	var board := TableBoard.new()
	board.settle(items, LeagueTableView.FULL)
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)
	var captions := 0
	var heads := 0
	var painted_caption_bottom := -1.0
	var painted_head_top := 100000.0
	var head_layer := board.get_node_or_null("Heads") as Control
	assert_not_null(head_layer, "the table lost its sticky head layer")
	if head_layer == null:
		board.free()
		return
	for child in head_layer.get_children():
		if not (child as Control).visible:
			continue
		var node_name := str(child.name)
		var control := child as Control
		var band: float = control.size.y
		if node_name.begins_with("Caption"):
			captions += 1
			painted_caption_bottom = maxf(painted_caption_bottom, control.position.y + caption_line)
		elif node_name.begins_with("Head"):
			heads += 1
			var label := control.get_node("Text") as Label
			assert_gte(label.position.y, 0.0, "a header label climbed out of its band")
			assert_lte(label.position.y + head_line, band + LeagueTableHead.GAP,
				"a header label grew into a neighbouring row")
			painted_head_top = minf(painted_head_top, control.position.y + label.position.y)
	assert_gte(painted_head_top - painted_caption_bottom, ChromeRhythm.CLEAR,
		"the painted caption and head glyph boxes stack tighter than the clear floor")
	assert_eq(captions, 3, "the full table lost a group caption on a dense desktop")
	assert_eq(heads, 22, "the full header lost a column on a dense desktop")
	board.free()

func test_the_desktop_header_lane_clears_every_league_door() -> void:
	var bold: Font = UiChrome.fonts()["bold"]
	for density in [1.0, 2.0]:
		ChromeDensity.sync(ChromeDensity.BASE, null, density)
		for vp in [Vector2(1600, 900), Vector2(1280, 720), Vector2(1024, 600), Vector2(913, 411)]:
			var back := LeagueExtra.back_rect(false)
			var door := LeagueExtra.nav_rect(vp)
			assert_false(door == Rect2(), "no desktop nav door lane at %s" % vp)
			assert_almost_eq(door.position.x, back.end.x + LeagueExtra.NAV_GAP, 0.01,
				"the desktop nav door left BACK's shoulder at %s" % vp)
			assert_almost_eq(door.position.y, back.position.y, 0.01,
				"the desktop nav door left BACK's top at %s" % vp)
			assert_almost_eq(door.size.y, back.size.y, 0.01,
				"the desktop nav door left BACK's height at %s" % vp)
			assert_almost_eq(door.size.x, 76.0, 0.01,
				"the desktop nav door lost its pill width at %s" % vp)
			assert_lte(door.end.y, LeagueChrome.HEADER,
				"the desktop nav door left the header at %s" % vp)
			assert_lte(door.end.y, LeagueBody.TOP,
				"the desktop nav door reached the body at %s" % vp)
			var band := LeagueExtra.header_band(vp, bold, "LEAGUE TABLE", "", 360.0)
			var title: Rect2 = band["title_rect"]
			assert_gte(title.position.x, door.end.x + LeagueExtra.NAV_LANE,
				"the desktop title lane sits on the nav door at %s" % vp)
			assert_false(title.intersects(door),
				"the desktop title paints through the nav door at %s" % vp)
			var plain := LeagueExtra.header_band(vp, bold, "LEAGUE TABLE", "", 360.0,
				true, false, false)
			assert_almost_eq((plain["title_rect"] as Rect2).position.x, LeagueExtra.TITLE_X,
				0.01, "a drawerless desktop header reserved a nav lane at %s" % vp)
			var lane: float = SearchBand.lane_start(vp, false, true)
			assert_gte(lane, door.end.x + SearchBand.LANE_GAP,
				"the desktop search lane sits on the nav door at %s" % vp)
			assert_almost_eq(SearchBand.lane_start(vp, false),
				back.end.x + SearchBand.LANE_GAP, 0.01,
				"a drawerless desktop search lane moved off BACK at %s" % vp)
			var field := SearchBand.field_rect(vp, false, 360.0, false, 0.0, true)
			if field != Rect2():
				assert_false(field.intersects(door),
					"the desktop search field sits on the nav door at %s" % vp)
				assert_gte(field.position.x, door.end.x,
					"the desktop search field left its lane at %s" % vp)
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)


func test_the_panel_drawer_door_is_a_finger_sized_header_door() -> void:
	var panel := LeaguePanel.new()
	panel.touch = true
	for vp in [Vector2(411, 914), Vector2(640, 360), Vector2(913, 411)]:
		var door := panel.tab_rect(vp)
		assert_eq(door, LeagueExtra.nav_rect(vp, true),
			"the drawer door left the header lane at %s" % vp)
		assert_gte(door.size.x, UiChrome.TAP_H, "the drawer door is narrower than a finger at %s" % vp)
		assert_gte(door.size.y, UiChrome.TAP_H, "the drawer door is shorter than a finger at %s" % vp)
		assert_gte(door.position.x, LeagueExtra.back_rect(true).end.x,
			"the drawer door sits on BACK at %s" % vp)
		assert_lte(door.end.y, LeagueChrome.HEADER, "the drawer door left the header band at %s" % vp)
		assert_lte(door.end.x, LeagueExtra.primary_rect(vp).position.x,
			"the drawer door sits under the primary door at %s" % vp)
		assert_eq(panel.hit(door.get_center(), vp), "panel",
			"the drawer door centre does not open it at %s" % vp)
		assert_eq(panel.hit(Vector2(door.position.x + 40.0, door.get_center().y), vp), "panel",
			"the inboard half of the drawer door does not open it at %s" % vp)
		assert_eq(panel.hit(Vector2(door.end.x + 8.0, door.get_center().y), vp), "",
			"a press beside the drawer door opened the panel at %s" % vp)


func test_a_window_too_narrow_for_the_header_door_keeps_the_edge_plate() -> void:
	var panel := LeaguePanel.new()
	panel.touch = true
	var vp := Vector2(280, 240)
	assert_eq(LeagueExtra.nav_rect(vp, true), Rect2(),
		"a narrow window still claims a header lane")
	var door := panel.tab_rect(vp)
	assert_gte(door.size.x, 48.0, "the edge plate is narrower than a finger")
	assert_gte(door.size.y, 48.0, "the edge plate is shorter than a finger")
	assert_gte(door.position.x, 16.0, "the edge plate starts in the system gesture strip")
	assert_eq(panel.hit(door.get_center(), vp), "panel", "the edge plate answers no press")


func test_the_desktop_drawer_door_sits_beside_back_in_the_header() -> void:
	var panel := LeaguePanel.new()
	for vp in [Vector2(1600, 900), Vector2(1280, 720), Vector2(1024, 600), Vector2(913, 411)]:
		var door := panel.tab_rect(vp)
		assert_eq(door, LeagueExtra.nav_rect(vp),
			"the desktop door left the header lane at %s" % vp)
		assert_almost_eq(door.position.x,
			LeagueExtra.back_rect().end.x + LeagueExtra.NAV_GAP, 0.01,
			"the desktop door left BACK's shoulder at %s" % vp)
		assert_almost_eq(door.position.y, LeagueExtra.back_rect().position.y, 0.01,
			"the desktop door left BACK's top edge at %s" % vp)
		assert_almost_eq(door.size, Vector2(76.0, 32.0), 0.01,
			"the desktop door changed shape at %s" % vp)
		assert_lte(door.end.y, LeagueChrome.HEADER,
			"the desktop door left the header band at %s" % vp)
		assert_lte(door.end.x, LeagueExtra.primary_rect(vp).position.x,
			"the desktop door sits under the primary door at %s" % vp)
		assert_eq(panel.hit(door.get_center(), vp), "panel",
			"the desktop door centre does not open it at %s" % vp)
		assert_eq(panel.hit(Vector2(door.end.x + 8.0, door.get_center().y), vp), "",
			"a press beside the desktop door opened the panel at %s" % vp)


func test_a_narrow_desktop_window_keeps_the_edge_plate_door() -> void:
	var panel := LeaguePanel.new()
	var vp := Vector2(340, 260)
	assert_eq(LeagueExtra.nav_rect(vp), Rect2(),
		"a narrow desktop window still claims a header lane")
	var door := panel.tab_rect(vp)
	assert_eq(door, Rect2(LeaguePanel.TAB_MARGIN, vp.y * 0.5 - LeaguePanel.TAB_H * 0.5,
		LeaguePanel.TAB_W, LeaguePanel.TAB_H),
		"the desktop fallback door left the edge plate")
	assert_eq(panel.hit(door.get_center(), vp), "panel",
		"the desktop edge plate answers no press")


func test_a_touch_full_table_still_pans_to_its_last_column() -> void:
	var view := LeagueTableView.new()
	view.mode = LeagueTableView.FULL
	var vp := Vector2(360.0, 780.0)
	var items: Array = view.layout(vp, {"table": _chrome_table(), "rules": LeagueRules.defaults(),
		"touch": true})
	var body := LeagueBody.new()
	body.set_sheet(items, vp, true)
	assert_gt(body.max_hscroll(), 0.0, "the touch full table does not offer a sideways pan")
	body.pan_by(Vector2(1.0e7, 0.0))
	var last: Dictionary = {}
	for item in body.doors():
		if str(item["id"]) == "tbl:sort:away_ga":
			last = item
	assert_false(last.is_empty(), "the away goals column has no door")
	assert_lte((last["rect"] as Rect2).end.x, vp.x + 0.5,
		"the last column is still off the window after the pan")
	body.free()


func test_settings_single_card_ignores_display_density() -> void:
	var boxes: Array = []
	for density in [1.0, 2.0]:
		ChromeDensity.sync(ChromeDensity.BASE, null, density)
		var sheet := SettingsScreen.new()
		add_child(sheet)
		sheet.open(0.7, true, Prefs.DEFAULT_MODE, Prefs.DEFAULT_CURRENCY, false, Vector2(1600, 900))
		var card_rect: Rect2 = sheet.rect_for("card")
		assert_almost_eq(card_rect.size.x, SettingsScreen.CARD_MAX_W, 0.5,
			"the settings card lost its 560-unit cap at density %s" % str(density))
		assert_almost_eq(card_rect.position.x, (1600.0 - card_rect.size.x) * 0.5, 0.5,
			"the settings card is not centred at density %s" % str(density))
		var row: Array = [[card_rect.position, card_rect.size]]
		for mode in Prefs.MODES:
			assert_gte(sheet.rect_for("mode:" + str(mode)).size.y, 44.0,
				"mode segment fell under the tap floor at density %s" % str(density))
		for code in sheet.card.prefs.currency_codes:
			var rect: Rect2 = sheet.rect_for("currency:%s" % str(code))
			assert_gte(rect.size.y, 44.0,
				"currency segment fell under the tap floor at density %s" % str(density))
			assert_gte(rect.size.x, SettingsPrefsLayout.MIN_BUTTON_W,
				"currency segment clipped at density %s" % str(density))
		boxes.append(row)
		sheet.queue_free()
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)
	assert_eq(boxes[0], boxes[1], "the settings card box moved with display density")


func test_the_board_sheets_flow_on_the_responsive_grid() -> void:
	var viewports := [Vector2(1600, 900), Vector2(1280, 720), Vector2(913, 411),
		Vector2(411, 914)]
	var expected := [3, 2, 1, 1]
	for i in range(viewports.size()):
		var vp: Vector2 = viewports[i]
		var touch := vp.x < 980.0
		var tag := "at %s" % str(vp)
		var grid := ResponsiveGrid.layout(vp)
		var cols := int(grid["cols"])
		var cell_w := float(grid["cell_w"])
		var usable := float(grid["usable_w"])
		assert_eq(cols, expected[i], "the board grid chose wrong columns %s" % tag)
		var windows: Array = []
		for k in range(3):
			windows.append({"country": "C%d" % k, "name": "LAND %d" % k, "open": true,
				"closes_on": "2026-09-01"})
		var tview := {"date": "2026-08-20", "touch": touch, "any_open": true,
			"windows": windows, "wars": [], "recent_wars": [], "loans": [], "news": [],
			"free_agents": [], "movers": [], "pipelines": [], "corridors": []}
		var window_rows: Array = []
		for raw in LeagueTransferSheet.new().layout(vp, tview):
			if str(raw["kind"]) == "window":
				window_rows.append(raw)
		assert_eq(window_rows.size(), 3, "the transfer sheet lost windows %s" % tag)
		for k in range(window_rows.size()):
			var rect: Rect2 = (window_rows[k] as Dictionary)["rect"]
			assert_almost_eq(rect.size.x, cell_w, 0.01,
				"a transfer window lost its cell width %s" % tag)
			assert_almost_eq(rect.position.x,
				ResponsiveGrid.cell_x(k % cols, cols, cell_w), 0.01,
				"a transfer window left its column %s" % tag)
			assert_lte(rect.end.x, vp.x - 24.0 + 0.01,
				"a transfer window ran past the margin %s" % tag)
		var feed: Array = []
		for k in range(3):
			feed.append({"id": "N%d" % k, "deal_id": "D%d" % k, "headline": "H %d" % k,
				"kind": "signing"})
		var news_rows: Array = []
		for raw in LeagueNewsSheet.new().layout(vp, {"count": 3, "touch": touch,
				"feed": feed}):
			if str(raw["kind"]) == "market_row":
				news_rows.append(raw)
		assert_eq(news_rows.size(), 3, "the news sheet lost its rows %s" % tag)
		for k in range(news_rows.size()):
			var rect: Rect2 = (news_rows[k] as Dictionary)["rect"]
			assert_almost_eq(rect.size.x, cell_w, 0.01,
				"a news row lost its cell width %s" % tag)
			assert_almost_eq(rect.position.x,
				ResponsiveGrid.cell_x(k % cols, cols, cell_w), 0.01,
				"a news row left its column %s" % tag)
		var candidates: Array = []
		for k in range(3):
			candidates.append({"manager_id": "M%d" % k, "name": "Manager %d" % k,
				"club_name": "Club %d" % k, "fit": 0.8})
		var pick_view := {"date": "2026-08-20", "touch": touch, "club_id": "ENG-ARS1",
			"club_name": "Arsenal", "query": "", "shortlist": candidates,
			"unemployed": candidates, "employed": candidates}
		var field: Dictionary = {}
		var pick_rows: Array = []
		for raw in LeagueJobPickSheet.new().layout(vp, pick_view):
			if str(raw.get("id", "")) == "jobpick:filter":
				field = raw
			if str(raw.get("kind", "")) == "market_row":
				pick_rows.append(raw)
		assert_false(field.is_empty(), "the picker lost its filter %s" % tag)
		var fr: Rect2 = field["rect"]
		assert_almost_eq(fr.position.x, 24.0, 0.01, "the picker filter lost its margin %s" % tag)
		assert_almost_eq(fr.size.x, usable, 0.01,
			"the picker filter is not full width %s" % tag)
		if touch:
			assert_gte(fr.size.y, 44.0, "the touch picker filter is under 44 %s" % tag)
		assert_eq(pick_rows.size(), 9, "the picker lost rows %s" % tag)
		for k in range(pick_rows.size()):
			var rect: Rect2 = (pick_rows[k] as Dictionary)["rect"]
			assert_almost_eq(rect.size.x, cell_w, 0.01,
				"a picker row lost its cell width %s" % tag)
			assert_almost_eq(rect.position.x,
				ResponsiveGrid.cell_x(k % 3 % cols, cols, cell_w), 0.01,
				"a picker row left its column %s" % tag)
		var vacancies: Array = []
		for k in range(3):
			vacancies.append({"club_id": "ENG-ARS1", "club_name": "Arsenal %d" % k,
				"days": k + 1, "caretaker": "Caretaker", "episode": "ep%d" % k})
		var jobs_items := LeagueJobsSheet.new().layout(vp, {"touch": touch,
			"vacancies": vacancies, "pressure": [], "shortlists": [], "rumours": [],
			"moves": [], "contracts": [], "unemployed": [], "feed": []})
		var vacancy_rows: Array = []
		var vacancy_buttons: Array = []
		for raw in jobs_items:
			var item: Dictionary = raw
			if str(item.get("kind", "")) == "market_row":
				vacancy_rows.append(item)
			if str(item.get("id", "")).begins_with("jpick:"):
				vacancy_buttons.append(item)
		assert_eq(vacancy_rows.size(), 3, "the jobs sheet lost vacancies %s" % tag)
		assert_eq(vacancy_buttons.size(), 3, "the jobs sheet lost APPOINT doors %s" % tag)
		for k in range(vacancy_rows.size()):
			var rect: Rect2 = (vacancy_rows[k] as Dictionary)["rect"]
			assert_almost_eq(rect.size.x, cell_w, 0.01,
				"a vacancy row lost its cell width %s" % tag)
			assert_almost_eq(rect.position.x,
				ResponsiveGrid.cell_x(k % cols, cols, cell_w), 0.01,
				"a vacancy row left its column %s" % tag)
			var br: Rect2 = (vacancy_buttons[k] as Dictionary)["rect"]
			assert_true(rect.encloses(br), "a vacancy button left its cell %s" % tag)
			assert_almost_eq(br.position.y + br.size.y * 0.5,
				rect.position.y + rect.size.y * 0.5, 0.01,
				"a vacancy button is not centred %s" % tag)
			assert_eq(int(vacancy_rows[k].get("right_inset", 0)), 112,
				"a vacancy row lost its right inset %s" % tag)
			if touch:
				assert_gte(br.size.y, 44.0, "a touch vacancy button is under 44 %s" % tag)


func test_the_detail_badge_and_note_rows_grow_with_the_scaled_caption_role() -> void:
	var nation := {"country": "England", "name": "ENGLAND",
		"labels": ["FAST", "FULL"], "ids": ["", "full"], "chosen": 0,
		"badge": "FULL", "kind": "full", "locked": false, "lock_reason": "LOCKED",
		"has_pending": true, "next_season_label": "", "pending_note": "PENDING"}
	var view := {"touch": false, "pending_count": 1, "pending_summary": "",
		"error": "", "floor_open": "",
		"regions": [{"id": "europe", "label": "Europe", "expanded": true,
			"nations": [nation]}]}
	for density in [1.0, 2.0, 2.5]:
		ChromeDensity.sync(ChromeDensity.BASE, null, density)
		var sheet := LeagueDetailSheet.new()
		var host := Control.new()
		Engine.get_main_loop().root.add_child(host)
		host.add_child(sheet.board)
		var items: Array = sheet.layout(Vector2(1280, 720), view)
		var chip := Rect2()
		var panel := Rect2()
		var note_h := 0.0
		for raw in items:
			var item: Dictionary = raw
			if str(item.get("kind", "")) == "panel":
				panel = item["rect"]
			if str(item.get("kind", "")) == "chip" and str(item.get("label", "")) == "FULL":
				chip = item["rect"]
			if str(item.get("kind", "")) == "note" and str(item.get("label", "")) == "LOCKED":
				note_h = (item["rect"] as Rect2).size.y
		host.queue_free()
		assert_gt(chip.size.y, 0.0, "the detail badge was missing at density %s" % density)
		var box: float = ChromeRhythm.box_h(UiTypography.font(LeagueDetailBoard.CHIP_SIZE),
			LeagueDetailBoard.CHIP_SIZE)
		assert_gte(chip.size.y, box + ChromeRhythm.ROW_PAD - 0.01,
			"the detail badge crushed its caption at density %s" % density)
		assert_true(panel.encloses(chip),
			"the detail badge left its card at density %s" % density)
		assert_gte(note_h, box - 0.01,
			"the detail lock note crushed its caption at density %s" % density)
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)
