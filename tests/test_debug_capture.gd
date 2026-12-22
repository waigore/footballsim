extends GdToolsTest


var dir := ""


func before_each() -> void:
	dir = "user://debug_test/%d" % Time.get_ticks_usec()


func after_each() -> void:
	var path := ProjectSettings.globalize_path("user://debug_test")
	if DirAccess.dir_exists_absolute(path):
		OS.move_to_trash(path)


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
	DebugPill.saved = Vector2(-1, -1)
	pill.free()
