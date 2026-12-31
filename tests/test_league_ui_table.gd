extends GdToolsTest


var rig: TestLeagueUiRig


func before_all() -> void:
	rig = TestLeagueUiRig.new(self, "table")
	rig.setup()


func after_all() -> void:
	await rig.teardown()


func test_the_hub_table_calendar_and_podium_draw() -> void:
	rig.game.menus.open_menu()
	rig.open_new_league()
	await get_tree().process_frame
	rig.screen().queue_redraw()
	await get_tree().process_frame
	rig.create_season_now()
	assert_eq(rig.screen().mode, rig.MODE_HUB, "the draw walk could not create a season")
	await get_tree().process_frame
	rig.screen().queue_redraw()
	await get_tree().process_frame
	rig.press_id("table")
	await get_tree().process_frame
	rig.screen().queue_redraw()
	await get_tree().process_frame
	rig.press_id("back")
	rig.press_id("calendar")
	await get_tree().process_frame
	rig.screen().queue_redraw()
	await get_tree().process_frame
	for item in rig.screen().buttons:
		if str(item["kind"]) == "cell":
			rig.press_id(str(item["id"]))
			break
	await get_tree().process_frame
	rig.screen().queue_redraw()
	await get_tree().process_frame
	rig.press_id("back")
	var active := rig.season()
	TestSeasonMint.mark_finished(active)
	rig.screen().pages.open_season(active)
	await get_tree().process_frame
	rig.screen().queue_redraw()
	await get_tree().process_frame
	assert_eq(rig.screen().mode, rig.MODE_PODIUM, "the podium did not draw")
	rig.leave_season()
	assert_false(rig.game.menus.league_active(), "the draw walk did not leave the league")


func test_keyboard_walks_the_league_and_respects_its_limits() -> void:
	rig.open_hub()
	var before := int(rig.season().record.fixtures.played())
	assert_true(rig.screen().key(KEY_ENTER), "Enter did not press Continue")
	LeagueBusy.tick(rig.screen())
	LeagueBusy.run_to_end(rig.screen())
	assert_gte(int(rig.season().record.fixtures.played()), before, "Enter lost matches")


	assert_true(rig.screen().key(KEY_ESCAPE), "Esc was not taken by the season")
	LeagueBusy.tick(rig.screen())
	assert_true(rig.screen().key(KEY_ESCAPE), "Esc was not taken at the root")
	LeagueBusy.tick(rig.screen())
	assert_true(rig.game.menus.league_active(), "Esc opened the main menu from the league")
	assert_eq(rig.screen().mode, rig.MODE_HUB, "Esc did not land on the hub")
	rig.press_id("system")
	rig.press_id("sys:menu")
	assert_false(rig.game.menus.league_active(), "MAIN MENU left the league open")
	assert_true(rig.game.menus.active(), "MAIN MENU did not return to the main menu")
	rig.game.menus.open_menu()
	rig.open_new_league()
	for i in range(30):
		rig.screen().key(KEY_A)
	assert_lte(str(rig.screen().state.wizard["name"]).length(), 24, "the name grew past its limit")
	rig.screen().key(KEY_BACKSPACE)
	assert_true(str(rig.screen().state.wizard["name"]).length() <= 24, "backspace broke the name")
	assert_false(rig.screen().key(KEY_TAB), "an unrelated key was taken")

func test_the_month_doors_and_an_empty_day_draw() -> void:
	rig.open_hub()
	rig.press_id("calendar")
	var month := str(rig.screen().current_view()["month"])
	rig.press_id("month:-1")
	assert_ne(str(rig.screen().current_view()["month"]), month, "the previous month door did nothing")
	rig.press_id("month:1")
	assert_eq(str(rig.screen().current_view()["month"]), month, "the next month door did not come back")
	var empty_day := ""
	for item in rig.screen().buttons:
		if str(item["kind"]) == "cell" and int((item["info"] as Dictionary).get("n", 0)) == 0:
			empty_day = str(item["id"])
			break
	if empty_day != "":
		rig.press_id(empty_day)
		assert_eq(rig.screen().state.day_fixtures.size(), 0, "an empty day listed fixtures")
	await get_tree().process_frame
	rig.screen().queue_redraw()
	await get_tree().process_frame
	rig.press_id("back")

func test_a_report_with_every_event_kind_draws() -> void:
	rig.open_hub()
	var season := rig.season()
	var fx: Dictionary = season.plan()[0]
	var fixture_id := str(fx["id"])
	season.record.report.save_result(fixture_id, 2, 1, "", "", season.record.standings)
	fx = season.record.fixtures.one(fixture_id)
	assert_eq(str(fx["status"]), "played", "there is no played fixture to report")
	season.record.report.add_events([
		{"fixture_id": fixture_id, "minute": 1, "kind": "goal", "player_id": "", "club_id": str(fx["home_club_id"]), "detail": "A. Player"},
		{"fixture_id": fixture_id, "minute": 2, "kind": "assist", "player_id": "", "club_id": str(fx["home_club_id"]), "detail": "B. Player"},
		{"fixture_id": fixture_id, "minute": 3, "kind": "yellow", "player_id": "", "club_id": str(fx["away_club_id"]), "detail": "C. Player"},
		{"fixture_id": fixture_id, "minute": 4, "kind": "red", "player_id": "", "club_id": str(fx["away_club_id"]), "detail": "D. Player"},
	])
	rig.screen().pages.open_season(season)
	rig.screen().pages.show_report(fixture_id)
	assert_eq(rig.screen().mode, rig.MODE_REPORT, "the report did not open")
	await get_tree().process_frame
	rig.screen().queue_redraw()
	await get_tree().process_frame
	var kinds := {}
	for item in rig.screen().buttons:
		if str(item["kind"]) == "event":
			kinds[str((item["event"] as Dictionary).get("kind", ""))] = true
	assert_true(kinds.has("red"), "the report lost the red card")
	rig.press_id("back")
	rig.leave_season()

func test_table_rows_and_the_podium_door() -> void:
	rig.open_hub()
	rig.press_id("table")
	var club_id := ""
	for item in rig.screen().buttons:
		if str(item["kind"]) == "table_row":
			club_id = str(item["id"])
			break
	assert_true(club_id != "", "the table laid out no club rows")
	rig.press_id(club_id)
	assert_true(rig.game.wiki_host.is_open(), "a club row did not open the team page")
	rig.game.wiki_host.screen.click("back")
	assert_eq(rig.screen().mode, rig.MODE_TABLE, "the club row left the table")
	rig.press_id("back")
	assert_eq(rig.screen().mode, rig.MODE_HUB, "Back did not leave the table")
	TestSeasonMint.mark_finished(rig.season())
	rig.screen().pages.open_season(rig.season())
	assert_eq(rig.screen().mode, rig.MODE_PODIUM, "a finished season did not land on the podium")


	rig.press_id("stats")
	rig.press_id("statstab:matchdays")
	rig.press_id("stats:podium")
	assert_eq(rig.screen().mode, rig.MODE_PODIUM, "the Stats podium door did not open")
	assert_false(rig.season().summary().is_empty(), "a complete season lost its summary")
	rig.press_id("table")
	assert_eq(rig.screen().mode, rig.MODE_TABLE, "the podium table door did not open")
	rig.press_id("back")
	rig.season().save.set_status("in_progress")
	rig.screen().pages.open_season(rig.season())
	rig.leave_season()


func test_the_table_row_opens_the_club_page_and_back_returns() -> void:
	rig.open_hub()
	rig.press_id("table")
	var club_id := ""
	for item in rig.screen().buttons:
		if str(item["kind"]) == "table_row":
			club_id = str(item["id"])
			break
	assert_true(club_id != "", "the table laid out no club rows")
	rig.press_id(club_id)
	assert_true(rig.game.wiki_host.is_open(), "a table club row did not open the team page")
	var landed: Dictionary = rig.game.wiki_host.screen.current()
	assert_eq(str(landed["page"]), rig.TEAM, "the table row opened another page")
	assert_eq(str(landed["id"]), club_id.substr(5), "the table row opened another club")
	assert_false(rig.game.menus.league_active(), "the season stayed painted under the page")
	rig.game.wiki_host.screen.click("back")
	assert_true(rig.game.menus.league_active(), "Back from the page did not give the season back")
	assert_eq(rig.screen().mode, rig.MODE_TABLE, "Back from the page lost the table")
	assert_true(rig.game.paused, "the season resumed the match under it")
	rig.leave_season()
	assert_false(rig.game.menus.league_active(), "MENU did not leave the season")

func test_a_phone_table_scrolls_by_drag_wheel_pan_and_keys() -> void:
	rig.open_scroll_hub()
	var saved: float = rig.screen().ui_scale
	rig.phone_scale()
	rig.press_id("table")
	assert_true(rig.screen().body.clip_contents, "the season body does not clip its content")
	assert_gt(rig.screen().body.max_scroll(), 0.0, "the table should overflow a phone viewport")
	rig.drag(Vector2(400.0, 300.0), Vector2(400.0, 180.0))
	assert_gt(rig.screen().body.scroll, 0.0, "a finger drag did not scroll the table")
	assert_eq(rig.screen().mode, rig.MODE_TABLE, "the drag clicked through a row")
	rig.screen().body.scroll_to(0.0)
	var host = rig.game.menus.league
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	host.handle_input(wheel, Vector2(400.0, 200.0))
	assert_gt(rig.screen().body.scroll, 0.0, "a wheel notch did not scroll the table")
	rig.screen().body.scroll_to(0.0)
	var pan := InputEventPanGesture.new()
	pan.delta = Vector2(0.0, 2.0)
	host.handle_input(pan, Vector2.ZERO)
	assert_gt(rig.screen().body.scroll, 0.0, "a trackpad pan did not scroll the table")
	assert_true(rig.screen().key(KEY_END), "END was ignored")
	assert_almost_eq(rig.screen().body.scroll, rig.screen().body.max_scroll(), 0.5, "END did not reach the last row")
	assert_true(rig.screen().key(KEY_HOME), "HOME was ignored")
	assert_eq(rig.screen().body.scroll, 0.0, "HOME did not return to the top")
	assert_true(rig.screen().key(KEY_PAGEDOWN), "PAGE DOWN was ignored")
	assert_gt(rig.screen().body.scroll, 0.0, "PAGE DOWN did not scroll")
	rig.press_id("back")
	assert_eq(rig.screen().mode, rig.MODE_HUB, "BACK left the table")
	assert_eq(rig.screen().body.scroll, 0.0, "a new pose should start at the top")
	rig.screen().ui_scale = saved
	rig.screen().refresh()

func test_a_phone_table_keeps_its_head_and_names_the_rows_below() -> void:
	rig.open_scroll_hub()
	var saved: float = rig.screen().ui_scale
	rig.phone_scale()
	rig.press_id("table")
	assert_true(rig.screen().body.has_heads, "the scrollable table lost its sticky heads")
	assert_true(rig.screen().body.more_below(), "the phone table hid MORE BELOW")
	var head := Rect2()
	for item in rig.screen().buttons:
		if str(item["id"]) == "tbl:sort:points":
			head = item["rect"]
	assert_false(head == Rect2(), "the phone table laid out no points head")
	var board: TableBoard = rig.screen().sheets.book.table.board
	var at_rest: Array = board.sticky_rects()
	rig.screen().body.scroll_to(rig.screen().body.max_scroll())
	assert_false(rig.screen().body.more_below(), "the cue outlived the last row")
	var scrolled: Array = board.sticky_rects()
	for i in range(at_rest.size()):
		assert_almost_eq((scrolled[i] as Rect2).position.y - rig.screen().body.scroll,
			(at_rest[i] as Rect2).position.y, 0.5, "a head scrolled away")
	rig.press(head.get_center())
	assert_eq(rig.screen().sheets.book.table.order.key, "points", "a pinned head press did not sort")
	rig.screen().ui_scale = saved
	rig.screen().refresh()
	rig.leave_season()


func test_a_row_scrolled_into_view_is_the_one_that_opens() -> void:
	rig.open_scroll_hub()
	var saved: float = rig.screen().ui_scale
	rig.phone_scale()
	rig.press_id("table")
	var last_id := ""
	var last_bottom := 0.0
	for item in rig.screen().buttons:
		if str(item["id"]).begins_with("club:"):
			last_id = str(item["id"])
			last_bottom = (item["rect"] as Rect2).end.y
	assert_true(last_id != "", "the table laid out no clubs")
	assert_gt(last_bottom, rig.screen().body.position.y + rig.screen().body.size.y,
		"the last club should start below the fold")
	rig.screen().body.scroll_to(rig.screen().body.max_scroll())
	var target: Dictionary = {}
	for item in rig.screen().buttons:
		if str(item["id"]) == last_id:
			target = item
	assert_false(target.is_empty(), "the last club vanished after the scroll")
	if target.is_empty():
		rig.screen().ui_scale = saved
		return
	assert_lte((target["rect"] as Rect2).end.y,
		rig.screen().body.position.y + rig.screen().body.size.y + 0.5, "the last club is still under the footer")
	rig.press((target["rect"] as Rect2).get_center())
	assert_true(rig.game.wiki_host.is_open(), "the scrolled club row did not open its page")
	var landed: Dictionary = rig.game.wiki_host.screen.current()
	assert_eq(str(landed["page"]), rig.TEAM, "the scrolled row opened another page")
	assert_eq(str(landed["id"]), last_id.substr(5), "the scrolled row opened another club")
	rig.game.wiki_host.screen.click("close")
	assert_eq(rig.screen().mode, rig.MODE_TABLE, "closing the page left the table")
	rig.screen().ui_scale = saved
	rig.screen().refresh()

func test_the_body_clamps_its_scroll_to_the_content() -> void:
	var body := LeagueBody.new()
	body.size = Vector2(400.0, 200.0)
	body.content_height = 500.0
	body.scroll_by(-100.0)
	assert_eq(body.scroll, 0.0, "the body scrolled above its first row")
	body.scroll_by(10000.0)
	assert_almost_eq(body.scroll, 300.0, 0.5, "the body did not stop at its last row")
	body.free()


func test_the_table_remembers_its_mode_in_the_save() -> void:
	rig.open_scroll_hub()
	var slug := str(rig.season().save.slug)
	rig.press_id("table")
	var view = rig.screen().sheets.book.table
	assert_eq(view.mode, LeagueTableView.FULL, "a desktop sheet did not open the full table")
	var heads := 0
	for item in rig.screen().buttons:
		if str(item["kind"]) == "head":
			heads += 1
	assert_eq(heads, 22, "the full header lost a column")
	rig.press_id("tbl:mode:compact")
	assert_eq(view.mode, LeagueTableView.COMPACT, "the mode door did not switch to compact")
	var stored: Dictionary = rig.season().save.read_meta()
	assert_eq(str(stored.get("table_mode", "")), "compact", "the mode was not written to the save")
	rig.press_id("back")
	rig.season().close()
	var reopened := rig.reopen(slug)
	assert_not_null(reopened, "the save did not reopen")
	rig.screen().pages.open_season(reopened)
	rig.press_id("table")
	assert_eq(view.mode, LeagueTableView.COMPACT, "the reopened season forgot its table reading")
	heads = 0
	for item in rig.screen().buttons:
		if str(item["kind"]) == "head":
			heads += 1
	assert_eq(heads, 10, "the compact header should be #, club and the whole overall record")
	rig.press_id("back")
	rig.leave_season()


func test_a_table_header_sorts_and_keeps_the_official_place() -> void:
	rig.open_scroll_hub()
	rig.press_id("continue")
	if rig.screen().mode == rig.MODE_REPORT:
		rig.press_id("back")
	rig.press_id("table")
	rig.press_id("tbl:sort:club")
	var names: Array = []
	for item in rig.screen().buttons:
		if str(item["kind"]) == "table_row":
			var row: Dictionary = item["row"]
			names.append(str(row["club_name"]))
			assert_eq(str(item["zone"]), rig.default_zone(int(row["position"])),
				"a zone band left its official place")
	assert_eq(names.size(), 20, "the sorted table lost rows")
	var expected := names.duplicate()
	expected.sort()
	assert_eq(names, expected, "the rows are not in club order")
	rig.press_id("tbl:sort:club")
	var reversed: Array = []
	for item in rig.screen().buttons:
		if str(item["kind"]) == "table_row":
			reversed.append(str((item["row"] as Dictionary)["club_name"]))
	expected.reverse()
	assert_eq(reversed, expected, "the second tap did not reverse the sort")
	var stored: Dictionary = rig.season().save.read_meta()
	assert_eq(str(stored.get("table_sort", "")), "club", "the sort was not written to the save")
	assert_eq(str(stored.get("table_dir", "")), "desc", "the direction was not written to the save")
	rig.press_id("back")
	rig.press_id("table")
	assert_eq(rig.screen().sheets.book.table.order.key, "club", "the table forgot its sort")
	assert_eq(rig.screen().sheets.book.table.order.dir, -1, "the table forgot its direction")
	rig.press_id("back")
	rig.leave_season()


func test_the_full_table_pans_sideways_on_a_phone() -> void:
	rig.open_scroll_hub()
	var saved: float = rig.screen().ui_scale
	rig.phone_scale()
	rig.press_id("table")
	var view = rig.screen().sheets.book.table
	assert_eq(view.mode, LeagueTableView.COMPACT, "a phone did not open the compact table")
	rig.press_id("tbl:mode:full")
	assert_eq(view.mode, LeagueTableView.FULL, "the mode door did not switch to full")
	assert_gt(rig.screen().body.max_hscroll(), 0.0, "the full table should be wider than the phone")
	rig.drag(Vector2(500.0, 250.0), Vector2(300.0, 250.0))
	assert_gt(rig.screen().body.hscroll, 0.0, "a sideways drag did not pan the table")
	assert_eq(rig.screen().mode, rig.MODE_TABLE, "the sideways drag clicked through a row")
	rig.press_id("tbl:mode:compact")
	assert_eq(view.mode, LeagueTableView.COMPACT, "the mode door did not come back to compact")
	assert_eq(rig.screen().body.max_hscroll(), 0.0, "the compact table should fit the phone")
	rig.press_id("back")
	rig.screen().ui_scale = saved
	rig.screen().refresh()
	rig.leave_season()


func test_the_hub_date_reveals_its_weekday_on_hover() -> void:
	rig.open_scroll_hub()
	rig.screen().queue_redraw()
	await get_tree().process_frame
	var zone: Dictionary = {}
	for z in rig.screen().hints.zones:
		zone = z
	assert_false(zone.is_empty(), "the hub painted no date")
	var date := str(zone["date"])
	rig.screen().mouse = (zone["rect"] as Rect2).get_center()
	assert_eq(str(rig.screen().tooltip.zone_at().get("date", "")), date,
		"a hovered hub date did not reach the overlay")
	assert_eq(FixtureCalendar.day_label(date), str(rig.season().state()["day"]),
		"the hub date and the season clock disagree")
	rig.leave_season()


func _table_row(i: int) -> Dictionary:
	return {"position": i + 1, "club_id": "C%d" % i, "club_abbr": "C%d" % i,
		"club_name": "Club %d" % i, "played": 0, "won": 0, "drawn": 0, "lost": 0,
		"gf": 0, "ga": 0, "points": 0, "home_played": 0, "home_won": 0,
		"home_drawn": 0, "home_lost": 0, "home_gf": 0, "home_ga": 0,
		"away_played": 0, "away_won": 0, "away_drawn": 0, "away_lost": 0,
		"away_gf": 0, "away_ga": 0, "form": []}


func _row_item(items: Array, id: String) -> Dictionary:
	for raw in items:
		if str((raw as Dictionary).get("id", "")) == id:
			return raw
	return {}


func test_table_tabs_filter_chips_fast_tags_and_notice() -> void:
	var table := LeagueTableView.new()
	add_child(table.board)
	table.mode = LeagueTableView.COMPACT
	var vp := Vector2(1600, 900)
	table.board.size = vp
	var comps := [
		{"id": "PL", "short": "Premier League", "name": "Premier League", "detail": "full"},
		{"id": "LL", "short": "La Liga", "name": "La Liga", "detail": "fast"},
		{"id": "BL", "short": "Bundesliga", "name": "Bundesliga", "detail": "fast"},
	]
	var view := {"table": [_table_row(0), _table_row(1)], "rules": {},
		"competitions": comps, "league_tab": "PL", "detail": "fast", "fast_notice": true}
	var items: Array = table.layout(vp, view)
	for id in ["tbl:filter:all", "tbl:filter:full", "tbl:filter:fast",
			"tbl:league:PL", "tbl:league:LL", "detail:open", "rules:open"]:
		assert_false(_row_item(items, id).is_empty(), "the table lost %s" % id)
	assert_true(str(_row_item(items, "tbl:league:LL").get("label", "")).ends_with(" · FAST"),
		"the fast tab lost its FAST tag")
	assert_true(str(view.get("notice", "")).begins_with("FAST SIM ·"),
		"the fast table lost its notice")
	var detail_rect: Rect2 = _row_item(items, "detail:open")["rect"]
	var rules_rect: Rect2 = _row_item(items, "rules:open")["rect"]
	assert_lt(detail_rect.end.x, rules_rect.position.x,
		"the DETAIL button sits right of RULES")
	assert_true(table.press("tbl:filter:fast", null), "the FAST filter did not press")
	assert_eq(table.detail_filter, "fast", "the FAST filter did not select fast detail")
	items = table.layout(vp, view)
	assert_true(bool(_row_item(items, "tbl:league:LL").get("selected", false)),
		"the FAST filter did not select the La Liga tab")
	assert_true(_row_item(items, "tbl:league:PL").is_empty(),
		"the FAST filter kept the Full tab visible")
	table.detail_filter = "all"
	var narrow: Array = table.layout(Vector2(400.0, 820.0), view)
	assert_false(_row_item(narrow, "tbl:filter:all").is_empty(),
		"the narrow filter row went missing")
	assert_lt((_row_item(narrow, "tbl:filter:all")["rect"] as Rect2).end.y,
		(_row_item(narrow, "tbl:league:PL")["rect"] as Rect2).position.y,
		"the narrow filter row sits beside the tabs")
	assert_false(table.press("tbl:filter:bogus", null), "an unknown filter pressed")
	assert_true(table.press("tbl:filter:full", null), "the FULL filter did not press")
	items = table.layout(vp, view)
	assert_true(bool(_row_item(items, "tbl:filter:full").get("selected", false)),
		"the FULL filter did not select its chip")
	assert_true(_row_item(items, "tbl:league:LL").is_empty(),
		"the FULL filter kept a Fast tab visible")
	assert_true(table.press("tbl:filter:all", null), "the ALL filter did not press")
	items = table.layout(vp, view)
	assert_false(_row_item(items, "tbl:league:LL").is_empty(),
		"the ALL filter did not bring the Fast tab back")
	assert_almost_eq(LeagueTableLayout.filter_h(Vector2(400.0, 820.0), true, true), 50.0, 0.01,
		"the touch filter row height is wrong")
	table.board.queue_free()


func test_hub_filters_scope_full_first_and_auto_full() -> void:
	var plan := [
		{"id": "f1", "competition_id": "LL", "detail": "fast", "auto_full": false,
			"watched": 0, "home_club_id": "A", "away_club_id": "B"},
		{"id": "f2", "competition_id": "PL", "detail": "full", "auto_full": false,
			"watched": 0, "home_club_id": "C", "away_club_id": "D"},
		{"id": "f3", "competition_id": "LL", "detail": "fast", "auto_full": true,
			"watched": 1, "home_club_id": "E", "away_club_id": "F"},
		{"id": "f4", "competition_id": "BSA", "detail": "fast", "auto_full": true,
			"watched": 0, "home_club_id": "G", "away_club_id": "H"},
	]
	var view := {"filters": {"league": "", "interest": false}, "scope": "", "interests": []}
	var flags := LeagueHubFilters.flags(view, plan)
	assert_eq(flags["comps"], ["PL", "LL", "BSA"],
		"the hub chips did not pin Full first")
	assert_eq(str(flags["scope"]), "full", "a mixed day did not default to FULL")
	var shown := LeagueHubFilters.shown(plan, flags)
	assert_eq(shown.map(func(fx): return str(fx["id"])), ["f2", "f3", "f4"],
		"the FULL scope did not keep auto-Full fast fixtures")
	var strip := LeagueHubFilters.strip(Vector2(1600, 900), flags, plan, false, 58.0, 0.0)
	var ids: Array = []
	var labels := {}
	for item in strip["items"]:
		var row: Dictionary = item
		ids.append(str(row.get("id", "")))
		if str(row.get("kind", "")) == "choice":
			var label := str(row.get("label", ""))
			assert_false(labels.has(label), "the hub strip repeated the chip label %s" % label)
			labels[label] = true
	assert_true(ids.has("hubscope:full") and ids.has("hubscope:all"),
		"the scope chips went missing")
	assert_true(labels.has("ALL LEAGUES (4)"), "the league chip did not name ALL LEAGUES")
	view["scope"] = "all"
	flags = LeagueHubFilters.flags(view, plan)
	assert_eq(LeagueHubFilters.shown(plan, flags).size(), 4,
		"ALL did not restore the fast fixtures")
	view["scope"] = ""
	view["filters"]["league"] = "LL"
	flags = LeagueHubFilters.flags(view, plan)
	assert_eq(str(flags["scope"]), "all", "a Fast league under FULL scope did not switch scope")
	assert_eq(LeagueHubFilters.shown(plan, flags).size(), 2,
		"a Fast league chip under FULL scope emptied the list")
	view["filters"]["league"] = "PL"
	flags = LeagueHubFilters.flags(view, plan)
	assert_eq(str(flags["scope"]), "full", "a Full league broke the FULL default scope")
	assert_eq(LeagueHubFilters.shown(plan, flags).size(), 1,
		"a Full league chip under FULL scope lost its fixture")
	view["filters"]["league"] = ""
	assert_eq(LeaguePlanSheet.auto_tag(plan[2]), "FULL · WATCH",
		"a watched fast tie lost its tag")
	assert_eq(LeaguePlanSheet.auto_tag(plan[3]), "FULL · FOLLOWED",
		"a followed fast tie lost its tag")
	assert_eq(LeaguePlanSheet.auto_tag(plan[0]), "", "a plain fast tie grew a tag")
	var items: Array = LeaguePlanSheet.layout(plan, {}, 24.0, 1576.0, 80.0, false,
		Vector2(1600, 900))
	var fast_head := false
	for item in items:
		if str((item as Dictionary).get("kind", "")) == "league_head" \
				and str((item as Dictionary).get("competition", "")) == "LL":
			assert_true(bool((item as Dictionary).get("fast", false)),
				"a fast competition head lost its FAST flag")
			fast_head = true
	assert_true(fast_head, "the plan layout lost the La Liga head")


func test_phone_tables_clear_the_filter_chips_and_header_doors() -> void:
	var comps := [
		{"id": "PL", "short": "Premier League", "name": "Premier League", "detail": "full"},
		{"id": "LL", "short": "La Liga", "name": "La Liga", "detail": "fast"},
	]
	for vp in [Vector2(913.0, 411.0), Vector2(411.0, 914.0), Vector2(360.0, 780.0)]:
		var table := LeagueTableView.new()
		add_child(table.board)
		table.mode = LeagueTableView.COMPACT
		table.board.size = vp
		var view := {"table": [_table_row(0), _table_row(1)], "rules": {},
			"competitions": comps, "league_tab": "PL", "detail": "fast",
			"fast_notice": true, "touch": true}
		var items: Array = table.layout(vp, view)
		var chip: Rect2 = _row_item(items, "tbl:filter:all")["rect"]
		var head := {}
		var band := {}
		for item in items:
			var row: Dictionary = item
			if str(row.get("kind", "")) == "head" and head.is_empty():
				head = row
			elif str(row.get("kind", "")) == "band" and str(row.get("id", "")) == "":
				band = row
		assert_false(head.is_empty(), "the table lost its head at %s" % vp)
		assert_false(band.is_empty(), "the table lost its tab band at %s" % vp)
		var head_rect: Rect2 = head["rect"]
		var band_rect: Rect2 = band["rect"]
		assert_lt(chip.end.y, head_rect.position.y + 0.01,
			"the touch filter chips overlap the table head at %s" % vp)
		assert_lt(band_rect.end.y, head_rect.position.y + 0.01,
			"the tab band overlaps the table head at %s" % vp)
		assert_gt(chip.size.y, LeagueTableLayout.TAB_CHIP_H + 0.01,
			"the touch filter chip lost its 44-unit tap height at %s" % vp)
		var detail: Rect2 = _row_item(items, "detail:open")["rect"]
		var rules: Rect2 = _row_item(items, "rules:open")["rect"]
		assert_lt(detail.end.x, rules.position.x + 0.01,
			"DETAIL collides with RULES at %s" % vp)
		var guards: Array = [Rect2(24.0, 6.0, 96.0, 44.0)]
		var panel := LeaguePanel.new()
		panel.touch = true
		var nav: Rect2 = panel.tab_rect(vp)
		if nav.position.x < vp.x * 0.5:
			guards.append(nav)
		var search: Rect2 = SearchBand.door_rect(vp)
		if search.size.x > 0.0:
			guards.append(search)
		for raw in guards:
			var guard: Rect2 = raw
			assert_false(guard.intersects(detail),
				"DETAIL collides with a header door at %s" % vp)
			assert_false(guard.intersects(rules),
				"RULES collides with a header door at %s" % vp)
		table.board.queue_free()
