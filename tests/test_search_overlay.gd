extends GdToolsTest


func test_doors_list_the_field_clear_collapse_chips_and_rows() -> void:
	var box := Control.new()
	box.size = Vector2(1600, 900)
	add_child(box)
	var overlay := SearchOverlay.new()
	box.add_child(overlay)
	var state := EntitySearchState.new()
	state.changed()
	state.set_type(EntitySearch.CLUB)
	var door := Rect2(300, 6, 44, 44)
	overlay.settle(state, Vector2(1600, 900), true, Rect2(24, 64, 1552, 48), -1.0, door)
	var ids: Array = []
	for item in overlay.doors():
		ids.append(str(item["id"]))
	assert_true(ids.has("search:door"), "a phone door lost its press target")
	assert_true(ids.has("search:field"), "the field lost its press target")
	assert_true(ids.has("search:collapse"), "the phone collapse lost its press target")
	assert_true(ids.has("search:chip:%s" % EntitySearch.CLUB), "the chips lost their press targets")
	state.expanded = false
	overlay.settle(state, Vector2(1600, 900), true, Rect2(), -1.0, door)
	var bare: Array = []
	for item in overlay.doors():
		bare.append(str(item["id"]))
	assert_true(bare.has("search:door"), "a pateless phone lost its door")
	assert_false(bare.has("search:field"), "a pateless phone painted a field")
	assert_eq(overlay.list_rect(), Rect2(), "a closed list kept a rect")
	box.queue_free()


func test_the_clear_door_wins_over_the_field() -> void:
	var box := Control.new()
	box.size = Vector2(1600, 900)
	add_child(box)
	var overlay := SearchOverlay.new()
	box.add_child(overlay)
	var state := EntitySearchState.new()
	state.query = "man"
	state.expanded = true
	state.open = true
	overlay.settle(state, Vector2(1600, 900), false, Rect2(640, 14, 320, 30), -1.0)
	assert_true(overlay._field.clear.visible, "a typed query hid its clear door")
	var clear := Rect2(overlay._field.clear.position, overlay._field.clear.size)
	assert_eq(overlay.button_at(clear.get_center()), "search:clear",
		"a press on the clear glyph focused the field instead")
	box.queue_free()
