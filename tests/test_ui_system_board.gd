extends GdToolsTest


const DESKTOP := Vector2(1600, 900)
const PHONE := Vector2(913, 411)
const VIEWPORTS := [DESKTOP, PHONE]

var sheet := LeagueSystemSheet.new()
var chrome := LeagueChromeView.new()
var hints := DateHints.new()


func before_all() -> void:
	add_child(sheet.board)
	add_child(chrome)


func after_all() -> void:
	if is_instance_valid(sheet.board):
		sheet.board.queue_free()
	if is_instance_valid(chrome):
		chrome.queue_free()


func _view(extra: Dictionary = {}) -> Dictionary:
	var view := {"naming": false, "save_name": "", "name": "My League", "date": "2026-09-05", "touch": false, "focus": ""}
	view.merge(extra, true)
	return view


func _open(vp: Vector2, payload: Dictionary) -> Array:
	sheet.board.size = vp
	return sheet.layout(vp, payload)


func _of_kind(items: Array, kind: String) -> Array:
	var out: Array = []
	for item in items:
		if str(item.get("kind", "")) == kind:
			out.append(item)
	return out


func _shown(pool: Array) -> Array:
	var out: Array = []
	for node in pool:
		if (node as Control).visible:
			out.append(node)
	return out


func test_every_row_lands_on_its_layout_rect() -> void:
	for vp in VIEWPORTS:
		var items := _open(vp, _view())
		var rows := _of_kind(items, "row")
		var shown := _shown(sheet.board._rows)
		assert_eq(rows.size(), LeagueSystemSheet.ACTIONS.size(),
			"the System sheet lost an action at %s" % vp)
		assert_eq(shown.size(), rows.size(), "an action row lost its Control at %s" % vp)
		for i in range(rows.size()):
			var rect: Rect2 = (rows[i] as Dictionary)["rect"]
			var node := shown[i] as Control
			assert_true(node.position.is_equal_approx(rect.position),
				"row %d left its rect at %s" % [i, vp])
			assert_true(node.size.is_equal_approx(rect.size),
				"row %d lost its size at %s" % [i, vp])


func test_a_row_reads_its_action_and_hint() -> void:
	var items := _open(DESKTOP, _view())
	var row: Dictionary = _of_kind(items, "row")[0]
	var panel := _shown(sheet.board._rows)[0] as Panel
	assert_eq((panel.get_node("Label") as Label).text, str(row["label"]),
		"the row lost its action label")
	assert_eq((panel.get_node("Hint") as Label).text, str(row["hint"]),
		"the row lost its hint")
	assert_eq((panel.get_node("Label") as Label).get_theme_font_size("font_size"),
		maxi(UiTheme.font_size(&"TypeLead"), ChromeDensity.min_units()),
		"the row lost its readable label")
	var style := panel.get_theme_stylebox("panel") as StyleBoxFlat
	assert_eq(style.bg_color, UiTheme.color(&"panel"), "the row left its panel ground")


func test_a_naming_sheet_reads_its_field_and_doors() -> void:
	var items := _open(DESKTOP, _view({"naming": true, "save_name": "My copy"}))
	assert_eq(_of_kind(items, "field").size(), 1, "SAVE AS drew no field")
	var doors := _of_kind(items, "button")
	assert_eq(doors.size(), 3, "SAVE AS lost a door")
	assert_true(sheet.board._field.visible, "the field stayed hidden")
	assert_eq(sheet.board._value.text, "My copy", "the field lost the suggested name")
	assert_eq(sheet.board._caption.text, "SAVE NAME", "the field lost its caption")
	assert_eq(_shown(sheet.board._doors).size(), 2, "a door lost its Control")
	var save := _shown(sheet.board._doors)[0] as Panel
	var cancel := _shown(sheet.board._doors)[1] as Panel
	assert_eq((save.get_node("Text") as Label).text, "SAVE", "SAVE lost its label")
	assert_eq((cancel.get_node("Text") as Label).text, "CANCEL", "CANCEL lost its label")
	var lit := save.get_theme_stylebox("panel") as StyleBoxFlat
	assert_eq(lit.bg_color, UiTheme.color(&"gold"), "the primary door left its gold")
	var dim := cancel.get_theme_stylebox("panel") as StyleBoxFlat
	assert_eq(dim.bg_color, UiTheme.color(&"panel_light"), "CANCEL left its panel")


func test_the_caret_only_shows_while_the_field_holds_focus() -> void:
	_open(DESKTOP, _view({"naming": true, "save_name": "My copy"}))
	assert_false(sheet.board._caret.visible, "a resting field drew a caret")
	_open(DESKTOP, _view({"naming": true, "save_name": "My copy",
		"focus": LeagueFieldFocus.SYSTEM}))
	assert_true(sheet.board._caret.visible, "a focused field drew no caret")
	assert_gte(sheet.board._caret.size.y, 1.0, "the caret collapsed to nothing")
	_open(DESKTOP, _view({"naming": true}))
	assert_false(sheet.board._caret.visible, "the caret outlived the focus")


func test_the_board_keeps_its_status_and_error_off_the_rows() -> void:
	var items := _open(DESKTOP, _view({"naming": true}))
	var top: float = 9999.0
	for item in items:
		if str(item.get("kind", "")) == "row":
			top = minf(top, (item["rect"] as Rect2).position.y)
	assert_gt(top, LeagueSystemSheet.HEADER + 26.0,
		"a naming sheet did not leave room for its status line")


func test_a_second_layout_reuses_the_pool() -> void:
	_open(DESKTOP, _view({"naming": true, "save_name": "My copy"}))
	var nodes: int = sheet.board.get_child_count()
	_open(DESKTOP, _view())
	assert_eq(sheet.board.get_child_count(), nodes, "a second layout minted new Controls")
	assert_false(sheet.board._field.visible, "a naming-free sheet kept its field")
	assert_false(sheet.board._caption.visible, "a naming-free sheet kept its caption")
	assert_eq(_shown(sheet.board._doors).size(), 0, "a naming-free sheet kept a door")


func test_the_board_stays_inside_both_viewports() -> void:
	for vp in VIEWPORTS:
		_open(vp, _view({"naming": true, "save_name": "My copy"}))
		var controls: Array = []
		controls.append_array(_shown(sheet.board._rows))
		controls.append_array(_shown(sheet.board._doors))
		controls.append(sheet.board._field)
		for node in controls:
			var rect: Rect2 = (node as Control).get_rect()
			assert_true(rect.position.x >= 0.0 and rect.end.x <= vp.x + 0.5,
				"a Control crossed the viewport edge at %s: %s" % [vp, rect])


func _paint(view: Dictionary, vp: Vector2 = DESKTOP) -> void:
	var sheet_paint := LeagueSystemSheet.new()
	hints.clear()
	chrome.size = vp
	chrome.begin()
	chrome.rect(Rect2(Vector2.ZERO, vp), Color(0.008, 0.014, 0.018, 0.94))
	var fonts: Dictionary = UiChrome.fonts()
	sheet_paint.draw_chrome(chrome, vp, fonts, view, hints)
	chrome.end()


func _visible() -> Array:
	var out: Array = []
	for child in chrome.get_children():
		var node := child as Control
		if node != null and node.visible:
			out.append(node)
	return out


func _labels() -> Array:
	var out: Array = []
	for child in _visible():
		if child is Label:
			out.append((child as Label).text)
	return out


func test_the_chrome_view_emits_controls_instead_of_painting_the_canvas() -> void:
	_paint({"name": "Alpha", "date": "2026-08-15", "touch": false})
	assert_gt(_labels().size(), 0, "the chrome emitted no top-band labels")
	assert_gt(_visible().size(), 0, "the chrome emitted no controls at all")


func test_the_header_reads_the_title_the_back_door_and_the_hairline() -> void:
	_paint({"name": "Alpha", "date": "2026-08-15", "touch": false})
	var joined := "\n".join(PackedStringArray(_labels()))
	assert_true(joined.contains("SYSTEM"), "the header lost its title")
	assert_true(joined.contains("BACK"), "the header lost its BACK door")
	var rule := false
	for child in _visible():
		if child is ColorRect and is_equal_approx((child as ColorRect).size.y, 1.0):
			rule = true
	assert_true(rule, "the header dropped its hairline")


func test_the_back_door_is_identical_at_desktop_and_phone() -> void:
	for vp in [DESKTOP, PHONE]:
		_paint({"name": "Alpha", "date": "2026-08-15", "touch": vp == PHONE}, vp)
		assert_true("\n".join(PackedStringArray(_labels())).contains("BACK"),
			"the back door vanished at %s" % vp)


func test_the_load_sheet_covers_the_pitch_with_an_opaque_veil() -> void:
	var load_sheet := LeagueLoadSheet.new()
	hints.clear()
	chrome.size = DESKTOP
	chrome.begin()
	chrome.rect(Rect2(Vector2.ZERO, DESKTOP), Color(0.008, 0.014, 0.018, 0.94))
	load_sheet.draw_load_chrome(chrome, DESKTOP, UiChrome.fonts(), {"touch": false}, hints)
	chrome.end()
	var veil := false
	for child in _visible():
		if child is ColorRect:
			var rect := child as ColorRect
			if rect.size.is_equal_approx(DESKTOP) and is_equal_approx(rect.color.a, 1.0):
				veil = true
	assert_true(veil, "the load sheet left the match pitch showing through")


func test_a_repaint_reuses_the_same_pooled_nodes() -> void:
	_paint({"name": "Alpha", "date": "2026-08-15", "touch": false})
	var before := _visible().size()
	_paint({"name": "Alpha", "date": "2026-08-15", "touch": false})
	assert_eq(_visible().size(), before, "a repeat repaint grew the control pool")


func test_the_action_rows_follow_the_shared_grid() -> void:
	var cases := [
		[Vector2(1600, 900), 3],
		[Vector2(1649, 900), 3],
		[Vector2(1280, 720), 2],
		[Vector2(1024, 600), 2],
		[Vector2(913, 411), 1],
		[Vector2(411, 914), 1],
	]
	for density in [1.0, 2.0]:
		ChromeDensity.sync(ChromeDensity.BASE, null, density)
		for entry in cases:
			var vp: Vector2 = entry[0]
			var usable := ResponsiveGrid.usable_width(vp)
			var cols: int = ResponsiveGrid.columns(usable)
			var cell_w: float = ResponsiveGrid.cell_width(usable, cols)
			assert_eq(cols, int(entry[1]),
				"System chose the wrong column count at %s density %s" % [vp, density])
			var items := _open(vp, _view())
			var rows := _of_kind(items, "row")
			assert_eq(rows.size(), LeagueSystemSheet.ACTIONS.size(),
				"the grid lost an action at %s" % vp)
			for i in range(rows.size()):
				var rect: Rect2 = (rows[i] as Dictionary)["rect"]
				assert_almost_eq(rect.position.x,
					ResponsiveGrid.cell_x(i, cols, cell_w, ResponsiveGrid.GUTTER, 24.0), 0.01,
					"row %d left its grid column at %s density %s" % [i, vp, density])
				assert_almost_eq(rect.size.x, cell_w, 0.01,
					"row %d left its grid cell at %s density %s" % [i, vp, density])
				assert_lte(rect.end.x, vp.x - 24.0 + 0.01,
					"row %d crossed the right margin at %s density %s" % [i, vp, density])
				if i % cols == 0:
					continue
				var prior: Rect2 = (rows[i - 1] as Dictionary)["rect"]
				assert_eq(rect.position.y, prior.position.y,
					"row %d wrapped early at %s density %s" % [i, vp, density])
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)


func test_naming_mode_fills_the_width_and_splits_its_doors() -> void:
	for vp in [Vector2(1600, 900), Vector2(1280, 720), Vector2(411, 914)]:
		var items := _open(vp, _view({"naming": true, "save_name": "Copy"}))
		var field: Rect2 = (_of_kind(items, "field")[0] as Dictionary)["rect"]
		var usable := ResponsiveGrid.usable_width(vp)
		assert_almost_eq(field.position.x, 24.0, 0.01, "SAVE NAME left the margin at %s" % vp)
		assert_almost_eq(field.size.x, usable, 0.01, "SAVE NAME left the usable width at %s" % vp)
		var save: Dictionary = {}
		var cancel: Dictionary = {}
		for item in _of_kind(items, "button"):
			if str(item["id"]) == "sys:commit":
				save = item
			elif str(item["id"]) == "sys:cancel":
				cancel = item
		var half := ResponsiveGrid.cell_width(usable, 2)
		assert_eq((save["rect"] as Rect2).position.x, 24.0, "SAVE left the left margin at %s" % vp)
		assert_almost_eq((save["rect"] as Rect2).size.x, half, 0.01,
			"SAVE did not take its half cell at %s" % vp)
		assert_almost_eq((cancel["rect"] as Rect2).position.x,
			ResponsiveGrid.cell_x(1, 2, half, ResponsiveGrid.GUTTER, 24.0), 0.01,
			"CANCEL did not start in the second cell at %s" % vp)
		assert_almost_eq((cancel["rect"] as Rect2).size.x, half, 0.01,
			"CANCEL did not take its half cell at %s" % vp)
		assert_almost_eq((cancel["rect"] as Rect2).end.x, vp.x - 24.0, 0.01,
			"CANCEL left the right margin at %s" % vp)


func test_naming_controls_meet_the_touch_floor_on_phones() -> void:
	for vp in [Vector2(913, 411), Vector2(411, 914)]:
		var items := _open(vp, _view({"naming": true, "save_name": "Copy", "touch": true}))
		var field: Rect2 = (_of_kind(items, "field")[0] as Dictionary)["rect"]
		assert_gte(field.size.y, UiChrome.TAP_H,
			"the SAVE NAME field is under the touch floor at %s" % vp)
		for item in _of_kind(items, "button"):
			var door: Rect2 = (item as Dictionary)["rect"]
			assert_gte(door.size.y, UiChrome.TAP_H,
				"%s is under the touch floor at %s" % [str(item.get("id", "")), vp])
		for item in _of_kind(items, "row"):
			var row: Rect2 = (item as Dictionary)["rect"]
			assert_gte(row.size.y, UiChrome.TAP_H,
				"%s is under the touch floor at %s" % [str(item.get("id", "")), vp])


func test_rows_and_naming_controls_stay_contained_across_densities() -> void:
	var profiles := [
		{"name": "desktop_1x", "scale": ChromeDensity.BASE, "density": 1.0, "vp": Vector2(1600, 900)},
		{"name": "retina_2x", "scale": 1.0, "density": 2.0, "vp": Vector2(1651, 900)},
		{"name": "phone_dense", "scale": 2.19, "density": 2.625, "vp": Vector2(913, 411)},
	]
	for profile in profiles:
		ChromeDensity.sync(float(profile["scale"]), null, float(profile["density"]))
		var vp: Vector2 = profile["vp"]
		for naming in [false, true]:
			_open(vp, _view({"naming": naming, "save_name": "My copy",
				"focus": LeagueFieldFocus.SYSTEM if naming else ""}))
			var label := (sheet.board._rows[0] as Panel).get_node("Label") as Label
			var hint := (sheet.board._rows[0] as Panel).get_node("Hint") as Label
			assert_eq(label.get_theme_font_size("font_size"),
				maxi(UiTheme.font_size(&"TypeLead"), ChromeDensity.min_units()),
				"row label size drifted at %s" % profile["name"])
			assert_eq(hint.get_theme_font_size("font_size"),
				maxi(UiTheme.font_size(&"TypeCaption"), ChromeDensity.min_units()),
				"row hint size drifted at %s" % profile["name"])
			assert_eq(UiRobotAudit.check_label_containment("league-system", sheet.board).size(), 0,
				"label escaped its panel at %s naming=%s" % [profile["name"], naming])
			assert_eq(UiRobotAudit.check_clipped_labels("league-system", sheet.board).size(), 0,
				"label clipped at %s naming=%s" % [profile["name"], naming])
			assert_eq(UiRobotAudit.check_overlaps("league-system", [],
				UiRobotAudit.collect_sibling_labels(sheet.board)).size(), 0,
				"sibling labels overlapped at %s naming=%s" % [profile["name"], naming])
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)
