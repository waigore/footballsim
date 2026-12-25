extends GdToolsTest


func _rect_color(parent: Control, node_name: String) -> Color:
	var child := parent.get_node_or_null(node_name)
	if child is ColorRect:
		return (child as ColorRect).color
	return Color(0, 0, 0, 0)


func test_neutral_fallback_for_empty_and_transparent() -> void:
	var n := WikiClubPalette.neutral()
	assert_false(bool(n["themed"]))
	assert_eq(n["bar"], UiTokens.C_GOLD)
	assert_eq(n["ink"], UiTokens.C_GOLD)
	assert_eq(n["wash"], UiTokens.C_BG)
	assert_eq(n["surface"], UiTokens.C_PANEL)
	assert_eq(n["secondary"], UiTokens.C_PANEL_LIGHT)
	assert_eq(n["active"], UiTokens.C_GOLD)
	assert_eq(WikiClubPalette.from_club({}), n)
	assert_eq(WikiClubPalette.from_club({"color": Color(1, 0, 0, 0)}), n)
	assert_eq(WikiClubPalette.from_club({"color": ""}), n)


func test_themed_wiki_row_paints_card_section_bar_and_door() -> void:
	var pal := WikiClubPalette.from_club({"color": "#ef0107", "shorts": "#ffffff"})
	assert_true(bool(pal["themed"]), "red club themed")
	var kv := WikiRow.new()
	add_child(kv)
	kv.size = Vector2(640.0, 34.0)
	kv.show_row({"k": "kv", "items": [["POSITION", "1", true], ["WON", "8", false]],
		"cols": 2, "card": true, "card_first": true, "card_last": true}, false, pal)
	assert_eq(_rect_color(kv, "CardBg"), pal["surface"], "card surface")
	assert_eq(_rect_color(kv, "CardTop"), pal["bar"], "card top bar")
	kv.queue_free()
	var sec := WikiRow.new()
	add_child(sec)
	sec.size = Vector2(640.0, 30.0)
	sec.show_row({"k": "section", "text": "TACTICAL PROFILE"}, false, pal)
	assert_eq(_rect_color(sec, "Accent"), pal["ink"], "section tick ink")
	sec.queue_free()
	var bar := WikiRow.new()
	add_child(bar)
	bar.size = Vector2(640.0, 24.0)
	bar.show_row({"k": "bar", "label": "PRESS", "value": 0.7}, false, pal)
	assert_eq(_rect_color(bar, "Fill"), pal["bar"], "bar fill")
	bar.queue_free()
	var neutral_sec := WikiRow.new()
	add_child(neutral_sec)
	neutral_sec.size = Vector2(640.0, 30.0)
	neutral_sec.show_row({"k": "section", "text": "LEAGUE TABLE"}, false)
	assert_eq(_rect_color(neutral_sec, "Accent"), UiTheme.color(&"gold"),
		"2-arg show_row keeps neutral gold")
	neutral_sec.queue_free()
