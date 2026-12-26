extends GdToolsTest


var dir := ""


func before_each() -> void:
	dir = "user://debug_test/%d" % Time.get_ticks_usec()
	DisplayCaps.clear_simulated_safe_margins()


func after_each() -> void:
	DisplayCaps.clear_simulated_safe_margins()
	var path := ProjectSettings.globalize_path("user://debug_test")
	if DirAccess.dir_exists_absolute(path):
		OS.move_to_trash(path)
	SoftKeyboard.on_height = Callable()


func _image(w: int, h: int) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color.RED)
	return img


func test_frames_crop_in_viewport_space_and_save() -> void:
	var img := _image(200, 100)
	var crop := FrameGrab.crop(img, Rect2(10, 5, 20, 10), Vector2(100, 50))
	assert_eq(crop.get_size(), Vector2i(40, 20), "logical rect scales to pixels")
	assert_null(FrameGrab.crop(img, Rect2(500, 500, 5, 5), Vector2(100, 50)), "outside")
	assert_null(FrameGrab.crop(null, Rect2(0, 0, 5, 5), Vector2(100, 50)), "no frame")
	assert_null(FrameGrab.read(null), "no viewport")
	assert_eq(FrameGrab.save_png(null, dir.path_join("x.png")), ERR_INVALID_PARAMETER, "nothing to save")
	assert_eq(FrameGrab.save_png(img, dir.path_join("x.png")), OK, "saved")
	assert_true(FileAccess.file_exists(dir.path_join("x.png")), "file on disk")


func test_keys_use_the_unambiguous_alphabet() -> void:
	var store := DebugIncidentStore.new(dir)
	for i in range(50):
		var key := store.new_key()
		assert_true(DebugIncidentStore.valid_key(key), "valid %s" % key)
	assert_false(DebugIncidentStore.valid_key("DBG-0O1IL"), "ambiguous characters refused")
	assert_false(DebugIncidentStore.valid_key("DBG-ABC"), "too short")
	assert_false(DebugIncidentStore.valid_key("XYZ-ABCDE"), "wrong prefix")


func test_incidents_round_trip_through_memory_and_disk() -> void:
	var store := DebugIncidentStore.new(dir)
	var key := store.add({"tag": "bug", "comment": "Keeper drifted", "created_at": "2026-12-21T10:00:00",
		"screen": "match"}, _image(64, 32), _image(8, 8), {"actions": [{"kind": "pass"}]})
	assert_true(DebugIncidentStore.valid_key(key), "key")
	assert_eq(str(store.get_incident(key)["files"]["match_trace"]), "match_trace.json", "trace file named")
	assert_false(store.png(key, "crop").is_empty(), "crop from memory")
	assert_true(store.png(key, "nope").is_empty(), "unknown frame")
	assert_true(store.persist(key), "written")
	assert_false(store.persist("DBG-ZZZZZ"), "unknown key not written")
	for file_name in ["incident.json", "crop.png", "full.png", "match_trace.json"]:
		assert_true(FileAccess.file_exists(store.dir_of(key).path_join(file_name)), file_name)
	var fresh := DebugIncidentStore.new(dir)
	assert_eq(str(fresh.get_incident(key)["comment"]), "Keeper drifted", "read back from disk")
	assert_eq(fresh.trace_of(key)["actions"].size(), 1, "trace from disk")
	assert_false(fresh.png(key, "full").is_empty(), "png from disk")
	assert_true(fresh.get_incident("DBG-ZZZZZ").is_empty(), "missing")
	var rows := fresh.list()
	assert_eq(rows.size(), 1, "listed from disk")
	assert_true(bool(rows[0]["has_match_trace"]), "trace flagged")
	assert_eq(str(rows[0]["comment_preview"]), "Keeper drifted", "preview")
	var plain := fresh.add({"tag": "enhancement", "comment": "Menu", "created_at": "2026-12-21T11:00:00"},
		null, null)
	assert_eq(str(fresh.get_incident(plain)["files"]["crop"]), "", "no crop file")
	assert_eq(fresh.list().size(), 2, "memory and disk merged")
	assert_eq(str(fresh.list()[1]["key"]), plain, "sorted by time")


func test_affected_ui_lists_hits_with_ancestors() -> void:
	var panel := Panel.new()
	panel.name = "Board"
	panel.position = Vector2(0, 0)
	panel.size = Vector2(200, 200)
	add_child(panel)
	var label := Label.new()
	label.name = "Title"
	label.text = "Hello"
	label.position = Vector2(10, 10)
	label.size = Vector2(60, 20)
	panel.add_child(label)
	var far := Button.new()
	far.name = "Far"
	far.position = Vector2(150, 150)
	far.size = Vector2(30, 30)
	panel.add_child(far)
	var rows := DebugUiTree.affected(panel, Rect2(12, 12, 10, 10), {panel: {"screen": "test"}})
	var names: Array = []
	for row in rows:
		names.append(str(row["name"]))
	assert_eq(names, ["Board", "Title"], "the hit and its ancestor, not the far button")
	assert_eq(str(rows[1]["text"]), "Hello", "label text")
	assert_eq((rows[1]["rect"] as Array).size(), 4, "rect")
	assert_eq(str(rows[0]["state"]["screen"]), "test", "self-drawn state attached")
	assert_eq(int(rows[0]["children"]), 2, "child count")
	panel.free()


func test_capture_selects_annotates_and_shows_a_key() -> void:
	var cap := DebugCapture.new()
	add_child(cap)
	cap.describe = func(_r: Rect2) -> String: return "2 players"
	var sent: Array = []
	cap.submitted.connect(func(r: Rect2, tag: String, text: String) -> void: sent.append([r, tag, text]))
	cap.begin(Vector2(10, 10))
	cap.finish(Vector2(14, 14))
	assert_eq(cap.stage, "select", "tiny selection refused")
	assert_true(cap.hint.visible, "hint shown")
	cap.begin(Vector2(100, 80))
	cap.drag(Vector2(20, 20))
	assert_eq(cap.readout.text, "80×60 px · 2 players", "live readout")
	cap.finish(Vector2(20, 20))
	assert_eq(cap.stage, "annotate", "annotate opens")
	assert_true(cap.annotate.visible, "popup visible")
	assert_true(cap.annotate.submit_door.disabled, "blank comment blocked")
	cap.annotate.comment.text = "   "
	cap.annotate._sync()
	assert_true(cap.annotate.submit_door.disabled, "whitespace blocked")
	cap.annotate.submit()
	assert_true(sent.is_empty(), "nothing sent")
	cap.redraw()
	assert_eq(cap.stage, "select", "redraw returns to selection")
	cap.begin(Vector2(20, 20))
	cap.finish(Vector2(100, 80))
	cap.annotate.set_tag("enhancement")
	cap.annotate.set_tag("nope")
	cap.annotate.comment.text = " Keeper stepped away "
	cap.annotate._sync()
	assert_false(cap.annotate.submit_door.disabled, "submit enabled")
	cap.annotate.submit()
	assert_eq(sent.size(), 1, "submitted once")
	assert_eq(sent[0][0], Rect2(20, 20, 80, 60), "rect")
	assert_eq(str(sent[0][1]), "enhancement", "tag")
	assert_eq(str(sent[0][2]), "Keeper stepped away", "trimmed comment")
	cap.show_key("DBG-7K3Q9", "Saved: screenshot.")
	assert_eq(cap.stage, "key", "key stage")
	assert_eq(cap.key_dialog.field.text, "DBG-7K3Q9", "key shown")
	cap.key_dialog.copy()
	assert_eq(cap.key_dialog.copy_door.text, "Copied", "copy feedback")
	assert_eq(Clipboard.last, "DBG-7K3Q9", "key on the clipboard")
	var closed: Array = [0]
	cap.closed.connect(func() -> void: closed[0] += 1)
	cap.back()
	assert_eq(int(closed[0]), 1, "back closes the key dialog")
	cap.free()


func test_escape_cancels_and_the_mouse_drags() -> void:
	var cap := DebugCapture.new()
	add_child(cap)
	var cancelled: Array = [0]
	cap.cancelled.connect(func() -> void: cancelled[0] += 1)
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = Vector2(5, 5)
	cap._gui_input(down)
	var move := InputEventMouseMotion.new()
	move.position = Vector2(50, 40)
	cap._gui_input(move)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.position = Vector2(50, 40)
	cap._gui_input(up)
	assert_eq(cap.stage, "annotate", "mouse drag selects")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	cap._input(esc)
	assert_eq(int(cancelled[0]), 1, "escape cancels")
	cap._input(InputEventMouseMotion.new())
	assert_eq(int(cancelled[0]), 1, "other input ignored")
	assert_eq(DebugCaptureFlow.saved_text({}), "Saved: screenshot, UI tree, breadcrumbs.", "summary")
	assert_eq(DebugCaptureFlow.saved_text({"actions": [1, 2], "frames": [1]}),
		"Saved: screenshot, UI tree, breadcrumbs, 30s match trace (2 actions, 1 frames).", "trace summary")
	cap.free()


func test_the_pill_taps_and_drags() -> void:
	var pill := DebugPill.new()
	add_child(pill)
	DebugPill.saved = Vector2(-1, -1)
	pill.place(Vector2(800, 600))
	assert_eq(pill.position, Vector2(DebugPill.INSET, 300.0 - DebugPill.SIDE * 0.5), "mid-left default")
	var taps: Array = [0]
	pill.tapped.connect(func() -> void: taps[0] += 1)
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.global_position = Vector2(20, 300)
	pill._gui_input(down)
	pill.release()
	assert_eq(int(taps[0]), 1, "a tap opens capture")
	pill._gui_input(down)
	var move := InputEventMouseMotion.new()
	move.global_position = Vector2(60, 340)
	pill._gui_input(move)
	pill.release()
	assert_eq(int(taps[0]), 1, "a drag does not tap")
	assert_ne(DebugPill.saved, Vector2(-1, -1), "position kept for the session")
	assert_eq(DebugPill.clamp_to(Vector2(-5, 900), Vector2(800, 600)), Vector2(0, 600 - DebugPill.SIDE),
		"kept on screen")
	assert_eq(DebugPill.clamp_to(Vector2(0, 0), Vector2(2000, 900), Rect2(80, 25, 1840, 875)),
		Vector2(80, 25), "kept inside the safe area start")
	assert_eq(DebugPill.clamp_to(Vector2(5000, 5000), Vector2(2000, 900), Rect2(80, 25, 1840, 875)),
		Vector2(80 + 1840 - DebugPill.SIDE, 25 + 875 - DebugPill.SIDE), "kept inside the safe area end")
	DebugPill.saved = Vector2(-1, -1)
	pill.free()


func test_badge_margins_clear_safe_insets() -> void:
	var badge := DebugBadge.new()
	add_child(badge)
	badge.apply_margins(Vector4(80, 25, 40, 12))
	assert_eq(badge.get_theme_constant("margin_left"), DebugBadge.INSET + 80, "left margin")
	assert_eq(badge.get_theme_constant("margin_top"), DebugBadge.INSET + 25, "top margin")
	assert_eq(badge.get_theme_constant("margin_right"), DebugBadge.INSET + 40, "right margin")
	assert_eq(badge.get_theme_constant("margin_bottom"), DebugBadge.INSET + 12, "bottom margin")
	badge.free()


func test_pill_owns_its_pointer_and_blocks_scene_input() -> void:
	var game := Node2D.new()
	add_child(game)
	var host := DebugHost.mount(game, PackedStringArray(["--debug", "--debug-port=9433"]), false)
	host.bridge.stop()
	host.add_pill()
	await get_tree().process_frame
	var pill := host.pill
	assert_not_null(pill, "touch builds the pill")
	pill.position = Vector2(40, 50)
	await get_tree().process_frame
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = Vector2(50, 60)
	var before := host.crumbs.snapshot().size()
	host._input(press)
	assert_eq(host.crumbs.snapshot().size(), before, "a pill press is not a breadcrumb")
	assert_true(host.blocks_scene_input(press), "the pill press reaches no screen")
	assert_true(pill.owns(press), "the pill claims its press")
	var outside := InputEventMouseButton.new()
	outside.button_index = MOUSE_BUTTON_LEFT
	outside.pressed = true
	outside.position = Vector2(900, 900)
	assert_false(host.blocks_scene_input(outside), "the rest of the screen stays live")
	host._input(outside)
	assert_eq(host.crumbs.snapshot().size(), before + 1, "other taps stay in the trail")
	pill._gui_input(press)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	release.position = Vector2(900, 900)
	assert_true(pill.owns(release), "a drag keeps the pointer until release")
	pill.release()
	assert_true(host.flow.is_open(), "the tap opened capture")
	var key := InputEventKey.new()
	key.keycode = KEY_A
	key.pressed = true
	assert_true(host.blocks_scene_input(key), "capture holds scene keys")
	assert_true(host.blocks_scene_input(press), "capture holds scene taps")
	host.flow.close()
	assert_false(host.blocks_scene_input(key), "keys return after capture closes")
	game.free()


func test_the_banner_sits_bottom_centre_in_the_band_and_clears_the_badge() -> void:
	DisplayCaps.simulate_safe_margins(Vector4(0.0, 0.0, 0.0, 24.0))
	for vp in [Vector2(1280, 720), Vector2(1920, 1080), Vector2(844, 390), Vector2(1097, 507)]:
		var cap := DebugCapture.new()
		add_child(cap)
		var band := ChromeRhythm.bottom_band_rect(vp, 24.0)
		var safe := DisplayCaps.safe_rect(vp)
		var r := cap.banner_rect(vp)
		assert_true(band.encloses(r),
			"the capture banner left the reserved band at %s: %s" % [vp, r])
		assert_true(safe.encloses(r),
			"the capture banner left the safe rect at %s: %s" % [vp, r])
		assert_almost_eq(r.get_center().x, vp.x * 0.5, 1.0,
			"the capture banner is not horizontally centred at %s" % vp)
		var badge := DebugBadge.new()
		add_child(badge)
		badge.show_status(8765, true)
		assert_false(r.intersects(badge.rect_for(vp)),
			"the capture banner overlaps the debug badge at %s" % vp)
		remove_child(badge)
		badge.free()
		remove_child(cap)
		cap.free()


func test_the_banner_text_fits_or_uses_the_compact_form() -> void:
	DisplayCaps.simulate_safe_margins(Vector4(0.0, 0.0, 0.0, 24.0))
	for vp in [Vector2(1280, 720), Vector2(1920, 1080), Vector2(844, 390), Vector2(1097, 507)]:
		var cap := DebugCapture.new()
		add_child(cap)
		cap.layout_banner(vp)
		await get_tree().process_frame
		var want: String = DebugCapture.COMPACT_BANNER if vp.x <= 844.0 else DebugCapture.BANNER
		assert_eq(cap.banner_text.text, want,
			"the capture banner chose the wrong copy at %s" % vp)
		var font := cap.banner_text.get_theme_font("font")
		var px := cap.banner_text.get_theme_font_size("font_size")
		var ink_w: float = font.get_string_size(want, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x \
			if font != null else 0.0
		var room: float = cap.banner.size.x - DebugCapture.BANNER_MARGIN * 2.0 \
			- float(DebugChromeKit.GAP) - DebugCapture.CANCEL_W
		assert_lte(ink_w, room + 0.5,
			"the capture banner text clips at %s: %.1f > %.1f" % [vp, ink_w, room])
		assert_gte(cap.banner_text.size.x, ink_w - 0.5,
			"the capture banner label box is narrower than its text at %s" % vp)
		remove_child(cap)
		cap.free()


func test_the_banner_hides_on_press_and_returns_after_rejection_or_redraw() -> void:
	var cap := DebugCapture.new()
	add_child(cap)
	assert_eq(cap.stage, "select", "capture did not open in select")
	assert_true(cap.banner.visible, "capture opened without its banner")
	cap.begin(Vector2(10, 10))
	assert_true(cap.dragging, "begin did not start a selection")
	assert_false(cap.banner.visible, "the banner stayed visible on pointer press")
	cap.drag(Vector2(80, 60))
	assert_false(cap.banner.visible, "the banner returned during drag motion")
	cap.finish(Vector2(80, 60))
	assert_eq(cap.stage, "annotate", "a valid selection did not enter annotate")
	assert_false(cap.banner.visible, "the banner stayed visible in annotate")
	cap.redraw()
	assert_eq(cap.stage, "select", "redraw did not return to select")
	assert_true(cap.banner.visible, "Redraw did not bring the banner back")
	cap.begin(Vector2(10, 10))
	assert_false(cap.banner.visible, "the banner stayed visible on a second press")
	cap.finish(Vector2(14, 14))
	assert_true(cap.hint.visible, "a tiny selection was not rejected")
	assert_true(cap.banner.visible, "the banner did not return after a too-small selection")
	cap.begin(Vector2(10, 10))
	cap.finish(Vector2(100, 80))
	cap.show_key("DBG-7K3Q9", "Saved: screenshot.")
	assert_eq(cap.stage, "key", "the key stage did not open")
	assert_false(cap.banner.visible, "the banner stayed visible in the key stage")
	cap.free()


func test_a_press_on_the_banner_passes_through_except_cancel() -> void:
	var cap := DebugCapture.new()
	add_child(cap)
	cap.layout_banner(Vector2(1280, 720))
	assert_eq(cap.banner.mouse_filter, Control.MOUSE_FILTER_IGNORE,
		"the banner container takes pointer presses")
	assert_eq(cap.banner_text.mouse_filter, Control.MOUSE_FILTER_IGNORE,
		"the banner text takes pointer presses")
	assert_eq(cap.banner_cancel.mouse_filter, Control.MOUSE_FILTER_STOP,
		"Cancel does not take its own presses")
	var row := cap.banner.get_child(0) as Control
	assert_eq(row.mouse_filter, Control.MOUSE_FILTER_IGNORE,
		"the banner row takes pointer presses")
	var cancelled: Array = [0]
	cap.cancelled.connect(func() -> void: cancelled[0] += 1)
	var inside := cap.banner_rect(Vector2(1280, 720)).get_center()
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = inside
	cap._gui_input(down)
	assert_true(cap.dragging, "a press on the banner did not start a selection")
	assert_false(cap.banner.visible, "the banner stayed visible while selecting")
	assert_eq(int(cancelled[0]), 0, "a press on the banner cancelled capture")
	cap.banner_cancel.pressed.emit()
	assert_eq(int(cancelled[0]), 1, "Cancel did not cancel capture")
	assert_true(cap.dragging, "Cancel started a selection")
	cap.free()


func test_the_frame_is_grabbed_before_the_overlay_is_mounted() -> void:
	DisplayCaps.simulate_safe_margins(Vector4(0.0, 0.0, 0.0, 24.0))
	var store := DebugIncidentStore.new(dir)
	var flow := DebugCaptureFlow.new(null, store)
	add_child(flow)
	var order: Array = []
	flow.frame_capture = func(_vp: Viewport) -> Image:
		order.append("overlay" if flow.layer != null else "frame")
		return _image(64, 64)
	flow.open()
	assert_true(flow.is_open(), "the flow did not open")
	assert_eq(order, ["frame"], "the frame was not grabbed before the overlay existed")
	assert_not_null(flow.full, "the grabbed frame was lost")
	flow.close()
	remove_child(flow)
	flow.free()


func test_f1_and_the_pill_open_capture_with_the_banner_visible() -> void:
	var game := Node2D.new()
	add_child(game)
	var host := DebugHost.mount(game, PackedStringArray(["--debug", "--debug-port=9444"]), false)
	host.bridge.stop()
	var f1 := InputEventKey.new()
	f1.keycode = KEY_F1
	f1.pressed = true
	host._input(f1)
	assert_true(host.flow.is_open(), "F1 did not open capture")
	assert_eq(host.flow.overlay.stage, "select", "F1 capture did not start in select")
	assert_true(host.flow.overlay.banner.visible, "F1 capture opened without its banner")
	host.flow.close()
	host.add_pill()
	host.pill.tapped.emit()
	assert_true(host.flow.is_open(), "the pill did not open capture")
	assert_eq(host.flow.overlay.stage, "select", "the pill capture did not start in select")
	assert_true(host.flow.overlay.banner.visible, "the pill capture opened without its banner")
	host.flow.close()
	game.free()


func test_a_narrow_viewport_hides_the_badge_while_capture_is_open() -> void:
	DisplayCaps.simulate_safe_margins(Vector4(0.0, 0.0, 0.0, 24.0))
	var sv := SubViewport.new()
	sv.size = Vector2i(411, 914)
	add_child(sv)
	var game := Node2D.new()
	sv.add_child(game)
	var host := DebugHost.mount(game, PackedStringArray(["--debug", "--debug-port=9445"]), false)
	host.bridge.stop()
	host.flow.open()
	host._sync_capture_badge()
	var vp := host._vp_size()
	assert_true(host.flow.overlay.banner_rect(vp).intersects(host.badge.rect_for(vp)),
		"the narrow fixture did not overlap the banner and badge")
	assert_false(host.badge.visible,
		"the debug badge stayed visible where the capture banner covers it")
	host.flow.close()
	host._sync_capture_badge()
	assert_true(host.badge.visible, "the debug badge did not return when capture closed")
	remove_child(sv)
	sv.free()


func test_annotate_fits_controls_above_the_soft_keyboard() -> void:
	var annotate := DebugAnnotate.new()
	add_child(annotate)
	await get_tree().process_frame
	var vp := annotate.get_viewport_rect().size
	assert_eq(DebugAnnotate.keyboard_inset(0.0, vp, Vector2(2400, 1080)), 0.0, "hidden keyboard")
	assert_almost_eq(DebugAnnotate.keyboard_inset(686.0, Vector2(2000, 900), Vector2(2400, 1080)),
		571.6667, 0.01, "keyboard pixels scale to the viewport")
	assert_eq(DebugAnnotate.keyboard_inset(686.0, Vector2(2000, 900), Vector2.ZERO), 0.0,
		"no window size")
	assert_eq(DebugAnnotate.fit_area(vp, 0.0), Rect2(Vector2.ZERO, vp), "full screen when hidden")
	var sample := DebugAnnotate.fit_area(Vector2(2000, 900), 571.6667)
	assert_almost_eq(sample.position.y, DebugAnnotate.KEY_MARGIN, 0.001, "top margin above the keyboard")
	assert_almost_eq(sample.size.y, 312.3333, 0.01, "area left above the keyboard")
	var kb := maxf(vp.y - 300.0, 0.0)
	SoftKeyboard.on_height = func() -> float: return kb
	annotate.open("480×330 px")
	await get_tree().process_frame
	await get_tree().process_frame
	var area := DebugAnnotate.fit_area(vp, kb)
	var sheet := annotate.panel
	assert_true(sheet.position.y >= area.position.y - 1.0, "sheet starts inside the free area")
	assert_true(sheet.position.y + sheet.size.y <= area.end.y + 1.0, "sheet ends above the keyboard")
	assert_gte(annotate.comment.custom_minimum_size.y, DebugAnnotate.MIN_COMMENT_H,
		"the comment field stays tappable")
	assert_lte(annotate.comment.custom_minimum_size.y, DebugAnnotate.COMMENT_H,
		"the comment field shrinks, never grows")
	assert_false(annotate.context.visible, "the context caption yields when space is tight")
	SoftKeyboard.on_height = func() -> float: return 0.0
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(annotate.offset_top, 0.0, "returned to the centre")
	assert_almost_eq(annotate.comment.custom_minimum_size.y, DebugAnnotate.COMMENT_H, 0.01,
		"the comment field restored")
	assert_true(annotate.context.visible, "the context caption returned")
	SoftKeyboard.on_height = Callable()
	annotate.close()
	annotate.free()
