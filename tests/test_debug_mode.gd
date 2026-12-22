extends GdToolsTest


const PRESETS := "res://export_presets.cfg"


func test_debug_is_off_without_the_flag_or_feature() -> void:
	assert_false(DebugMode.enabled(PackedStringArray(), false), "no flag, no feature")
	assert_false(DebugMode.enabled(PackedStringArray(["--debug-port=9000", "--paused"]), false),
		"a port alone does not turn debug on")


func test_debug_turns_on_from_the_flag_or_the_feature_tag() -> void:
	assert_true(DebugMode.enabled(PackedStringArray(["--debug"]), false), "the --debug flag")
	assert_true(DebugMode.enabled(PackedStringArray(), true), "the debug_mode feature tag")


func test_port_parsing_falls_back_to_the_default() -> void:
	assert_eq(DebugMode.port(PackedStringArray()), 8765, "default port")
	assert_eq(DebugMode.port(PackedStringArray(["--debug", "--debug-port=9123"])), 9123,
		"explicit port")
	assert_eq(DebugMode.port(PackedStringArray(["--debug-port=abc"])), 8765, "not a number")
	assert_eq(DebugMode.port(PackedStringArray(["--debug-port=0"])), 8765, "below range")
	assert_eq(DebugMode.port(PackedStringArray(["--debug-port=70000"])), 8765, "above range")


func test_mount_creates_nothing_when_debug_is_off() -> void:
	var game := Node2D.new()
	add_child(game)
	var host := DebugHost.mount(game, PackedStringArray(), false)
	assert_null(host, "no host without debug")
	assert_eq(game.get_child_count(), 0, "nothing was attached to the game")
	game.free()


func test_mount_adds_a_host_and_a_badge_when_debug_is_on() -> void:
	var game := Node2D.new()
	add_child(game)
	var host := DebugHost.mount(game, PackedStringArray(["--debug", "--debug-port=9001"]), false)
	assert_not_null(host, "host mounted")
	assert_eq(host.get_parent(), game, "host lives under the game")
	assert_eq(host.port, 9001, "host reads the port")
	assert_not_null(host.badge, "badge built")
	assert_eq(host.bridge_ok, host.bridge.listening(), "badge state follows the bind")
	assert_eq(host.badge.label.text, DebugBadge.text_for(9001, host.bridge_ok), "badge names the port")
	assert_eq(host.badge.mouse_filter, Control.MOUSE_FILTER_IGNORE, "badge never takes taps")
	assert_eq(host.status_text(), host.badge.label.text, "status mirrors the badge")
	game.free()


func test_badge_reports_a_failed_bridge() -> void:
	assert_eq(DebugBadge.text_for(8765, false), "DEBUG (bridge off)", "bridge off text")
	assert_eq(DebugBadge.text_for(8765, true), "DEBUG :8765", "bridge on text")


func test_only_debug_presets_carry_the_debug_feature() -> void:
	var cfg := ConfigFile.new()
	assert_eq(cfg.load(PRESETS), OK, "export presets load")
	var debug_presets := 0
	for section in cfg.get_sections():
		if not cfg.has_section_key(section, "name"):
			continue
		var preset_name := str(cfg.get_value(section, "name"))
		var features := str(cfg.get_value(section, "custom_features", ""))
		var is_debug := preset_name.ends_with(" Debug")
		if is_debug:
			debug_presets += 1
		assert_eq(features.contains(DebugMode.FEATURE), is_debug,
			"%s debug_mode tag must match its debug name" % preset_name)
	assert_gte(debug_presets, 2, "Android and iOS debug presets exist")


func test_safe_area_margins_scale_into_the_viewport() -> void:
	var margins := DisplayCaps.safe_margins(Vector2(2400, 1080), Rect2(96, 30, 2208, 1050),
		Vector2(2000, 900))
	assert_almost_eq(margins.x, 80.0, 0.001, "left cutout")
	assert_almost_eq(margins.y, 25.0, 0.001, "top cutout")
	assert_almost_eq(margins.z, 80.0, 0.001, "right cutout")
	assert_almost_eq(margins.w, 0.0, 0.001, "bottom cutout")
	var rect := DisplayCaps.insets_rect(margins, Vector2(2000, 900))
	assert_almost_eq(rect.position.x, 80.0, 0.001, "safe rect left")
	assert_almost_eq(rect.position.y, 25.0, 0.001, "safe rect top")
	assert_almost_eq(rect.size.x, 1840.0, 0.001, "safe rect width")
	assert_almost_eq(rect.size.y, 875.0, 0.001, "safe rect height")
	assert_eq(DisplayCaps.safe_margins(Vector2.ZERO, Rect2(0, 0, 10, 10), Vector2(2000, 900)),
		Vector4.ZERO, "no screen")
	assert_eq(DisplayCaps.safe_margins(Vector2(2400, 1080), Rect2(), Vector2(2000, 900)),
		Vector4.ZERO, "no area")
	assert_eq(DisplayCaps.safe_area_margins(Vector2(2000, 900)), Vector4.ZERO,
		"desktop ignores the display safe area")
