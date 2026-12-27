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
	assert_eq(MenuLayout.FOOT, UiTheme.color(&"soft"), "the menu kept its own footer ink")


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

var sheet = null

func before_all() -> void:
	sheet = load("res://scripts/ui/team_select.gd").new()
	add_child(sheet)
	sheet.size = DESKTOP

func after_all() -> void:
	if is_instance_valid(sheet):
		sheet.queue_free()


func _open(vp: Vector2, touch: bool = false) -> void:
	sheet.ui_scale = 1.0
	sheet.size = vp
	sheet.touch = touch
	sheet.setup("ENG-MUN1", "ENG-MCI1")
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
