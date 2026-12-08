extends GdToolsTest


func test_the_lane_places_rows_inside_the_outer_margin() -> void:
	var lane := SheetLane.new(Vector2(400.0, 800.0), 10.0, 30.0, 5.0)
	var items: Array = []
	var box := lane.row(items, {"id": "a", "kind": "row"})
	assert_eq(box, Rect2(24.0, 10.0, 352.0, 30.0), "the lane lost its outer margin")
	var laid: Dictionary = items[0]
	assert_eq(laid["rect"], box, "the lane did not write the row rect")
	assert_almost_eq(lane.y, 45.0, 0.01, "the lane did not step a row and its gap")
	assert_eq(lane.width(), 352.0, "the lane measured the wrong body width")
	assert_eq(lane.rect(20.0).size.y, 20.0, "an explicit height was ignored")
	assert_eq(lane.at(100.0, 50.0), Rect2(100.0, 45.0, 50.0, 30.0),
		"the lane lost a partial-width row")


func test_captions_and_notes_step_their_shared_rhythm() -> void:
	var lane := SheetLane.new(Vector2(400.0, 800.0), 10.0, 30.0, 5.0)
	var items: Array = []
	lane.caption(items, "TERMS")
	assert_almost_eq(lane.y, 34.0, 0.01, "a caption did not step 20 plus 4")
	lane.note(items, "No rows")
	assert_almost_eq(lane.y, 60.0, 0.01, "a note did not step 22 plus 4")
	lane.caption(items, "BIDS", 18.0, 6.0)
	assert_almost_eq(lane.y, 84.0, 0.01, "a tight caption did not honour its gap")
	lane.note(items, "Closed", 20.0, 2.0)
	assert_almost_eq(lane.y, 106.0, 0.01, "a short note did not honour its gap")
	assert_eq(str(items[0]["kind"]), "caption", "a caption lost its kind")
	assert_eq(str(items[1]["kind"]), "note", "a note lost its kind")
	assert_eq(str(items[1]["id"]), "", "a note claimed a door")
	lane.skip(9.0)
	assert_almost_eq(lane.y, 115.0, 0.01, "the lane ignored a section gap")


func test_a_row_can_step_by_its_own_height_and_gap() -> void:
	var lane := SheetLane.new(Vector2(1600.0, 900.0), 20.0, 34.0)
	var items: Array = []
	var box := lane.row(items, {"id": "t", "kind": "term"}, 24.0, 2.0)
	assert_eq(box.size, Vector2(1552.0, 24.0), "the lane lost the tall row")
	assert_almost_eq(lane.y, 46.0, 0.01, "the lane lost a two-pixel row step")
	lane.row(items, {"id": "u", "kind": "term"}, -1.0, -1.0)
	assert_almost_eq(lane.y, 86.0, 0.01, "the lane lost its default row step")
