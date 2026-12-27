extends GdToolsTest


const DATE := "2026-07-12"
const DAY := "12/JUL/2026"
const VIEWPORTS := [
	Vector2(1280.0, 720.0),
	Vector2(1920.0, 1080.0),
	Vector2(844.0, 390.0),
	Vector2(1097.0, 507.0),
	Vector2(411.0, 914.0),
]


class DateHost:
	extends Control
	var touch := false
	var holding := false
	var mouse := Vector2(-1000.0, -1000.0)
	var hints := DateHints.new()
	var rows_hints: DateHints = null
	var vp := Vector2(1280.0, 720.0)

	func design_vp() -> Vector2:
		return vp


func _font() -> Font:
	return UiTheme.medium()


func _width(text: String) -> float:
	return StatusBarLayout.text_width(_font(), text)


func _placed(width: float, tip_full: String = "", tip_short: String = "") -> Dictionary:
	var vp := Vector2(width, 720.0)
	return StatusBarLayout.layout(_font(), vp, Vector4.ZERO, false, true, "My Save",
		"2026-27", DATE, tip_full, tip_short)


func test_save_context_copy_and_calendar_year() -> void:
	assert_eq(StatusBarLayout.context(true, "My Save", "2026-27", DATE),
		"My Save · 2026-27 · 12/JUL/2026", "the save context copy drifted")
	assert_eq(StatusBarLayout.context(true, "My Save", "2026", DATE),
		"My Save · 2026 · 12/JUL/2026", "a calendar-year season label was rewritten")
	assert_eq(StatusBarLayout.context(true, "my save", "2026-27", DATE),
		"my save · 2026-27 · 12/JUL/2026", "the save name lost the player's capitals")


func test_snapshot_context_and_missing_parts() -> void:
	assert_eq(StatusBarLayout.context(false, "", "", DATE), "SNAPSHOT · 12/JUL/2026",
		"the snapshot context copy drifted")
	assert_eq(StatusBarLayout.context(false, "Ignored", "Ignored", DATE),
		"SNAPSHOT · 12/JUL/2026", "a snapshot showed a save name or season")
	assert_eq(StatusBarLayout.context(false, "", "", ""), "",
		"a snapshot with no date produced context")
	assert_eq(StatusBarLayout.context(true, "My Save", "", DATE), "My Save · 12/JUL/2026",
		"an empty season left a separator")
	assert_eq(StatusBarLayout.context(true, "", "2026-27", DATE), "2026-27 · 12/JUL/2026",
		"an empty save name left a separator")
	assert_eq(StatusBarLayout.context(true, "My Save", "2026-27", ""), "My Save · 2026-27",
		"an empty date left a separator")
	assert_eq(StatusBarLayout.context(true, "", "", DATE), "12/JUL/2026",
		"a date-only save context drifted")
	assert_eq(StatusBarLayout.context(true, "  ", " ", ""), "",
		"blank parts produced a context")
	assert_eq(StatusBarLayout.context(true, "My Save", "2026-27", "2026-07"),
		"My Save · 2026-27", "a bad date produced a label")
	for save_open in [true, false]:
		for name in ["", "My Save"]:
			for season in ["", "2026-27"]:
				for date in ["", DATE]:
					var text := StatusBarLayout.context(save_open, name, season, date)
					assert_false(text.begins_with("·") or text.ends_with("·"),
						"stray separator at the edge: %s" % text)
					assert_false(text.contains("·  ·") or text.contains("· ·"),
						"stray separator inside: %s" % text)


func test_context_never_uses_a_save_label_or_mixes_snapshot() -> void:
	for text in [StatusBarLayout.context(true, "", "2026-27", DATE),
			StatusBarLayout.context(false, "", "", DATE),
			StatusBarLayout.context(true, "", "", DATE)]:
		assert_false(text.begins_with("SAVE"), "the bar used SAVE as a label: %s" % text)
	var live := StatusBarLayout.context(true, "My Save", "2026-27", DATE)
	assert_false(live.contains("SNAPSHOT"), "a snapshot date leaked into a save context")
	assert_true(live.ends_with(DAY), "the save context lost its date")


func test_layout_full_and_tip_fallbacks() -> void:
	var tip_full := "HOLD A VERY LONG PIECE OF TIP TEXT FOR THE FALLBACK CHECK"
	var tip_short := "HOLD A CLUB NAME IN THIS LONG SHORT TIP"
	var ctx := StatusBarLayout.context(true, "My Save", "2026-27", DATE)
	var base := 48.0 + _width(ctx) + StatusBarLayout.TIP_GAP
	assert_gt(_width(tip_short), StatusBarLayout.TIP_MIN + 4.0,
		"the short tip fixture is too narrow")
	var full := _placed(base + _width(tip_full) + 4.0, tip_full, tip_short)
	assert_eq(str(full["context"]), ctx, "the full context did not fit in a wide bar")
	assert_eq(str(full["tip"]), tip_full, "the full tip was not used in a wide bar")
	var short := _placed(base + _width(tip_short) + 2.0, tip_full, tip_short)
	assert_eq(str(short["context"]), ctx, "the context shrank before the tip")
	assert_eq(str(short["tip"]), tip_short, "the short tip did not replace the full tip")
	var cut := _placed(base + StatusBarLayout.TIP_MIN + 4.0, tip_full, tip_short)
	assert_true(str(cut["tip"]).ends_with("…"), "a short room did not shorten the tip")
	assert_lte(_width(str(cut["tip"])),
		StatusBarLayout.TIP_MIN + 4.0 + 0.01, "the shortened tip overflowed its room")
	var none := _placed(base + StatusBarLayout.TIP_MIN - 4.0, tip_full, tip_short)
	assert_eq(str(none["tip"]), "", "a tip showed below its minimum room")
	assert_eq(str(none["context"]), ctx, "dropping the tip shrank the context")


func test_narrow_context_falls_back_in_order() -> void:
	var long_name := "A Very Long Save Name That Needs Shortening"
	var ctx := StatusBarLayout.context(true, long_name, "2026-27", DATE)
	var rest := " · 2026-27 · " + DAY
	var avail := _width(rest) + StatusBarLayout.NAME_MIN + 10.0
	var shortened := StatusBarLayout.fit_context(_font(), true, long_name, "2026-27", DATE,
		avail)
	assert_true(shortened.ends_with(rest), "the season was dropped before the name shrank")
	assert_true(shortened.contains("…"), "the save name was not shortened with an ellipsis")
	assert_lte(_width(shortened), avail + 0.01, "the shortened context overflowed its room")
	var avail_drop := _width(rest) + StatusBarLayout.NAME_MIN - 4.0
	var dropped := StatusBarLayout.fit_context(_font(), true, long_name, "2026-27", DATE,
		avail_drop)
	assert_false(dropped.contains("2026-27"), "the season stayed after the name shrank")
	assert_true(dropped.ends_with(" · " + DAY), "the date was lost when the season dropped")
	assert_true(dropped.contains("…"), "the name was not shortened after the season dropped")
	var avail_day := _width(DAY) + StatusBarLayout.NAME_MIN - 4.0
	var day_only := StatusBarLayout.fit_context(_font(), true, long_name, "2026-27", DATE,
		avail_day)
	assert_eq(day_only, DAY, "the save name was not dropped last")
	var snapshot := StatusBarLayout.fit_context(_font(), false, "", "", DATE,
		_width(DAY) - 4.0)
	assert_eq(snapshot, DAY, "the snapshot word did not drop before the date")
	assert_true(_width(ctx) > avail, "the fixture did not need shrinking")


func test_narrow_context_never_overlaps_tip_or_cuts_date() -> void:
	var tip_full := "HOLD A CLUB OR PLAYER NAME TO FOLLOW"
	var tip_short := "HOLD A NAME TO FOLLOW"
	for width in [140.0, 220.0, 320.0, 420.0, 520.0, 640.0, 800.0, 1280.0]:
		var out := _placed(width, tip_full, tip_short)
		var ctx := str(out["context"])
		var tip := str(out["tip"])
		var bounds: Vector2 = out["bounds"]
		var avail := bounds.y - bounds.x
		assert_lte(_width(ctx), avail + 0.01,
			"the context overflowed at %s wide" % width)
		assert_true(ctx == "" or ctx.ends_with(DAY),
			"the date was cut or left out at %s wide: %s" % [width, ctx])
		if tip != "":
			assert_lte(_width(ctx) + StatusBarLayout.TIP_GAP + _width(tip), avail + 0.01,
				"the context and tip overlapped at %s wide" % width)


func test_bar_rect_stays_above_the_reserved_band() -> void:
	var font := _font()
	var bar := StatusBar.new()
	for raw in VIEWPORTS:
		var vp: Vector2 = raw
		for safe in [0.0, 24.0]:
			var margins := Vector4(0.0, 0.0, 0.0, safe)
			bar.present(true, "My Save", "2026-27", DATE, "", "", vp, margins, false)
			assert_true(bar.shown(), "the bar hid at %s with inset %s" % [vp, safe])
			var band_top := StatusBarLayout.content_bottom(vp, safe, font, false)
			assert_almost_eq(bar.position.x, 0.0, 0.01, "the bar left the left edge")
			assert_almost_eq(bar.size.x, vp.x, 0.01, "the bar is not full width")
			assert_almost_eq(bar.position.y + bar.size.y, band_top, 0.01,
				"the bar does not touch the top of the band at %s with inset %s"
					% [vp, safe])
			assert_lte(bar.position.y + bar.size.y, band_top + 0.01,
				"the bar entered the band at %s with inset %s" % [vp, safe])
			assert_gte(bar.size.y, StatusBarLayout.BAR_H, "the bar shrank below its floor")
			assert_true(bar.size.y >= StatusBarLayout.height(font) - 0.01,
				"the bar is shorter than its text")
	bar.free()


func test_content_and_button_row_stack_above_the_bar() -> void:
	var font := _font()
	var vp := Vector2(1280.0, 720.0)
	var shown_rect := StatusBarLayout.bar_rect(vp, 0.0, font)
	var usable := StatusBarLayout.content_bottom(vp, 0.0, font, false)
	var content := StatusBarLayout.content_bottom(vp, 0.0, font, true)
	assert_almost_eq(content, shown_rect.position.y - StatusBarLayout.CLEAR, 0.01,
		"scrolling content does not stop 8 above the bar")
	assert_almost_eq(StatusBarLayout.body_bottom(vp, 0.0, font, true, 44.0),
		content - 44.0 - StatusBarLayout.CLEAR, 0.01,
		"the button row and body do not stack above the bar in order")
	assert_almost_eq(usable, vp.y - 56.0, 0.01,
		"the hidden bar content room is not the reserved band top")
	assert_almost_eq(StatusBarLayout.body_bottom(vp, 0.0, font, false, 44.0),
		usable - 44.0 - StatusBarLayout.CLEAR, 0.01,
		"a hidden bar broke the button row stacking")


func test_safe_insets_and_column_alignment() -> void:
	var vp := Vector2(1280.0, 720.0)
	var margins := Vector4(10.0, 0.0, 30.0, 24.0)
	var span := StatusBarLayout.bounds(vp, margins)
	assert_almost_eq(span.x, 34.0, 0.01, "the text ignored the left safe area")
	assert_almost_eq(span.y, vp.x - 54.0, 0.01, "the text ignored the right safe area")
	var column := Rect2(160.0, 0.0, 960.0, 720.0)
	var aligned := StatusBarLayout.bounds(vp, margins, column)
	assert_eq(aligned, Vector2(160.0, 1120.0), "the text did not align to the screen column")
	var bar := StatusBar.new()
	bar.present(true, "My Save", "2026-27", DATE, "", "", vp, margins, false, column)
	assert_almost_eq(bar._context.position.x, 160.0, 0.01,
		"the bar placed its context outside the column")
	assert_almost_eq(bar._context.position.x + bar._context.size.x, 1120.0, 0.01,
		"the bar placed its text width outside the column")
	assert_almost_eq(bar._tip.position.x + bar._tip.size.x, 1120.0, 0.01,
		"the bar placed its tip outside the column")
	bar.free()


func test_collapse_requires_all_three_conditions() -> void:
	var font := _font()
	var m := Vector4.ZERO
	var hidden := StatusBarLayout.layout(font, Vector2(844.0, 390.0), m, true, true,
		"My Save", "2026-27", DATE, "", "")
	assert_false(bool(hidden["shown"]), "a short wide screen with a dated header kept the bar")
	var portrait := StatusBarLayout.layout(font, Vector2(390.0, 844.0), m, true, true,
		"My Save", "2026-27", DATE, "", "")
	assert_true(bool(portrait["shown"]), "a portrait phone lost the bar")
	var tall := StatusBarLayout.layout(font, Vector2(1280.0, 720.0), m, true, true,
		"My Save", "2026-27", DATE, "", "")
	assert_true(bool(tall["shown"]), "a tall wide screen lost the bar")
	var headless := StatusBarLayout.layout(font, Vector2(844.0, 390.0), m, false, true,
		"My Save", "2026-27", DATE, "", "")
	assert_true(bool(headless["shown"]), "a header with no date or season hid the bar")


func test_collapse_threshold_is_619_hidden_and_620_shown() -> void:
	var font := _font()
	var m := Vector4(0.0, 0.0, 0.0, 0.0)
	var low := StatusBarLayout.layout(font, Vector2(1000.0, 619.0), m, true, true,
		"My Save", "2026-27", DATE, "", "")
	assert_false(bool(low["shown"]), "619 high kept the bar in a dated wide header")
	var edge := StatusBarLayout.layout(font, Vector2(1000.0, 620.0), m, true, true,
		"My Save", "2026-27", DATE, "", "")
	assert_true(bool(edge["shown"]), "620 high lost the bar in a dated wide header")


func test_hidden_bar_reserves_no_space_or_date_area() -> void:
	var font := _font()
	var vp := Vector2(844.0, 390.0)
	var margins := Vector4(0.0, 0.0, 0.0, 24.0)
	var out := StatusBarLayout.layout(font, vp, margins, true, true, "My Save",
		"2026-27", DATE, "TIP", "TIP")
	assert_false(bool(out["shown"]), "the bar did not collapse")
	assert_eq(out["rect"], Rect2(), "a hidden bar kept a rect")
	assert_eq(out["date_rect"], Rect2(), "a hidden bar left a date area")
	assert_eq(str(out["context"]), "", "a hidden bar kept context text")
	assert_eq(str(out["tip"]), "", "a hidden bar kept tip text")
	assert_almost_eq(float(out["content_bottom"]),
		StatusBarLayout.content_bottom(vp, 24.0, font, false), 0.01,
		"a hidden bar still reserved bottom space")
	var bar := StatusBar.new()
	bar.present(true, "My Save", "2026-27", DATE, "TIP", "TIP", vp, margins, true)
	assert_false(bar.shown(), "the component stayed visible after collapsing")
	assert_true(bar.date_zone().is_empty(), "the collapsed component kept a date zone")
	bar.free()


func test_empty_context_and_tip_hides_the_bar() -> void:
	var font := _font()
	var vp := Vector2(1280.0, 720.0)
	var margins := Vector4(0.0, 0.0, 0.0, 0.0)
	var empty := StatusBarLayout.layout(font, vp, margins, false, false, "", "", "",
		"", "")
	assert_false(bool(empty["shown"]), "a bar with nothing to say stayed up")
	assert_eq(empty["rect"], Rect2(), "an empty bar reserved a rect")
	var tip_only := StatusBarLayout.layout(font, vp, margins, false, false, "", "", "",
		"TIP", "TIP")
	assert_true(bool(tip_only["shown"]), "a bar with a tip but no context hid")
	assert_eq(str(tip_only["context"]), "", "a tip-only bar invented context")


func test_present_skips_rebuild_for_identical_values() -> void:
	var bar := StatusBar.new()
	var vp := Vector2(1280.0, 720.0)
	var margins := Vector4(0.0, 0.0, 0.0, 0.0)
	assert_true(bar.present(true, "My Save", "2026-27", DATE, "TIP", "TIP", vp, margins,
		false), "the first present did not build")
	assert_eq(bar.rebuilds, 1, "the first present did not count a build")
	assert_false(bar.present(true, "My Save", "2026-27", DATE, "TIP", "TIP", vp, margins,
		false), "identical values built again")
	assert_eq(bar.rebuilds, 1, "identical values increased the build count")
	bar.free()


func test_present_rebuilds_when_any_value_changes() -> void:
	var bar := StatusBar.new()
	var vp := Vector2(1280.0, 720.0)
	var margins := Vector4(0.0, 0.0, 0.0, 0.0)
	bar.present(true, "My Save", "2026-27", DATE, "TIP", "TIP", vp, margins, false)
	assert_true(bar.present(false, "My Save", "2026-27", DATE, "TIP", "TIP", vp, margins,
		false), "a save flag change did not rebuild")
	assert_true(bar.present(false, "Other", "2026-27", DATE, "TIP", "TIP", vp, margins,
		false), "a save name change did not rebuild")
	assert_true(bar.present(false, "Other", "2027", DATE, "TIP", "TIP", vp, margins,
		false), "a season change did not rebuild")
	assert_true(bar.present(false, "Other", "2027", "2026-08-01", "TIP", "TIP", vp,
		margins, false), "a date change did not rebuild")
	assert_true(bar.present(false, "Other", "2027", "2026-08-01", "OTHER", "TIP", vp,
		margins, false), "a tip change did not rebuild")
	assert_true(bar.present(false, "Other", "2027", "2026-08-01", "OTHER", "TIP",
		Vector2(1000.0, 720.0), margins, false), "a window change did not rebuild")
	assert_true(bar.present(false, "Other", "2027", "2026-08-01", "OTHER", "TIP",
		Vector2(1000.0, 720.0), Vector4(0.0, 0.0, 0.0, 24.0), false),
		"a safe area change did not rebuild")
	assert_true(bar.present(false, "Other", "2027", "2026-08-01", "OTHER", "TIP",
		Vector2(1000.0, 720.0), Vector4(0.0, 0.0, 0.0, 24.0), true),
		"a header change did not rebuild")
	assert_eq(bar.rebuilds, 9, "one rebuild was counted per change")
	bar.free()


func test_component_uses_theme_typography_and_muted_ink() -> void:
	var bar := StatusBar.new()
	bar.present(true, "My Save", "2026-27", DATE, "HOLD A NAME TO FOLLOW",
		"HOLD A NAME TO FOLLOW", Vector2(1280.0, 720.0), Vector4.ZERO, false)
	assert_eq(bar._context.text, "My Save · 2026-27 · 12/JUL/2026", "the context label is wrong")
	assert_eq(bar._tip.text, "HOLD A NAME TO FOLLOW", "the tip label is wrong")
	assert_eq(bar._context.get_theme_font("font"), UiTheme.medium(),
		"the context left the medium font")
	assert_eq(bar._tip.get_theme_font("font"), UiTheme.medium(), "the tip left the medium font")
	var read := StatusBarLayout.font_size()
	assert_eq(bar._context.get_theme_font_size("font_size"), read,
		"the context ignored the reading size")
	assert_eq(bar._tip.get_theme_font_size("font_size"), read, "the tip ignored the reading size")
	assert_eq(bar._context.get_theme_color("font_color"), UiTheme.color(&"soft"),
		"the context left the soft ink")
	assert_eq(bar._tip.get_theme_color("font_color"), UiTheme.color(&"dim"),
		"the tip left the dim ink")
	var gold := UiTheme.color(&"gold")
	assert_ne(bar._context.get_theme_color("font_color"), gold, "the context went gold")
	assert_ne(bar._tip.get_theme_color("font_color"), gold, "the tip went gold")
	bar.free()


func test_component_looks_flat_and_ignores_presses() -> void:
	var bar := StatusBar.new()
	bar.present(true, "My Save", "2026-27", DATE, "TIP", "TIP", Vector2(1280.0, 720.0),
		Vector4.ZERO, false)
	assert_eq(bar.mouse_filter, Control.MOUSE_FILTER_IGNORE, "the bar catches presses")
	assert_eq(bar.focus_mode, Control.FOCUS_NONE, "the bar takes keyboard focus")
	assert_eq(bar.mouse_default_cursor_shape, Control.CURSOR_ARROW,
		"the bar shows a pointing hand")
	assert_eq(bar.get_child_count(), 4, "the bar grew an extra plate or icon")
	var bg := bar.get_child(0) as ColorRect
	var rule := bar.get_child(1) as ColorRect
	assert_not_null(bg, "the bar background is not a plain colour")
	assert_not_null(rule, "the bar top line is not a plain colour")
	assert_eq(bg.color, UiTheme.color(&"bg"), "the bar background left the theme background")
	assert_true(is_equal_approx(bg.color.a, 1.0), "the bar background is not opaque")
	assert_true(is_equal_approx(bg.position.y, 0.0) and is_equal_approx(bg.size.y, bar.size.y),
		"the background does not cover the bar")
	assert_true(is_equal_approx(rule.size.y, 1.0), "the top line is not one unit tall")
	assert_true(is_equal_approx(rule.position.y, 0.0), "the top line is not at the top edge")
	assert_ne(rule.color, UiTheme.color(&"gold"), "the top line went gold")
	for child in bar.get_children():
		var ctrl := child as Control
		assert_eq(ctrl.mouse_filter, Control.MOUSE_FILTER_IGNORE,
			"a bar child catches presses: %s" % ctrl.name)
		assert_eq(ctrl.focus_mode, Control.FOCUS_NONE,
			"a bar child takes keyboard focus: %s" % ctrl.name)
		assert_eq(ctrl.mouse_default_cursor_shape, Control.CURSOR_ARROW,
			"a bar child shows a pointing hand: %s" % ctrl.name)
	bar.free()


func test_component_positions_text_inside_safe_area() -> void:
	var bar := StatusBar.new()
	var vp := Vector2(1280.0, 720.0)
	var margins := Vector4(10.0, 0.0, 30.0, 0.0)
	bar.present(true, "My Save", "2026-27", DATE, "TIP", "TIP", vp, margins, false)
	assert_almost_eq(bar._context.position.x, 34.0, 0.01,
		"the context does not start 24 inside the left safe area")
	assert_almost_eq(bar._tip.position.x + bar._tip.size.x, vp.x - 54.0, 0.01,
		"the tip does not end 24 inside the right safe area")
	assert_almost_eq(bar._context.size.y, bar.size.y, 0.01,
		"the context label does not fill the bar height")
	assert_eq(bar._context.vertical_alignment, VERTICAL_ALIGNMENT_CENTER,
		"the context label is not centred in the bar")
	bar.free()


func test_snapshot_moves_into_the_bar_and_hides_when_collapsed() -> void:
	var bar := StatusBar.new()
	var vp := Vector2(1280.0, 720.0)
	bar.present(false, "", "", DATE, "", "", vp, Vector4.ZERO, false)
	assert_true(bar.shown(), "the snapshot bar did not show")
	assert_eq(bar._context.text, "SNAPSHOT · 12/JUL/2026", "the snapshot copy drifted")
	assert_false(bar._context.text.begins_with("SAVE"), "the snapshot went back to SAVE")
	bar.present(false, "", "", DATE, "", "", Vector2(844.0, 390.0), Vector4.ZERO, true)
	assert_false(bar.shown(), "the snapshot bar stayed on a dated short header")
	assert_true(bar.date_zone().is_empty(), "the collapsed snapshot kept a date zone")
	bar.free()


func test_hover_on_the_date_shows_weekday_above_the_bar() -> void:
	var host := DateHost.new()
	add_child(host)
	var bar := StatusBar.new()
	host.add_child(bar)
	bar.present(true, "My Save", "2026-27", DATE, "", "", host.vp, Vector4.ZERO, false)
	var zone := bar.date_zone()
	assert_eq(str(zone.get("date", "")), DATE, "the bar reported the wrong date")
	host.hints.add(zone["rect"] as Rect2, str(zone["date"]))
	var overlay := DateOverlay.attach(host, null, false)
	host.mouse = (zone["rect"] as Rect2).get_center()
	overlay._settle()
	assert_true(overlay.tooltip.visible, "hovering the date showed no weekday bubble")
	var label := overlay.tooltip.get_node("Label") as Label
	assert_eq(label.text, "SUN", "the weekday is wrong")
	var panel := overlay.tooltip.get_node("Panel") as Panel
	assert_lte(panel.position.y + panel.size.y, bar.position.y + 0.01,
		"the weekday bubble did not open above the bar")
	host.mouse = Vector2.ZERO
	overlay._settle()
	assert_false(overlay.tooltip.visible, "the bubble stayed off the date")
	host.queue_free()


func test_hold_on_the_date_shows_weekday_on_touch() -> void:
	var host := DateHost.new()
	host.touch = true
	add_child(host)
	var bar := StatusBar.new()
	host.add_child(bar)
	bar.present(true, "My Save", "2026-27", DATE, "", "", host.vp, Vector4.ZERO, false)
	var zone := bar.date_zone()
	host.hints.add(zone["rect"] as Rect2, str(zone["date"]))
	var overlay := DateOverlay.attach(host, null, false)
	host.mouse = (zone["rect"] as Rect2).get_center()
	overlay._settle()
	assert_false(overlay.tooltip.visible, "touch showed the weekday without a hold")
	host.holding = true
	overlay._settle()
	assert_true(overlay.tooltip.visible, "holding the date showed no weekday bubble")
	assert_eq((overlay.tooltip.get_node("Label") as Label).text, "SUN",
		"the held weekday is wrong")
	host.queue_free()


func test_the_date_area_is_the_text_plus_padding_at_full_height() -> void:
	var out := StatusBarLayout.layout(_font(), Vector2(1280.0, 720.0), Vector4.ZERO, false,
		true, "My Save", "2026-27", DATE, "", "")
	var rect: Rect2 = out["rect"]
	var zone: Rect2 = out["date_rect"]
	var date_w := _width(DAY)
	assert_almost_eq(zone.size.x, date_w + StatusBarLayout.DATE_PAD * 2.0, 0.01,
		"the date area is not the date text plus 8 each side")
	assert_almost_eq(zone.size.y, rect.size.y, 0.01,
		"the date area does not cover the full bar height")
	assert_almost_eq(zone.position.y, rect.position.y, 0.01,
		"the date area does not start at the bar top")
	assert_almost_eq(zone.end.x, float(out["bounds"].x) + _width(str(out["context"]))
		+ StatusBarLayout.DATE_PAD, 0.01, "the date area is not around the date text")


func test_the_bar_has_no_process_and_no_active_children() -> void:
	var bar := StatusBar.new()
	var methods: Array = []
	for entry in bar.get_script().get_script_method_list():
		methods.append(str(entry.get("name", "")))
	assert_false(methods.has("_process"), "the bar has per-frame work")
	assert_false(methods.has("_gui_input"), "the bar handles presses")
	assert_false(methods.has("_input"), "the bar handles keys")
	bar.free()
