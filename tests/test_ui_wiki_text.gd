extends GdToolsTest


const WIKI := "scripts/ui/wiki_text.gd"

const REUSERS := [
	"scripts/ui/cup_list.gd",
	"scripts/ui/cup_tie_list.gd",
	"scripts/ui/leaf_text.gd",
	"scripts/ui/league_panel_view.gd",
	"scripts/ui/result_event_line.gd",
	"scripts/ui/result_event_list.gd",
	"scripts/ui/result_labels.gd",
]


func test_wiki_text_owns_the_ascent_read() -> void:
	var text := FileAccess.get_file_as_string(WIKI)
	assert_false(text.is_empty(), "the shared text module did not load")
	assert_true(text.contains("static func ascent("),
		"the shared text module lost the ascent read")
	for path in REUSERS:
		var copy := FileAccess.get_file_as_string(path)
		assert_false(copy.is_empty(), "%s did not load" % path)
		assert_eq(copy.find("font.get_ascent("), -1,
			"%s still reads the baseline itself" % path)


func test_the_raw_label_factories_are_retired() -> void:
	for path in ["scripts/ui/cup_list.gd", "scripts/ui/cup_tie_list.gd"]:
		var copy := FileAccess.get_file_as_string(path)
		assert_eq(copy.find("func _label("), -1, "%s still copies a label factory" % path)
	var panel := FileAccess.get_file_as_string("scripts/ui/league_panel_view.gd")
	assert_true(panel.contains("WikiText.label(self,"), "the panel stopped pooling its text")
	var event := FileAccess.get_file_as_string("scripts/ui/result_event_line.gd")
	assert_true(event.contains("WikiText.new_label("), "the event line stopped pooling its text")


func test_the_ascent_reads_the_font() -> void:
	var label := WikiText.new_label(12, true, UiTheme.color(&"text"))
	add_child(label)
	var font: Font = label.get_theme_font("font")
	assert_not_null(font, "the probe label lost its font")
	assert_almost_eq(WikiText.ascent(label, 12), font.get_ascent(12), 0.01,
		"the ascent ignored the font")
	label.queue_free()


func test_the_delegated_label_keeps_its_shape() -> void:
	var result := ResultLabels.label("Score", 11, true, UiTheme.color(&"gold"))
	assert_eq(result.name, "Score", "the result label lost its name")
	assert_eq(result.vertical_alignment, VERTICAL_ALIGNMENT_TOP, "the result label lost its valign")
	assert_true(result.clip_text, "the result label stopped clipping")
	assert_eq(result.mouse_filter, Control.MOUSE_FILTER_IGNORE,
		"the result label started catching the mouse")
	assert_eq(result.get_theme_color("font_color"), UiTheme.color(&"gold"),
		"the result label lost its ink")
	result.free()
	var leaf := LeafText.label("Probe", 12, HORIZONTAL_ALIGNMENT_RIGHT, true)
	assert_eq(leaf.horizontal_alignment, HORIZONTAL_ALIGNMENT_RIGHT, "the leaf lost its align")
	assert_eq(leaf.vertical_alignment, VERTICAL_ALIGNMENT_TOP, "the leaf lost its valign")
	assert_eq(leaf.mouse_filter, Control.MOUSE_FILTER_IGNORE, "the leaf took the mouse")
	leaf.free()