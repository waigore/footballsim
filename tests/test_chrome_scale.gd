extends GdToolsTest

const REF := Vector2(1600, 900)

var game = null
var pristine: Dictionary = {}


static func _mount(root: Node) -> void:
	root.game = TestChromeHost.new()
	root.game.name = "ChromeHost"
	root.add_child(root.game)
	root.game.build()
	await root.get_tree().process_frame


func before_all() -> void:
	await _mount(self)
	game._sync_overlay_scale()
	pristine = {"scale": game.chrome_scale, "hud": game.hud_scale}
	game.open_select(false)
	game._sync_overlay_scale()


func after_all() -> void:
	if is_instance_valid(game):
		game.queue_free()


func test_a_short_window_sits_above_the_layout_floor() -> void:
	var fullscreen := ChromeDensity.scale_for(Vector2(1512, 824))
	assert_lt(fullscreen, ChromeDensity.BASE, "a short retina window kept the reference scale")
	assert_gte(fullscreen, ChromeDensity.FLOOR, "a short window fell under the layout floor")
	assert_almost_eq(ChromeDensity.scale_for(Vector2(640, 360)), ChromeDensity.FLOOR, 0.001,
		"a tiny window did not stop at the layout floor")

func test_a_taller_window_than_the_reference_reads_larger() -> void:
	var small := ChromeDensity.scale_for(Vector2(800, 450))
	var full := ChromeDensity.scale_for(Vector2(1512, 824))
	assert_gt(full, small, "two desktop windows of different point height shared one scale")

func test_a_caption_lifts_to_the_reading_floor_in_density_points() -> void:
	ChromeDensity.sync(2.19, null, 2.625)
	var units := ChromeDensity.read_size(ChromeDensity.MIN_READ)
	assert_gte(float(units) * 2.19 / 2.625, float(ChromeDensity.MIN_READ),
		"a phone caption still paints under the reading floor")
	ChromeDensity.sync(1.0, null, 2.0)
	assert_eq(ChromeDensity.read_size(1), 20, "a retina desktop caption kept its hairline size")
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)
	assert_eq(ChromeDensity.read_size(1), ChromeDensity.MIN_READ,
		"a stock desktop caption was lifted off the design floor")

func test_the_scale_is_one_design_unit_per_reading_point() -> void:
	var s := ChromeDensity.scale_for(REF)
	assert_almost_eq(s, ChromeDensity.BASE, 0.001, "the reference window lost its base scale")


	assert_gte(10.0 * s, 12.0, "a 10-unit caption is still too small")

func test_the_scale_grows_with_the_window() -> void:
	var ref := ChromeDensity.scale_for(REF)
	var tall := ChromeDensity.scale_for(Vector2(1920, 1080))
	assert_gt(tall, ref, "a taller window did not enlarge the chrome")
	assert_almost_eq(tall, 1.5, 0.001, "1080 points of window should read 1.5 units per point")
	assert_gt(ChromeDensity.scale_for(Vector2(2560, 1440)), tall,
		"a very tall window did not keep growing")

func test_the_scale_is_monotonic_and_capped() -> void:
	var prev := 0.0
	for h in [360.0, 600.0, 720.0, 900.0, 1080.0, 1440.0, 2160.0]:
		var s := ChromeDensity.scale_for(Vector2(h * 16.0 / 9.0, h))
		assert_gte(s, prev, "the scale fell as the window grew to %s" % h)
		assert_lte(s, ChromeDensity.MAX, "the scale left its range at %s" % h)
		prev = s
	assert_almost_eq(ChromeDensity.scale_for(Vector2(6000, 4000)), ChromeDensity.MAX, 0.001,
		"a huge window should clamp at the cap")

func test_the_scale_clamps_a_zero_window() -> void:
	assert_almost_eq(ChromeDensity.scale_for(Vector2.ZERO), ChromeDensity.FLOOR, 0.001,
		"a zero window should floor, not divide")

func test_the_reading_floor_is_ten_design_units() -> void:


	assert_eq(ChromeDensity.MIN_READ, 10, "the non-match caption floor moved")

func test_the_tap_floor_lifts_a_small_control_only_on_touch() -> void:
	assert_almost_eq(UiChrome.tap_h(24.0, false), 24.0, 0.001, "a mouse grew a control")
	assert_almost_eq(UiChrome.tap_h(24.0, true), UiChrome.TAP_H, 0.001,
		"a finger kept a control below the tap floor")
	assert_almost_eq(UiChrome.tap_h(52.0, true), 52.0, 0.001,
		"a door already over the floor was shrunk to it")

const DESKTOP := Vector2(1600, 900)
const PHONE := Vector2(913, 411)
const TALL := Vector2(2560, 1440)
const VIEWPORTS := [DESKTOP, PHONE, TALL]
const CHROME_SCRIPTS := [
	"res://scripts/ui/report_board.gd",
	"res://scripts/ui/report_rows.gd",
	"res://scripts/ui/report_header.gd",
	"res://scripts/ui/report_chrome.gd",
	"res://scripts/ui/table_board.gd",
	"res://scripts/ui/system_board.gd",
	"res://scripts/ui/sheet_row.gd",
	"res://scripts/ui/league_busy.gd",
	"res://scripts/ui/pinned_strip.gd",
]

func test_the_menu_sheet_reads_at_the_chrome_scale() -> void:
	game.menus.open_menu()
	var shell = game.menus.shell
	assert_almost_eq(shell.ui_scale, game.chrome_scale, 0.001,
		"the menu shell did not take the shared chrome scale")
	var layer_scale: float = game.bar_layer.transform.get_scale().y
	assert_almost_eq(layer_scale, game.chrome_scale, 0.01,
		"the menu layer is not scaled by the chrome scale")
	var viewport_h: float = shell.get_viewport().get_visible_rect().size.y
	assert_almost_eq(shell.design_vp().y, viewport_h / game.chrome_scale, 1.0,
		"the menu design space does not shrink by the chrome scale")


func test_the_match_overlay_keeps_its_own_scale() -> void:
	assert_almost_eq(game.hud.ui_scale, game.hud_scale, 0.001,
		"the match HUD took the chrome scale")
	assert_almost_eq(game.hud_layer.transform.get_scale().y, game.hud_scale, 0.01,
		"the match HUD layer was rescaled by the chrome path")
	if not game.touch:
		assert_lt(game.hud_scale, game.chrome_scale,
			"a desktop window should keep the HUD flat and the chrome readable")


func test_the_league_and_encyclopedia_layers_read_at_the_chrome_scale() -> void:
	game.menus.league.open_wizard()
	var league = game.menus.league
	assert_almost_eq(league.screen.ui_scale, game.chrome_scale, 0.001,
		"the league sheet did not take the chrome scale")
	assert_almost_eq(league.layer.transform.get_scale().y, game.chrome_scale, 0.01,
		"the league layer is not scaled by the chrome scale")
	game.menus.league.close()
	game.wiki_host.open_page(WikiModel.LEAGUE, "")
	assert_almost_eq(game.wiki_host.screen.ui_scale, game.chrome_scale, 0.001,
		"the encyclopedia did not take the chrome scale")
	assert_almost_eq(game.wiki_host.layer.transform.get_scale().y, game.chrome_scale, 0.01,
		"the encyclopedia layer is not scaled by the chrome scale")
	game.wiki_host.close()


func test_the_fixture_sheet_reads_at_the_chrome_scale() -> void:
	game._sync_overlay_scale()
	assert_almost_eq(game.selector.ui_scale, game.chrome_scale, 0.001,
		"the fixture picker did not take the chrome scale")
	assert_almost_eq(game.sel_layer.transform.get_scale().y, game.chrome_scale, 0.01,
		"the fixture picker layer is not scaled by the chrome scale")


func test_the_handset_override_still_wins() -> void:
	game.dev.ui_scale = 2.19
	game._sync_overlay_scale()
	assert_almost_eq(game.hud_scale, 2.19, 0.001, "the forced phone scale was not applied")
	assert_almost_eq(game.chrome_scale, 2.19, 0.01, "the chrome scale did not follow the phone pose")
	game.dev.ui_scale = 0.0
	game._sync_overlay_scale()
	assert_almost_eq(game.chrome_scale, maxf(game.hud_scale, ChromeDensity.non_match_scale()), 0.001,
		"the desktop chrome scale did not come back")
	assert_almost_eq(game.chrome_scale, pristine["scale"], 0.001,
		"the desktop chrome scale did not settle back to the boot scale")


func test_a_menu_door_is_tappable_in_window_space() -> void:
	game.menus.open_menu()
	var shell = game.menus.shell
	var door: Rect2 = shell.menu.rect_for("settings")
	assert_gt(door.size.x, 0.0, "the settings door is missing")
	var at: Vector2 = door.get_center() * shell.ui_scale
	game.menus.input.handle(_click(at), at)
	assert_eq(shell.screen, AppShell.SCREEN_SETTINGS, "a window-space click missed the settings door")
	game.menus.close()


func _click(at: Vector2) -> InputEventMouseButton:
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = at
	return down
