extends GdToolsTest

const ROW_H := 34.0


func test_the_label_compacts_below_its_breakpoint() -> void:
	assert_true(NationLabel.compact(559.99), "a row room below the breakpoint stayed wide")
	assert_false(NationLabel.compact(560.0), "a row room at the breakpoint compacted")
	assert_false(NationLabel.compact(1000.0), "a comfortable row room compacted")


func test_a_country_keeps_its_full_name_when_wide_and_its_code_when_compact() -> void:
	assert_eq(NationLabel.text_for("Netherlands", true), "NED",
		"a compact country did not drop to its code")
	assert_eq(NationLabel.text_for("Netherlands", false), "NETHERLANDS",
		"a wide country did not keep its full name")
	assert_eq(NationLabel.code_for("england"), "ENG", "the code was not upper-cased")


func test_a_country_without_a_code_falls_back_to_its_full_name() -> void:
	assert_eq(NationLabel.code_for("Atlantis"), "", "an unknown country invented a code")
	assert_eq(NationLabel.text_for("Atlantis", true), "ATLANTIS",
		"an unknown country dropped to an invented code")
	assert_eq(NationLabel.flag_for("Atlantis"), null, "an unknown country invented a flag")


func test_the_label_reads_the_shared_flag_and_code_tables() -> void:
	for country in LeaguePyramidLinks.chains().keys():
		var name := str(country)
		assert_ne(NationLabel.code_for(name), "", "%s lost its code" % name)
		assert_not_null(NationLabel.flag_for(name), "%s lost its flag" % name)
		assert_eq(NationLabel.text_for(name, true), NationLabel.code_for(name),
			"%s compacted to the wrong text" % name)
		assert_eq(NationLabel.text_for(name, false), name.to_upper(),
			"%s did not keep its full name" % name)
	assert_eq(NationLabel.code_for("Turkey"), "TUR", "Turkey did not resolve to TUR")
	assert_not_null(NationLabel.flag_for("Turkey"), "Turkey lost its flag")


func test_need_reserves_the_flag_and_gap_only_when_a_flag_exists() -> void:
	var px: int = ChromeDensity.read_size(10)
	var flag_w: float = EntityLabel.icon_size(ROW_H).x
	assert_almost_eq(NationLabel.need("Netherlands", false, ROW_H, px),
		flag_w + NationLabel.FLAG_GAP
		+ UiTheme.bold().get_string_size("NETHERLANDS", HORIZONTAL_ALIGNMENT_LEFT, -1, px).x, 0.01,
		"the need for a flagged nation dropped its flag or gap")
	assert_almost_eq(NationLabel.need("Netherlands", true, ROW_H, px),
		flag_w + NationLabel.FLAG_GAP
		+ UiTheme.bold().get_string_size("NED", HORIZONTAL_ALIGNMENT_LEFT, -1, px).x, 0.01,
		"the need for a compact nation dropped its flag or gap")
	assert_almost_eq(NationLabel.need("Atlantis", false, ROW_H, px),
		UiTheme.bold().get_string_size("ATLANTIS", HORIZONTAL_ALIGNMENT_LEFT, -1, px).x, 0.01,
		"a flagless nation still reserved a flag column")
	assert_almost_eq(flag_w, EntityLabel.flag_box(EntityLabel.icon_size(ROW_H).y).x, 0.01,
		"the reserved flag width broke the flag box proportions")


func test_settle_paints_flag_and_name_inside_the_rect() -> void:
	var px: int = ChromeDensity.read_size(10)
	var label := NationLabel.new()
	add_child(label)
	label.settle(Rect2(10.0, 20.0, 140.0, ROW_H), "Netherlands", false, px)
	assert_true(label.visible, "a painted label stayed hidden")
	assert_eq(label.position, Vector2(10.0, 20.0), "the label ignored its rect origin")
	assert_eq(label.size, Vector2(140.0, ROW_H), "the label ignored its rect size")
	var flag := label.get_node("Flag") as TextureRect
	var text := label.get_node("Text") as Label
	assert_true(flag.visible, "a flagged nation hid its flag")
	assert_not_null(flag.texture, "a flagged nation painted an empty flag")
	assert_almost_eq(flag.position.x, 0.0, 0.01, "the flag did not sit at the left edge")
	assert_almost_eq(flag.position.y + flag.size.y * 0.5, ROW_H * 0.5, 0.01,
		"the flag was not vertically centred")
	assert_almost_eq(flag.size.x / flag.size.y, 4.0 / 3.0, 0.01,
		"the painted flag lost its 4:3 proportions")
	assert_almost_eq(text.position.x, flag.size.x + NationLabel.FLAG_GAP, 0.01,
		"the name did not clear the flag")
	assert_almost_eq(text.position.x + text.size.x, 140.0, 0.01,
		"the name overran the rect right edge")
	assert_almost_eq(text.size.y, ROW_H, 0.01, "the name did not span the row height")
	assert_eq(text.vertical_alignment, VERTICAL_ALIGNMENT_CENTER,
		"the name was not vertically centred")
	assert_eq(text.text_overrun_behavior, TextServer.OVERRUN_TRIM_ELLIPSIS,
		"the name clips without an ellipsis")
	assert_eq(text.text, "NETHERLANDS", "the wide label painted the wrong name")
	assert_eq(text.get_theme_font_size("font_size"), px, "the label ignored its font size")
	label.queue_free()


func test_settle_without_a_flag_starts_the_name_at_the_left_edge() -> void:
	var px: int = ChromeDensity.read_size(10)
	var label := NationLabel.new()
	add_child(label)
	label.settle(Rect2(0.0, 0.0, 120.0, ROW_H), "Atlantis", false, px)
	var flag := label.get_node("Flag") as TextureRect
	var text := label.get_node("Text") as Label
	assert_false(flag.visible, "a flagless nation kept an empty flag box")
	assert_almost_eq(text.position.x, 0.0, 0.01, "a flagless nation still indented its name")
	assert_almost_eq(text.size.x, 120.0, 0.01, "a flagless nation did not take the full width")
	assert_eq(text.text, "ATLANTIS", "the flagless label painted the wrong name")
	label.queue_free()


func test_a_compact_label_paints_its_code_and_fits_a_short_row() -> void:
	var px: int = ChromeDensity.read_size(10)
	var label := NationLabel.new()
	add_child(label)
	label.settle(Rect2(0.0, 0.0, 36.0, ROW_H), "Netherlands", true, px)
	var text := label.get_node("Text") as Label
	assert_true(text.text.ends_with("…"), "an overflowing compact code kept no ellipsis")
	assert_lte(UiTheme.bold().get_string_size(text.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x,
		text.size.x + 0.01,
		"a fitted compact code still runs wider than its text room")
	label.queue_free()


func test_a_long_flagless_name_ellipsizes_inside_its_text_room() -> void:
	var px: int = ChromeDensity.read_size(10)
	var label := NationLabel.new()
	add_child(label)
	label.settle(Rect2(0.0, 0.0, 24.0, ROW_H), "Atlantis", false, px)
	var flag := label.get_node("Flag") as TextureRect
	var text := label.get_node("Text") as Label
	assert_false(flag.visible, "an unknown country drew a flag box")
	assert_almost_eq(text.position.x, 0.0, 0.01, "an unknown country indented its name")
	assert_true(text.text.ends_with("…"), "a long flagless name kept no ellipsis")
	assert_lte(UiTheme.bold().get_string_size(text.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x,
		text.size.x + 0.01,
		"a long flagless name runs wider than its text room")
	label.queue_free()
