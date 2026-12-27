extends GdToolsTest


const VIEWPORTS := [
	Vector2(1280, 720),
	Vector2(1920, 1080),
	Vector2(844, 390),
	Vector2(1097, 507),
	Vector2(411, 914),
]


class FakeScreen:
	extends RefCounted
	var mouse := Vector2.ZERO
	var hints := DateHints.new()
	var rows_hints: DateHints = null
	var touch := false
	var holding := false
	var vp := Vector2.ZERO

	func design_vp() -> Vector2:
		return vp


func before_each() -> void:
	DisplayCaps.clear_simulated_safe_margins()
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)


func after_each() -> void:
	DisplayCaps.clear_simulated_safe_margins()
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)


func _save(name: String = "My Save", season: String = "2026-27",
		date: String = "2026-07-12") -> Dictionary:
	return {
		"save_open": true, "save_name": name, "season": season, "date": date,
		"snapshot_date": "2025-01-01", "tip_full": "", "tip_short": "",
	}


func _snapshot(date: String = "2026-08-15") -> Dictionary:
	return {
		"save_open": false, "save_name": "", "season": "", "date": "",
		"snapshot_date": date, "tip_full": "", "tip_short": "",
	}


func _width(font: Font, text: String) -> float:
	return ChromeRhythm.width(font, text, StatusBarLayout.SIZE)


func _layout_at(values: Dictionary, available: float) -> Dictionary:
	var vp := Vector2(available + StatusBarLayout.SIDE * 2.0, 900.0)
	return StatusBarLayout.layout(values, vp, UiTheme.medium())


func _make_bar(values: Dictionary, vp: Vector2, options: Dictionary = {}) -> StatusBar:
	var bar := StatusBar.new()
	add_child(bar)
	bar.refresh(values, vp, options)
	return bar


func _drop_bar(bar: StatusBar) -> void:
	if is_instance_valid(bar):
		bar.queue_free()


func test_save_copy_names_the_save_season_and_date_without_a_save_label() -> void:
	var values := _save("Custom Club", "2026-27", "2026-07-12")
	assert_eq(StatusBarLayout.context_text(values),
		"Custom Club · 2026-27 · 12/JUL/2026", "the save context copy moved")
	values["save_name"] = "My Save"
	var named := StatusBarLayout.context_text(values)
	assert_eq(named, "My Save · 2026-27 · 12/JUL/2026", "the save name lost its capitals")
	assert_false(named.contains("SNAPSHOT"), "a save showed the snapshot label")
	assert_false(named.contains("01/JAN/2025"), "a save showed the snapshot date")
	assert_false(named.begins_with("SAVE"), "a save context used SAVE as a label")


func test_snapshot_copy_uses_snapshot_and_calendar_year_season_shows_once() -> void:
	assert_eq(StatusBarLayout.context_text(_snapshot()),
		"SNAPSHOT · 15/AUG/2026", "the snapshot context copy moved")
	assert_eq(StatusBarLayout.context_text(_save("My Save", "2026")),
		"My Save · 2026 · 12/JUL/2026", "a calendar-year season printed twice")
	var parts := StatusBarLayout.context_parts(_save("My Save", "2026"))
	assert_eq(str(parts[1]), "2026", "the published calendar-year label was rewritten")


func test_missing_context_parts_drop_their_separators() -> void:
	assert_eq(StatusBarLayout.context_text(_save("", "2026-27")),
		"2026-27 · 12/JUL/2026", "a missing save name left a separator")
	assert_eq(StatusBarLayout.context_text(_save("My Save", "")),
		"My Save · 12/JUL/2026", "a missing season left a separator")
	assert_eq(StatusBarLayout.context_text(_save("My Save", "2026-27", "")),
		"My Save · 2026-27", "a missing date left a separator")
	assert_eq(StatusBarLayout.context_text(_save("", "", "")), "",
		"empty save parts produced context")
	assert_eq(StatusBarLayout.context_text(_snapshot("")), "",
		"a snapshot with no date produced context")
	assert_eq(StatusBarLayout.context_text(_snapshot("2026-08")), "",
		"an invalid snapshot date produced context")
	for text in [StatusBarLayout.context_text(_save("", "2026-27")),
			StatusBarLayout.context_text(_save("My Save", "")),
			StatusBarLayout.context_text(_save("My Save", "2026-27", ""))]:
		assert_false(text.begins_with(StatusBarLayout.SEP), "a context began with a separator")
		assert_false(text.ends_with(StatusBarLayout.SEP), "a context ended with a separator")
		assert_false(text.contains(StatusBarLayout.SEP + StatusBarLayout.SEP),
			"a context left a hole between separators")
	var font := UiTheme.medium()
	var no_date := _save("A Very Long Save Name For Width Tests", "2026-27", "")
	var no_date_room := _width(font, "2026-27") + 1.0
	var no_date_text := str(_layout_at(no_date, no_date_room)["context"])
	assert_true(no_date_text.contains("…"), "a missing date did not shorten the save name")
	assert_lte(_width(font, no_date_text), no_date_room + 0.01,
		"a missing-date context overflowed its room")
	var season_only := _save("", "A Very Long Season Label For Width Tests", "")
	var season_room := _width(font, "2026-27") + 1.0
	var season_text := str(_layout_at(season_only, season_room)["context"])
	assert_lte(_width(font, season_text), season_room + 0.01,
		"a season-only context overflowed its room")
	var no_date_name := _save("Long Save Name Only", "", "")
	var name_room := _width(font, "Long") + 1.0
	var name_text := str(_layout_at(no_date_name, name_room)["context"])
	assert_lte(_width(font, name_text), name_room + 0.01,
		"a name-only context overflowed its room")
	var season_day := _save("", "2026-27", "2026-07-12")
	var day_only_room := _width(font, "12/JUL/2026") + 1.0
	assert_eq(str(_layout_at(season_day, day_only_room)["context"]), "12/JUL/2026",
		"a nameless narrow context kept the season instead of dropping to the date")


func test_context_width_falls_back_from_full_to_short_name_then_season_then_name() -> void:
	var font := UiTheme.medium()
	var values := _save("A Very Long Save Name For Width Tests", "2026-27", "2026-07-12")
	var full := StatusBarLayout.context_text(values)
	var name := str(values["save_name"])
	var season := str(values["season"])
	var day := FixtureCalendar.day_label("2026-07-12")
	var full_w := _width(font, full)
	var name_w := _width(font, name)
	var date_tail := _width(font, StatusBarLayout.SEP + day)
	var season_tail := _width(font, StatusBarLayout.SEP + season + StatusBarLayout.SEP + day)
	var roomy := _layout_at(values, full_w + 10.0)
	assert_eq(str(roomy["context"]), full, "a fitting full context was shortened")
	var shortened := _layout_at(values, full_w - 1.0)
	var shortened_text := str(shortened["context"])
	assert_true(shortened_text.ends_with(day), "shortening the name dropped the date")
	assert_true(shortened_text.contains(season), "shortening the name dropped the season")
	assert_true(shortened_text.contains("…"), "an overlong save name was not ellipsized")
	assert_lte(_width(font, shortened_text), full_w - 1.0 + 0.01,
		"the shortened context overflowed its room")
	var drop_at := minf(season_tail + StatusBarLayout.NAME_MIN - 1.0,
		name_w + date_tail - 1.0)
	assert_gte(drop_at, date_tail + StatusBarLayout.NAME_MIN,
		"test fixture widths do not leave room for the dropped-season case")
	var dropped := str(_layout_at(values, drop_at)["context"])
	assert_false(dropped.contains(season), "a narrow context kept the season")
	assert_true(dropped.contains("…"), "the remaining name was not ellipsized")
	assert_true(dropped.ends_with(day), "dropping the season lost the date")
	assert_lte(_width(font, dropped), drop_at + 0.01,
		"the dropped-season context overflowed its room")
	var day_only := str(_layout_at(values, _width(font, day) + 1.0)["context"])
	assert_eq(day_only, day, "a very narrow context did not drop the save name")
	var cut := str(_layout_at(values, _width(font, day) - 10.0)["context"])
	assert_eq(cut, day, "a narrow width cut the date")
	var snap_values := _snapshot()
	var snap_day := FixtureCalendar.day_label("2026-08-15")
	var snap_full := StatusBarLayout.context_text(snap_values)
	assert_eq(str(_layout_at(snap_values, _width(font, snap_full) + 10.0)["context"]),
		snap_full, "a fitting snapshot context was shortened")
	var snap_narrow := str(_layout_at(snap_values, _width(font, snap_day) + 1.0)["context"])
	assert_eq(snap_narrow, snap_day,
		"a narrow snapshot kept the placeholder or cut the date")


func test_tip_prefers_full_then_short_then_an_ellipsis_when_96_units_remain() -> void:
	var font := UiTheme.medium()
	var values := _save()
	values["tip_full"] = "HOLD A CLUB NAME TO FOLLOW IT"
	values["tip_short"] = "HOLD A NAME TO FOLLOW"
	var context := StatusBarLayout.context_text(values)
	var context_w := _width(font, context)
	var full := str(values["tip_full"])
	var short := str(values["tip_short"])
	var full_w := _width(font, full)
	var short_w := _width(font, short)
	var roomy := _layout_at(values, context_w + StatusBarLayout.GAP + full_w + 10.0)
	assert_eq(str(roomy["tip"]), full, "the full tip did not win when it fit")
	var short_avail := context_w + StatusBarLayout.GAP + short_w + 1.0
	var short_layout := _layout_at(values, short_avail)
	assert_eq(str(short_layout["tip"]), short, "the short tip did not win when only it fit")
	var long_tip := "LONG-PRESS A CLUB OR PLAYER NAME TO FOLLOW THEM"
	assert_gt(_width(font, long_tip), StatusBarLayout.TIP_MIN,
		"the shortened-tip fixture is shorter than 96 units")
	values["tip_full"] = long_tip
	values["tip_short"] = ""
	var shortened := _layout_at(values, context_w + StatusBarLayout.GAP
		+ StatusBarLayout.TIP_MIN + 0.5)
	var shortened_text := str(shortened["tip"])
	assert_true(shortened_text.ends_with("…"), "the shortened tip did not end in an ellipsis")
	assert_lte(_width(font, shortened_text),
		StatusBarLayout.TIP_MIN + 0.5 + 0.01, "the shortened tip overflowed its room")
	var none := _layout_at(values, context_w + StatusBarLayout.GAP
		+ StatusBarLayout.TIP_MIN - 1.0)
	assert_eq(str(none["tip"]), "", "a tip appeared with less than 96 units of room")
	assert_eq(none["tip_rect"] as Rect2, Rect2(), "a hidden tip kept a rect")
	var context_rect := roomy["context_rect"] as Rect2
	var tip_rect := roomy["tip_rect"] as Rect2
	assert_lte(context_rect.end.x + StatusBarLayout.GAP, tip_rect.position.x + 0.01,
		"the context and tip did not keep their 24-unit gap")


func test_a_tip_alone_still_shows_and_sits_at_the_right_edge() -> void:
	var font := UiTheme.medium()
	var values := _snapshot("")
	values["tip_full"] = "HOLD A CLUB NAME TO FOLLOW IT"
	values["tip_short"] = "HOLD A NAME TO FOLLOW"
	var tip_w := _width(font, str(values["tip_full"]))
	var info := _layout_at(values, tip_w + 10.0)
	assert_true(bool(info["visible"]), "a tip alone hid the bar")
	assert_eq(str(info["context"]), "", "a missing snapshot date produced context")
	assert_eq(str(info["tip"]), str(values["tip_full"]), "a fitting tip alone was dropped")
	var tip_rect := info["tip_rect"] as Rect2
	var vp := Vector2(tip_w + 10.0 + StatusBarLayout.SIDE * 2.0, 900.0)
	assert_almost_eq(tip_rect.end.x, vp.x - StatusBarLayout.SIDE, 0.01,
		"a tip alone did not end at the right safe inset")
	assert_eq(str(StatusBarLayout.context_text(values)), "",
		"a missing snapshot date produced context elsewhere")


func test_height_and_bar_rect_touch_the_reserved_band_with_and_without_safe_inset() -> void:
	var font := UiTheme.medium()
	var want_h := maxf(StatusBarLayout.BAR_H, ChromeRhythm.box_h(font, StatusBarLayout.SIZE)
		+ StatusBarLayout.PAD)
	assert_almost_eq(StatusBarLayout.height(font), want_h, 0.01, "the status bar height moved")
	var values := _save()
	values["tip_full"] = "HOLD A CLUB NAME TO FOLLOW IT"
	values["tip_short"] = "HOLD A NAME TO FOLLOW"
	for vp in VIEWPORTS:
		for inset in [0.0, 24.0]:
			var margins := Vector4(0.0, 0.0, 0.0, inset)
			var bar := StatusBarLayout.bar_rect(vp as Vector2, font, inset)
			var band := ChromeRhythm.bottom_band_rect(vp as Vector2, inset)
			assert_eq(bar.position.x, 0.0, "the bar did not span from the left edge")
			assert_almost_eq(bar.size.x, (vp as Vector2).x, 0.01,
				"the bar did not span the full width")
			assert_almost_eq(bar.size.y, want_h, 0.01, "the bar height moved at %s inset=%s"
				% [vp, inset])
			assert_almost_eq(bar.end.y, band.position.y, 0.01,
				"the bar did not touch the reserved band at %s inset=%s" % [vp, inset])
			assert_lte(bar.end.y, ChromeRhythm.usable_bottom(vp as Vector2, inset) + 0.01,
				"the bar entered the reserved band at %s inset=%s" % [vp, inset])
			var info := StatusBarLayout.layout(values, vp as Vector2, font, margins)
			assert_true(bool(info["visible"]), "the bar hid at %s inset=%s" % [vp, inset])
			var context_rect := info["context_rect"] as Rect2
			assert_gte(context_rect.position.x, bar.position.x - 0.01,
				"the context crossed the left bar edge at %s" % vp)
			assert_lte(context_rect.end.x, bar.end.x + 0.01,
				"the context crossed the right bar edge at %s" % vp)
			var date_rect := info["date_rect"] as Rect2
			if not str(info["date"]) == "":
				assert_almost_eq(date_rect.size.y, bar.size.y, 0.01,
					"the date active area did not fill the bar height at %s" % vp)
				assert_gte(date_rect.position.x, bar.position.x - 0.01,
					"the date active area crossed the left bar edge at %s" % vp)


func test_a_centred_column_or_safe_side_margins_own_the_text_span() -> void:
	var vp := Vector2(1600.0, 900.0)
	var column := Rect2(220.0, 0.0, 1160.0, 900.0)
	var values := _save()
	values["tip_full"] = "HOLD A CLUB NAME TO FOLLOW IT"
	var info := StatusBarLayout.layout(values, vp, UiTheme.medium(), Vector4.ZERO, column)
	var context_rect := info["context_rect"] as Rect2
	var tip_rect := info["tip_rect"] as Rect2
	assert_almost_eq(context_rect.position.x, column.position.x, 0.01,
		"the context did not align to the centred column")
	assert_almost_eq(tip_rect.end.x, column.end.x, 0.01,
		"the tip did not align to the centred column")
	var margins := Vector4(20.0, 0.0, 30.0, 0.0)
	var inset_info := StatusBarLayout.layout(values, vp, UiTheme.medium(), margins)
	var inset_context := inset_info["context_rect"] as Rect2
	var inset_tip := inset_info["tip_rect"] as Rect2
	assert_almost_eq(inset_context.position.x, margins.x + StatusBarLayout.SIDE, 0.01,
		"the context did not clear the left safe area and inset")
	assert_almost_eq(inset_tip.end.x, vp.x - margins.z - StatusBarLayout.SIDE, 0.01,
		"the tip did not clear the right safe area and inset")


func test_button_row_and_body_stack_above_the_bar_or_move_down_when_it_hides() -> void:
	var font := UiTheme.medium()
	var vp := Vector2(1280.0, 720.0)
	var bar := StatusBarLayout.bar_rect(vp, font)
	var button_h := 44.0
	var shown_button := StatusBarLayout.button_bottom(vp, font, 0.0, true)
	var hidden_button := StatusBarLayout.button_bottom(vp, font, 0.0, false)
	assert_almost_eq(shown_button, bar.position.y - ChromeRhythm.CLEAR, 0.01,
		"the fixed button row did not clear the bar by 8")
	assert_almost_eq(hidden_button, ChromeRhythm.usable_bottom(vp), 0.01,
		"a hidden bar left the button row above its old place")
	var shown_body := StatusBarLayout.content_bottom(vp, font, 0.0, button_h, true)
	var hidden_body := StatusBarLayout.content_bottom(vp, font, 0.0, button_h, false)
	assert_almost_eq(shown_body, shown_button - ChromeRhythm.CLEAR - button_h, 0.01,
		"the body did not clear the fixed button row by 8")
	assert_almost_eq(hidden_body, hidden_button - ChromeRhythm.CLEAR - button_h, 0.01,
		"hiding the bar did not move the body down")
	assert_gt(hidden_body, shown_body, "hiding the bar did not free space for the body")
	var barless_body := StatusBarLayout.content_bottom(vp, font, 0.0, 0.0, true)
	var hidden_barless := StatusBarLayout.content_bottom(vp, font, 0.0, 0.0, false)
	assert_almost_eq(barless_body, ChromeRhythm.usable_bottom(vp) - StatusBarLayout.height(font)
		- ChromeRhythm.CLEAR, 0.01, "a bar-only body did not end 8 above the bar")
	assert_almost_eq(hidden_barless, ChromeRhythm.usable_bottom(vp), 0.01,
		"a hidden bar left body clearance behind")


func test_collapse_requires_all_three_conditions_and_hides_without_context_or_tip() -> void:
	var values := _save()
	assert_false(StatusBarLayout.is_shown(Vector2(1097.0, 507.0), values, true),
		"a short wide screen with header context kept the bar")
	assert_false(StatusBarLayout.is_shown(Vector2(1097.0, 619.0), values, true),
		"619 high with header context kept the bar")
	assert_true(StatusBarLayout.is_shown(Vector2(1097.0, 620.0), values, true),
		"620 high with header context hid the bar")
	assert_true(StatusBarLayout.is_shown(Vector2(1097.0, 507.0), values, false),
		"a header with no context hid the bar")
	assert_true(StatusBarLayout.is_shown(Vector2(400.0, 400.0), values, true),
		"a square screen counted as wider than tall")
	assert_true(StatusBarLayout.is_shown(Vector2(411.0, 914.0), values, true),
		"a portrait screen hid the bar")
	assert_true(StatusBarLayout.is_shown(Vector2(1600.0, 900.0), values, true),
		"a tall desktop screen hid the bar")
	var empty := _snapshot("")
	assert_false(StatusBarLayout.is_shown(Vector2(1600.0, 900.0), empty, false),
		"an empty bar stayed visible")
	assert_false(StatusBarLayout.is_shown(Vector2(1600.0, 900.0), empty, true),
		"an empty bar stayed visible with a header context")
	var info := StatusBarLayout.layout(values, Vector2(1097.0, 507.0), UiTheme.medium(),
		Vector4.ZERO, Rect2(), true)
	assert_false(bool(info["visible"]), "the hidden layout still reported visible")
	assert_eq(info["bar"] as Rect2, Rect2(), "the hidden layout kept a bar rect")
	assert_eq(info["date_rect"] as Rect2, Rect2(), "the hidden layout kept a date area")
	assert_eq(str(info["date"]), "", "the hidden layout kept a date code")


func test_component_renders_plain_theme_text_and_a_muted_top_line() -> void:
	var vp := Vector2(1600.0, 900.0)
	var values := _save("Custom Name", "2026-27", "2026-07-12")
	values["tip_full"] = "HOLD A CLUB NAME TO FOLLOW IT"
	values["tip_short"] = "HOLD A NAME TO FOLLOW"
	var bar := _make_bar(values, vp)
	assert_true(bar.visible, "the rendered bar stayed hidden")
	var info := StatusBarLayout.layout(values, vp, UiTheme.medium(),
		DisplayCaps.safe_area_margins(vp))
	var expected_bar := info["bar"] as Rect2
	assert_eq(bar.position, expected_bar.position, "the bar moved off its layout rect")
	assert_eq(bar.size, expected_bar.size, "the bar lost its layout size")
	var context := bar.get_node("Context") as Label
	var tip := bar.get_node("Tip") as Label
	assert_eq(context.text, "Custom Name · 2026-27 · 12/JUL/2026",
		"the component painted the wrong context")
	assert_eq(tip.text, "HOLD A CLUB NAME TO FOLLOW IT",
		"the component painted the wrong tip")
	var px := ChromeDensity.read_size(StatusBarLayout.SIZE)
	for label in [context, tip]:
		assert_eq((label as Label).get_theme_font("font"), UiTheme.medium(),
			"a status label left the medium font")
		assert_eq((label as Label).get_theme_font_size("font_size"), px,
			"a status label left the reading size")
		assert_ne((label as Label).get_theme_color("font_color"), UiTheme.color(&"gold"),
			"a status label used gold ink")
	assert_eq(context.get_theme_color("font_color"), UiTheme.color(&"soft"),
		"the context left the soft ink")
	assert_eq(tip.get_theme_color("font_color"), UiTheme.color(&"dim"),
		"the tip left the dim ink")
	var background := bar.get_node("Background") as ColorRect
	assert_almost_eq(background.color.a, 1.0, 0.001, "the bar background was not opaque")
	assert_almost_eq(background.color.r, UiTheme.color(&"panel").r, 0.001,
		"the bar background left the theme panel colour")
	var line := bar.get_node("Line") as ColorRect
	assert_eq(line.color, UiTheme.color(&"border"), "the top line left the theme border colour")
	assert_almost_eq(line.size.y, 1.0, 0.001, "the bar drew more than one top line")
	assert_false(bar.is_processing(), "the status bar runs per-frame work")
	assert_eq(bar.focus_mode, Control.FOCUS_NONE, "the status bar takes keyboard focus")
	for node in [bar, background, line, context, tip]:
		assert_eq((node as Control).mouse_filter, Control.MOUSE_FILTER_IGNORE,
			"%s takes pointer input" % (node as Node).name)
		assert_eq((node as Control).focus_mode, Control.FOCUS_NONE,
			"%s takes keyboard focus" % (node as Node).name)
	assert_eq(bar.get_signal_connection_list("gui_input").size(), 0,
		"the status bar listens for presses")
	_drop_bar(bar)


func test_component_refreshes_on_value_viewport_safe_area_and_text_scale_changes() -> void:
	var vp := Vector2(1600.0, 900.0)
	var bar := _make_bar(_save(), vp)
	var context := bar.get_node("Context") as Label
	assert_eq(context.text, "My Save · 2026-27 · 12/JUL/2026", "the first render lost its copy")
	bar.refresh(_save("Next Save", "2027"), vp)
	assert_eq(context.text, "Next Save · 2027 · 12/JUL/2026",
		"a save change did not refresh the context")
	bar.refresh(_snapshot(), Vector2(1280.0, 720.0))
	assert_eq(context.text, "SNAPSHOT · 15/AUG/2026", "a snapshot change did not refresh")
	assert_eq(bar.size.x, 1280.0, "a viewport change did not resize the bar")
	DisplayCaps.simulate_safe_margins(Vector4(0.0, 0.0, 0.0, 24.0))
	var inset_vp := Vector2(1280.0, 720.0)
	bar.refresh(_snapshot(), inset_vp)
	var want_bar := StatusBarLayout.bar_rect(inset_vp, UiTheme.medium(), 24.0)
	assert_eq(bar.position, want_bar.position, "a safe-area change did not move the bar")
	ChromeDensity.sync(1.0, null, 2.0)
	var scaled_px := ChromeDensity.read_size(StatusBarLayout.SIZE)
	assert_gt(scaled_px, StatusBarLayout.SIZE, "the text-scale fixture did not grow")
	bar.refresh(_snapshot(), inset_vp)
	assert_eq(context.get_theme_font_size("font_size"), scaled_px,
		"a text-scale change did not refresh the label size")
	assert_almost_eq(bar.size.y, StatusBarLayout.height(UiTheme.medium()), 0.01,
		"a text-scale change did not refresh the bar height")
	bar.refresh(_save(), Vector2(1097.0, 507.0), {"header_has_context": true})
	assert_false(bar.visible, "a refresh to a collapsed state kept the bar visible")
	assert_true(bar.date_zone().is_empty(), "a refresh to hidden kept a date zone")
	_drop_bar(bar)


func test_setting_the_same_values_twice_does_not_rebuild_the_bar() -> void:
	var vp := Vector2(1600.0, 900.0)
	var values := _save()
	var bar := _make_bar(values, vp)
	var ids: Array = []
	for child in bar.get_children():
		ids.append(child.get_instance_id())
	var context_id := (bar.get_node("Context") as Label).get_instance_id()
	var background_id := (bar.get_node("Background") as ColorRect).get_instance_id()
	var color_before := (bar.get_node("Background") as ColorRect).color
	bar.refresh(values.duplicate(), vp)
	assert_eq(bar.get_child_count(), ids.size(), "an identical refresh minted children")
	for i in range(ids.size()):
		assert_eq(bar.get_child(i).get_instance_id(), ids[i],
			"an identical refresh rebuilt child %d" % i)
	assert_eq((bar.get_node("Context") as Label).get_instance_id(), context_id,
		"an identical refresh rebuilt the context label")
	assert_eq((bar.get_node("Background") as ColorRect).get_instance_id(), background_id,
		"an identical refresh rebuilt the background")
	assert_eq((bar.get_node("Background") as ColorRect).color, color_before,
		"an identical refresh repainted the background")
	_drop_bar(bar)


func test_a_hidden_component_takes_no_space_and_leaves_no_date_zone() -> void:
	var vp := Vector2(1097.0, 507.0)
	var bar := _make_bar(_save(), vp, {"header_has_context": true})
	assert_false(bar.visible, "the collapsed bar stayed visible")
	assert_eq(bar.size, Vector2.ZERO, "the hidden bar kept a size")
	assert_true(bar.date_zone().is_empty(), "the hidden bar kept a date zone")
	var hints := DateHints.new()
	bar.add_date_hint(hints)
	assert_eq(hints.zones.size(), 0, "the hidden bar registered a date hint")
	_drop_bar(bar)


func test_the_date_zone_has_eight_units_each_side_and_fills_the_bar() -> void:
	var vp := Vector2(1600.0, 900.0)
	var bar := _make_bar(_save(), vp)
	var zone := bar.date_zone()
	assert_false(zone.is_empty(), "a visible save date produced no zone")
	assert_eq(str(zone["date"]), "2026-07-12", "the date zone lost its ISO date")
	var rect: Rect2 = zone["rect"]
	var day := FixtureCalendar.day_label("2026-07-12")
	var day_w := ChromeRhythm.width(UiTheme.medium(), day, StatusBarLayout.SIZE)
	assert_almost_eq(rect.size.y, bar.size.y, 0.01, "the date zone did not fill the bar height")
	assert_almost_eq(rect.size.x, day_w + StatusBarLayout.DATE_PAD * 2.0, 0.01,
		"the date zone did not pad eight units each side")
	var hints := DateHints.new()
	bar.add_date_hint(hints)
	bar.add_date_hint(null)
	assert_eq(hints.zones.size(), 1, "the date zone was not added to the host hints")
	assert_eq(str(hints.at(rect.get_center()).get("date", "")), "2026-07-12",
		"the host hint missed the date zone centre")
	assert_true(hints.at(Vector2(rect.position.x - 0.5, rect.get_center().y)).is_empty(),
		"the date zone answered left of its active area")
	_drop_bar(bar)


func test_hover_and_touch_hold_reveal_the_weekday_above_the_bar() -> void:
	var vp := Vector2(1600.0, 900.0)
	var bar := _make_bar(_save(), vp)
	var zone := bar.date_zone()
	var zone_rect: Rect2 = zone["rect"]
	var hints := DateHints.new()
	bar.add_date_hint(hints)
	var screen := FakeScreen.new()
	screen.vp = vp
	screen.hints = hints
	screen.mouse = zone_rect.get_center()
	var over := DateOverlay.new()
	add_child(over)
	over.screen = screen
	over._settle()
	assert_true(over.tooltip.visible, "desktop hover did not reveal the weekday")
	var label := over.tooltip.get_node("Label") as Label
	assert_eq(label.text, FixtureCalendar.weekday_label("2026-07-12"),
		"the weekday bubble named the wrong day")
	var panel := over.tooltip.get_node("Panel") as Panel
	assert_lte(panel.position.y + panel.size.y, bar.position.y + 0.01,
		"the weekday bubble did not open above the bar")
	assert_gte(panel.position.y, 0.0, "the weekday bubble left the viewport")
	screen.touch = true
	screen.holding = false
	over._settle()
	assert_false(over.tooltip.visible, "touch revealed the weekday without a hold")
	screen.holding = true
	over._settle()
	assert_true(over.tooltip.visible, "touch hold did not reveal the weekday")
	over.screen = null
	over._settle()
	assert_false(over.tooltip.visible, "the weekday bubble outlived its host")
	over.queue_free()
	_drop_bar(bar)


func test_a_high_density_bar_never_clips_its_text_or_enters_the_band() -> void:
	ChromeDensity.sync(1.0, null, 2.0)
	assert_eq(ChromeDensity.read_size(StatusBarLayout.SIZE), 20,
		"the high-density fixture did not reach readable minimum 20")
	var font := UiTheme.medium()
	var vp := Vector2(411.0, 914.0)
	var values := _save()
	values["tip_full"] = "LONG-PRESS A CLUB NAME TO FOLLOW IT"
	values["tip_short"] = "LONG-PRESS A NAME TO FOLLOW"
	var info := StatusBarLayout.layout(values, vp, font, Vector4(0.0, 0.0, 0.0, 24.0))
	assert_true(bool(info["visible"]), "the high-density portrait bar hid")
	var bar := info["bar"] as Rect2
	assert_gte(bar.size.y, ChromeRhythm.box_h(font, StatusBarLayout.SIZE)
		+ StatusBarLayout.PAD - 0.01, "the high-density bar clipped its text height")
	assert_lte(bar.end.y, ChromeRhythm.usable_bottom(vp, 24.0) + 0.01,
		"the high-density bar entered the reserved band")
	var context_rect := info["context_rect"] as Rect2
	assert_lte(context_rect.end.x, bar.end.x + 0.01,
		"the high-density context crossed the bar edge")
	var tip_rect := info["tip_rect"] as Rect2
	if not str(info["tip"]) == "":
		assert_lte(tip_rect.end.x, bar.end.x + 0.01,
			"the high-density tip crossed the bar edge")
		assert_lte(context_rect.end.x + StatusBarLayout.GAP, tip_rect.position.x + 0.01,
			"the high-density context and tip overlapped")
