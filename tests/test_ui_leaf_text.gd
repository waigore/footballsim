extends GdToolsTest


const LEAVES := [
	"scripts/ui/leaf_text.gd",
]

const CALLERS := [
	"scripts/ui/cup_card.gd",
	"scripts/ui/cup_tie_card.gd",
	"scripts/ui/pre_match_view.gd",
	"scripts/ui/pre_match_side.gd",
	"scripts/ui/picker_view.gd",
	"scripts/ui/table_row.gd",
	"ui/components/plan_row.gd",
]


func test_the_pooled_leaf_text_is_the_only_copy() -> void:
	var text := FileAccess.get_file_as_string(LEAVES[0])
	assert_false(text.is_empty(), "the leaf text module did not load")
	for helper in ["static func label(", "static func place(", "static func place_right("]:
		assert_true(text.contains(helper), "the leaf text module lost %s" % helper)


func test_no_leaves_reach_into_the_shared_text_helpers() -> void:
	for path in CALLERS:
		var text := FileAccess.get_file_as_string(path)
		assert_false(text.is_empty(), "%s did not load" % path)
		for helper in ["func _label(", "func _place(", "func _place_right("]:
			assert_eq(text.find(helper), -1, "%s still copies %s" % [path, helper])


func test_the_pooled_label_keeps_the_leaf_shape() -> void:
	var leaf := LeafText.label("Probe", 12, HORIZONTAL_ALIGNMENT_RIGHT, true)
	assert_eq(leaf.name, "Probe", "the label lost its name")
	assert_eq(leaf.horizontal_alignment, HORIZONTAL_ALIGNMENT_RIGHT, "the label lost its align")
	assert_eq(leaf.vertical_alignment, VERTICAL_ALIGNMENT_TOP, "the label lost its valign")
	assert_true(leaf.clip_text, "the label stopped clipping")
	assert_eq(leaf.mouse_filter, Control.MOUSE_FILTER_IGNORE, "the label started catching the mouse")
	assert_eq(leaf.get_theme_font_size("font_size"), 12, "the label lost its size")
	assert_not_null(leaf.get_theme_font("font"), "the label lost its font")
	leaf.free()


func test_the_pooled_place_sits_the_baseline_on_the_font() -> void:
	var leaf := LeafText.label("Probe", 12, HORIZONTAL_ALIGNMENT_LEFT, false)
	add_child(leaf)
	LeafText.place(leaf, Vector2(20.0, 40.0), 12, 100.0)
	var ascent: float = leaf.get_theme_font("font").get_ascent(12)
	assert_almost_eq(leaf.position.x, 20.0, 0.01, "the leaf left its baseline column")
	assert_almost_eq(leaf.position.y, 40.0 - ascent, 0.01, "the leaf ignored the font ascent")
	assert_almost_eq(leaf.size.x, 100.0, 0.01, "the leaf ignored its width")
	LeafText.place_right(leaf, Vector2(200.0, 40.0), 12)
	var width: float = leaf.size.x
	assert_almost_eq(
		leaf.position.x + width, 200.0 + 2.0, 0.01, "the leaf ignored its right edge"
	)
	assert_almost_eq(leaf.position.y, 40.0 - ascent, 0.01, "the right leaf ignored the ascent")
	LeafText.place(leaf, Vector2(20.0, 40.0), 12, -30.0)
	assert_eq(leaf.size.x, 1.0, "the leaf grew past its column")
	var blank := Label.new()
	blank.name = "Blank"
	blank.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	blank.clip_text = true
	blank.mouse_filter = Control.MOUSE_FILTER_STOP
	blank.add_theme_font_size_override("font_size", 12)
	LeafText.place(blank, Vector2(20.0, 40.0), 9, 50.0)
	assert_eq(blank.size.x, 50.0, "the defaulted leaf lost its column")
	LeafText.place_right(blank, Vector2(80.0, 40.0), 9)
	assert_almost_eq(
		blank.position.x + blank.size.x, 82.0, 0.01, "the defaulted leaf lost its right edge"
	)
	blank.free()
	leaf.queue_free()
