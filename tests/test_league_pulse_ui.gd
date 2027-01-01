extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_pulse_ui")
var CACHE_DIR := TestScratch.dir("cache_pulse_ui")
const PRISTINE := "pulse_ui_pristine.sqlite"
const SEED := 9377
const DESK := Vector2(1600, 900)
const PHONE := Vector2(411, 913)
const LANDSCAPE := Vector2(913, 411)

var opened: Array = []


class FakePages:
	var pushed := 0
	func push_page() -> void:
		pushed += 1


class FakePulseScreen extends RefCounted:
	signal club_requested(club_id: String)
	signal manager_requested(manager_id: String)
	signal entity_requested(page: String, id: String)
	var season = null
	var touch := false
	var mode := "pulse"
	var panel := LeaguePanel.new()
	var pages := FakePages.new()
	var refreshes := 0
	var input = null
	func refresh() -> void:
		refreshes += 1


func before_all() -> void:
	SeasonAdvanceConstraints.assert_on_breach = false
	JobsConstraints.assert_on_breach = false
	MarketConstraints.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var built := LeagueSeasonInterest.create("_pulse_ui_pristine", "generated", "fixture_days",
		SEED, ["PL"], false)
	assert_not_null(built, "the pulse UI pristine was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR, PRISTINE)
	built.close()
	WorldPulse.clear_cache()


func after_all() -> void:
	SeasonAdvanceConstraints.assert_on_breach = true
	JobsConstraints.assert_on_breach = true
	MarketConstraints.assert_on_breach = true
	for season in opened:
		season.close()
	opened.clear()
	WorldPulse.clear_cache()
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _fresh(name: String):
	var season := TestSeasonMint.restore(SAVE_DIR, name, PRISTINE)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	WorldPulse.clear_cache()
	return season


func _clubs() -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = 'PL' AND stub = 0 ORDER BY id;"):
		out.append(str(row["id"]))
	return out


func _player(club_id: String) -> String:
	return str(PLDatabase.row(
		"SELECT id FROM player WHERE club_id = ? ORDER BY id LIMIT 1;",
		[club_id]).get("id", ""))


func _seed_results(season, club_id: String) -> void:
	var rows := PLDatabase.rows(
		"SELECT id FROM league_fixture WHERE competition_id = 'PL' "
		+ "AND (home_club_id = ? OR away_club_id = ?) "
		+ "ORDER BY kickoff, kickoff_time, id LIMIT 4;", [club_id, club_id])
	for raw in rows:
		PLDatabase.execute(
			"UPDATE league_fixture SET status = 'played', home_goals = 1, away_goals = 0 "
			+ "WHERE id = ?;", [str((raw as Dictionary)["id"])])


func _make_brink(season, club_id: String) -> void:
	_seed_results(season, club_id)
	PLDatabase.execute(
		"UPDATE league_table SET played = 10, won = 0, drawn = 0, lost = 10, "
		+ "points = 0, gf = 2, ga = 30 WHERE club_id = ?;", [club_id])
	PLDatabase.execute(
		"UPDATE club_seat SET board_patience = 0.35, appointed_on = '2000-01-01' "
		+ "WHERE club_id = ?;", [club_id])
	PLDatabase.execute(
		"UPDATE club_finance SET reputation = (SELECT MAX(reputation) FROM club_finance "
		+ "WHERE club_id IN (SELECT id FROM club WHERE competition_id = 'PL')) "
		+ "WHERE club_id = ?;", [club_id])


func _make_form(season, club_id: String) -> String:
	var player_id := _player(club_id)
	var fixtures := PLDatabase.rows(
		"SELECT id, kickoff FROM league_fixture WHERE competition_id = 'PL' "
		+ "ORDER BY kickoff, kickoff_time, id LIMIT 3;")
	for i in range(fixtures.size()):
		PLDatabase.execute(
			"INSERT OR REPLACE INTO player_form (player_id, fixture_id, kickoff, season_index, "
			+ "rating, goals, assists, yellow, red, own_goal, result) "
			+ "VALUES (?, ?, ?, ?, 8.2, 1, 0, 0, 0, 0, 'W');",
			[player_id, str((fixtures[i] as Dictionary)["id"]),
			 str((fixtures[i] as Dictionary)["kickoff"]), season.save.season_index()])
	return player_id


func _make_crisis(season, club_id: String) -> void:
	PLDatabase.execute(
		"UPDATE club_finance SET in_arrears = 1, ffp_state = 'breach', updated_on = ?, "
		+ "season_index = ? WHERE club_id = ?;",
		[str(season.save.current_date()), season.save.season_index(), club_id])


func _craft_mix(season) -> void:
	var clubs := _clubs()
	_make_brink(season, str(clubs[0]))
	_make_brink(season, str(clubs[1]))
	_make_crisis(season, str(clubs[2]))
	_make_form(season, str(clubs[3]))
	WorldPulse.clear_cache()


func _craft_cap(season) -> void:
	var clubs := _clubs()
	for i in range(14):
		_make_brink(season, str(clubs[i]))
	_make_crisis(season, str(clubs[14]))
	_make_form(season, str(clubs[15]))
	WorldPulse.clear_cache()


func _view(season, lens: String = "world", category: String = "all",
		touch: bool = false) -> Dictionary:
	var fake := FakePulseScreen.new()
	fake.season = season
	fake.touch = touch
	fake.set_meta("pulse_lens", lens)
	fake.set_meta("pulse_category", category)
	return LeaguePulseView.build(fake, season.state(), season)


func _find_arc(view: Dictionary, family: String) -> Dictionary:
	for raw in view.get("arcs", []):
		var arc: Dictionary = raw
		if str(arc.get("family", "")) == family:
			return arc
	return {}


func _items_of(items: Array, kind: String) -> Array:
	var out: Array = []
	for item in items:
		if str((item as Dictionary).get("kind", "")) == kind:
			out.append(item)
	return out


func test_the_league_drawer_places_news_and_pulse_with_their_icons() -> void:
	var rows := LeaguePanel.rows(true)
	assert_gte(rows.size(), 3, "the drawer lost its rows")
	assert_eq(str(rows[0].get("id", "")), "nav:fixtures", "the fixtures row moved")
	assert_eq(str(rows[1].get("id", "")), "nav:news", "news is not drawer row #2")
	assert_eq(str(rows[1].get("label", "")), "NEWS", "the news row label drifted")
	assert_eq(str(rows[1].get("icon", "")), "news", "the news row lost its icon")
	assert_eq(str(rows[1].get("pose", "")), "news_hub", "the news row lost its pose")
	assert_true(ResourceLoader.exists("res://assets/ui/league/news.png"),
		"the authored news drawer icon is missing")
	assert_eq(str(rows[2].get("id", "")), "nav:pulse", "pulse is not drawer row #3")
	assert_eq(str(rows[2].get("label", "")), "PULSE", "the pulse row label drifted")
	assert_eq(str(rows[2].get("icon", "")), "pulse", "the pulse row lost its icon")
	assert_eq(str(rows[2].get("pose", "")), "pulse", "the pulse row lost its pose")
	assert_true(ResourceLoader.exists("res://assets/icons/league/pulse.png"),
		"the authored pulse drawer icon is missing")
	var panel := LeaguePanel.new()
	panel.cups = true
	panel.europe_on = true
	panel.conmebol_on = false
	var list := panel.items()
	var pulse_index := -1
	for i in range(list.size()):
		if str(list[i].get("id", "")) == "nav:pulse":
			pulse_index = i
	assert_gte(pulse_index, 0, "the drawer lost the pulse row")
	var fit_desk := LeaguePanel.metrics(DESK, list.size())
	assert_eq(int(fit_desk["cols"]), 1, "the desktop drawer folded into columns")
	var fit_phone := LeaguePanel.metrics(LANDSCAPE, list.size())
	assert_gte(int(fit_phone["cols"]), 2, "the compact phone drawer did not fold into columns")
	assert_gte(float(fit_phone["row"]), LeaguePanel.TAP_FLOOR,
		"the compact phone drawer rows dropped below the tap floor")
	panel.touch = true
	var rect := panel.item_rect(LANDSCAPE, pulse_index)
	assert_gte(rect.size.y, LeaguePanel.TAP_FLOOR, "the phone pulse row is under 44 tall")
	var fake := FakePulseScreen.new()
	fake.mode = "hub"
	LeaguePanelDoors.nav(fake, "pulse")
	assert_eq(fake.mode, LeagueModes.MODE_PULSE, "the drawer PULSE row opened another mode")
	assert_gte(fake.pages.pushed, 1, "opening PULSE did not push a page")


func test_the_pulse_pose_is_browse_only_and_registered_for_ux_vlm() -> void:
	assert_eq(LeaguePose.reading_of(LeagueModes.MODE_PULSE), "pulse",
		"the pulse pose lost its panel reading")
	assert_eq(LeaguePose.build_of(LeagueModes.MODE_PULSE), "pulse",
		"the pulse pose lost its view builder")
	assert_false(LeaguePose.primary_of(LeagueModes.MODE_PULSE),
		"the pulse pose claims a primary CONTINUE")
	var text := FileAccess.get_file_as_string("res://tools/ux_vlm/screens.yaml")
	assert_true(text.contains("- id: league-pulse"), "league-pulse is not in the screens catalogue")
	assert_true(text.contains("kind: browse"), "league-pulse is not a browse screen")
	for script in ["scripts/ui/league_pulse_sheet.gd", "scripts/ui/league_pulse_view.gd",
			"scripts/ui/pulse_board.gd", "scripts/ui/pulse_arc_card.gd",
			"scripts/ui/pulse_pill.gd", "scripts/ui/league_pulse_doors.gd"]:
		assert_true(text.contains(script), "the catalogue is missing %s" % script)
	var icons := FileAccess.get_file_as_string("res://tools/arch/arch_ui_icons.txt")
	assert_true(icons.contains("assets/icons/league/pulse.png"),
		"the pulse icon is not in the required UI icon list")


func test_the_sheet_lays_out_grid_cards_chips_and_watch_doors() -> void:
	var season = _fresh("sheet")
	_craft_mix(season)
	var view := _view(season)
	assert_eq(str(view.get("lens", "")), "world", "the default lens is not WORLD")
	assert_eq(str(view.get("category", "")), "all", "the default category is not ALL")
	assert_eq((view.get("lens_chips", []) as Array).size(), 2, "the lens chips count moved")
	assert_eq((view.get("category_chips", []) as Array).size(), 4,
		"the category chips count moved")
	var items := LeaguePulseSheet.new().layout(DESK, view)
	assert_eq(str(items[0].get("id", "")), "back", "the sheet lost its BACK door")
	assert_true(bool(items[0].get("pinned", false)), "BACK is not pinned top-left")
	var ids := []
	for item in items:
		ids.append(str((item as Dictionary).get("id", "")))
	assert_false(ids.has("continue"), "the pulse sheet carries a CONTINUE door")
	var cards := _items_of(items, "pulse_card")
	assert_eq(cards.size(), (view.get("arcs", []) as Array).size(),
		"the sheet dropped a card")
	var first_rect: Rect2 = (cards[0] as Dictionary)["rect"]
	var second_rect: Rect2 = (cards[1] as Dictionary)["rect"]
	assert_eq(first_rect.position.y, second_rect.position.y, "desktop cards lost their 2-col row")
	assert_gt(second_rect.position.x, first_rect.position.x, "the second column did not shift")
	for raw in cards:
		var card: Dictionary = raw
		var arc: Dictionary = card["arc"]
		var rect: Rect2 = card["rect"]
		assert_almost_eq(rect.size.y, PulseArcCard.measure(arc, rect.size.x, false), 0.01,
			"a card height disagreed with its measure")
	assert_true(ids.has("table"), "no club card offered its TABLE door")
	assert_true(ids.has("toggle:" + str((_find_arc(view, "club").get("next_fixture", {})
		as Dictionary).get("id", ""))), "no card carried a one-tap watch door")
	var hot_arc := _find_arc(view, "hot_seat")
	assert_true(ids.has("manager:" + str(hot_arc.get("manager_id", ""))),
		"a hot-seat card did not open its manager")
	var hot_doors := PulseArcCard.door_items(hot_arc, Rect2(0, 0, 500,
		PulseArcCard.measure(hot_arc, 500, false)), false)
	assert_eq(str((hot_doors[0] as Dictionary).get("id", "")),
		"club:" + str(hot_arc.get("club_id", "")), "the hot-seat card lost its CLUB door")
	assert_eq(str((hot_doors[0] as Dictionary).get("label", "")), "CLUB",
		"the hot-seat secondary label is not CLUB")
	var club_arc := _find_arc(view, "club")
	var club_doors := PulseArcCard.door_items(club_arc, Rect2(0, 0, 500,
		PulseArcCard.measure(club_arc, 500, false)), false)
	assert_eq(str((club_doors[0] as Dictionary).get("id", "")), "table",
		"the club card secondary door is not TABLE")
	assert_eq(PulseArcCard.primary_door(hot_arc), "manager:" + str(hot_arc.get("manager_id", "")),
		"the hot-seat primary door is not the manager page")
	assert_eq(PulseArcCard.primary_door(club_arc), "club:" + str(club_arc.get("club_id", "")),
		"the club primary door is not the club page")
	var player_arc := _find_arc(view, "player")
	assert_eq(PulseArcCard.primary_door(player_arc),
		"player:" + str(player_arc.get("player_id", "")),
		"the player primary door is not the player page")


func test_narrow_phone_chips_wrap_to_2x2_and_fit_labels() -> void:
	var season = _fresh("phone")
	_craft_mix(season)
	var view := _view(season, "world", "all", true)
	var items := LeaguePulseSheet.new().layout(PHONE, view)
	var lens_chips := []
	var cat_chips := []
	for raw in items:
		var item: Dictionary = raw
		if str(item.get("kind", "")) != "pulse_chip":
			continue
		if str(item.get("id", "")).begins_with("pulse:cat:"):
			cat_chips.append(item)
		else:
			lens_chips.append(item)
	assert_eq(lens_chips.size(), 2, "the phone lost its lens chips")
	assert_eq(cat_chips.size(), 4, "the phone lost its category chips")
	var first: Rect2 = (cat_chips[0] as Dictionary)["rect"]
	var second: Rect2 = (cat_chips[1] as Dictionary)["rect"]
	var third: Rect2 = (cat_chips[2] as Dictionary)["rect"]
	var fourth: Rect2 = (cat_chips[3] as Dictionary)["rect"]
	assert_eq(first.position.y, second.position.y, "the first phone chip row split")
	assert_gt(third.position.y, first.position.y, "the phone chips did not wrap to a second row")
	assert_eq(third.position.x, first.position.x, "the phone chip third column drifted")
	assert_eq(fourth.position.x, second.position.x, "the phone chip fourth column drifted")
	for raw in lens_chips + cat_chips:
		var item: Dictionary = raw
		var rect: Rect2 = item["rect"]
		assert_gte(rect.size.y, 44.0, "a phone chip is under 44 tall")
		var font: Font = UiTypography.font(PulsePill.SIZE)
		if font != null:
			var width: float = font.get_string_size(str(item.get("label", "")),
				HORIZONTAL_ALIGNMENT_LEFT, -1, UiTypography.size(PulsePill.SIZE)).x
			assert_lte(width, rect.size.x - 8.0,
				"a phone chip label is wider than its plate: %s" % str(item.get("label", "")))
	var desk_view := _view(season, "world", "all", false)
	var desk_items := LeaguePulseSheet.new().layout(DESK, desk_view)
	var desk_cats := []
	for raw in desk_items:
		if str((raw as Dictionary).get("kind", "")) == "pulse_chip" \
				and str((raw as Dictionary).get("id", "")).begins_with("pulse:cat:"):
			desk_cats.append(raw)
	assert_eq(desk_cats.size(), 4, "the desktop lost a category chip")
	var y0: float = ((desk_cats[0] as Dictionary)["rect"] as Rect2).position.y
	for raw in desk_cats:
		assert_eq(((raw as Dictionary)["rect"] as Rect2).position.y, y0,
			"the desktop category chips wrapped into rows")


func test_the_cap_footer_and_category_without_starvation() -> void:
	var season = _fresh("cap_ui")
	_craft_cap(season)
	var view := _view(season)
	assert_eq((view.get("arcs", []) as Array).size(), WorldPulse.CAP,
		"the world view did not cap at twelve cards")
	assert_true(bool(view.get("capped", false)), "the capped view lost its flag")
	assert_gt(int(view.get("total", 0)), WorldPulse.CAP, "the cap fixture built too few arcs")
	assert_eq(str(view.get("footer", "")), WorldPulseCopy.footer_text(int(view["total"]),
		WorldPulse.CAP), "the capped footer copy drifted")
	var items := LeaguePulseSheet.new().layout(DESK, view)
	var notes := _items_of(items, "note")
	var footer_found := false
	for raw in notes:
		if str((raw as Dictionary).get("label", "")) == str(view.get("footer", "")):
			footer_found = true
	assert_true(footer_found, "the capped footer was not laid out")
	var clubs_view := _view(season, "world", "clubs")
	assert_gte((clubs_view.get("arcs", []) as Array).size(), 1,
		"the hot-seat cap starved the clubs view")
	assert_eq(str(clubs_view.get("footer", "")), "", "a short category view kept the footer")
	var players_view := _view(season, "world", "players")
	assert_gte((players_view.get("arcs", []) as Array).size(), 1,
		"the hot-seat cap starved the players view")
	var world_caption := _view(season).get("caption", "")
	assert_true(str(world_caption).ends_with("12 ARCS"),
		"the header caption did not count the shown cards: %s" % str(world_caption))


func test_named_empty_states_and_one_tap_recovery() -> void:
	var season = _fresh("empty_ui")
	var fake := FakePulseScreen.new()
	fake.season = season
	var view := LeaguePulseView.build(fake, season.state(), season)
	assert_eq(str((view.get("empty", {}) as Dictionary).get("text", "")),
		"NO ARCS · THE WORLD IS QUIET", "the quiet world empty state drifted")
	assert_true(str(view.get("caption", "")).ends_with("QUIET"),
		"the quiet world caption did not say QUIET")
	LeaguePulseDoors.press(fake, "pulse:lens:my_teams")
	assert_eq(fake.get_meta("pulse_lens", ""), "my_teams", "the lens door did not switch")
	var follow := LeaguePulseView.build(fake, season.state(), season)
	assert_eq(str((follow.get("empty", {}) as Dictionary).get("text", "")),
		"NO FOLLOWED TEAMS · FOLLOW CLUBS OR PLAYERS TO TRACK THEIR ARCS",
		"the no-followed empty state drifted")
	var follow_items := LeaguePulseSheet.new().layout(DESK, follow)
	var buttons := _items_of(follow_items, "pulse_button")
	assert_eq(str((buttons[0] as Dictionary).get("id", "")), "pulse:teams",
		"the no-followed recovery door moved")
	assert_true(LeaguePulseDoors.press(fake, "pulse:teams"), "the teams recovery door refused")
	assert_eq(fake.mode, LeagueModes.MODE_INTEREST, "the teams recovery door did not open")
	fake.mode = LeagueModes.MODE_PULSE
	var clubs := _clubs()
	season.set_interest(str(clubs[0]), true)
	WorldPulse.clear_cache()
	fake.set_meta("pulse_lens", "my_teams")
	fake.set_meta("pulse_category", "all")
	var none := LeaguePulseView.build(fake, season.state(), season)
	assert_eq(str((none.get("empty", {}) as Dictionary).get("text", "")),
		"NO ARCS FOR YOUR TEAMS · SWITCH TO WORLD TO BROWSE ALL LEAGUES",
		"the followed-empty empty state drifted")
	assert_true(LeaguePulseDoors.press(fake, "pulse:lens:world"),
		"the view world door refused")
	var season2 = _fresh("empty_category")
	_craft_mix(season2)
	season2.set_interest(str(_clubs()[3]), true)
	WorldPulse.clear_cache()
	fake.season = season2
	fake.set_meta("pulse_lens", "my_teams")
	fake.set_meta("pulse_category", "hot_seat")
	var cat := LeaguePulseView.build(fake, season2.state(), season2)
	assert_eq(str((cat.get("empty", {}) as Dictionary).get("text", "")),
		"NO HOT SEAT ARCS RIGHT NOW", "the empty-category copy drifted")
	var cat_items := LeaguePulseSheet.new().layout(DESK, cat)
	var cat_buttons := _items_of(cat_items, "pulse_button")
	assert_eq(str((cat_buttons[0] as Dictionary).get("id", "")), "pulse:cat:all",
		"the empty-category recovery door moved")
	assert_true(LeaguePulseDoors.press(fake, "pulse:cat:all"),
		"the show-all recovery door refused")
	assert_eq(fake.get_meta("pulse_category", ""), "all", "the show-all door did not reset the filter")


func test_pulse_pills_and_cards_draw_from_controls() -> void:
	var season = _fresh("controls")
	_craft_mix(season)
	var view := _view(season)
	var card := PulseArcCard.new()
	var arc := _find_arc(view, "hot_seat")
	var width := 460.0
	var height := PulseArcCard.measure(arc, width, false)
	add_child(card)
	card.show_arc(arc, width, false)
	assert_almost_eq(card.size.y, height, 0.01, "the card size drifted from its measure")
	assert_eq((card.get_node("Badge") as Label).text, str(arc.get("badge", "")),
		"the card lost its family badge")
	assert_true((card.get_node("Headline") as Label).text.contains(
		str(arc.get("manager_name", "")).to_upper()), "the card lost its headline")
	var beats: Array = arc.get("beats", [])
	assert_true(beats.size() >= 1, "the crafted card has no beat to draw")
	assert_true((card.get_node("Beat0") as Label).text.contains(
		str(beats[0].get("text", ""))), "the card lost its first beat")
	for i in range(beats.size()):
		assert_true((card.get_node("Beat%d" % i) as Label).visible,
			"the card hid a visible beat")
	card.free()
	var board := PulseBoard.new()
	add_child(board)
	board.size = DESK
	var items := LeaguePulseSheet.new().layout(DESK, view)
	board.settle(items)
	assert_gte(board._cards.size(), 1, "the board pooled no card for the sheet")
	assert_true((board._cards[0] as PulseArcCard).visible, "the first card stayed hidden")
	var pill_on := PulsePill.new()
	add_child(pill_on)
	pill_on.show_pill("WORLD 3", true)
	var box_on := pill_on.get_theme_stylebox("panel") as StyleBoxFlat
	var ink_on := (pill_on.get_node("Text") as Label).get_theme_color("font_color")
	pill_on.show_pill("WORLD 3", false)
	var box_off := pill_on.get_theme_stylebox("panel") as StyleBoxFlat
	var ink_off := (pill_on.get_node("Text") as Label).get_theme_color("font_color")
	assert_true(box_on.bg_color != box_off.bg_color, "selected and unselected pills look alike")
	assert_true(ink_on != ink_off, "selected and unselected pill ink looks alike")
	assert_eq(box_on.border_color.a < 1.0, true, "the selected pill lost its gold accent")
	pill_on.free()
	board.free()


func test_entity_doors_and_one_tap_watch_toggle() -> void:
	var season = _fresh("entity_doors")
	_craft_mix(season)
	var fake := FakePulseScreen.new()
	fake.season = season
	var picks := {}
	fake.club_requested.connect(func(id: String) -> void: picks["club"] = id)
	fake.manager_requested.connect(func(id: String) -> void: picks["manager"] = id)
	fake.entity_requested.connect(func(page: String, id: String) -> void:
		picks[page] = id)
	var view := LeaguePulseView.build(fake, season.state(), season)
	var hot := _find_arc(view, "hot_seat")
	assert_true(LeagueDoorRegistry.press(fake, PulseArcCard.primary_door(hot)),
		"the hot-seat card body door refused")
	assert_eq(str(picks.get("manager", "")), str(hot.get("manager_id", "")),
		"the hot-seat card opened another manager")
	var club_arc := _find_arc(view, "club")
	assert_true(LeagueDoorRegistry.press(fake, PulseArcCard.primary_door(club_arc)),
		"the club card body door refused")
	assert_eq(str(picks.get("club", "")), str(club_arc.get("club_id", "")),
		"the club card opened another club")
	var player_arc := _find_arc(view, "player")
	assert_true(LeagueDoorRegistry.press(fake, PulseArcCard.primary_door(player_arc)),
		"the player card body door refused")
	assert_eq(str(picks.get("player", "")), str(player_arc.get("player_id", "")),
		"the player card opened another player")
	var next: Dictionary = hot.get("next_fixture", {})
	assert_false(next.is_empty(), "the hot-seat card has no upcoming fixture")
	var fixture_id := str(next.get("id", ""))
	assert_eq(int(season.record.fixtures.one(fixture_id)["watched"]), 0,
		"the watch fixture started watched")
	assert_true(LeagueSeasonDoors.press(fake, "toggle:" + fixture_id),
		"the one-tap watch door refused")
	assert_eq(int(season.record.fixtures.one(fixture_id)["watched"]), 1,
		"the one-tap watch door did not turn watch on")
	WorldPulse.clear_cache()
	var after := LeaguePulseView.build(fake, season.state(), season)
	var same := _by_key(after, str(hot.get("arc_key", "")))
	assert_true(str((same.get("next_fixture", {}) as Dictionary).get("label", "")).begins_with(
		"WATCHING"), "the watch door did not flip its label to WATCHING")
	assert_true(LeagueSeasonDoors.press(fake, "toggle:" + fixture_id),
		"the one-tap watch door refused its second press")
	assert_eq(int(season.record.fixtures.one(fixture_id)["watched"]), 0,
		"the one-tap watch door did not turn watch off")
	WorldPulse.clear_cache()
	var again := LeaguePulseView.build(fake, season.state(), season)
	var same_off := _by_key(again, str(hot.get("arc_key", "")))
	assert_true(str((same_off.get("next_fixture", {}) as Dictionary).get("label", "")).begins_with(
		"WATCH"), "the watch door did not flip its label back to WATCH")


func _by_key(view: Dictionary, key: String) -> Dictionary:
	for raw in view.get("arcs", []):
		var arc: Dictionary = raw
		if str(arc.get("arc_key", "")) == key:
			return arc
	return {}


func test_pulse_door_filters_are_pulse_only() -> void:
	var fake := FakePulseScreen.new()
	fake.mode = "hub"
	assert_false(LeaguePulseDoors.press(fake, "pulse:cat:clubs"),
		"a non-pulse screen took the category filter")
	fake.mode = LeagueModes.MODE_PULSE
	var before := fake.refreshes
	assert_true(LeaguePulseDoors.press(fake, "pulse:lens:my_teams"), "the lens door refused")
	assert_eq(fake.get_meta("pulse_lens", ""), "my_teams", "the lens door did not store the lens")
	assert_true(LeaguePulseDoors.press(fake, "pulse:cat:players"), "the category door refused")
	assert_eq(fake.get_meta("pulse_category", ""), "players",
		"the category door did not store the category")
	assert_gte(fake.refreshes, before + 2, "the pulse doors did not refresh")
	LeaguePulseDoors.press(fake, "pulse:lens:bogus")
	assert_eq(fake.get_meta("pulse_lens", ""), "my_teams", "an unknown lens overwrote the filter")
	LeaguePulseDoors.press(fake, "pulse:cat:bogus")
	assert_eq(fake.get_meta("pulse_category", ""), "players", "an unknown category overwrote the filter")


func test_pulse_board_keeps_doors_above_cards_after_an_empty_view() -> void:
	var season = _fresh("board_layers")
	var sheet := LeaguePulseSheet.new()
	var board := PulseBoard.new()
	add_child(board)
	board.size = DESK
	board.settle(sheet.layout(DESK, _view(season, "my_teams", "all")))
	assert_eq((board._cards as Array).size(), 0, "the quiet view pooled a card")
	_craft_mix(season)
	board.settle(sheet.layout(DESK, _view(season, "world", "all")))
	assert_gte((board._cards as Array).size(), 1, "the world view pooled no card")
	var card := board._cards[0] as PulseArcCard
	var layer := card.get_parent() as Node
	assert_eq(layer.get_index(), 0, "the card layer does not draw beneath the pills")
	assert_lt(layer.get_index(), (board._buttons[1] as Node).get_index(),
		"the card layer draws over its own door button")
	board.free()


func test_the_pulse_arc_grid_follows_the_responsive_grid() -> void:
	var season = _fresh("grid_pulse")
	_craft_mix(season)
	var view := _view(season)
	var arcs: Array = view.get("arcs", [])
	assert_gte(arcs.size(), 3, "the grid probe built too few arcs")
	var viewports := [DESK, Vector2(1280, 720), LANDSCAPE, PHONE]
	var expected := [3, 2, 1, 1]
	var seen: Array = []
	for density in [1.0, 2.0]:
		TestUiGridProbe.sync(density)
		var per_density: Array = []
		for i in range(viewports.size()):
			var vp: Vector2 = viewports[i]
			var tag := "at %s density %s" % [str(vp), str(density)]
			var v := view.duplicate(true)
			v["touch"] = vp.x < 980.0
			var items := LeaguePulseSheet.new().layout(vp, v)
			var grid := TestUiGridProbe.layout(vp)
			var cols := int(grid["cols"])
			var cell_w := float(grid["cell_w"])
			assert_eq(cols, expected[i], "the pulse grid chose wrong columns %s" % tag)
			var cards := _items_of(items, "pulse_card")
			assert_eq(cards.size(), arcs.size(), "the pulse grid lost a card %s" % tag)
			for j in range(cards.size()):
				var item: Dictionary = cards[j]
				var rect: Rect2 = item["rect"]
				assert_almost_eq(rect.size.x, cell_w, 0.01,
					"a pulse card width drifted %s" % tag)
				assert_almost_eq(rect.position.x,
					TestUiGridProbe.cell_x(j % cols, cols, cell_w), 0.01,
					"a pulse card left its column %s" % tag)
				assert_lte(rect.end.x, vp.x - 24.0 + 0.01,
					"a pulse card ran past the margin %s" % tag)
				for raw in PulseArcCard.door_items(item["arc"] as Dictionary, rect,
						bool(v["touch"])):
					assert_true(rect.encloses((raw as Dictionary)["rect"] as Rect2),
						"a pulse door left its card %s" % tag)
			for a in range(cards.size()):
				for b in range(a + 1, cards.size()):
					assert_false(((cards[a] as Dictionary)["rect"] as Rect2).intersects(
						(cards[b] as Dictionary)["rect"] as Rect2),
						"two pulse cards overlap %s" % tag)
			per_density.append([cols, cell_w,
				((cards[0] as Dictionary)["rect"] as Rect2).position.x])
		seen.append(per_density)
	TestUiGridProbe.sync(1.0)
	assert_eq(seen[0], seen[1], "the pulse grid columns moved with display density")


func test_the_league_networks_screen_is_registered_for_ux_vlm() -> void:
	assert_eq(LeaguePose.reading_of("networks"), "transfers",
		"the networks pose lost its reading")
	assert_eq(LeaguePose.build_of("networks"), "networks",
		"the networks pose lost its view builder")
	assert_false(LeaguePose.primary_of("networks"),
		"the networks pose claims a primary CONTINUE")
	var sheets := LeagueSheets.new()
	assert_true(sheets.has_sheet("networks"), "the networks sheet is not registered")
	assert_true(LeagueViewBuilders.BUILDERS.has("networks"),
		"the networks view builder is not registered")
	var text := FileAccess.get_file_as_string("res://tools/ux_vlm/screens.yaml")
	assert_true(text.contains("- id: league-networks"),
		"league-networks is not in the screens catalogue")
	assert_true(text.contains("title: Club Networks"),
		"league-networks lost its catalogue title")
	assert_true(text.contains("kind: browse"), "league-networks is not a browse screen")
	for script in ["scripts/ui/league_networks_sheet.gd", "scripts/ui/league_networks_view.gd",
			"scripts/ui/league_board_sheet.gd", "scripts/ui/league_market_pager.gd",
			"scripts/ui/market_board.gd", "scripts/ui/market_board_rows.gd"]:
		assert_true(text.contains(script), "the catalogue is missing %s" % script)
