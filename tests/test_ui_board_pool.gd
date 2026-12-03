extends GdToolsTest


const POOL := "scripts/ui/board_pool.gd"

const BOARDS := [
	"scripts/ui/cup_draw_board.gd",
	"scripts/ui/cup_list.gd",
	"scripts/ui/cup_tie_list.gd",
	"scripts/ui/interest_board.gd",
	"scripts/ui/league_body.gd",
	"scripts/ui/league_calendar_board.gd",
	"scripts/ui/league_europe_body.gd",
	"scripts/ui/league_panel_view.gd",
	"scripts/ui/market_board.gd",
	"scripts/ui/pinned_strip.gd",
	"scripts/ui/plan_row_strip.gd",
	"scripts/ui/report_board.gd",
	"scripts/ui/result_card.gd",
	"scripts/ui/result_event_list.gd",
	"scripts/ui/start_board.gd",
	"scripts/ui/stats_board.gd",
	"scripts/ui/system_board.gd",
	"scripts/ui/table_board.gd",
]


func test_the_board_pool_is_the_only_copy() -> void:
	var text := FileAccess.get_file_as_string(POOL)
	assert_false(text.is_empty(), "the board pool module did not load")
	for helper in [
		"static func hide_tail(",
		"static func plate(",
		"static func leaf(",
		"static func league_badges(",
		"static func chip(",
		"static func chip_at(",
		"static func pool(",
		"static func texted(",
		"static func rule(",
		"static func centred(",
		"static func at(",
		"static func text(",
	]:
		assert_true(text.contains(helper), "the board pool module lost %s" % helper)
	for path in BOARDS:
		var board := FileAccess.get_file_as_string(path)
		assert_false(board.is_empty(), "%s did not load" % path)
		for helper in ["func _hide_from(", "func _box(", "func _text(", "_league_badge"]:
			assert_eq(board.find(helper), -1, "%s still copies %s" % [path, helper])
	var start := FileAccess.get_file_as_string("scripts/ui/start_board.gd")
	for helper in ["BoardPool.pool(", "BoardPool.at(", "BoardPool.leaf(", "BoardPool.hide_tail("]:
		assert_true(start.contains(helper), "start_board stopped pooling through %s" % helper)
	var ties := FileAccess.get_file_as_string("scripts/ui/cup_tie_list.gd")
	assert_eq(ties.find("func _rule("), -1, "cup_tie_list still builds its own hairline")


func test_the_league_badges_join_names_behind_a_uefa_toggle() -> void:
	assert_eq(BoardPool.league_badges("PL"), PLRepository.shared().competition_name("PL"),
		"the badge lost its single competition")
	assert_eq(BoardPool.league_badges(""), "PL", "an empty badge lost its fallback")
	var both := BoardPool.league_badges("PL", "on")
	for cid in LeagueUefa.IDS:
		assert_true(both.contains(str(cid)), "the badge dropped uefa %s" % str(cid))
	assert_true(both.begins_with(PLRepository.shared().competition_name("PL")),
		"the badge put uefa ahead of the domestic league")


func test_the_tail_hides_only_the_unused_pool() -> void:
	var pool: Array = [Control.new(), Control.new(), Panel.new()]
	BoardPool.hide_tail(pool, 1)
	assert_true((pool[0] as Control).visible, "the used head was hidden")
	assert_false((pool[1] as Control).visible, "the tail kept an unused node")
	assert_false((pool[2] as Control).visible, "the tail kept its last node")
	BoardPool.hide_tail(pool, 0)
	assert_false((pool[0] as Control).visible, "an empty pool kept its head")
	(pool[2] as Control).visible = true
	BoardPool.hide_tail(pool, 3)
	assert_true((pool[2] as Control).visible, "a full pool hid its tail")
	for node in pool:
		(node as Control).free()


func test_the_plate_keeps_the_corner_and_border() -> void:
	var box := BoardPool.plate(Color.BLACK, 6, Color.WHITE)
	assert_eq(box.bg_color, Color.BLACK, "the plate lost its fill")
	assert_eq(box.corner_radius_top_left, 6, "the plate lost its radius")
	assert_eq(box.border_width_left, 1, "the plate lost its default edge")
	assert_eq(box.border_color, Color.WHITE, "the plate lost its edge colour")
	var plain := BoardPool.plate(Color.RED, 3, Color.GREEN, 0)
	assert_eq(plain.border_width_left, 0, "the plate drew an edge at width zero")


func test_the_leaf_pools_one_labelled_control() -> void:
	var pool: Array = []
	var host := Control.new()
	add_child(host)
	var leaf := BoardPool.leaf(pool, host, 0, "Caption", 11, true, &"dim")
	assert_eq(leaf.name, "Caption0", "the leaf lost its pool name")
	assert_eq(leaf.get_parent(), host, "the leaf lost its parent")
	assert_eq(leaf.get_theme_font_size("font_size"), 11, "the leaf lost its size")
	assert_eq(pool.size(), 1, "the leaf did not pool one entry")
	leaf.visible = false
	var again := BoardPool.leaf(pool, host, 0, "Caption", 11, true, &"dim")
	assert_true(again.visible, "the reused leaf stayed hidden")
	assert_eq(pool.size(), 1, "the leaf pooled a second copy")
	host.free()


func test_the_chip_pools_its_centred_text() -> void:
	var pool: Array = []
	var host := Control.new()
	add_child(host)
	var chip := BoardPool.chip(pool, host, 0, 10, &"soft")
	assert_eq(chip.name, "Chip0", "the chip lost its pool name")
	assert_eq(chip.mouse_filter, Control.MOUSE_FILTER_IGNORE, "the chip took the mouse")
	var label := chip.get_node("Text") as Label
	assert_not_null(label, "the chip lost its text")
	assert_eq(label.horizontal_alignment, HORIZONTAL_ALIGNMENT_CENTER, "the chip lost its centring")
	assert_eq(label.get_theme_font_size("font_size"), 10, "the chip lost its size")
	BoardPool.chip_at(chip, Rect2(4.0, 6.0, 40.0, 20.0), "AUTO", true, 6)
	assert_eq(chip.position, Vector2(4.0, 6.0), "the chip lost its rect")
	assert_eq(chip.size, Vector2(40.0, 20.0), "the chip lost its size")
	assert_eq(label.text, "AUTO", "the chip lost its label")
	var box := chip.get_theme_stylebox("panel") as StyleBoxFlat
	assert_eq(box.bg_color, UiTheme.color(&"gold").darkened(0.1), "the on chip lost its gold")
	BoardPool.chip_at(chip, Rect2(4.0, 6.0, 40.0, 20.0), "OFF", false, 6)
	box = chip.get_theme_stylebox("panel") as StyleBoxFlat
	assert_eq(box.bg_color, UiTheme.color(&"panel"), "the off chip lost its panel")
	host.free()


func test_the_pool_builds_one_ignored_panel_per_index() -> void:
	var pool: Array = []
	var host := Control.new()
	var panel := BoardPool.pool(pool, host, 0, "Plate", func(node: Panel) -> void:
		WikiText.label(node, "Text", 11, true, UiTheme.color(&"text")))
	assert_eq(panel.name, "Plate0", "the pool lost its plate name")
	assert_eq(panel.mouse_filter, Control.MOUSE_FILTER_IGNORE, "the plate took the mouse")
	assert_eq(panel.get_parent(), host, "the plate lost its parent")
	add_child(host)
	assert_true(panel.has_node("Text"), "the builder did not fill the plate")
	assert_eq(pool.size(), 1, "the pool built no entry")
	var again := BoardPool.pool(pool, host, 0, "Plate", func(_node: Panel) -> void: pass)
	assert_is(again, panel, "the pool rebuilt a used plate")
	assert_eq(pool.size(), 1, "the pool grew past its index")
	host.free()


func test_the_pool_places_a_plate_on_its_rect() -> void:
	var panel := Panel.new()
	add_child(panel)
	BoardPool.at(panel, Rect2(8.0, 12.0, 40.0, 20.0), Color.BLACK, 6, Color.WHITE)
	assert_eq(panel.position, Vector2(8.0, 12.0), "the plate lost its rect")
	assert_eq(panel.size, Vector2(40.0, 20.0), "the plate lost its size")
	var box := panel.get_theme_stylebox("panel") as StyleBoxFlat
	assert_eq(box.bg_color, Color.BLACK, "the plate lost its fill")
	assert_eq(box.border_width_left, 1, "the plate lost its edge")
	panel.free()


func test_the_pool_dresses_its_label_flat_or_centred() -> void:
	var panel := Panel.new()
	panel.size = Vector2(60.0, 24.0)
	var label := WikiText.label(panel, "Text", 11, true, UiTheme.color(&"text"))
	var flat := BoardPool.text(panel, "Text", "SAVE", UiTheme.color(&"dim"), false)
	assert_eq(flat.text, "SAVE", "the flat label lost its text")
	assert_eq(flat.position.x, 0.0, "the flat label left its plate edge")
	assert_true(flat.visible, "the flat label stayed hidden")
	var centred := BoardPool.text(panel, "Text", "AUTO", UiTheme.color(&"ink"), true)
	assert_eq(centred.text, "AUTO", "the centred label lost its text")
	assert_gt(centred.position.x, 0.0, "the centred label sat on the plate edge")
	assert_is(label, centred, "the plate pooled a second label")
	panel.free()


func test_the_texted_panel_pools_its_own_label() -> void:
	var pool: Array = []
	var host := Control.new()
	add_child(host)
	var panel := BoardPool.texted(pool, host, 0, "Choice", 12, true, &"text")
	assert_eq(panel.name, "Choice0", "the texted panel lost its pool name")
	assert_eq(panel.mouse_filter, Control.MOUSE_FILTER_IGNORE, "the texted panel took the mouse")
	var label := panel.get_node("Text") as Label
	assert_eq(label.get_theme_font_size("font_size"), 12, "the texted label lost its size")
	assert_eq(label.get_theme_color("font_color"), UiTheme.color(&"text"),
		"the texted label lost its ink")
	assert_eq(pool.size(), 1, "the texted panel built no entry")
	var again := BoardPool.texted(pool, host, 0, "Choice", 12, true, &"gold")
	assert_is(again, panel, "the texted panel rebuilt a used plate")
	assert_eq(pool.size(), 1, "the texted panel grew past its index")
	host.free()


func test_the_rule_pools_one_hairline() -> void:
	var pool: Array = []
	var host := Control.new()
	add_child(host)
	var rule := BoardPool.rule(pool, host, 0, "HeadRule")
	assert_eq(rule.name, "HeadRule0", "the rule lost its pool name")
	assert_eq(rule.color, Color(1, 1, 1, 0.10), "the rule lost its default hairline")
	assert_eq(rule.mouse_filter, Control.MOUSE_FILTER_IGNORE, "the rule took the mouse")
	var edge := BoardPool.rule(pool, host, 1, "BandRule", UiTheme.color(&"border"))
	assert_eq(edge.color, UiTheme.color(&"border"), "the rule lost its custom colour")
	var again := BoardPool.rule(pool, host, 0, "HeadRule")
	assert_is(again, rule, "the rule rebuilt a used hairline")
	assert_eq(pool.size(), 2, "the rule grew past its index")
	host.free()


func test_the_centred_label_sits_on_the_row_baseline() -> void:
	var panel := Panel.new()
	panel.size = Vector2(80.0, 26.0)
	var label := WikiText.label(panel, "Text", 12, true, UiTheme.color(&"text"))
	var out := BoardPool.centred(panel, "Text", "CREATE", UiTheme.color(&"ink"), 12)
	assert_is(out, label, "the centred helper pooled a second label")
	assert_eq(out.text, "CREATE", "the centred label lost its text")
	assert_eq(out.get_theme_color("font_color"), UiTheme.color(&"ink"),
		"the centred label lost its ink")
	assert_true(out.visible, "the centred label stayed hidden")
	var base := out.position.y + ChromeRhythm.ascent(UiTheme.bold(), 12)
	var want := ChromeRhythm.row_baseline(panel.size.y, UiTheme.bold(), 12)
	assert_lte(absf(base - want), 0.51, "the centred label left the row baseline")
	panel.free()
