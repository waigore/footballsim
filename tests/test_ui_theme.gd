extends GdToolsTest


func test_the_theme_resource_loads() -> void:
	assert_true(UiTheme.has_theme(), "the Theme resource did not load from %s" % UiTheme.PATH)
	var theme := UiTheme.theme()
	assert_not_null(theme, "the Theme resource is null")
	assert_not_null(theme.default_font, "the Theme has no default font")


func test_every_palette_key_lives_in_the_theme() -> void:
	var theme := UiTheme.theme()
	assert_not_null(theme, "the Theme resource is null")
	for key in UiTheme.color_keys():
		assert_true(theme.has_color(key, &"Colors"), "the Theme is missing colour %s" % key)
		assert_eq(UiTheme.color(key), theme.get_color(key, &"Colors"),
			"colour %s did not read back from the Theme" % key)


func test_the_generated_palette_matches_the_theme() -> void:
	assert_eq(UiChrome.C_BG, UiTheme.color(&"bg"), "UiChrome kept its own background")
	assert_eq(UiChrome.C_PANEL, UiTheme.color(&"panel"), "UiChrome kept its own panel")
	assert_eq(UiChrome.C_PANEL_LIGHT, UiTheme.color(&"panel_light"), "UiChrome kept a second panel")
	assert_eq(UiChrome.C_BORDER, UiTheme.color(&"border"), "UiChrome kept its own border")
	assert_eq(UiChrome.C_TEXT, UiTheme.color(&"text"), "UiChrome kept its own ink")
	assert_eq(UiChrome.C_DIM, UiTheme.color(&"dim"), "UiChrome kept its own dim")
	assert_eq(UiChrome.C_SOFT, UiTheme.color(&"soft"), "UiChrome kept its own soft ink")
	assert_eq(UiChrome.C_GOLD, UiTheme.color(&"gold"), "UiChrome kept its own gold")
	assert_eq(UiChrome.C_LIVE, UiTheme.color(&"live"), "UiChrome kept its own live green")
	assert_eq(UiChrome.C_DANGER, UiTheme.color(&"danger"), "UiChrome kept its own danger red")


func test_the_forks_point_at_the_same_palette() -> void:
	assert_eq(WikiChrome.PANEL, UiTheme.color(&"panel"), "the encyclopedia kept a second palette")
	assert_eq(WikiChrome.PANEL_LIGHT, UiTheme.color(&"panel_light"), "the encyclopedia kept a second panel")
	assert_eq(WikiChrome.BORDER, UiTheme.color(&"border"), "the encyclopedia kept a second border")
	assert_eq(WikiChrome.TEXT, UiTheme.color(&"text"), "the encyclopedia kept its own ink")
	assert_eq(WikiChrome.GOLD, UiTheme.color(&"gold"), "the encyclopedia kept its own gold")
	assert_eq(WikiChrome.DIM, UiTheme.color(&"soft"), "the encyclopedia kept a third dim")
	assert_eq(HudChrome.BORDER, UiTheme.color(&"border"), "the HUD kept a second border")


func test_the_theme_carries_the_fonts() -> void:
	var bold := UiTheme.bold()
	var med := UiTheme.medium()
	var body := UiTheme.body()
	assert_not_null(bold, "the Theme has no bold font")
	assert_not_null(med, "the Theme has no medium font")
	assert_not_null(body, "the Theme has no body font")
	var fonts := UiChrome.fonts()
	assert_eq(fonts.get("bold"), bold, "UiChrome loaded its own bold font")
	assert_eq(fonts.get("med"), med, "UiChrome loaded its own medium font")
	assert_eq(fonts.get("body"), body, "UiChrome loaded its own body font")


func test_every_control_role_carries_a_font_size() -> void:
	for role in UiTheme.roles():
		assert_gt(UiTheme.font_size(role), 0, "role %s has no font size in the Theme" % role)


func test_every_shared_style_exists() -> void:
	for name in [&"panel", &"panel_light", &"sheet", &"chip"]:
		assert_not_null(UiTheme.box(&"Panel", name), "Panel/%s is missing" % name)
	for name in [&"normal", &"hover", &"pressed", &"primary", &"primary_hover", &"danger"]:
		assert_not_null(UiTheme.box(&"Button", name), "Button/%s is missing" % name)
	var door := UiTheme.box(&"Button", &"normal")
	assert_gt(door.bg_color.a, 0.0, "the default door has no fill")
	assert_gt(door.corner_radius_top_left, 0, "the default door has no radius")


func test_a_plain_control_inherits_the_theme() -> void:
	var theme := UiTheme.theme()
	assert_not_null(theme, "the Theme resource is null")
	var button := Button.new()
	button.theme = theme
	add_child(button)
	assert_gt(button.get_theme_font_size(&"font_size"), 0, "a themed door took no font size")
	assert_not_null(button.get_theme_stylebox(&"normal"), "a themed door took no style")
	button.queue_free()


func test_the_theme_owns_the_readability_floor() -> void:
	assert_gt(UiTheme.font_size(&"Caption"), 0, "the caption role has no size")
	assert_eq(ChromeDensity.read_size(1), ChromeDensity.MIN_READ,
		"the legacy reading floor moved without the Theme")


func test_a_primary_secondary_pair_keeps_its_hierarchy_above_the_floor() -> void:
	assert_eq(ChromeDensity.MIN_STEP, 3, "the primary/secondary step moved")
	var cases := [
		[1.0, 10, Vector2i(13, 10), Vector2i(13, 10)],
		[2.0, 16, Vector2i(19, 16), Vector2i(19, 16)],
		[2.5, 20, Vector2i(23, 20), Vector2i(23, 20)],
	]
	for raw in cases:
		var row: Array = raw
		var density := float(row[0])
		ChromeDensity.sync(ChromeDensity.BASE, null, density)
		assert_eq(ChromeDensity.min_units(), int(row[1]),
			"the readability floor moved at density %s" % str(density))
		assert_eq(ChromeDensity.read_pair(13, 8), row[2],
			"the club pair is wrong at density %s" % str(density))
		assert_eq(ChromeDensity.read_pair(12, 9), row[3],
			"the player pair is wrong at density %s" % str(density))
		for raw_pair in [[13, 8], [12, 9], [20, 18], [6, 4]]:
			var design: Array = raw_pair
			var sizes := ChromeDensity.read_pair(int(design[0]), int(design[1]))
			assert_gte(sizes.y, ChromeDensity.min_units(),
				"the secondary line fell under the floor at density %s" % str(density))
			assert_gte(sizes.y, int(design[1]),
				"the secondary line fell under its design size at density %s" % str(density))
			assert_gte(sizes.x, int(design[0]),
				"the primary line fell under its design size at density %s" % str(density))
			assert_gte(sizes.x, sizes.y + ChromeDensity.MIN_STEP,
				"the primary line lost its step at density %s" % str(density))
		for size in [9, 10, 11, 13, 14]:
			assert_eq(ChromeDensity.read_size(size),
				maxi(size, ChromeDensity.min_units()),
				"single-line read_size() changed at density %s" % str(density))
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)


func test_a_text_scale_change_refreshes_the_status_bar_labels() -> void:
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)
	var bar := StatusBar.new()
	var vp := Vector2(1280.0, 720.0)
	bar.present(true, "My Save", "2026-27", "2026-07-12", "TIP", "TIP", vp,
		Vector4.ZERO, false)
	var base_size := StatusBarLayout.font_size()
	assert_eq(bar._context.get_theme_font_size("font_size"), base_size,
		"the context started at the wrong reading size")
	assert_eq(bar._tip.get_theme_font_size("font_size"), base_size,
		"the tip started at the wrong reading size")
	var base_zone: Rect2 = bar.date_zone()["rect"]
	ChromeDensity.sync(ChromeDensity.BASE, null, 2.0)
	var scaled_size := StatusBarLayout.font_size()
	assert_gt(scaled_size, base_size, "the fixture did not raise the reading size")
	assert_true(bar.present(true, "My Save", "2026-27", "2026-07-12", "TIP", "TIP", vp,
		Vector4.ZERO, false), "a text scale change did not rebuild the bar")
	assert_eq(bar._context.get_theme_font_size("font_size"), scaled_size,
		"the context label kept the old font size")
	assert_eq(bar._tip.get_theme_font_size("font_size"), scaled_size,
		"the tip label kept the old font size")
	assert_almost_eq(bar.size.y, StatusBarLayout.height(UiTheme.medium()), 0.01,
		"the bar height did not follow the new text size")
	var zone: Rect2 = bar.date_zone()["rect"]
	assert_almost_eq(zone.size.x, StatusBarLayout.text_width(UiTheme.medium(), "12/JUL/2026")
		+ StatusBarLayout.DATE_PAD * 2.0, 0.01, "the date area did not follow the new text size")
	assert_gt(zone.size.x, base_zone.size.x, "the date area stayed at the old text size")
	bar.free()
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)


func test_a_missing_theme_falls_back_to_the_baked_palette() -> void:
	UiTheme.use_path_for_tests("res://ui/themes/absent.tres")
	assert_false(UiTheme.has_theme(), "a missing Theme still reported itself")
	assert_eq(UiTheme.color(&"gold"), UiTheme.FALLBACK[&"gold"], "the fallback colour moved")
	assert_eq(UiTheme.color(&"absent"), Color.MAGENTA, "an unknown colour lost its sentinel")
	assert_false(UiTheme.has_color(&"gold"), "a colour was found without a Theme")
	assert_null(UiTheme.style(&"Panel", &"panel"), "a style survived without a Theme")
	assert_null(UiTheme.box(&"Panel", &"panel"), "a stylebox survived without a Theme")
	assert_null(UiTheme.font(&"Body"), "a font survived without a Theme")
	assert_eq(UiTheme.font_size(&"Body"), 0, "a font size survived without a Theme")
	assert_null(UiTheme.body(), "the body font survived without a Theme")
	var fonts := UiChrome.fonts()
	assert_not_null(fonts["bold"], "the chrome lost its bold font without a Theme")
	assert_not_null(fonts["med"], "the chrome lost its medium font without a Theme")
	assert_not_null(fonts["body"], "the chrome lost its body font without a Theme")
	UiTheme.reset_for_tests()
	assert_true(UiTheme.has_theme(), "the Theme did not come back")


func test_the_chrome_exposes_the_shared_theme() -> void:
	assert_eq(UiChrome.theme(), UiTheme.theme(), "UiChrome reached a different Theme")
	assert_true(UiChrome.theme().has_stylebox(&"panel", &"Panel"),
		"the shared Theme has no panel style")


func test_the_picker_reads_the_shared_palette() -> void:
	var script: Script = load("res://scripts/ui/team_select.gd")
	assert_not_null(script, "the fixture picker script did not load")
	var consts := script.get_script_constant_map()
	assert_eq(consts.get("C_PANEL"), UiTheme.color(&"panel"), "the picker kept a second panel")
	assert_eq(consts.get("C_PANEL_LIGHT"), UiTheme.color(&"panel_light"), "the picker kept a third panel")
	assert_eq(consts.get("C_BORDER"), UiTheme.color(&"border"), "the picker kept a second border")
	assert_eq(consts.get("C_TEXT"), UiTheme.color(&"text"), "the picker kept its own ink")
	assert_eq(consts.get("C_DIM"), UiTheme.color(&"dim"), "the picker kept its own dim")
	assert_eq(consts.get("C_GOLD"), UiTheme.color(&"gold"), "the picker kept its own gold")


const REF := Vector2i(1600, 900)

func test_the_multiplier_is_the_window_stretch_times_the_layer_scale() -> void:
	assert_almost_eq(TypeDensity.multiplier(1.2, 2.19), 2.628, 0.001,
		"the phone overlay density is not the stretch times the layer")
	assert_almost_eq(TypeDensity.multiplier(1.0, 1.25), 1.25, 0.001,
		"a desktop sheet lost its own scale")
	assert_almost_eq(TypeDensity.multiplier(1.6, 1.6), 2.56, 0.001,
		"a 1440p window's sheet density is wrong")

func test_a_layer_at_or_below_one_unit_never_thins_the_type() -> void:
	assert_almost_eq(TypeDensity.multiplier(1.0, 1.0), 1.0, 0.001, "the desktop HUD moved off the stock path")
	assert_almost_eq(TypeDensity.multiplier(0.5, 1.0), 1.0, 0.001, "a shrinking window thinned the type")
	assert_almost_eq(TypeDensity.multiplier(1.0, 0.75), 1.0, 0.001, "a shrinking layer thinned the type")

func test_the_density_is_capped() -> void:
	assert_almost_eq(TypeDensity.multiplier(4.0, 2.6), TypeDensity.MAX, 0.001, "the cap did not hold")
	assert_gte(TypeDensity.MAX, 4.0, "the cap must still cover a 4K phone")

func test_a_headless_run_uses_the_stock_path() -> void:
	var host := Node2D.new()
	add_child(host)
	var view: Viewport = host.get_viewport()
	assert_almost_eq(TypeDensity.window_stretch(view), 1.0, 0.001, "a headless run invented a stretch")
	assert_almost_eq(TypeDensity.window_stretch(null), 1.0, 0.001, "a missing viewport invented a stretch")
	assert_almost_eq(TypeDensity.apply(null, 2.19), 0.0, 0.001, "a missing viewport was given a density")
	host.queue_free()

func test_headless_window_metrics_use_the_reference_frame() -> void:
	var before := DisplayServer.window_get_size()
	var fallback := Vector2(ChromeDensity.REF_H * 16.0 / 9.0, ChromeDensity.REF_H)
	assert_eq(ChromeDensity.window_points(), fallback,
		"the default headless window invented a chrome frame")
	DisplayServer.window_set_size(Vector2i(1280, 720))
	await get_tree().process_frame
	if DisplayCaps.window_size().x > 0.0:
		assert_eq(ChromeDensity.window_points(),
			Vector2(1280.0, 720.0) / maxf(DisplayCaps.screen_scale(), 1.0),
			"a resized headless window lost its frame")
	DisplayServer.window_set_size(before)
	await get_tree().process_frame

func test_a_viewport_with_no_size_reports_no_stretch() -> void:
	var host := Node2D.new()
	add_child(host)
	var view: Viewport = host.get_viewport()
	var before: float = view.oversampling_override
	assert_almost_eq(TypeDensity.apply(view, 2.0), 2.0, 0.001, "an unlaid viewport lost its layer scale")
	view.oversampling_override = before
	host.queue_free()

func test_applying_the_density_moves_and_clears_the_viewport_override() -> void:
	var host := Node2D.new()
	add_child(host)
	var view: Viewport = host.get_viewport()
	var before: float = view.oversampling_override
	var applied: float = TypeDensity.apply(view, TypeDensity.MAX)
	assert_almost_eq(applied, TypeDensity.MAX, 0.001, "the applied factor is not the multiplier")
	assert_almost_eq(view.oversampling_override, TypeDensity.MAX, 0.001, "the viewport kept its old density")
	TypeDensity.apply(view, 1.0)
	assert_almost_eq(view.oversampling_override, 0.0, 0.001, "the override was not cleared at the stock density")
	view.oversampling_override = before
	host.queue_free()

func test_the_density_does_not_move_glyph_metrics() -> void:
	var host := Node2D.new()
	add_child(host)
	var view: Viewport = host.get_viewport()
	var font: Font = load("res://fonts/BarlowCondensed-Medium.ttf")
	var before: float = view.oversampling_override
	var samples := ["Brighton & Hove Albion", "MCI 44' HAALAND", "WWWWWWWWWW", "iiiiiiiiii"]
	var sizes := [9, 11, 15, 20, 30, 48]
	var measured := []
	for density in [1.0, 2.628]:
		view.oversampling_override = density
		var row := []
		for s in samples:
			for size in sizes:
				row.append(font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size))
		measured.append(row)
	assert_eq(measured[0], measured[1], "the atlas density moved a glyph's advance")
	view.oversampling_override = before
	host.queue_free()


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


const DESKTOP := Vector2(1600, 900)
const PHONE := Vector2(913, 411)
const PORTRAIT := Vector2(411, 914)
const TABLET := Vector2(1024, 600)
const VIEWPORTS := [DESKTOP, PHONE, PORTRAIT, TABLET]
const PICKER_SIZES := [Vector2(1280, 720), Vector2(1920, 1080), Vector2(844, 390),
	Vector2(800, 360), Vector2(1097, 507), Vector2(411, 914)]
const PICKER_SNAPSHOT := {"save_open": false, "name": "", "season_label": "",
	"date": "2026-12-10"}
const PICKER_SAVE := {"save_open": true, "name": "My Save", "season_label": "2026-27",
	"date": "2026-07-12"}

var sheet = null
var _all_ids: Array = []

func before_all() -> void:
	sheet = load("res://scripts/ui/team_select.gd").new()
	add_child(sheet)
	sheet.size = DESKTOP
	_all_ids = sheet.ids.duplicate()

func after_all() -> void:
	if is_instance_valid(sheet):
		sheet.queue_free()


func _open(vp: Vector2, touch: bool = false) -> void:
	sheet.ui_scale = 1.0
	sheet.size = vp
	sheet.touch = touch
	sheet.setup("ENG-MUN1", "ENG-MCI1")
	sheet.view.context = {}
	sheet.view.settle(vp)
	sheet.buttons = sheet.view.all_buttons()


func _open_picker(vp: Vector2, touch: bool, ctx: Dictionary) -> void:
	sheet.ui_scale = 1.0
	sheet.size = vp
	sheet.touch = touch
	sheet.league_filter = ""
	sheet.chip_first = 0
	sheet.ids = _all_ids.duplicate()
	sheet.setup("ENG-MUN1", "ENG-MCI1")
	sheet.view.context = ctx
	sheet.view.settle(vp)
	sheet.buttons = sheet.view.all_buttons()


func _ids() -> Array:
	var out: Array = []
	for b in sheet.buttons:
		out.append(str(b["id"]))
	return out


func test_the_picker_starts_on_a_home_and_away_pick() -> void:
	_open(DESKTOP)
	assert_eq(sheet.home_id(), "ENG-MUN1", "the home pick did not take")
	assert_eq(sheet.away_id(), "ENG-MCI1", "the away pick did not take")


func test_every_expected_door_is_present_on_every_viewport() -> void:
	for vp in VIEWPORTS:
		_open(vp, vp.y < 620.0)
		var ids := _ids()
		for want in ["confirm", "random", "back", "league", "team_home", "team_away",
				"home_prev", "home_next", "away_prev", "away_next", "win:draw", "win:extra"]:
			assert_true(ids.has(want), "%s is missing at %s" % [want, vp])


func test_every_door_is_hittable_by_its_own_rect() -> void:
	for vp in VIEWPORTS:
		_open(vp, vp.y < 620.0)
		for item in sheet.buttons:
			var r: Rect2 = item["rect"]
			assert_gt(r.size.x, 0.0, "%s has no width at %s" % [item["id"], vp])
			assert_eq(sheet.view.hit(r.get_center()), str(item["id"]),
				"%s did not hit its own centre at %s" % [item["id"], vp])


func test_the_chrome_doors_sit_inside_the_viewport() -> void:
	for vp in VIEWPORTS:
		_open(vp, vp.y < 620.0)
		for item in sheet.buttons:
			var id := str(item["id"])
			if not id in ["back", "league", "confirm", "random"]:
				continue
			var r: Rect2 = item["rect"]
			assert_gte(r.position.x, -0.01, "%s starts off the left at %s" % [id, vp])
			assert_lte(r.end.x, vp.x + 0.01, "%s runs off the right at %s" % [id, vp])
			assert_gte(r.position.y, -0.01, "%s starts off the top at %s" % [id, vp])
			assert_lte(r.end.y, vp.y + 0.01, "%s runs off the bottom at %s" % [id, vp])


func test_the_phone_chips_and_winner_segments_meet_the_tap_floor() -> void:
	_open(PHONE, true)
	for item in sheet.buttons:
		var id := str(item["id"])
		if id.begins_with("league:") or id.begins_with("win:"):
			assert_gte((item["rect"] as Rect2).size.y, UiChrome.TAP_H,
				"%s is under a finger on the phone" % id)


func test_the_home_arrow_cycles_the_home_club() -> void:
	_open(DESKTOP)
	var before: String = sheet.home_id()
	sheet.click("home_next")
	assert_ne(sheet.home_id(), before, "the home arrow did not move the club")
	sheet.click("home_prev")
	assert_eq(sheet.home_id(), before, "the home arrow did not come back")


func test_the_winner_segment_takes_the_choice() -> void:
	_open(DESKTOP)
	assert_eq(str(sheet.winner_mode), "draw", "a friendly did not default to a draw")
	sheet.click("win:extra")
	assert_eq(str(sheet.winner_mode), "extra", "the picker did not take extra time")
	sheet.click("win:draw")
	assert_eq(str(sheet.winner_mode), "draw", "the picker did not go back to a draw")


func test_the_league_chips_switch_the_filter() -> void:
	_open(DESKTOP)
	var chip_id := ""
	for id in _ids():
		if str(id).begins_with("league:") and str(id) != "league:":
			chip_id = str(id)
			break
	assert_gt(chip_id.length(), 0, "the picker drew no competition chip")
	sheet.click(chip_id)
	assert_eq(str(sheet.league_filter), chip_id.substr(7), "the chip did not set the filter")


func _chips_in_sheet(vp: Vector2) -> void:
	for item in sheet.buttons:
		var id := str(item["id"])
		if not (id.begins_with("league:") or id.begins_with("chips_")):
			continue
		var r: Rect2 = item["rect"]
		assert_gte(r.position.x, -0.01, "%s starts off the left at %s" % [id, vp])
		assert_lte(r.end.x, vp.x + 0.01, "%s runs off the right at %s" % [id, vp])


func test_the_competition_strip_pages_inside_the_sheet() -> void:
	sheet.set_league("")
	sheet.chip_first = 0
	for spec in [[DESKTOP, false], [PHONE, true], [PORTRAIT, true]]:
		_open(spec[0], spec[1])
		_chips_in_sheet(spec[0])
		assert_false(_ids().has("chips_prev"), "the first page offered a back step at %s" % spec[0])
	_open(DESKTOP)
	var rows: Array = LeagueCompetitionLabels.competition_rows()
	var paged: bool = LeagueChromePicker.picker_chip_page(DESKTOP, rows.size()) < rows.size()
	assert_eq(_ids().has("chips_next"), paged, "the forward step does not match the strip's fit")
	sheet.click("chips_next")
	_open(DESKTOP)
	_chips_in_sheet(DESKTOP)
	assert_eq(int(sheet.chip_first) > 0, paged, "the forward step did not page the strip")
	assert_eq(_ids().has("chips_prev"), paged, "a later page lost its back step")
	sheet.click("chips_prev")
	assert_eq(int(sheet.chip_first), 0, "the back step did not return to the first page")
	if rows.size() > 17:
		sheet.key(KEY_9, true)
		_open(DESKTOP)
		assert_true(_ids().has("league:" + str(rows[17]["id"])), "a keyed competition stayed off the page")
	sheet.set_league("")
	sheet.chip_first = 0
	_open(DESKTOP)


func test_the_picker_back_door_keeps_the_shared_top_left_lane() -> void:
	for vp in [DESKTOP, PHONE]:
		assert_almost_eq(sheet.back_rect(vp).position.x, 24.0, 0.5,
			"the picker's BACK is not top-left at %s" % vp)


func test_a_press_on_empty_space_answers_nothing() -> void:
	_open(DESKTOP)
	assert_eq(sheet.view.hit(Vector2(1.0, 1.0)), "", "the corner answered a hit")


func test_the_hover_lights_the_door_under_the_pointer() -> void:
	_open(DESKTOP)
	var door: Rect2 = sheet.back_rect(DESKTOP)
	var view = sheet.view
	view.set_mouse(door.get_center())
	assert_true((view._chrome["back"] as PickerDoor).hover, "the back door did not light")
	view.set_mouse(Vector2(-50, -50))
	assert_false((view._chrome["back"] as PickerDoor).hover, "the back door stayed lit off the doors")


func test_an_empty_filter_reports_no_card_doors() -> void:
	sheet.ui_scale = 1.0
	sheet.size = DESKTOP
	sheet.league_filter = "__none__"
	sheet.ids = []
	sheet.view.settle(DESKTOP)
	sheet.buttons = sheet.view.all_buttons()
	assert_true(sheet.view._empty.visible, "the empty filter drew no message")
	for b in sheet.buttons:
		assert_false(str(b["id"]) == "team_home", "an empty filter still offered a club card")


func _picker_plan(vp: Vector2, touch: bool, ctx: Dictionary) -> Dictionary:
	return LeagueChromePicker.picker_plan(vp, touch, sheet.header_line(),
		bool(ctx.get("save_open", false)), str(ctx.get("date", "")) != ""
			or str(ctx.get("name", "")) != "")


func test_the_picker_count_sits_in_the_header_once_and_fits_every_size() -> void:
	for vp in PICKER_SIZES:
		for touch in [false, true]:
			_open_picker(vp, touch, PICKER_SNAPSHOT)
			var plan := _picker_plan(vp, touch, PICKER_SNAPSHOT)
			var line: String = sheet.header_line()
			assert_true(line.begins_with("1384 CLUBS · "),
				"the all-competitions count lost its live number: %s" % line)
			assert_true(line.ends_with(" COMPETITIONS"),
				"the all-competitions count lost its competition number: %s" % line)
			assert_true(sheet.view._lane.visible, "the header count is hidden at %s" % vp)
			assert_eq(sheet.view._lane.text, line, "the header count was cut at %s" % vp)
			var count: Rect2 = (plan["count"] as Dictionary)["rect"]
			var w: float = UiTheme.medium().get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1,
				10).x
			assert_lte(w, count.size.x + 0.5, "the count overflows its header lane at %s" % vp)
			var head := plan["head"] as Dictionary
			if bool(plan["under"]):
				assert_true(bool(head["title"]), "the count went under a missing title at %s" % vp)
			else:
				assert_true(count.position.x > sheet.back_rect(vp).end.x,
					"the count collided with BACK at %s" % vp)
				assert_lte(count.end.x, vp.x - 162.0 + 0.5,
					"the count collided with LEAGUE at %s" % vp)
			for other in [sheet.back_rect(vp), Rect2(vp.x - 162.0, 12.0, 138.0, 44.0)]:
				assert_false(count.intersects(other), "the count overlaps a chrome door at %s" % vp)


func test_the_picker_bar_and_follow_tip_follow_the_open_save() -> void:
	_open_picker(Vector2(1280, 720), false, PICKER_SNAPSHOT)
	assert_true(sheet.view.status_bar.shown(), "the snapshot picker hid its bar")
	assert_eq(sheet.view.status_bar._context.text,
		StatusBarLayout.context(false, "", "", "2026-12-10"),
		"the snapshot picker bar named the wrong context")
	assert_eq(sheet.view.status_bar._tip.text, "",
		"a snapshot picker added a follow tip")
	_open_picker(Vector2(1280, 720), false, PICKER_SAVE)
	assert_true(sheet.view.status_bar.shown(), "the save picker hid its bar")
	assert_eq(sheet.view.status_bar._context.text,
		StatusBarLayout.context(true, "My Save", "2026-27", "2026-07-12"),
		"the save picker bar named the wrong context")
	assert_eq(sheet.view.status_bar._tip.text, "HOLD A CLUB CARD TO FOLLOW",
		"the mouse picker lost its full follow tip")
	_open_picker(Vector2(913, 411), true, PICKER_SAVE)
	assert_eq(sheet.view.status_bar._tip.text, "LONG-PRESS A CLUB CARD TO FOLLOW",
		"the touch picker lost its long-press tip")
	_open_picker(Vector2(411, 914), true, PICKER_SAVE)
	assert_true(sheet.view.status_bar._tip.text.begins_with("LONG-PRESS A CLUB"),
		"the narrow touch tip lost its short wording")


func test_the_picker_door_hints_stay_inside_their_buttons() -> void:
	for row in [[ChromeDensity.BASE, 1.0, Vector2(1280, 720)],
			[ChromeDensity.BASE, 2.0, Vector2(1280, 720)],
			[1.0, 2.0, Vector2(1600, 900)]]:
		var scale: float = row[0]
		var density: float = row[1]
		var vp: Vector2 = row[2]
		var where := "scale %s density %s %s" % [scale, density, vp]
		ChromeDensity.sync(scale, null, density)
		_open_picker(vp, false, PICKER_SAVE)
		for id in ["confirm", "random"]:
			var door: PickerDoor = sheet.view._chrome[id]
			assert_true(door._hint.visible,
				"the %s door lost its key hint at %s" % [id, where])
			var label_bottom: float = door._label.position.y + door._label.size.y
			var hint_bottom: float = door._hint.position.y + door._hint.size.y
			assert_gte(door._label.position.y, 0.0,
				"the %s label clipped the top at %s" % [id, where])
			assert_gte(door._hint.position.y - label_bottom - ChromeRhythm.ROW_PAD + 0.01,
				0.0, "the %s hint crowded its label at %s" % [id, where])
			assert_lte(hint_bottom, door.size.y + 0.01,
				"the %s hint left its button at %s" % [id, where])
			assert_gte(door.size.y - hint_bottom, 1.0 - 0.01,
				"the %s hint sat flush on the bottom edge at %s" % [id, where])
			var step: int = door._label.get_theme_font_size("font_size") \
				- door._hint.get_theme_font_size("font_size")
			assert_gte(step, UiTypography.MIN_STEP,
				"the %s label and hint lost their %d-unit step at %s"
				% [id, UiTypography.MIN_STEP, where])
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)


func test_the_picker_short_screens_put_one_row_above_the_bar() -> void:
	for row in [[Vector2(844, 390), 252.0, 242.0], [Vector2(800, 360), 222.0, 214.0]]:
		var vp: Vector2 = row[0]
		var row_y: float = row[1]
		var card_end: float = row[2]
		_open_picker(vp, true, PICKER_SAVE)
		var plan := _picker_plan(vp, true, PICKER_SAVE)
		assert_true(bool(plan["one_row"]), "the short picker kept two rows at %s" % vp)
		assert_true(bool(plan["bar_shown"]), "the picker bar hid at %s" % vp)
		var bar_rect := StatusBarLayout.bar_rect(vp, DisplayCaps.safe_bottom(vp), UiTheme.medium())
		assert_almost_eq(bar_rect.end.y, vp.y - 56.0, 0.5, "the bar left the band top at %s" % vp)
		var cards: Array = plan["cards"]
		assert_lte((cards[0] as Rect2).end.y, card_end + 1.0,
			"the cards ran past the row room at %s" % vp)
		var specs: Array = (plan["winner_specs"] as Array) + (plan["door_specs"] as Array)
		assert_eq(specs.size(), 4, "the one-row strip lost a control at %s" % vp)
		var ids: Array = []
		var last_x := -1.0
		for item in specs:
			var r: Rect2 = (item as Dictionary)["rect"]
			var id := str((item as Dictionary)["id"])
			ids.append(id)
			assert_almost_eq(r.position.y, row_y, 0.5,
				"the %s control left the single row at %s" % [id, vp])
			assert_gte(r.size.y, 44.0, "the %s control is under a finger at %s" % [id, vp])
			assert_gt(r.position.x, last_x, "the %s control overlapped its neighbour at %s" % [id, vp])
			last_x = r.position.x
			assert_lte(r.end.y, bar_rect.position.y - 8.0 + 0.01,
				"the %s control sat behind the bar at %s" % [id, vp])
		assert_eq(ids, ["draw", "extra", "confirm", "random"],
			"the one-row controls are out of order at %s" % vp)
		assert_eq((sheet.view._win[0] as PickerDoor)._label.text, "ALLOW DRAW",
			"ALLOW DRAW lost its label at %s" % vp)
		assert_eq((sheet.view._win[1] as PickerDoor)._label.text, "EXTRA TIME & PENS",
			"EXTRA TIME & PENS lost its label at %s" % vp)
		assert_eq((sheet.view._chrome["confirm"] as PickerDoor)._label.text, "KICK OFF",
			"KICK OFF lost its label at %s" % vp)
		assert_eq((sheet.view._chrome["random"] as PickerDoor)._label.text, "RANDOM",
			"RANDOM lost its label at %s" % vp)


func test_every_picker_control_stays_clear_at_every_size() -> void:
	for inset in [0.0, 24.0]:
		DisplayCaps.simulate_safe_margins(Vector4(0.0, 0.0, 0.0, inset))
		for vp in PICKER_SIZES:
			for touch in [false, true]:
				_open_picker(vp, touch, PICKER_SAVE)
				var plan := _picker_plan(vp, touch, PICKER_SAVE)
				var band := ChromeRhythm.bottom_band_rect(vp, DisplayCaps.safe_bottom(vp))
				var boxes: Array = [["count", (plan["count"] as Dictionary)["rect"]]]
				var cards: Array = plan["cards"]
				for i in range(cards.size()):
					boxes.append(["card:%d" % i, cards[i]])
				for arrow in plan["arrow_specs"]:
					boxes.append([str(arrow["id"]), arrow["rect"]])
				for win in plan["winner_specs"]:
					boxes.append(["win:" + str(win["id"]), win["rect"]])
				for door in plan["door_specs"]:
					boxes.append([str(door["id"]), door["rect"]])
				var bar_shown := bool(plan["bar_shown"])
				var bar_rect := StatusBarLayout.bar_rect(vp, DisplayCaps.safe_bottom(vp),
					UiTheme.medium())
				if bar_shown:
					boxes.append(["bar", bar_rect])
				for entry in boxes:
					var r: Rect2 = entry[1]
					assert_false(r.intersects(band),
						"the %s box entered the band at %s" % [entry[0], vp])
					assert_lte(r.end.y, band.position.y + 0.5,
						"the %s box crossed the band at %s" % [entry[0], vp])
					if bar_shown and str(entry[0]) != "bar":
						assert_lte(r.end.y, bar_rect.position.y - 8.0 + 0.01,
							"the %s box sat behind the bar at %s" % [entry[0], vp])
				for i in range(boxes.size()):
					for j in range(i + 1, boxes.size()):
						assert_false((boxes[i][1] as Rect2).intersects(boxes[j][1] as Rect2),
							"%s overlaps %s at %s" % [boxes[i][0], boxes[j][0], vp])
				for arrow in plan["arrow_specs"]:
					var a: Rect2 = arrow["rect"]
					assert_gte(a.position.x, -0.01,
						"the %s arrow starts off-screen at %s" % [arrow["id"], vp])
					assert_lte(a.end.x, vp.x + 0.01,
						"the %s arrow runs off-screen at %s" % [arrow["id"], vp])
					assert_gte(a.size.y, 44.0, "an arrow is too short at %s" % vp)
				if touch:
					for item in (plan["winner_specs"] as Array) + (plan["door_specs"] as Array):
						assert_gte(((item as Dictionary)["rect"] as Rect2).size.y, 44.0,
							"the %s control is under a finger at %s" % [item["id"], vp])
	DisplayCaps.clear_simulated_safe_margins()


func test_the_picker_bar_hides_before_the_controls_crowd_it() -> void:
	_open_picker(Vector2(640, 300), true, PICKER_SAVE)
	var plan := _picker_plan(Vector2(640, 300), true, PICKER_SAVE)
	assert_false(bool(plan["bar_shown"]), "the picker bar stayed on a window too short for it")
	assert_false(sheet.view.status_bar.shown(), "the hidden picker kept its bar up")
	var band := ChromeRhythm.bottom_band_rect(Vector2(640, 300), 0.0)
	for spec in (plan["winner_specs"] as Array) + (plan["door_specs"] as Array):
		var r: Rect2 = (spec as Dictionary)["rect"]
		assert_gte(r.size.y, 44.0, "the %s control is under a finger" % spec["id"])
		assert_lte(r.end.y, band.position.y + 0.5,
			"the %s control entered the band" % spec["id"])


func test_the_picker_puts_arrow_pairs_under_the_cards_when_the_sides_have_no_room() -> void:
	_open_picker(Vector2(411, 914), false, PICKER_SNAPSHOT)
	var plan := _picker_plan(Vector2(411, 914), false, PICKER_SNAPSHOT)
	assert_true(bool(plan["under"]), "the portrait picker kept side arrows")
	var cards: Array = plan["cards"]
	for spec in plan["arrow_specs"]:
		var r: Rect2 = spec["rect"]
		assert_gte(r.position.y, (cards[0] as Rect2).end.y + 4.0,
			"the %s arrow stayed beside the cards" % spec["id"])
		assert_lte(r.end.y, (plan["door_specs"][0] as Dictionary)["rect"].position.y - 8.0 + 0.01,
			"the %s arrow dropped onto the controls" % spec["id"])
	_open_picker(Vector2(1280, 720), false, PICKER_SNAPSHOT)
	assert_false(bool(_picker_plan(Vector2(1280, 720), false, PICKER_SNAPSHOT)["under"]),
		"the wide picker moved its arrows under the cards")


func test_the_picker_side_labels_clear_the_chips_and_the_cards() -> void:
	for vp in PICKER_SIZES:
		for touch in [false, true]:
			_open_picker(vp, touch, PICKER_SAVE)
			var plan := _picker_plan(vp, touch, PICKER_SAVE)
			var band := LeagueChromePicker.picker_chips_band(vp, touch)
			var cards: Array = plan["cards"]
			for i in range(2):
				var card: PickerCard = sheet.view._cards[i]
				var label: Label = card._side
				var font := label.get_theme_font("font")
				var px := label.get_theme_font_size("font_size")
				var rect := Rect2(card.position + label.position,
					Vector2(card.size.x, font.get_height(px)))
				assert_gte(rect.position.y, band.end.y - 0.01,
					"the %s side label overlapped the chips at %s" % [label.text, vp])
				assert_lte(rect.end.y, (cards[i] as Rect2).position.y + 0.01,
					"the %s side label ran into its card at %s" % [label.text, vp])


func test_the_picker_card_leads_with_the_full_club_name_and_falls_back() -> void:
	var card := PickerCard.new()
	add_child(card)
	var team := {"id": "ENG-MUN1", "abbr": "MUN", "name": "Manchester United",
		"nickname": "The Red Devils", "formation": "4-2-3-1", "manager": "R. Amorim",
		"color": UiTheme.color(&"gold")}
	card.size = Vector2(460.0, 250.0)
	card.show_team(team, 0, false, "ENG-MUN1")
	assert_eq(card._name.text, "MANCHESTER UNITED",
		"the wide card did not lead with the full club name")
	assert_true(card._abbr.visible and card._abbr.text == "MUN",
		"the wide card lost its muted 3-letter code line")
	assert_eq(card._abbr.get_meta(&"typography_role"), &"label",
		"the muted code line left the closed label role")
	var heading_px: int = card._name.get_theme_font_size("font_size")
	var code_px: int = card._abbr.get_theme_font_size("font_size")
	assert_true(code_px <= heading_px - 3,
		"the muted code lost its 3-unit hierarchy at the heading role")
	var closed := false
	for role in [&"headline", &"title", &"section", &"subhead"]:
		if UiTypography.pair(role, &"label").x == heading_px:
			closed = true
	assert_true(closed, "the card heading left the closed bold heading roles")
	var flag := card.get_node_or_null("Flag0") as TextureRect
	if flag != null:
		var want_h: float = EntityLabel.heading_flag_size(float(heading_px)).y
		assert_almost_eq(flag.size.y, want_h, 0.01,
			"the card flag ignored the shared heading flag sizing")
		var name_font: Font = card._name.get_theme_font("font")
		var baseline: float = card._name.position.y + name_font.get_ascent(heading_px)
		assert_almost_eq(flag.position.y + flag.size.y * 0.5,
			baseline - name_font.get_ascent(heading_px) * 0.5, 0.01,
			"the card flag left the heading cap box")
		var text_w: float = name_font.get_string_size(card._name.text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, heading_px).x
		var total: float = flag.size.x + 8.0 + text_w
		var lane_centre: float = PickerCard.INNER_LEFT + (card.size.x
			- PickerCard.INNER_LEFT - PickerCard.INNER_RIGHT) * 0.5
		assert_almost_eq(flag.position.x + total * 0.5, lane_centre, 0.01,
			"the card flag and heading left the card centre")
		var text_left: float = card._name.position.x \
			+ (card._name.size.x - text_w) * 0.5
		assert_almost_eq(text_left, flag.position.x + flag.size.x + 8.0, 0.01,
			"the card heading flag overlapped the full club name")
		assert_eq(card._name.vertical_alignment, VERTICAL_ALIGNMENT_TOP,
			"the card heading centred its text box away from the cap line")
	card.size = Vector2(120.0, 250.0)
	card.show_team(team, 0, false, "ENG-MUN1")
	assert_eq(card._name.text, "MUN",
		"the narrow card did not promote the 3-letter code to the heading")
	assert_false(card._abbr.visible, "the narrow card printed the 3-letter code twice")
	assert_true(card._view.visible, "the narrow card lost its VIEW CLUB cue")
	assert_gte(card._name.position.x, PickerCard.INNER_LEFT - 0.01,
		"the narrow heading left the card lane")
	assert_lte(card._name.position.x + card._name.size.x,
		card.size.x - PickerCard.INNER_RIGHT + 0.01,
		"the narrow heading ran past the card lane")
	card.queue_free()


func test_the_picker_card_drops_lines_as_it_shrinks() -> void:
	var card := PickerCard.new()
	add_child(card)
	var team := {"id": "ENG-MUN1", "abbr": "MUN", "name": "Manchester City",
		"nickname": "The Citizens", "formation": "4-2-3-1", "manager": "P. Guardiola",
		"color": UiTheme.color(&"gold")}
	card.size = Vector2(460.0, 250.0)
	card.show_team(team, 0, false, "ENG-MUN1")
	assert_true(card._abbr.visible and card._nick.visible and card._meta.visible,
		"the tall wide card dropped a line")
	var saw_nick_drop := false
	var saw_meta_drop := false
	for step in range(25):
		var h: float = 250.0 - float(step) * 6.0
		card.size = Vector2(460.0, h)
		card.show_team(team, 0, false, "ENG-MUN1")
		assert_true(card._name.visible and card._view.visible,
			"the card lost a required line at h=%s" % h)
		if not card._nick.visible and card._meta.visible:
			saw_nick_drop = true
		if not card._meta.visible:
			saw_meta_drop = true
		assert_false(not card._meta.visible and card._nick.visible,
			"formation and manager dropped before the nickname at h=%s" % h)
		for pair in [[card._name, "heading"], [card._abbr, "code"], [card._nick, "nick"],
				[card._meta, "meta"], [card._view, "view"]]:
			var label := pair[0] as Label
			if not label.visible:
				continue
			var px: int = label.get_theme_font_size("font_size")
			var font: Font = label.get_theme_font("font")
			var top: float = label.position.y
			var bottom: float = top + font.get_height(px)
			assert_gte(bottom, top, "the %s line inverted at h=%s" % [str(pair[1]), h])
		if not card._abbr.visible and not card._nick.visible and not card._meta.visible:
			break
	assert_true(saw_nick_drop, "the nickname never dropped as the card shrank")
	assert_true(saw_meta_drop, "formation and manager never dropped as the card shrank")
	card.queue_free()


func _paint_roles(painter: Callable) -> Array:
	var canvas := Control.new()
	canvas.size = DESKTOP
	var painted: Array = [false]
	canvas.draw.connect(func() -> void:
		if not painted[0]:
			painted[0] = true
			painter.call(canvas))
	UiTypography.clear_records()
	UiTypography.set_audit(true)
	add_child(canvas)
	canvas.queue_redraw()
	for i in range(5):
		if painted[0]:
			break
		await get_tree().process_frame
	UiTypography.set_audit(false)
	var out: Array = UiTypography.records().duplicate()
	UiTypography.clear_records()
	canvas.free()
	assert_true(painted[0], "the test canvas never painted")
	return out


func _roles_of(records: Array) -> Array:
	var out: Array = []
	for rec in records:
		out.append(rec["role"])
	return out


func test_hud_chrome_records_role_and_legacy_text_on_the_hud_layer() -> void:
	TestTypographyProbe.sync_layers(2.0, 1.0)
	var ink := HudChrome.new()
	var font: Font = UiTheme.bold()
	var records: Array = await _paint_roles(func(c: CanvasItem) -> void:
		ink.text(c, Vector2(10, 40), "HOME", &"title", Color.WHITE, font)
		ink.text(c, Vector2(10, 80), "AWAY", "caption", Color.WHITE, font)
		ink.text(c, Vector2(10, 120), "90:00", 34, Color.WHITE, font))
	TestTypographyProbe.sync(1.0)
	assert_eq(_roles_of(records), [&"title", &"caption", &"display"],
		"the HUD recorded the wrong roles")
	assert_eq(records[0]["surface"], &"hud", "HUD text was recorded off the HUD layer")
	assert_eq(records[1]["px"], 20, "HUD text ignored the HUD floor")
	var box: Rect2 = records[0]["rect"]
	assert_almost_eq(box.position.y, 40.0 - font.get_ascent(22), 0.01,
		"the HUD record lost its baseline")


func test_chrome_text_records_roles_and_alignment() -> void:
	TestTypographyProbe.sync(1.0)
	var records: Array = await _paint_roles(func(c: CanvasItem) -> void:
		UiChrome.text(c, Vector2(10, 40), "HOME", &"title")
		UiChrome.text(c, Vector2(10, 80), "AWAY", 13)
		UiChrome.text_r(c, 300.0, 120.0, "90:00", "body")
		UiChrome.text_px(c, Vector2(10, 160), "RAW", 13))
	assert_eq(_roles_of(records), [&"title", &"body", &"body"],
		"chrome text recorded the wrong roles")
	assert_eq(records[0]["surface"], &"chrome", "chrome text was recorded off its layer")
	var box: Rect2 = records[2]["rect"]
	assert_almost_eq(box.end.x, 300.0, 0.01, "right-aligned text missed its edge")


func test_wordmark_and_sheet_headers_use_closed_roles() -> void:
	TestTypographyProbe.sync(1.0)
	var fonts: Dictionary = UiChrome.fonts()
	var mark: Array = await _paint_roles(func(c: CanvasItem) -> void:
		UiChrome.wordmark_c(c, 400.0, 60.0, &"display", fonts["bold"]))
	assert_eq(_roles_of(mark), [&"display", &"display"], "the wordmark lost its role")
	var head: Rect2 = mark[0]["rect"]
	var tail: Rect2 = mark[1]["rect"]
	assert_almost_eq((head.position.x + tail.end.x) * 0.5, 400.0, 0.01,
		"the wordmark is off centre")
	var headers: Array = await _paint_roles(func(c: CanvasItem) -> void:
		UiChrome.sheet_header(c, DESKTOP, fonts, "SETTINGS", "ESC")
		UiChrome.sheet_header(c, PHONE, fonts, "SETTINGS"))
	assert_eq(_roles_of(headers), [&"label", &"hero", &"headline"],
		"the sheet headers picked the wrong roles")


func test_buttons_and_chips_default_to_closed_roles() -> void:
	TestTypographyProbe.sync(1.0)
	var font: Font = UiTheme.bold()
	var cache: Dictionary = {}
	var r := Rect2(20, 20, 200, 44)
	var records: Array = await _paint_roles(func(c: CanvasItem) -> void:
		UiChrome.button(c, cache, r, "PLAY", font, true, -1, "ENTER")
		UiChrome.button(c, cache, r, "BACK", font, false, null)
		UiChrome.button(c, cache, r, "NEXT", font, false, &"title")
		UiChrome.button(c, cache, r, "PREV", font, false, "subhead")
		UiChrome.button(c, cache, r, "LOCK", font, false, 22, "", false)
		UiChrome.chip(c, cache, r, "LIVE", font))
	assert_eq(_roles_of(records),
		[&"lead", &"caption", &"meta", &"title", &"subhead", &"title", &"body"],
		"buttons and chips picked the wrong roles")


func test_league_chrome_takes_role_and_raw_sizes() -> void:
	TestTypographyProbe.sync(1.0)
	var view := LeagueChromeView.new()
	add_child(view)
	view.begin()
	UiChrome.text_px(view, Vector2(10, 40), "RAW", 17)
	UiChrome.text_c(view, 200.0, 80.0, "MID", &"title")
	UiChrome.text_r(view, 300.0, 120.0, "END", "lead")
	view.end()
	var sizes: Dictionary = {}
	for node in view.find_children("*", "Label", true, false):
		var leaf: Label = node
		sizes[leaf.text] = leaf.get_theme_font_size("font_size")
	view.free()
	assert_eq(sizes, {"RAW": 17, "MID": 22, "END": 15}, "league chrome lost the resolved sizes")


func test_wiki_and_leaf_text_accept_roles() -> void:
	TestTypographyProbe.sync(1.0)
	var font: Font = UiTheme.bold()
	var want: float = font.get_string_size("SQUAD", HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
	assert_almost_eq(WikiText.width(font, "SQUAD", &"title"), want, 0.01,
		"wiki width ignored the role")
	assert_eq(WikiText.fit(font, "SQUAD", &"title", want + 1.0), "SQUAD",
		"wiki fit cut text that fits its role")
	var leaf: Label = LeafText.label("Leaf", &"body", HORIZONTAL_ALIGNMENT_LEFT, false)
	leaf.text = "SQUAD"
	assert_eq(leaf.get_meta(&"typography_role"), &"body", "wiki style lost the role")
	assert_almost_eq(WikiText.ascent(leaf, &"title"), UiTheme.medium().get_ascent(22), 0.01,
		"wiki ascent ignored the role")
	LeafText.place(leaf, Vector2(10, 60), &"title", 200.0)
	assert_eq(leaf.get_meta(&"typography_role"), &"title", "leaf placement lost the role")
	assert_almost_eq(leaf.position.y, 60.0 - font.get_ascent(22), 0.01,
		"leaf placement missed the role baseline")
	LeafText.place_right(leaf, Vector2(300, 100), &"lead")
	assert_eq(leaf.get_theme_font_size("font_size"), 15, "right placement lost the role size")
	leaf.free()


func test_rhythm_measures_roles_without_a_font() -> void:
	TestTypographyProbe.sync(1.0)
	assert_almost_eq(ChromeRhythm.ascent(null, &"section"), 20.0, 0.01,
		"fontless ascent ignored the role")
	assert_almost_eq(ChromeRhythm.clear(null, &"section", &"caption"), 14.0, 0.01,
		"clearance ignored the roles")
	assert_eq(ChromeRhythm.fit("SQUAD", UiTheme.bold(), &"title", 1.0), "",
		"fit kept text with no room for an ellipsis")
