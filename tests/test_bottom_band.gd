extends GdToolsTest


func before_all() -> void:
	BottomBandFixtures.setup()


func after_all() -> void:
	BottomBandFixtures.teardown()


func before_each() -> void:
	BottomBandFixtures.simulate_safe_area()


func after_each() -> void:
	BottomBandFixtures.clear_safe_area()


func _surface_failures(sid: String, vp: Vector2, touch: bool) -> Array:
	var failures: Array = []
	var rects: Array = BottomBandFixtures.surface_rects(sid, vp, touch)
	var band := BottomBandFixtures.band_rect(vp)
	var usable := BottomBandFixtures.usable_bottom(vp)
	if rects.is_empty():
		failures.append("%s at %s (touch=%s): no rects reported"
			% [sid, str(vp), touch])
		return failures
	for entry in rects:
		var r: Rect2 = entry["rect"]
		if r.size.x <= 0.5 or r.size.y <= 0.5:
			continue
		if r.intersects(band) or r.end.y > usable + 0.5:
			failures.append("%s at %s (touch=%s): %s rect %s intersects band %s"
				% [sid, str(vp), touch, str(entry["id"]), str(r), str(band)])
	return failures


func test_the_band_helpers_follow_the_accepted_geometry() -> void:
	assert_eq(BottomBandFixtures.band_height(), 56.0, "the reserved band height changed")
	var vp := Vector2(1280.0, 720.0)
	assert_eq(BottomBandFixtures.band_rect(vp), Rect2(0.0, 640.0, 1280.0, 56.0),
		"the band rect does not sit above the safe area")
	assert_eq(BottomBandFixtures.usable_bottom(vp), 640.0,
		"usable bottom does not match the band top")
	assert_eq(BottomBandFixtures.band_reserve(vp), 80.0,
		"the reserve does not add the safe inset and band")
	assert_eq(BottomBandFixtures.scroll_extent(600.0, 720.0, 80.0), 600.0,
		"a body fitting above the band gained trailing pad")
	assert_eq(BottomBandFixtures.scroll_extent(700.0, 720.0, 80.0), 804.0,
		"an overflowing body did not add the band reserve and end pad")


func test_every_registered_surface_has_a_geometry_factory() -> void:
	var registry := BottomBandFixtures.registry()
	var ids: Array = []
	for entry in registry.get("surfaces", []):
		ids.append(str(entry["id"]))
	assert_gte(ids.size(), 20, "the registry lost its surfaces")
	for sid in ids:
		var rects := BottomBandFixtures.surface_rects(str(sid), Vector2(1280.0, 720.0), false)
		assert_false(rects.is_empty(),
			"the geometry test has no factory for registered surface %s" % str(sid))


func test_every_registered_surface_stays_out_of_the_bottom_band() -> void:
	var registry := BottomBandFixtures.registry()
	var failures: Array = []
	for entry in registry.get("surfaces", []):
		var sid := str(entry["id"])
		for vp in BottomBandFixtures.TOP_VIEWPORTS:
			for touch in [false, true]:
				failures.append_array(_surface_failures(sid, vp as Vector2, touch))
	assert_eq(failures.size(), 0, "\n".join(PackedStringArray(failures)))


func test_the_geometry_check_is_deterministic() -> void:
	var registry := BottomBandFixtures.registry()
	var failures: Array = []
	for entry in registry.get("surfaces", []):
		var sid := str(entry["id"])
		for vp in BottomBandFixtures.TOP_VIEWPORTS:
			for touch in [false, true]:
				var first := str(BottomBandFixtures.surface_rects(sid, vp as Vector2, touch))
				var second := str(BottomBandFixtures.surface_rects(sid, vp as Vector2, touch))
				if first != second:
					failures.append("%s at %s (touch=%s): %s != %s"
						% [sid, str(vp), touch, first, second])
	assert_eq(failures.size(), 0,
		"the geometry collection changed between identical runs:\n"
		+ "\n".join(PackedStringArray(failures)))


func test_scrolling_pages_scroll_their_last_row_above_the_band() -> void:
	for vp in BottomBandFixtures.TOP_VIEWPORTS:
		var v: Vector2 = vp
		var body := BottomBandFixtures.league_body_probe(v)
		var reserve := BottomBandFixtures.band_reserve(v)
		assert_almost_eq(float(body["reserve"]), reserve, 0.01,
			"the full-bleed league body did not reserve the band at %s" % str(v))
		assert_almost_eq(float(body["trailing"]), reserve + 24.0, 0.01,
			"the full-bleed league body did not add reserve plus end pad at %s" % str(v))
		assert_lte(float(body["cue_end"]), BottomBandFixtures.usable_bottom(v) + 0.01,
			"the MORE BELOW cue entered the band at %s" % str(v))
		assert_lte(float(body["fixed_bar_end"]), BottomBandFixtures.usable_bottom(v) + 0.01,
			"the league fixed-bar body entered the band at %s" % str(v))
		for touch in [false, true]:
			var listed := BottomBandFixtures.custom_list_probe(v, touch)
			assert_almost_eq(float(listed["trailing"]), reserve + 24.0, 0.01,
				"the custom list did not add reserve plus end pad at %s" % str(v))
			assert_almost_eq(float(listed["last_bottom"]),
				BottomBandFixtures.usable_bottom(v) - 24.0, 0.01,
				"the last custom list card did not land 24 units above the band at %s" % str(v))


func test_a_control_moved_into_the_band_is_reported_with_its_name() -> void:
	var vp := Vector2(844.0, 390.0)
	var band := BottomBandFixtures.band_rect(vp)
	var bad: Array = [BottomBandFixtures._rect("banner",
		Rect2(20.0, band.position.y + 4.0, 120.0, 44.0))]
	var failures: Array = []
	for entry in bad:
		var r: Rect2 = entry["rect"]
		if r.intersects(band) or r.end.y > BottomBandFixtures.usable_bottom(vp) + 0.5:
			failures.append("synthetic_surface at %s (touch=false): %s rect %s intersects band %s"
				% [str(vp), str(entry["id"]), str(r), str(band)])
	assert_eq(failures.size(), 1, "a control in the band was not reported")
	var message := str(failures[0])
	assert_true(message.contains("synthetic_surface"), "the failure lost the surface name")
	assert_true(message.contains("844.0, 390.0"), "the failure lost the viewport")
	assert_true(message.contains("banner"), "the failure lost the element name")
