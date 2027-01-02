extends GdToolsTest


const DESKTOP := Vector2(1600, 900)
const PHONE := Vector2(913, 411)
const VIEWPORTS := [DESKTOP, PHONE]

var view: LeaguePanelView = null
var panel: LeaguePanel = null


func before_all() -> void:
	PLDatabase.cache_dir = TestScratch.dir("cache_test_ui_league_drawer")
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	view = LeaguePanelView.new()
	add_child(view)
	panel = LeaguePanel.new()

func after_all() -> void:
	if is_instance_valid(view):
		view.queue_free()
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _closed(vp: Vector2, touch: bool = false) -> void:
	panel.active = "hub"
	panel.touch = touch
	panel.slide = 0.0
	panel.target = 0.0
	view.sync(vp, panel, panel.active)


func _open(vp: Vector2, touch: bool = false) -> void:
	panel.active = "hub"
	panel.touch = touch
	panel.slide = 1.0
	panel.target = 1.0
	view.sync(vp, panel, panel.active)


func test_nothing_is_built_when_the_drawer_has_no_pose() -> void:
	_open(DESKTOP)
	assert_true(view.visible, "an open drawer was left hidden")
	view.sync(DESKTOP, panel, "")
	assert_false(view.visible, "a blank pose kept a drawer on screen")


func test_the_closed_tab_reads_as_a_panel_at_its_rect() -> void:
	for vp in VIEWPORTS:
		_closed(vp)
		assert_true(view.visible, "the closed tab was hidden at %s" % vp)
		assert_true(view._tab.visible, "the tab was not shown at %s" % vp)
		assert_false(view._drawer.visible, "the drawer was open while closed at %s" % vp)
		assert_false(view._scrim.visible, "a shut drawer still dimmed the sheet at %s" % vp)
		var rect: Rect2 = panel.tab_rect(vp)
		assert_eq(view._tab.position, rect.position, "the tab left its rect at %s" % vp)
		assert_eq(view._tab.size, rect.size, "the tab changed size at %s" % vp)
		for row in view._rows:
			assert_false((row["panel"] as Control).visible,
				"a nav row stayed on a shut drawer at %s" % vp)


func test_a_phone_tab_carries_its_nav_label_and_rules() -> void:
	_closed(PHONE, true)
	assert_true(view._tab_label.visible, "a phone tab lost its NAV label")
	assert_eq(view._tab_rules.size(), 3, "a phone tab lost its rules")
	for rule in view._tab_rules:
		assert_true((rule as ColorRect).visible, "a phone tab rule was hidden")
		assert_eq((rule as ColorRect).size, Vector2(LeaguePanelView.ICON, 2.0),
			"a phone tab rule changed shape")
	_open(PHONE, true)
	assert_false(view._tab.visible, "the tab stayed over an open phone drawer")


func test_a_desktop_tab_is_a_header_nav_pill() -> void:
	for vp in [Vector2(1600, 900), Vector2(1280, 720), Vector2(1024, 600), Vector2(913, 411)]:
		_closed(vp)
		var rect: Rect2 = panel.tab_rect(vp)
		assert_lte(rect.end.y, LeagueChrome.HEADER,
			"the desktop nav pill left the header band at %s" % vp)
		assert_true(view._tab_label.visible, "the desktop nav pill lost its label at %s" % vp)
		assert_eq(view._tab_label.text, "NAV", "the desktop nav pill label changed at %s" % vp)
		assert_eq(str(view._tab_label.get_meta(&"typography_role", "")), "label",
			"the desktop NAV label left the label typography role at %s" % vp)
		assert_almost_eq(view._tab_label.position.y, 0.0, 0.01,
			"the desktop NAV label lifted off its pill at %s" % vp)
		assert_almost_eq(view._tab_label.size.y, rect.size.y, 0.01,
			"the desktop NAV label does not run the pill height at %s" % vp)
		assert_gte(rect.end.x - (view._tab_label.position.x + view._tab_label.size.x), 8.0,
			"the desktop NAV label lost its right inset at %s" % vp)
		assert_gte(view._tab_label.size.x, 30.0,
			"the desktop NAV label lane is too narrow to fit at %s" % vp)
		var first: ColorRect = view._tab_rules[0]
		assert_eq(first.size, Vector2(14.0, 2.0),
			"a desktop nav pill bar changed shape at %s" % vp)
		assert_almost_eq(first.position.x, 10.0, 0.01,
			"the desktop nav pill bars left their inset at %s" % vp)
		for i in range(1, view._tab_rules.size()):
			var prev: ColorRect = view._tab_rules[i - 1]
			var rule: ColorRect = view._tab_rules[i]
			assert_true(rule.visible, "a desktop nav pill bar was hidden at %s" % vp)
			assert_eq(rule.size, first.size, "a desktop nav pill bar changed shape at %s" % vp)
			assert_almost_eq(rule.position.y - prev.position.y, 5.0, 0.01,
				"the desktop nav pill bars lost their pitch at %s" % vp)
		var last: ColorRect = view._tab_rules[view._tab_rules.size() - 1]
		assert_almost_eq(first.position.y, rect.size.y - (last.position.y + last.size.y), 0.01,
			"the desktop nav pill bars are not vertically centred at %s" % vp)
		assert_almost_eq(view._tab_label.position.x,
			first.position.x + first.size.x + 6.0, 0.01,
			"the desktop NAV label left its gap to the bars at %s" % vp)
		var box := view._tab.get_theme_stylebox("panel") as StyleBoxFlat
		assert_not_null(box, "the desktop nav pill has no plate at %s" % vp)
		if box != null:
			assert_eq(box.get_corner_radius(CORNER_TOP_LEFT), 7,
				"the desktop nav pill lost BACK's corner radius at %s" % vp)
			assert_almost_eq(box.border_color.a, 0.55, 0.01,
				"the desktop nav pill lost its gold edge at %s" % vp)
			assert_eq(box.bg_color, UiTheme.color(&"panel_light"),
				"the desktop nav pill left the light panel fill at %s" % vp)


func test_the_desktop_tab_label_follows_the_density_floor() -> void:
	TestTypographyProbe.sync(2.0)
	_closed(DESKTOP)
	assert_eq(view._tab_label.get_theme_font_size(&"font_size"), UiTypography.size(&"label"),
		"the desktop NAV label did not follow the density floor")
	assert_eq(str(view._tab_label.get_meta(&"typography_role", "")), "label",
		"the desktop NAV label lost its label role at the density floor")
	TestTypographyProbe.sync(1.0)
	_closed(DESKTOP)


func test_the_open_drawer_settles_over_its_rect() -> void:
	for vp in VIEWPORTS:
		_open(vp)
		assert_true(view._drawer.visible, "the drawer was hidden at %s" % vp)
		assert_true(view._scrim.visible, "the open drawer painted no dim at %s" % vp)
		assert_false(view._tab.visible, "the tab stayed on an open drawer at %s" % vp)
		var rect: Rect2 = panel.panel_rect(vp)
		assert_eq(view._drawer.position, rect.position, "the drawer left its rect at %s" % vp)
		assert_eq(view._drawer.size, rect.size, "the drawer changed size at %s" % vp)
		assert_eq(view._scrim.size, vp, "the dim did not cover the sheet at %s" % vp)
		assert_almost_eq(view._accent.position.x, rect.end.x - LeaguePanelView.ACCENT, 0.01,
			"the gold edge left the drawer at %s" % vp)
		assert_almost_eq(view._accent.size.y, vp.y, 0.01,
			"the gold edge did not run the sheet at %s" % vp)


func test_every_nav_row_follows_its_item_rect() -> void:
	for vp in VIEWPORTS:
		_open(vp, vp == PHONE)
		var items: Array = panel.items()
		assert_gte(view._rows.size(), items.size(), "the drawer pooled fewer rows than it shows")
		for i in range(items.size()):
			var rect: Rect2 = panel.item_rect(vp, i)
			var node := view._rows[i]["panel"] as Control
			assert_true(node.visible, "row %d was hidden at %s" % [i, vp])
			assert_almost_eq(node.position.x, rect.position.x, 0.01,
				"row %d left its rect at %s" % [i, vp])
			assert_almost_eq(node.position.y, rect.position.y, 0.01,
				"row %d left its rect at %s" % [i, vp])
			assert_almost_eq(node.size.x, rect.size.x, 0.01,
				"row %d changed size at %s" % [i, vp])
			assert_almost_eq(node.size.y, rect.size.y, 0.01,
				"row %d changed size at %s" % [i, vp])
			assert_eq((view._rows[i]["label"] as Label).text, str(items[i]["label"]),
				"row %d lost its label at %s" % [i, vp])


func test_the_news_row_sits_second_and_carries_the_unread_badge() -> void:
	var items: Array = panel.items()
	assert_eq(str(items[0]["id"]), "nav:fixtures", "CLUBS stopped being first")
	assert_eq(str(items[1]["id"]), "nav:news", "NEWS is not the second row")
	_open(DESKTOP)
	panel.news_unread = 3
	view.sync(DESKTOP, panel, panel.active)
	var row: Dictionary = view._rows[1]
	var badge := row["badge"] as Label
	var label := row["label"] as Label
	assert_true(badge.visible, "the badge stayed hidden with three unread")
	assert_eq(badge.text, "3", "the badge read another number")
	assert_almost_eq(label.size.x, panel.item_rect(DESKTOP, 1).size.x - 78.0, 0.5,
		"the label did not make room for the badge")
	panel.news_unread = 0
	view.sync(DESKTOP, panel, panel.active)
	assert_false(badge.visible, "the badge stayed visible at zero")
	assert_almost_eq(label.size.x, panel.item_rect(DESKTOP, 1).size.x - 58.0, 0.5,
		"the label kept the badge inset at zero")
	panel.news_unread = 150
	view.sync(DESKTOP, panel, panel.active)
	assert_eq(badge.text, "99+", "the badge did not cap at 99+")
	panel.news_unread = 0


func test_the_active_row_is_gold_and_the_others_are_not() -> void:
	_open(DESKTOP)
	panel.active = "table"
	view.sync(DESKTOP, panel, panel.active)
	var gold := UiTheme.color(&"gold")
	var active := false
	var quiet := false
	for row in view._rows:
		if not (row["panel"] as Control).visible:
			continue
		var box := (row["panel"] as Panel).get_theme_stylebox("panel") as StyleBoxFlat
		if box == null:
			continue
		if box.bg_color.r == gold.r and box.bg_color.g == gold.g and box.bg_color.b == gold.b \
				and box.bg_color.a > 0.0:
			active = true
			assert_true((row["accent"] as ColorRect).visible,
				"the gold row lost its accent bar")
		elif box.bg_color.a == 0.0:
			quiet = true
			assert_false((row["accent"] as ColorRect).visible,
				"a plain row kept an accent bar")
	assert_true(active, "the active row was not tinted gold")
	assert_true(quiet, "the other rows carried the active fill")


func test_every_page_reads_a_row_the_drawer_paints() -> void:
	var poses := {}
	for item in LeaguePanel.ITEMS:
		poses[str(item["pose"])] = true
	for mode in LeaguePose.METADATA:
		var reading := LeagueView.panel_reading(str(mode))
		if reading == "":
			continue
		assert_true(poses.has(reading),
			"%s reads %s but the drawer paints no such row" % [mode, reading])
	assert_eq(LeagueView.panel_reading(LeagueModes.MODE_HUB), "hub",
		"Today's Fixtures names a row the drawer does not paint")
	assert_eq(LeagueView.panel_reading(LeagueModes.MODE_REPORT), "hub",
		"a match report does not mark its parent page")


func test_todays_fixtures_marks_the_fixtures_row() -> void:
	_open(DESKTOP)
	panel.active = LeagueView.panel_reading(LeagueModes.MODE_HUB)
	view.sync(DESKTOP, panel, panel.active)
	var marked := ""
	var list: Array = panel.items()
	for i in range(list.size()):
		var row: Dictionary = view._rows[i]
		if not (row["accent"] as ColorRect).visible:
			continue
		var box := (row["panel"] as Panel).get_theme_stylebox("panel") as StyleBoxFlat
		if box != null and box.bg_color.a > 0.0:
			marked = str(list[i]["id"])
	assert_eq(marked, "nav:fixtures", "Today's Fixtures left its drawer row flat")


func test_the_open_drawer_drops_its_hold_hint_and_keeps_rows_clear_of_the_band() -> void:
	_open(DESKTOP)
	var texts: Array = []
	for child in view.get_children():
		if child is Label and (child as Label).visible:
			texts.append((child as Label).text)
	var joined := " ".join(PackedStringArray(texts))
	assert_false(joined.contains("HOLD A TEAM") or joined.contains("LONG-PRESS"),
		"the drawer kept its hold hint: %s" % joined)
	for vp in [DESKTOP, PHONE]:
		var list: Array = panel.items()
		var last: Rect2 = panel.item_rect(vp, list.size() - 1)
		var floor_y: float = StatusBarLayout.content_bottom(vp, 0.0, UiTheme.medium(), false)
		assert_lte(last.end.y, floor_y + 0.01,
			"a drawer row entered the reserved band at %s" % vp)


func test_a_shorter_nav_hides_the_rows_it_no_longer_needs() -> void:
	_open(DESKTOP)
	assert_gte(view._rows.size(), 3, "the drawer built too few rows")
	panel.europe_on = false
	panel.cups = false
	view.sync(DESKTOP, panel, panel.active)
	var items: Array = panel.items()
	for i in range(items.size(), view._rows.size()):
		assert_false((view._rows[i]["panel"] as Control).visible,
			"row %d stayed visible after the nav shrank" % i)


func test_every_row_loads_its_icon() -> void:
	_open(DESKTOP)
	for row in view._rows:
		if not (row["panel"] as Control).visible:
			continue
		var icon := row["icon"] as TextureRect
		assert_not_null(icon.texture, "a nav row lost its icon texture")
		assert_eq(icon.size, Vector2(LeaguePanelView.ICON, LeaguePanelView.ICON),
			"a nav icon changed shape")


func test_the_drawer_paints_nothing_by_hand() -> void:
	for path in ["res://scripts/ui/league_panel.gd", "res://scripts/ui/league_panel_view.gd",
			"res://scripts/ui/league_overlay.gd"]:
		var text := FileAccess.get_file_as_string(path)
		assert_false(text.is_empty(), "%s did not load" % path)
		assert_eq(text.find("func _draw("), -1, "%s still owns a _draw" % path)
		assert_eq(text.find("draw_rect"), -1, "%s still draws rectangles" % path)
const NARROW := Vector2(360, 780)
const CACHE_DIR := "cache_test_hub_filter"


class _FakeSave:
	extends RefCounted
	var fast := {}

	func is_fast(competition_id: String) -> bool:
		return bool(fast.get(competition_id, false))


class _FakeSeason:
	extends RefCounted
	var save = null


class Fake extends Control:
	class Stub extends RefCounted:
		func is_open() -> bool:
			return false

		func list_open() -> bool:
			return false

	const MODE_HUB := LeagueModes.MODE_HUB
	var mode := LeagueModes.MODE_HUB
	var sheets := LeagueSheets.new()
	var state := LeagueUiState.new()
	var touch := false
	var refreshes := 0
	var nav := LeagueNavStack.new()
	var deal_id := ""
	var season = null
	var body = null
	var pinned = null
	var search := Stub.new()
	var interest := Stub.new()
	var delete := Stub.new()
	var drag_from := Vector2(-10000, -10000)

	func _init() -> void:
		state.mode = mode

	func refresh() -> void:
		refreshes += 1


func _fx(id: String, comp: String, home: String = "", away: String = "",
		watched: int = 0) -> Dictionary:
	return {"id": id, "competition_id": comp, "matchday": 1, "kickoff": "2026-09-12",
		"kickoff_time": "15:00", "home_club_id": home, "away_club_id": away,
		"home_name": home, "away_name": away, "home_goals": 0, "away_goals": 0,
		"status": "pending", "watched": watched, "suggested": 0}


func _mixed_day() -> Array:
	return [_fx("p1", "PL", "PL-A", "PL-B", 1), _fx("p2", "PL", "PL-C", "PL-D"),
		_fx("l1", "LL", "LL-A", "LL-B"), _fx("l2", "LL", "LL-C", "LL-D"),
		_fx("l3", "LL", "LL-E", "LL-F")]


func _busy_day() -> Array:
	var plan: Array = []
	var comps := ["PL", "LL", "BL", "SA", "ER", "BSA", "APD", "LIB", "UCL"]
	for i in range(comps.size()):
		plan.append(_fx("f%d" % i, str(comps[i]), "H%d" % i, "A%d" % i))
	return plan


func _chips(items: Array) -> Dictionary:
	var out := {}
	for item in items:
		if str(item.get("kind", "")) == "choice":
			out[str(item["id"])] = item
	return out


func _rect(items: Array, id: String) -> Rect2:
	for item in items:
		if str(item.get("id", "")) == id:
			return item["rect"]
	return Rect2()


func _state(plan: Array, extra: Dictionary = {}) -> Dictionary:
	var state := {"plan": plan, "interests": [], "can_suggest": false, "date": "2026-09-12",
		"played": 0, "total": 38, "filters": {"league": "", "interest": false}}
	state.merge(extra, true)
	return state


func test_a_mixed_day_offers_counted_competition_chips() -> void:
	var plan := _mixed_day()
	var flags := LeagueHubFilters.flags(_state(plan), plan)
	assert_true(bool(flags["mixed"]), "a two-competition day did not read as mixed")
	var items: Array = LeagueHubFilters.strip(DESKTOP, flags, plan, false,
		LeagueChrome.HEADER, 0.0)["items"]
	var chips := _chips(items)
	assert_true(chips.has(LeagueHubFilters.ALL_CHIP), "a mixed day lost its ALL chip")
	assert_true(chips.has(LeagueHubFilters.ALL_CHIP + "PL"), "a mixed day lost its PL chip")
	assert_true(chips.has(LeagueHubFilters.ALL_CHIP + "LL"), "a mixed day lost its LL chip")
	assert_true(str(chips[LeagueHubFilters.ALL_CHIP]["label"]).contains("(5)"),
		"the ALL chip lost its whole-day count: %s" % chips[LeagueHubFilters.ALL_CHIP]["label"])
	assert_true(str(chips[LeagueHubFilters.ALL_CHIP + "LL"]["label"]).contains("(3)"),
		"the La Liga chip lost its count: %s" % chips[LeagueHubFilters.ALL_CHIP + "LL"]["label"])
	assert_true(bool(chips[LeagueHubFilters.ALL_CHIP]["selected"]),
		"a fresh hub did not start on ALL")
	assert_true(bool(chips[LeagueHubFilters.ALL_CHIP]["pinned"]),
		"a competition chip scrolls away with the fixtures")


func test_a_single_competition_day_hides_competition_chips() -> void:
	var plan: Array = [_fx("p1", "PL", "PL-A", "PL-B"), _fx("p2", "PL", "PL-C", "PL-D")]
	var flags := LeagueHubFilters.flags(_state(plan), plan)
	assert_false(bool(flags["mixed"]), "a one-league day read as mixed")
	assert_true(LeagueHubFilters.strip(DESKTOP, flags, plan, false, LeagueChrome.HEADER,
		0.0)["items"].is_empty(), "a one-league day drew competition chips")
	var followed := LeagueHubFilters.flags(_state(plan, {"interests": ["PL-A"]}), plan)
	var chips := _chips(LeagueHubFilters.strip(DESKTOP, followed, plan, false,
		LeagueChrome.HEADER, 0.0)["items"])
	assert_false(chips.has(LeagueHubFilters.ALL_CHIP), "a one-league day kept an ALL chip")
	assert_true(chips.has(LeagueHubFilters.INTEREST_CHIP),
		"a followed club on a one-league day raised no FOLLOWED chip")


func test_followed_combines_with_a_competition_and_can_empty_the_list() -> void:
	var plan := _mixed_day()
	var view := _state(plan, {"interests": ["LL-A"],
		"filters": {"league": "PL", "interest": true}})
	var flags := LeagueHubFilters.flags(view, plan)
	assert_eq(LeagueHubFilters.shown(plan, flags).size(), 0,
		"FOLLOWED on a league with no followed club kept a fixture")
	var items: Array = LeagueSheet.new().hub_layout(DESKTOP, view)
	var empty := ""
	for item in items:
		if str(item.get("kind", "")) == "empty":
			empty = str(item["label"])
	assert_eq(empty, "No fixtures match these filters.",
		"an empty combined filter said nothing")
	assert_false(_chips(items).is_empty(),
		"an empty combined filter dropped the chip strip")
	assert_gt(_rect(items, "continue").size.x, 0.0,
		"an empty combined filter dropped CONTINUE")
	var both := LeagueHubFilters.flags(_state(plan, {"interests": ["LL-A"],
		"filters": {"league": "LL", "interest": true}}), plan)
	var kept := LeagueHubFilters.shown(plan, both)
	assert_eq(kept.size(), 1, "FOLLOWED did not combine with the La Liga chip")
	assert_eq(str((kept[0] as Dictionary)["id"]), "l1", "the combined filter kept the wrong tie")


func test_a_filter_leaves_continue_and_the_whole_day_hint() -> void:
	var plan := _mixed_day()
	var filtered := _state(plan, {"filters": {"league": "LL", "interest": false}})
	var items: Array = LeagueSheet.new().hub_layout(DESKTOP, filtered)
	var rows := 0
	var summary := ""
	for item in items:
		if str(item.get("kind", "")) == "row":
			rows += 1
		if str(item.get("kind", "")) == "hint" \
				and str(item.get("label", "")).begins_with("SHOWING"):
			summary = str(item["label"])
	assert_eq(rows, 3, "the LL chip kept the wrong number of hub rows")
	assert_eq(summary, "SHOWING 3 OF 5 TODAY · CONTINUE PLAYS ALL",
		"the filtered hub did not name the whole-day context")
	assert_eq(LeagueSheet.body_hint(filtered), "CONTINUE OPENS THE NEXT WATCH",
		"a watched game hidden by the filter stopped naming CONTINUE")
	var quiet := _state([_fx("p1", "PL", "PL-A", "PL-B"), _fx("l1", "LL", "LL-A", "LL-B")],
		{"filters": {"league": "LL", "interest": false}})
	assert_eq(LeagueSheet.body_hint(quiet), "",
		"a filtered hub with no watch kept an instruction line")


func test_narrow_chip_labels_stay_distinct_across_every_competition() -> void:
	var labels := {}
	var rows := PLRepositoryCatalogue.shared().competitions()
	assert_eq(rows.size(), 118, "the shipped seed carries every competition")
	for row in rows:
		var cid := str(row.get("id", ""))
		var label := LeagueCompetitionLabels.competition_chip_label(row, 66.0)
		assert_false(label.strip_edges() == "", "%s has a blank narrow badge" % cid)
		assert_true(labels.get(label, "") == "",
			"%s and %s share the narrow badge %s" % [cid, labels.get(label, ""), label])
		labels[label] = cid
	assert_eq(labels.size(), rows.size(),
		"two competitions still collide on a narrow chip badge")


func test_every_competition_has_a_unique_short_code() -> void:
	var rows := PLRepositoryCatalogue.shared().competitions()
	var codes := LeagueCompetitionLabels.competition_codes()
	assert_eq(codes.size(), rows.size(), "a competition was left without a code")
	var seen := {}
	for row in rows:
		var cid := str(row.get("id", ""))
		var code := str(codes.get(cid, ""))
		assert_ne(code, "", "%s has no short code" % cid)
		assert_false(seen.has(code), "%s and %s share the code %s" % [cid, seen.get(code, ""), code])
		seen[code] = cid
		assert_eq(LeagueCompetitionLabels.competition_code(row), code,
			"%s reads a different code through the single-row lookup" % cid)
	assert_eq(LeagueCompetitionLabels.competition_code(
		{"id": "LL3", "short_name": "PRIMERA FEDERACIÓN"}),
		"LL3", "the third Spanish tier lost its authored code")
	assert_eq(LeagueCompetitionLabels.competition_code(
		{"id": "LL4", "short_name": "SEGUNDA FEDERACIÓN"}),
		"LL4", "the fourth Spanish tier lost its authored code")


func test_derived_competition_codes_are_deterministic_and_unique() -> void:
	assert_eq(LeagueCompetitionLabels.competition_code(
		{"id": "ZZ", "short_name": "SOMEWHERE"}), "SOMEW",
		"a one-word competition did not fall back to its first letters")
	assert_eq(LeagueCompetitionLabels.competition_code(
		{"id": "XX", "short_name": "PRIMERA FEDERACIÓN"}), "PF",
		"a multi-word competition did not derive its initials")
	var codes := LeagueCompetitionLabels.competition_codes([
		{"id": "AA", "short_name": "SAME NAME"},
		{"id": "BB", "short_name": "SUPER NOVA"},
		{"id": "", "short_name": "EMPTY"},
		{"id": "QZ", "short_name": ""},
	])
	assert_eq(str(codes.get("AA", "")), "SN", "the first colliding code drifted")
	assert_eq(str(codes.get("BB", "")), "SN2", "a colliding code gained no suffix")
	assert_false(codes.has(""), "an empty id took a code")
	assert_eq(str(codes.get("QZ", "")), "?", "a nameless competition lost its fallback")


func test_a_busy_day_scrolls_its_strip_instead_of_squishing_chips() -> void:
	var plan := _busy_day()
	var flags := LeagueHubFilters.flags(_state(plan), plan)
	var built: Dictionary = LeagueHubFilters.strip(NARROW, flags, plan, true,
		LeagueChrome.HEADER, 0.0)
	assert_gt(float(built["max_scroll"]), 0.0,
		"a nine-competition phone day fit without a scroll, so the chips were squished")
	for chip in _chips(built["items"]).values():
		var rect: Rect2 = chip["rect"]
		assert_gte(rect.size.y, UiTokens.TAP_H, "a strip chip is under a thumb")
		assert_gte(rect.size.x, LeagueHubFilters.CHIP_MIN_W, "a strip chip is too narrow to read")
	assert_true(bool((_chips(built["items"])[LeagueHubFilters.ALL_CHIP] as Dictionary)
		.get("in_band", false)), "a strip chip is not clipped to the pinned band")
	var scrolled: Array = LeagueHubFilters.strip(NARROW, flags, plan, true,
		LeagueChrome.HEADER, 120.0)["items"]
	assert_lt(_rect(scrolled, LeagueHubFilters.ALL_CHIP).position.x,
		_rect(built["items"], LeagueHubFilters.ALL_CHIP).position.x,
		"scrolling the strip did not shift its chips")


func test_the_strip_band_paints_only_inside_its_view() -> void:
	var plan := _mixed_day()
	var flags := LeagueHubFilters.flags(_state(plan), plan)
	var built: Dictionary = LeagueHubFilters.strip(DESKTOP, flags, plan, false,
		LeagueChrome.HEADER, 0.0)
	var strip := PinnedStrip.new()
	add_child(strip)
	strip.settle(built["items"], DESKTOP)
	var band := strip.get_node("Band") as Control
	assert_not_null(band, "the strip lost its clipped band")
	assert_true(band.clip_contents, "the strip band does not clip its chips")
	assert_eq(band.position, (built["view"] as Rect2).position, "the band left its view")
	assert_almost_eq(band.size.x, (built["view"] as Rect2).size.x, 0.01,
		"the band took the wrong width")
	assert_gt(band.get_child_count(), 0, "the band pooled no chip")
	strip.queue_free()


func test_same_day_keeps_the_filter_and_a_new_day_resets_it() -> void:
	var fake := Fake.new()
	assert_false(LeagueHubFilters.sync(fake.state, "2026-09-12"), "the first sync moved a filter")
	fake.state.hub_filter = {"league": "LL", "interest": true}
	assert_false(LeagueHubFilters.sync(fake.state, "2026-09-12"),
		"a same-day refresh reset the filter")
	assert_eq(str(fake.state.hub_filter["league"]), "LL", "a same-day refresh lost the league")
	var entry := LeagueNavStack.snapshot(fake)
	assert_eq(str((entry["hub_filter"] as Dictionary)["league"]), "LL",
		"the nav snapshot dropped the hub filter")
	var restored := Fake.new()
	LeagueNavStack.restore(restored, entry)
	assert_eq(str(restored.state.hub_filter["league"]), "LL",
		"coming back to the hub lost the league filter")
	assert_true(bool(restored.state.hub_filter["interest"]),
		"coming back to the hub lost FOLLOWED")
	assert_true(LeagueHubFilters.sync(fake.state, "2026-09-13"),
		"a new calendar day kept the old filter")
	assert_eq(str(fake.state.hub_filter["league"]), "", "a new day kept the league chip")
	assert_false(bool(fake.state.hub_filter["interest"]), "a new day kept FOLLOWED")


func test_the_hub_chip_doors_toggle_and_clear_the_filter() -> void:
	var fake := Fake.new()
	fake.state.hub_filter = {"league": "", "interest": false}
	assert_true(LeagueSeasonDoors.press(fake, LeagueHubFilters.ALL_CHIP + "LL"),
		"the LL chip took no press")
	assert_eq(str(fake.state.hub_filter["league"]), "LL", "the LL chip was not recorded")
	assert_true(LeagueSeasonDoors.press(fake, LeagueHubFilters.ALL_CHIP + "LL"),
		"the LL chip did not take a second press")
	assert_eq(str(fake.state.hub_filter["league"]), "", "the LL chip did not toggle back")
	assert_true(LeagueSeasonDoors.press(fake, LeagueHubFilters.INTEREST_CHIP),
		"FOLLOWED took no press")
	assert_true(bool(fake.state.hub_filter["interest"]), "FOLLOWED was not recorded")
	assert_true(LeagueSeasonDoors.press(fake, LeagueHubFilters.INTEREST_CHIP),
		"FOLLOWED did not take a second press")
	assert_false(bool(fake.state.hub_filter["interest"]), "FOLLOWED did not toggle off")
	fake.mode = LeagueModes.MODE_TABLE
	assert_false(LeagueSeasonDoors.press(fake, LeagueHubFilters.ALL_CHIP + "PL"),
		"a hub chip answered from another sheet")


func test_a_fast_league_chip_switches_the_scope_and_full_clears_it() -> void:
	var fake := Fake.new()
	var save := _FakeSave.new()
	save.fast = {"LL": true}
	var holder := _FakeSeason.new()
	holder.save = save
	fake.season = holder
	fake.state.hub_filter = {"league": "", "interest": false}
	fake.state.set_meta("hub_scope", "full")
	assert_true(LeagueSeasonDoors.press(fake, LeagueHubFilters.ALL_CHIP + "LL"),
		"the Fast league chip took no press")
	assert_eq(str(fake.state.hub_filter["league"]), "LL", "the Fast league chip was not recorded")
	assert_eq(str(fake.state.get_meta("hub_scope", "")), "all",
		"the Fast league chip left the FULL scope on")
	assert_true(LeagueSeasonDoors.press(fake, LeagueHubFilters.SCOPE_CHIP + "full"),
		"the FULL scope chip took no press")
	assert_eq(str(fake.state.get_meta("hub_scope", "")), "full",
		"the FULL scope chip did not stick")
	assert_eq(str(fake.state.hub_filter["league"]), "",
		"the FULL scope kept a Fast league filter active")
	assert_true(LeagueSeasonDoors.press(fake, LeagueHubFilters.ALL_CHIP + "PL"),
		"the Full league chip took no press")
	assert_eq(str(fake.state.get_meta("hub_scope", "")), "full",
		"a Full league chip disturbed the FULL scope")
	assert_eq(str(fake.state.hub_filter["league"]), "PL",
		"the Full league chip was not recorded")


func test_the_view_feeds_the_hub_its_filter_and_scroll() -> void:
	var fake := Fake.new()
	fake.state.hub_filter = {"league": "LL", "interest": true}
	fake.state.hub_scroll = 42.0
	var view: Dictionary = LeagueView.build(fake)
	assert_eq(str((view["filters"] as Dictionary)["league"]), "LL",
		"the hub view lost the league filter")
	assert_true(bool((view["filters"] as Dictionary)["interest"]),
		"the hub view lost FOLLOWED")
	assert_almost_eq(float(view["hub_scroll"]), 42.0, 0.01, "the hub view lost its strip scroll")


func test_a_wipe_resets_the_filter_and_the_strip_scroll() -> void:
	var fake := Fake.new()
	fake.state.hub_filter = {"league": "PL", "interest": true}
	fake.state.hub_scroll = 88.0
	fake.state.hub_filter_date = "2026-09-12"
	LeagueHubFilters.reset(fake.state)
	assert_eq(str(fake.state.hub_filter["league"]), "", "reset kept the league chip")
	assert_false(bool(fake.state.hub_filter["interest"]), "reset kept FOLLOWED")
	assert_eq(str(fake.state.hub_filter_date), "", "reset kept the tracked date")


func test_the_input_swipes_the_strip_only_inside_its_band() -> void:
	var fake := Fake.new()
	fake.sheets.hub.filter_max = 200.0
	fake.sheets.hub.filter_band = Rect2(24.0, LeagueChrome.HEADER, 300.0, 46.0)
	var input := LeagueScreenInput.new(fake)
	fake.drag_from = Vector2(100.0, LeagueChrome.HEADER + 10.0)
	input.scroll_by(0.0, 80.0)
	assert_almost_eq(float(fake.state.hub_scroll), 80.0, 0.01,
		"a swipe inside the band did not scroll the strip")
	fake.state.hub_scroll = 0.0
	fake.drag_from = Vector2(100.0, 700.0)
	input.scroll_by(0.0, 80.0)
	assert_almost_eq(float(fake.state.hub_scroll), 0.0, 0.01,
		"a swipe outside the band scrolled the strip")
