extends GdToolsTest


const DESKTOP := Vector2(1600, 900)
const PHONE := Vector2(913, 411)


func _select() -> FloorSelect:
	var select := FloorSelect.new()
	add_child(select)
	return select


func _list() -> FloorList:
	var list := FloorList.new()
	add_child(list)
	return list


func test_the_select_prints_the_option_it_would_open_on() -> void:
	var select := _select()
	select.set_options(["NOT IN THIS SAVE", "1 LEAGUE · PREMIER LEAGUE",
		"2 LEAGUES · PREMIER LEAGUE, CHAMPIONSHIP"], 2)
	assert_eq(select.value(), "2 LEAGUES · PREMIER LEAGUE, CHAMPIONSHIP",
		"the closed control does not print the chosen option")
	assert_eq((select.get_node("Row/Value") as Label).text,
		"2 LEAGUES · PREMIER LEAGUE, CHAMPIONSHIP",
		"the closed control paints another string than its value")
	select.set_options(["NOT IN THIS SAVE"], 0)
	assert_eq(select.value(), "NOT IN THIS SAVE", "the off option lost its copy")
	select.queue_free()


func test_the_closed_control_ellipsizes_its_label_before_the_caret() -> void:
	var select := _select()
	var label := select.get_node("Row/Value") as Label
	var caret := select.get_node("Row/Caret") as Control
	var full := "5 LEAGUES · PREMIER LEAGUE, CHAMPIONSHIP, LEAGUE ONE, LEAGUE TWO, NATIONAL LEAGUE"
	select.set_options([full], 0)
	select.settle(Rect2(24.0, 40.0, 140.0, FloorSelect.HEIGHT))
	await get_tree().process_frame
	assert_eq(label.text, full, "the closed control trimmed the stored option string")
	assert_true(label.clip_text, "the closed control stopped clipping its label")
	assert_eq(label.text_overrun_behavior, TextServer.OVERRUN_TRIM_ELLIPSIS,
		"the closed control does not end overflow with an ellipsis")
	assert_eq(label.autowrap_mode, TextServer.AUTOWRAP_OFF,
		"the closed control wrapped its floor label")
	assert_eq(label.size_flags_horizontal, Control.SIZE_EXPAND_FILL,
		"the closed control lost its fill before the caret")
	assert_eq(select.size.y, FloorSelect.HEIGHT, "a long label grew the closed control")
	assert_lte(label.position.x + label.size.x, caret.position.x + 0.01,
		"the closed label can paint over the caret")
	var ink := UiTheme.bold().get_string_size(full, HORIZONTAL_ALIGNMENT_LEFT, -1,
		label.get_theme_font_size("font_size")).x
	assert_gt(ink, label.size.x, "the probe label was too short to overflow")
	select.queue_free()


func test_the_open_option_row_ellipsizes_inside_its_right_inset() -> void:
	var seat := FloorOptionRow.new()
	add_child(seat)
	seat.size = Vector2(180.0, 30.0)
	var full := "5 LEAGUES · PREMIER LEAGUE, CHAMPIONSHIP, LEAGUE ONE, LEAGUE TWO, NATIONAL LEAGUE"
	seat.paint(full, false, false)
	var label := seat.get_node("Text") as Label
	assert_eq(label.text, full, "the open row trimmed the stored option string")
	assert_true(label.clip_text, "the open row stopped clipping its label")
	assert_eq(label.text_overrun_behavior, TextServer.OVERRUN_TRIM_ELLIPSIS,
		"the open row does not end overflow with an ellipsis")
	assert_eq(label.autowrap_mode, TextServer.AUTOWRAP_OFF, "the open row wrapped its floor label")
	assert_eq(seat.size.y, 30.0, "a long label grew the open row")
	assert_eq(label.size.y, 30.0, "a long label grew the row's text box")
	assert_lte(label.position.x + label.size.x, seat.size.x - FloorOptionRow.INSET + 0.01,
		"the open row's label runs past its right inset")
	var ink := UiTheme.bold().get_string_size(full, HORIZONTAL_ALIGNMENT_LEFT, -1,
		label.get_theme_font_size("font_size")).x
	assert_gt(ink, label.size.x, "the probe label was too short to overflow")
	seat.queue_free()


func test_the_select_never_shows_a_blank() -> void:
	var select := _select()
	select.set_options([], 0)
	assert_eq(select.value(), "", "an empty list grew a label out of nothing")
	select.set_options(["ONLY"], 9)
	assert_eq(select.value(), "ONLY", "an out-of-range index did not clamp")
	select.queue_free()


func test_the_select_paints_every_state_from_its_own_rect() -> void:
	var select := _select()
	select.set_options(["A", "B"], 0)
	select.settle(Rect2(24.0, 40.0, 240.0, FloorSelect.HEIGHT))
	assert_eq(select.position, Vector2(24.0, 40.0), "the select left its rect")
	assert_eq(select.size, Vector2(240.0, FloorSelect.HEIGHT), "the select lost its size")
	assert_gte(select.size.y, 34.0, "the select fell under a finger")
	select.set_open(true)
	assert_true(select.opened, "the caret state did not read open")
	select.set_disabled(true)
	assert_true(select.disabled, "the select did not read disabled")
	select.queue_free()


func test_the_list_caps_at_five_rows_and_scrolls_the_rest() -> void:
	var list := _list()
	list.set_options(["0", "1", "2", "3", "4", "5", "6"], 0)
	assert_eq(list.visible_rows(), FloorList.VISIBLE_CAP, "the list lost its five-row cap")
	assert_eq(list.items().size(), FloorList.VISIBLE_CAP, "the list painted more than its cap")
	assert_gt(list.max_scroll(), 0.0, "a longer list does not scroll")
	list.scroll_by(1000.0)
	assert_eq(str(list.items()[list.items().size() - 1]["label"]), "6",
		"scrolling to the end did not reach the last option")
	list.queue_free()


func test_a_long_list_shrinks_its_height_before_it_clips() -> void:
	var list := _list()
	list.set_options(["0", "1", "2"], 0)
	assert_eq(list.visible_rows(), 3, "a short list claimed five rows")
	var short := list.list_height()
	list.set_options(["0", "1", "2", "3", "4"], 0)
	assert_gt(list.list_height(), short, "a long list did not grow its box")
	assert_eq(list.visible_rows(), 5, "a five-row list lost a row")
	assert_eq(list.max_scroll(), 0.0, "a list that fits still scrolls")
	list.set_options(["0", "1", "2", "3", "4", "5"], 0)
	assert_gt(list.max_scroll(), 0.0, "a six-row list does not scroll its sixth row")
	list.queue_free()


func test_the_list_flips_up_when_the_fold_below_is_short() -> void:
	var list := _list()
	list.set_options(["0", "1", "2"], 0)
	var anchor := Rect2(24.0, 300.0, 240.0, 34.0)
	var vp := Vector2(913, 411)
	var below := FloorListMetrics.place_for(anchor, vp, vp.y - 60.0,
		list.visible_rows(), list.touch)
	assert_lte(below.position.y, anchor.position.y, "the list did not flip up near the fold")
	assert_gte(below.position.y, FloorList.EDGE_INSET, "the flipped list left the sheet edge")
	assert_lte(below.end.y, anchor.position.y, "the flipped list sits on its own row")
	var tall := Rect2(24.0, 100.0, 240.0, 34.0)
	var roomy := FloorListMetrics.place_for(tall, Vector2(913, 600), 600.0,
		list.visible_rows(), list.touch)
	assert_gte(roomy.position.y, tall.end.y, "a roomy list opened upwards")
	assert_lte(roomy.end.y, 600.0 - FloorList.EDGE_INSET + 0.01,
		"a roomy list ran past the fold")
	assert_lte(roomy.end.x, 913.0 - FloorList.EDGE_INSET + 0.01, "the list ran off the sheet")
	assert_gte(roomy.position.x, FloorList.EDGE_INSET - 0.01, "the list touched the sheet edge")
	list.queue_free()


func test_only_the_marked_row_wins_a_press_and_a_press_picks_it() -> void:
	var list := _list()
	list.set_options(["0", "1", "2"], 1)
	list.settle(Rect2(24.0, 40.0, 240.0, list.list_height()))
	var second := list.row_rect(1)
	var third := list.row_rect(2)
	assert_eq(list.row_at(second.get_center()), 1, "the second row did not answer its own rect")
	assert_eq(list.row_at(third.get_center()), 2, "the third row did not answer its own rect")
	assert_eq(list.row_at(Vector2(4.0, 4.0)), -1, "a press outside a row hit a row")
	assert_eq(list.row_at(Vector2(600.0, 40.0)), -1, "a press off the panel hit a row")
	var seen: Array = []
	list.picked.connect(func(index: int) -> void: seen.append(index))
	assert_true(list.pick(2), "a legal pick was refused")
	assert_eq(seen, [2], "the pick did not announce its index")
	assert_eq(list.selected, 2, "the picked row did not keep the mark")
	assert_false(list.pick(9), "an out-of-range pick was accepted")
	list.queue_free()


func test_a_row_owns_its_mark_bar_label_and_plate() -> void:
	var seat := FloorOptionRow.new()
	add_child(seat)
	seat.size = Vector2(200.0, 30.0)
	seat.paint("HOME", false, false)
	assert_true(seat is Panel, "the row stopped being a panel seat")
	assert_false((seat.get_node("Mark") as ColorRect).visible, "an unmarked row lit its bar")
	assert_eq((seat.get_node("Text") as Label).text, "HOME", "the row lost its label")
	seat.paint("HOME", false, true)
	var bar := seat.get_node("Mark") as ColorRect
	assert_true(bar.visible, "a marked row hid its bar")
	assert_eq(bar.color, UiTheme.color(&"gold"), "the marked bar stopped reading the theme")
	assert_eq(bar.position, Vector2(2.0, FloorOptionRow.PAD), "the mark bar left its inset")
	seat.paint("HOME", true, true)
	assert_eq((seat.get_node("Text") as Label).get_theme_color("font_color"),
		UiTheme.color(&"gold"), "the chosen row stopped inking gold")
	seat.queue_free()


func test_the_list_seats_are_option_rows_that_track_its_state() -> void:
	var list := _list()
	list.set_options(["A", "B", "C"], 0)
	list.settle(Rect2(24.0, 40.0, 240.0, list.list_height()))
	assert_true(list.get_node_or_null("Skin") is Panel, "the list lost its plate skin")
	for seat in list.get_children():
		if not str(seat.name).begins_with("Option"):
			continue
		assert_true(seat is FloorOptionRow, "the list built a row that is not a FloorOptionRow")
	var first := list.get_node("Option0") as FloorOptionRow
	var second := list.get_node("Option1") as FloorOptionRow
	assert_true((first.get_node("Text") as Label).get_theme_color("font_color") \
		== UiTheme.color(&"gold"), "the chosen row's seat lost its gold ink")
	assert_true((second.get_node("Mark") as ColorRect).visible == false,
		"an unchosen row lit its mark bar under settle")
	list.move_mark(1)
	assert_true((second.get_node("Mark") as ColorRect).visible, "the mark did not repaint its seat")
	assert_false((first.get_node("Mark") as ColorRect).visible, "the old seat kept its bar")
	list.queue_free()


func test_the_list_moves_its_mark_with_the_keyboard() -> void:
	var list := _list()
	list.set_options(["0", "1", "2", "3", "4", "5", "6"], 0)
	list.move_mark(1)
	assert_eq(list.mark, 1, "Down did not move the mark")
	list.move_mark(-5)
	assert_eq(list.mark, 0, "Up ran the mark off the top")
	list.mark_last()
	assert_eq(list.mark, 6, "End did not reach the last option")
	assert_eq(str(list.items()[list.items().size() - 1]["label"]), "6",
		"the mark moved without scrolling its row into view")
	list.mark_first()
	assert_eq(list.mark, 0, "Home did not return the mark")
	assert_eq(list.scroll, 0.0, "Home did not return the scroll")
	list.queue_free()


func test_the_list_paints_its_plate_through_a_skin_child() -> void:
	var list := _list()
	list.set_options(["0", "1", "2"], 0)
	list.settle(Rect2(24.0, 40.0, 240.0, list.list_height()))
	var skin := list.get_node_or_null("Skin") as Panel
	assert_true(skin != null, "the list owns no plate of its own")
	assert_eq(skin.size, list.size, "the plate does not fill the list")
	assert_true(skin.visible, "a settled list hid its plate")
	list.queue_free()


func test_the_list_answers_its_rect_without_a_window_probe() -> void:
	var list := _list()
	list.set_options(["0", "1", "2"], 1)
	var anchor := Rect2(24.0, 300.0, 240.0, 34.0)
	var rect := FloorListMetrics.place_for(anchor, Vector2(913, 411), 351.0,
		list.visible_rows(), list.touch)
	assert_eq(rect.size.y, list.list_height(), "the placed rect lost the list height")
	assert_eq(rect.size.y, FloorListMetrics.height_for(3, false),
		"the placed rect lost the metric height")
	assert_eq(rect.position.x, FloorListMetrics.place_for(anchor, Vector2(913, 411), 351.0,
		3, false).position.x, "the placed rect drifted from its metric twin")
	list.queue_free()


func test_the_list_accepts_an_opt_in_row_cap_and_shows_its_scroll_bar() -> void:
	var list := _list()
	list.visible_cap = 10
	var labels: Array = []
	for i in range(14):
		labels.append(str(i))
	list.set_options(labels, 0)
	assert_eq(list.visible_rows(), 10, "the opt-in cap did not raise the visible rows")
	list.settle(Rect2(24.0, 40.0, 240.0, list.list_height()))
	assert_eq(list.items().size(), 10, "the list painted past its opt-in cap")
	assert_true((list.get_node("ScrollBar") as ColorRect).visible,
		"an overflowing list hid its scroll indicator")
	list.visible_cap = FloorList.VISIBLE_CAP
	list.set_options(["0", "1"], 0)
	list.settle(Rect2(24.0, 40.0, 240.0, list.list_height()))
	assert_false((list.get_node("ScrollBar") as ColorRect).visible,
		"a fitting list painted a scroll indicator")
	list.queue_free()


func test_heading_rows_carry_a_flag_and_cannot_be_selected() -> void:
	var list := _list()
	var england := load("res://assets/icons/flags/gb-eng.svg") as Texture2D
	var spain := load("res://assets/icons/flags/es.svg") as Texture2D
	var entries := [
		{"label": "England", "heading": true, "flag": england},
		{"label": "Premier League", "id": "PL", "indent": 14.0},
		{"label": "Spain", "heading": true, "flag": spain},
		{"label": "La Liga", "id": "LL", "indent": 14.0},
	]
	list.set_options(entries, 1)
	list.settle(Rect2(24.0, 40.0, 240.0, list.list_height()))
	assert_false(list.is_selectable(0), "a heading read as selectable")
	assert_true(list.is_selectable(1), "a league read as a heading")
	assert_false(list.pick(0), "the list picked a heading")
	assert_true(list.pick(3), "the list refused a league")
	list.mark_first()
	assert_eq(list.mark, 1, "Home landed on a heading")
	list.move_mark(1)
	assert_eq(list.mark, 3, "Down did not skip the next nation heading")
	list.move_mark(-1)
	assert_eq(list.mark, 1, "Up did not skip the nation heading")
	list.mark_last()
	assert_eq(list.mark, 3, "End did not reach the last league")
	var heading := list.get_node("Option0") as FloorOptionRow
	assert_true((heading.get_node("Flag") as TextureRect).visible, "a heading hid its flag")
	assert_false((heading.get_node("Mark") as ColorRect).visible, "a heading lit a mark bar")
	assert_eq((heading.get_node("Text") as Label).get_theme_color("font_color"),
		UiTheme.color(&"dim"), "a heading stopped reading muted")
	var league := list.get_node("Option1") as FloorOptionRow
	assert_eq((league.get_node("Text") as Label).position.x,
		FloorOptionRow.MARK_W + 8.0 + 14.0, "an indented league left its indent")
	list.queue_free()


func test_the_select_can_lead_with_a_flag() -> void:
	var select := _select()
	var england := load("res://assets/icons/flags/gb-eng.svg") as Texture2D
	select.set_options(["England · Premier League"], 0, england)
	select.settle(Rect2(24.0, 40.0, 240.0, FloorSelect.HEIGHT))
	var flag := select.get_node("Row/Flag") as TextureRect
	assert_true(flag.visible, "the flagged select hid its flag")
	assert_eq(flag.texture, england, "the flagged select drew another flag")
	assert_eq(select.value(), "England · Premier League", "the flagged select lost its copy")
	select.set_options(["Other · Custom"], 0, null)
	assert_false(flag.visible, "a flagless select kept its flag")
	select.queue_free()


func test_the_picker_placement_clamps_below_its_anchor() -> void:
	var anchor := Rect2(24.0, 100.0, 240.0, 34.0)
	var rows := FloorListMetrics.cap_below(anchor, Vector2(913, 411), 411.0, 80, true, 7)
	assert_lte(rows, 7, "the touch picker exceeded its cap")
	var rect := FloorListMetrics.place_below(anchor, Vector2(913, 411), 411.0, 80, true, 7, rows)
	assert_gte(rect.position.y, anchor.end.y, "the picker list opened above its anchor")
	assert_lte(rect.end.y, 411.0 - FloorList.EDGE_INSET + 0.01,
		"the picker list ran past the fold")


func test_the_tick_keeps_its_label_tick_and_reason_when_disabled() -> void:
	var tick := TickButton.new()
	add_child(tick)
	tick.setup("DOMESTIC CUPS", true, false, "")
	tick.settle(Rect2(24.0, 40.0, 240.0, TickButton.HEIGHT))
	assert_true(tick.checked, "the tick did not start checked")
	assert_eq((tick.get_node("Text") as Label).text, "DOMESTIC CUPS", "the tick lost its label")
	assert_false((tick.get_node("Reason") as Label).visible, "a tick with no reason painted one")
	var roomy := tick.size.y
	tick.set_disabled(true, "CUPS NEED A LEAGUE")
	assert_eq(tick.size.y, roomy, "the disabled tick changed the row height")
	assert_eq((tick.get_node("Reason") as Label).text, "CUPS NEED A LEAGUE",
		"the disabled tick lost its reason")
	assert_true((tick.get_node("Reason") as Label).visible, "the disabled tick hid its reason")
	assert_true((tick.get_node("Text") as Label).text == "DOMESTIC CUPS",
		"the disabled tick dropped its label")
	assert_true((tick.get_node("Box") as Panel).visible, "the disabled tick dropped its box")
	assert_false(tick.toggle(), "a disabled tick toggled anyway")
	tick.queue_free()


func test_a_tick_never_clips_the_reason_it_paints() -> void:
	var tick := TickButton.new()
	add_child(tick)
	tick.setup("CUPS", false, true, "CUPS NEED A LEAGUE")
	var text := tick.get_node("Text") as Label
	var hint := tick.get_node("Reason") as Label
	tick.settle(Rect2(24.0, 40.0, 240.0, TickButton.HEIGHT))
	if TickButton.caption_height() <= tick.size.y:
		assert_true(hint.visible, "a row with room hid its reason")
	else:
		assert_false(hint.visible, "a row too short for its reason clipped it anyway")
		assert_eq(text.size.y, tick.size.y, "a single-line tick lost the row's height")
	tick.settle(Rect2(24.0, 40.0, 240.0, TickButton.caption_height() + 4.0))
	assert_true(hint.visible, "a caption-sized row hid its reason")
	assert_eq(text.size.y, TickButton._line_height(TickButton.LABEL_SIZE),
		"the label took more than its own line")
	assert_lte(hint.position.y + hint.size.y, tick.size.y + 0.01,
		"the reason runs past the row it was laid out in")
	assert_gte(hint.size.y, TickButton._line_height(TickButton.REASON_SIZE),
		"the reason line is shorter than the type it paints")
	tick.queue_free()


func test_the_tick_relays_out_when_its_container_resizes_it() -> void:
	var tick := TickButton.new()
	add_child(tick)
	tick.setup("THIS MATCH ONLY", true)
	tick.size = Vector2(0.0, 44.0)
	var text := tick.get_node("Text") as Label
	assert_lt(text.size.x, 10.0, "a zero-width tick claimed label room")
	tick.size = Vector2(260.0, 44.0)
	assert_gt(text.size.x, 100.0, "the tick label collapsed after resize")
	assert_lte(text.position.x + text.size.x, tick.size.x + 0.01,
		"the label runs past the resized tick")
	var holder := VBoxContainer.new()
	add_child(holder)
	tick.get_parent().remove_child(tick)
	holder.add_child(tick)
	holder.size = Vector2(240.0, 44.0)
	tick.size = Vector2(240.0, 44.0)
	assert_gt(text.size.x, 0.0, "a container-parented tick lost its label width")
	assert_lte(text.position.x + text.size.x, tick.size.x + 0.01,
		"a container-parented label runs past its row")
	holder.queue_free()


func test_the_tick_toggles_only_when_live() -> void:
	var tick := TickButton.new()
	add_child(tick)
	tick.setup("DOMESTIC CUPS", true, false, "")
	assert_true(tick.toggle(), "a live tick refused to toggle")
	assert_false(tick.checked, "the tick did not turn off")
	assert_true((tick.get_node("Box") as Panel).visible, "the tick lost its box")
	tick.queue_free()


func test_no_control_reaches_for_a_window_or_a_popup() -> void:
	for path in ["res://ui/components/floor_select.gd", "res://ui/components/floor_list.gd",
			"res://ui/components/floor_option_row.gd", "res://ui/components/tick_button.gd"]:
		var source := FileAccess.get_file_as_string(path)
		assert_true(source != "", "%s is missing" % path)
		for banned in ["OptionButton", "PopupMenu", "popup(", "Window"]:
			assert_false(source.contains(banned), "%s reaches for %s" % [path, banned])


func test_the_controls_are_container_built_and_theme_read() -> void:
	for path in ["res://ui/components/floor_select.gd", "res://ui/components/floor_list.gd",
			"res://ui/components/floor_option_row.gd", "res://ui/components/tick_button.gd"]:
		var source := FileAccess.get_file_as_string(path)
		assert_false(source.contains("func _draw("), "%s paints its layout" % path)
		assert_true(source.contains("UiTheme.color("), "%s forks its own palette" % path)
		assert_false(source.contains("OS.get_name"), "%s branches on the platform" % path)
