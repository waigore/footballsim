extends GdToolsTest


func test_occlusion_detector_catches_wrong_hit_and_opaque_blocker() -> void:
	var doors := [{"id": "play", "rect": Rect2(10, 10, 120, 48), "visible": true, "disabled": false}]
	var bad_hit := func(_p: Vector2) -> String:
		return "other"
	var f1 := UiRobotAudit.check_occlusion("main-menu", doors, bad_hit)
	assert_eq(f1.size(), 1)
	assert_eq(str(f1[0]["rule"]), "occluded_control")

	var root := Control.new()
	var target := Control.new()
	target.name = "TargetDoor"
	target.position = Vector2(10, 10)
	target.size = Vector2(120, 48)
	root.add_child(target)
	var blocker := ColorRect.new()
	blocker.name = "ModalBlocker"
	blocker.position = Vector2(0, 0)
	blocker.size = Vector2(200, 200)
	blocker.color = Color(0, 0, 0, 0.8)
	blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(blocker)
	add_child(root)
	var doors_with_node := [{
		"id": "play",
		"rect": Rect2(10, 10, 120, 48),
		"visible": true,
		"disabled": false,
		"node": target,
	}]
	var good_hit := func(_p: Vector2) -> String:
		return "play"
	var f2 := UiRobotAudit.check_occlusion("main-menu", doors_with_node, good_hit, root)
	assert_eq(f2.size(), 1)
	assert_eq(str(f2[0]["rule"]), "occluded_control")
	root.queue_free()


func test_dead_control_detector() -> void:
	var before := {"screen": "main-menu", "mode": "", "scroll": 0.0, "hscroll": 0.0, "fingerprint": "a"}
	var same := {"screen": "main-menu", "mode": "", "scroll": 2.0, "hscroll": 0.0, "fingerprint": "a"}
	var dead := UiRobotAudit.check_dead_control("main-menu", "settings", before, same)
	assert_eq(dead.size(), 1)
	assert_eq(str(dead[0]["rule"]), "dead_control")

	var moved := {"screen": "main-menu", "mode": "", "scroll": 24.0, "hscroll": 0.0, "fingerprint": "a"}
	assert_eq(UiRobotAudit.check_dead_control("main-menu", "settings", before, moved).size(), 0)


func test_scroll_surface_detector() -> void:
	var bad := UiRobotAudit.check_scroll_surface("league-hub", "LeagueBody", {
		"overflow_v": true,
		"can_scroll_v": false,
		"moved_v": 0.0,
		"cue_overflow": false,
		"cue_at_end": true,
	})
	assert_eq(bad.size(), 3)
	assert_eq(str(bad[0]["rule"]), "unscrollable_panel")

	var good := UiRobotAudit.check_scroll_surface("league-hub", "LeagueBody", {
		"overflow_v": true,
		"can_scroll_v": true,
		"moved_v": 48.0,
		"cue_overflow": true,
		"cue_at_end": false,
	})
	assert_eq(good.size(), 0)


func test_clipped_controls_and_labels_detector() -> void:
	var doors := [
		{"id": "collapsed", "rect": Rect2(10, 10, 0, 44), "visible": true},
		{"id": "offscreen", "rect": Rect2(900, 10, 100, 44), "visible": true},
	]
	var f := UiRobotAudit.check_clipped_controls("settings", doors, Rect2(0, 0, 800, 600))
	assert_eq(f.size(), 2)

	var root := Control.new()
	var lbl := Label.new()
	lbl.name = "OverflowLabel"
	lbl.text = "A very long unwrapped label that will definitely overflow a tiny box"
	lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	lbl.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	lbl.clip_text = true
	root.add_child(lbl)
	add_child(root)
	lbl.size = Vector2(20, 24)
	var lf := UiRobotAudit.check_clipped_labels("settings", root)
	assert_eq(lf.size(), 1)
	assert_eq(str(lf[0]["rule"]), "clipped_text")
	root.queue_free()


func test_overlaps_detector() -> void:
	var doors := [
		{"id": "a", "rect": Rect2(10, 10, 100, 44), "visible": true},
		{"id": "b", "rect": Rect2(80, 20, 100, 44), "visible": true},
	]
	var parent := Control.new()
	var labels := [
		{"id": "l1", "rect": Rect2(10, 10, 80, 20), "parent": parent},
		{"id": "l2", "rect": Rect2(50, 12, 80, 20), "parent": parent},
	]
	var f := UiRobotAudit.check_overlaps("league-table", doors, labels)
	assert_eq(f.size(), 2)
	assert_eq(str(f[0]["rule"]), "overlapping_controls")
	assert_eq(str(f[1]["rule"]), "overlapping_labels")
	parent.free()


func test_touch_ergonomics_and_flow_health() -> void:
	var doors := [
		{"id": "tiny", "rect": Rect2(0, 0, 20, 32), "visible": true, "disabled": false},
		{"id": "cal:1", "rect": Rect2(0, 50, 24, 44), "visible": true, "disabled": false, "calendar_cell": true},
	]
	var f := UiRobotAudit.check_touch_ergonomics("league-calendar", doors, true, false)
	assert_eq(f.size(), 2)
	assert_eq(UiRobotAudit.check_touch_ergonomics("league-calendar", doors, false, false).size(), 0)

	var hud_doors := [
		{"id": "speed", "rect": Rect2(0, 0, 24, 30), "visible": true, "disabled": false},
		{"id": "hud_toggle", "rect": Rect2(40, 0, 60, 36), "visible": true, "disabled": false},
	]
	var hf := UiRobotAudit.check_touch_ergonomics("match-hud", hud_doors, true, true)
	assert_eq(hf.size(), 1)
	assert_eq(str(hf[0]["locator"]), "hud_toggle")

	var stall := UiRobotAudit.check_flow_health("league-hub", true, "busy never cleared")
	assert_eq(stall.size(), 1)
	assert_eq(str(stall[0]["rule"]), "flow_stall")


func test_coverage_gate_and_baseline_reconciliation() -> void:
	var ids := ["main-menu", "settings", "league-podium", "new-unmapped"]
	var visited := {"main-menu": true, "settings": true}
	var off := {"league-podium": "rollover", "removed-screen": "stale"}
	var cf := UiRobotAudit.reconcile_coverage(ids, visited, off)
	assert_eq(cf.size(), 2)
	assert_eq(str(cf[0]["rule"]), "coverage_unmapped")
	assert_eq(str(cf[1]["rule"]), "coverage_stale")

	var real_cat := UiRobotAudit.load_screens_yaml()
	var real_off := UiRobotAudit.load_coverage_yaml()
	assert_true(real_cat["ids"].size() > 10)
	for k in real_off.keys():
		assert_true(real_cat["ids"].has(k))

	var findings := [UiRobotAudit.make_finding("settings", "clipped_text", "lbl", "overflow")]
	var base := [UiRobotAudit.make_finding("main-menu", "dead_control", "old", "fixed")]
	var rec := UiRobotAudit.reconcile_baseline(findings, base)
	assert_eq(rec["new_findings"].size(), 1)
	assert_eq(rec["stale_baseline"].size(), 1)


func test_label_containment_catches_parent_panel_overflow_and_vertical_clip() -> void:
	var root := Control.new()
	var panel := Panel.new()
	panel.name = "Row0"
	panel.position = Vector2(0, 0)
	panel.size = Vector2(560, 46)
	var lbl := Label.new()
	lbl.name = "Label"
	lbl.text = "QUICK SAVE"
	lbl.add_theme_font_size_override("font_size", 20)
	lbl.position = Vector2(8, 4)
	lbl.size = Vector2(544, 28)
	panel.add_child(lbl)
	var hint := Label.new()
	hint.name = "Hint"
	hint.text = "overwrite this save"
	hint.add_theme_font_size_override("font_size", 20)
	hint.position = Vector2(8, 36)
	hint.size = Vector2(544, 28)
	panel.add_child(hint)
	root.add_child(panel)
	add_child(root)
	var bad := UiRobotAudit.check_label_containment("league-system", root)
	assert_eq(bad.size(), 1)
	assert_eq(str(bad[0]["rule"]), "label_overflows_parent")
	assert_eq(str(bad[0]["locator"]), "Row0/Hint")
	hint.position = Vector2(8, 52)
	var below := UiRobotAudit.check_label_containment("league-system", root)
	assert_eq(below.size(), 1)
	assert_eq(str(below[0]["rule"]), "label_overflows_parent")
	assert_eq(str(below[0]["locator"]), "Row0/Hint")
	hint.position = Vector2(8, 36)
	panel.size = Vector2(560, 64)
	var eyebrow := Label.new()
	eyebrow.name = "Side"
	eyebrow.text = "HOME"
	eyebrow.add_theme_font_size_override("font_size", 11)
	eyebrow.position = Vector2(0, -24)
	eyebrow.size = Vector2(560, 14)
	panel.add_child(eyebrow)
	assert_eq(UiRobotAudit.check_label_containment("league-system", root).size(), 0)
	lbl.position = Vector2(500, 4)
	var wide := UiRobotAudit.check_label_containment("league-system", root)
	assert_eq(wide.size(), 1)
	assert_eq(str(wide[0]["rule"]), "label_overflows_parent")
	assert_eq(str(wide[0]["locator"]), "Row0/Label")
	root.queue_free()
