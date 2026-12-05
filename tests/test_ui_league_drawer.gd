extends GdToolsTest


const DESKTOP := Vector2(1600, 900)
const PHONE := Vector2(913, 411)
const VIEWPORTS := [DESKTOP, PHONE]

var view: LeaguePanelView = null
var panel: LeaguePanel = null


func before_all() -> void:
	view = LeaguePanelView.new()
	add_child(view)
	panel = LeaguePanel.new()

func after_all() -> void:
	if is_instance_valid(view):
		view.queue_free()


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
			assert_eq(node.position, rect.position, "row %d left its rect at %s" % [i, vp])
			assert_eq(node.size, rect.size, "row %d changed size at %s" % [i, vp])
			assert_eq((view._rows[i]["label"] as Label).text, str(items[i]["label"]),
				"row %d lost its label at %s" % [i, vp])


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


func test_the_footer_speaks_the_verb_its_pointer_owns() -> void:
	assert_eq(LeaguePanelView.footer_hint(false), "HOLD A TEAM NAME TO MARK IT",
		"a desktop footer told a mouse user to long-press")
	assert_eq(LeaguePanelView.footer_hint(true), "LONG-PRESS A TEAM NAME TO MARK IT",
		"a phone footer dropped its long-press word")
	_open(DESKTOP)
	assert_eq(view._footer.text, "HOLD A TEAM NAME TO MARK IT",
		"the open desktop drawer kept the long-press footer")
	_open(PHONE, true)
	assert_eq(view._footer.text, "LONG-PRESS A TEAM NAME TO MARK IT",
		"the open phone drawer lost its long-press footer")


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
