extends GdToolsTest


class _ScrollBody:
	extends Control
	var scroll_metrics: Dictionary = {}


class _LeagueDoorBody:
	extends Control


class _LeagueDoorSource:
	extends RefCounted
	var body: Control = null
	var buttons: Array = []

	func design_vp() -> Vector2:
		return Vector2(913.0, 411.0)


class _ScrollSurface:
	extends Control
	var scroll := 0.0
	var content := 0.0

	func max_scroll() -> float:
		return maxf(content - size.y, 0.0)

	func scroll_to(at: float) -> void:
		scroll = clampf(at, 0.0, max_scroll())


class _StickyBoard:
	extends Control

	func sync_sticky(_scroll: float, _hscroll: float) -> void:
		pass

	func head_rect() -> Rect2:
		return Rect2()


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


func test_scroll_surface_detector_checks_the_padded_end_clearance() -> void:
	var bad := UiRobotAudit.check_scroll_surface("league-hub", "LeagueBody", {
		"overflow_v": true,
		"can_scroll_v": true,
		"moved_v": 48.0,
		"end_clear_v": 0.0,
	})
	assert_eq(bad.size(), 1, "a missing end clearance was not caught")
	assert_eq(str(bad[0]["rule"]), "scroll_end_gap")
	var good := UiRobotAudit.check_scroll_surface("league-hub", "LeagueBody", {
		"overflow_v": true,
		"can_scroll_v": true,
		"moved_v": 48.0,
		"end_clear_v": 24.0,
	})
	assert_eq(good.size(), 0, "the exact end clearance raised a finding")


func test_scroll_end_gap_detector_accepts_overflow_and_fit_metrics() -> void:
	var root := Control.new()
	root.size = Vector2(400.0, 300.0)
	var body := _ScrollBody.new()
	body.size = Vector2(400.0, 300.0)
	body.scroll_metrics = {"name": "FakeBody", "axes": {
		"v": {"raw": 500.0, "view": 300.0, "extent": 524.0, "max": 224.0},
		"h": {"raw": 300.0, "view": 300.0, "extent": 300.0, "max": 0.0},
	}}
	root.add_child(body)
	add_child(root)
	assert_eq(UiRobotAudit.check_scroll_end_gap("league-hub", root).size(), 0,
		"a clean overflowing body raised a false scroll-end finding")
	body.scroll_metrics = {"name": "FakeBody", "axes": {
		"v": {"raw": 500.0, "view": 300.0, "extent": 500.0, "max": 200.0},
	}}
	var missing := UiRobotAudit.check_scroll_end_gap("league-hub", root)
	assert_eq(missing.size(), 1, "a missing trailing gap was not caught")
	assert_eq(str(missing[0]["rule"]), "scroll_end_gap")
	body.scroll_metrics = {"name": "FakeBody", "axes": {
		"v": {"raw": 500.0, "view": 300.0, "extent": 548.0, "max": 248.0},
	}}
	var stacked := UiRobotAudit.check_scroll_end_gap("league-hub", root)
	assert_eq(stacked.size(), 1, "a double-stacked trailing gap was not caught")
	assert_eq(str(stacked[0]["rule"]), "scroll_end_gap")
	body.scroll_metrics = {"name": "FakeBody", "axes": {
		"v": {"raw": 200.0, "view": 300.0, "extent": 224.0, "max": 0.0},
	}}
	var extra := UiRobotAudit.check_scroll_end_gap("league-hub", root)
	assert_eq(extra.size(), 1, "a fitting body that added trailing extent was not caught")
	assert_eq(str(extra[0]["rule"]), "scroll_end_extra")
	body.scroll_metrics = {"name": "FakeBody", "axes": {
		"v": {"raw": 200.0, "view": 300.0, "extent": 200.0, "max": 40.0},
	}}
	var overflow := UiRobotAudit.check_scroll_end_gap("league-hub", root)
	assert_eq(overflow.size(), 1, "a fitting body that still scrolled was not caught")
	assert_eq(str(overflow[0]["rule"]), "scroll_end_overflow")
	body.visible = false
	body.scroll_metrics = {"name": "FakeBody", "axes": {
		"v": {"raw": 500.0, "view": 300.0, "extent": 500.0, "max": 200.0},
	}}
	assert_eq(UiRobotAudit.check_scroll_end_gap("league-hub", root).size(), 0,
		"a hidden body raised a scroll-end finding")
	root.queue_free()


func test_scroll_end_gap_detector_reads_real_league_body_metrics() -> void:
	var root := Control.new()
	root.size = Vector2(400.0, 300.0)
	var body := LeagueBody.new()
	root.add_child(body)
	add_child(root)
	body.set_sheet([{"id": "", "rect": Rect2(0.0, LeagueBody.TOP, 200.0, 300.0)}],
		Vector2(400.0, 300.0), true, 0.0)
	assert_eq(UiRobotAudit.check_scroll_end_gap("league-hub", root).size(), 0,
		"an overflowing league body raised a scroll-end finding")
	body._raw_height = body.content_height - 12.0
	assert_gt(body._raw_height, body.size.y, "the probe body did not overflow")
	var bad := UiRobotAudit.check_scroll_end_gap("league-hub", root)
	assert_eq(bad.size(), 1, "the detector missed a real league body's broken metrics")
	assert_eq(str(bad[0]["rule"]), "scroll_end_gap")
	root.queue_free()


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


func test_overlaps_detector_treats_a_nested_name_touch_zone_as_intentional() -> void:
	var doors := [
		{"id": "fixture:x", "rect": Rect2(0, 0, 200, 60), "visible": true},
		{"id": "club:A", "rect": Rect2(173, 8, 28, 44), "visible": true, "nested": true},
	]
	assert_eq(UiRobotAudit.check_overlaps("league-hub", doors, []).size(), 0,
		"a name touch zone grown inside its row was flagged as a collision")
	doors[1]["rect"] = Rect2(185, 8, 28, 44)
	assert_eq(UiRobotAudit.check_overlaps("league-hub", doors, []).size(), 1,
		"a name touch zone that spilled out of its row was missed")


func test_overlaps_detector_clips_scrolling_doors() -> void:
	var doors := [
		{"id": "club:ENG-HUL1", "rect": Rect2(10, 10, 100, 48), "visible": true,
			"clip": Rect2(0, 0, 200, 40)},
		{"id": "tbl:mode:compact", "rect": Rect2(10, 42, 100, 44), "visible": true},
	]
	assert_eq(UiRobotAudit.check_overlaps("league-table", doors, []).size(), 0,
		"a clipped scrolling row overlapped fixed chrome")
	doors[0].erase("clip")
	var unclipped := UiRobotAudit.check_overlaps("league-table", doors, [])
	assert_eq(unclipped.size(), 1, "an unclipped row overlap was missed")
	assert_eq(str(unclipped[0]["rule"]), "overlapping_controls")


func test_visible_league_doors_clip_scrolling_rows_to_body() -> void:
	var body := _LeagueDoorBody.new()
	body.position = Vector2(0.0, 58.0)
	body.size = Vector2(913.0, 245.0)
	var source := _LeagueDoorSource.new()
	source.body = body
	source.buttons = [
		{"id": "club:ENG-HUL1", "kind": "table_row", "rect": Rect2(24.0, 263.0, 865.0, 48.0)},
		{"id": "tbl:mode:compact", "kind": "button", "pinned": true,
			"rect": Rect2(24.0, 309.0, 104.0, 44.0)},
	]
	var route := UiRobotRoute.new(null, {}, 0)
	var doors: Array = route._visible_league_doors(source)
	body.free()
	assert_eq(doors.size(), 2)
	assert_true((doors[0] as Dictionary).get("clip") is Rect2,
		"a scrolling league row carried no body clip")
	assert_eq(UiRobotAudit.check_overlaps("league-table", doors, []).size(), 0,
		"a clipped league row overlapped the mode bar")


func test_touch_ergonomics_and_flow_health() -> void:
	var doors := [
		{"id": "tiny", "rect": Rect2(0, 0, 20, 32), "visible": true, "disabled": false},
		{"id": "cal:1", "rect": Rect2(0, 50, 24, 44), "visible": true, "disabled": false, "calendar_cell": true},
	]
	var f := UiRobotAudit.check_touch_ergonomics("league-calendar", doors, true, false)
	assert_eq(f.size(), 2)
	assert_eq(UiRobotAudit.check_touch_ergonomics("league-calendar", doors, false, false).size(), 0)

	var clipped := [
		{"id": "tbl:league:JP", "rect": Rect2(0, 0, 1.2, 44), "raw_rect": Rect2(0, 0, 44, 44),
			"visible": true, "disabled": false},
	]
	assert_eq(UiRobotAudit.check_touch_ergonomics("league-table", clipped, true, false).size(), 0,
		"a scrolled-clipped chip was judged by its clipped sliver instead of its full width")
	clipped[0]["raw_rect"] = Rect2(0, 0, 20, 44)
	assert_eq(UiRobotAudit.check_touch_ergonomics("league-table", clipped, true, false).size(), 1,
		"a truly narrow standalone button was missed")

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

	var robot_only := [{"screen_id": "settings", "rule": "clipped_text", "locator": "lbl",
		"issue": "https://github.com/waigore/footballsim/issues/3015", "tool": "robot"}]
	var shots_only := [{"screen_id": "settings", "rule": "clipped_text", "locator": "lbl",
		"issue": "https://github.com/waigore/footballsim/issues/3015", "tool": "shots"}]
	assert_eq(UiRobotAudit.reconcile_baseline([], robot_only, "robot")["stale_baseline"].size(), 1,
		"a robot baseline row stopped being stale-checked for the robot")
	assert_eq(UiRobotAudit.reconcile_baseline([], robot_only, "shots")["stale_baseline"].size(), 0,
		"a robot-only baseline row failed the shots stale check")
	assert_eq(UiRobotAudit.reconcile_baseline([], shots_only, "robot")["stale_baseline"].size(), 0,
		"a shots-only baseline row failed the robot stale check")
	assert_eq(UiRobotAudit.reconcile_baseline(findings, shots_only, "robot")["new_findings"].size(), 1,
		"a shots-only baseline row swallowed a robot finding")

	var phone_only := [{"screen_id": "settings", "rule": "clipped_text", "locator": "lbl",
		"issue": "https://github.com/waigore/footballsim/issues/3015", "tool": "shots",
		"viewport": "phone_portrait"}]
	assert_eq(UiRobotAudit.reconcile_baseline([], phone_only, "shots", "desktop")["stale_baseline"].size(), 0,
		"a phone-only baseline row failed the desktop stale check")
	assert_eq(UiRobotAudit.reconcile_baseline([], phone_only, "shots", "phone_portrait")["stale_baseline"].size(), 1,
		"a phone-only baseline row stopped being stale-checked for phone portrait")
	var phone_finding := UiRobotAudit.make_finding("settings", "clipped_text", "lbl", "overflow",
		"phone_portrait")
	assert_eq(UiRobotAudit.reconcile_baseline([phone_finding], phone_only, "shots",
		"phone_portrait")["new_findings"].size(), 0,
		"a phone portrait finding missed its viewport baseline row")
	var desk_finding := UiRobotAudit.make_finding("settings", "clipped_text", "lbl", "overflow", "desktop")
	assert_eq(UiRobotAudit.reconcile_baseline([desk_finding], phone_only, "shots",
		"desktop")["new_findings"].size(), 1,
		"a phone-only baseline row swallowed a desktop finding")


func test_layout_baseline_has_no_layout_rule_rows() -> void:
	var layout_rules := [
		"track_misaligned",
		"column_misaligned",
		"overlapping_labels",
		"overlapping_controls",
		"label_overflows_parent",
		"row_overflows_parent",
		"outer_margin",
		"band_clearance",
	]
	var rows := UiRobotAudit.load_known_findings()
	for row in rows:
		var rule := str(row.get("rule", ""))
		assert_false(layout_rules.has(rule),
			"layout rule '%s' on '%s' must be fixed, not baselined in known_findings.json" % [
				rule, str(row.get("screen_id", ""))])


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


func test_scroll_content_layer_is_not_a_row_plate() -> void:
	var root := Control.new()
	root.size = Vector2(1600.0, 720.0)
	var body := _ScrollBody.new()
	body.name = "LeagueBody"
	body.size = Vector2(1600.0, 720.0)
	root.add_child(body)
	var board := Control.new()
	board.name = "MarketBoard"
	board.size = Vector2(1600.0, 720.0)
	body.add_child(board)
	var hero := PanelContainer.new()
	hero.name = "Hero0"
	hero.position = Vector2(24.0, 40.0)
	hero.size = Vector2(1552.0, 640.0)
	board.add_child(hero)
	_make_label(hero, "Headline", "HERO HEADLINE", Vector2(8.0, 8.0), Vector2(200.0, 20.0))
	_make_label(board, "Text0", "TOP STORIES", Vector2(24.0, 1197.5), Vector2(44.0, 12.0))
	add_child(root)
	var clean := UiRobotAudit.check_row_containment("league-news-hub", root)
	clean.append_array(UiRobotAudit.check_label_containment("league-news-hub", root))
	assert_eq(clean.size(), 0, "a caption below the scroll content layer raised a finding")
	_make_label(hero, "Deck", "DECK", Vector2(8.0, 660.0), Vector2(200.0, 20.0))
	var bad := UiRobotAudit.check_label_containment("league-news-hub", root)
	assert_eq(bad.size(), 1, "a label overflowing its hero plate was missed")
	assert_eq(str(bad[0]["rule"]), "label_overflows_parent")
	assert_eq(str(bad[0]["locator"]), "Hero0/Deck")
	root.queue_free()


func _make_label(parent: Control, nm: String, text: String, pos: Vector2,
		box: Vector2) -> Label:
	var lbl := Label.new()
	lbl.name = nm
	lbl.text = text
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.position = pos
	lbl.size = box
	parent.add_child(lbl)
	return lbl


func _bar_group(ends: Array, high_x: Array = []) -> Control:
	var root := Control.new()
	root.name = "BarGroup"
	root.size = Vector2(1600.0, 38.0 * float(ends.size()))
	for i in range(ends.size()):
		var row := Control.new()
		row.name = "Row%d" % i
		row.position = Vector2(0.0, 38.0 * float(i))
		row.size = Vector2(1600.0, 38.0)
		root.add_child(row)
		var track := ColorRect.new()
		track.name = "Track"
		track.position = Vector2(300.0, 8.0)
		track.size = Vector2(float(ends[i]) - 300.0, 6.0)
		row.add_child(track)
		if not high_x.is_empty():
			_make_label(row, "High", "High", Vector2(float(high_x[i]) - 30.0, 26.0),
				Vector2(30.0, 12.0))
	return root


func test_track_alignment_catches_dbg_r9sm2_and_accepts_aligned_tracks() -> void:
	var misaligned := _bar_group([1439.0, 1440.0, 1464.0, 1475.0])
	add_child(misaligned)
	var bad := UiRobotAudit.check_track_alignment("encyclopedia", misaligned)
	assert_gt(bad.size(), 0, "misaligned bar tracks raised no finding")
	for f in bad:
		assert_eq(str(f["rule"]), "track_misaligned")
	var locs: Array = []
	for f in bad:
		locs.append(str(f["locator"]))
	assert_true(locs.has("BarGroup/Row2"), "the misaligned row was not located")
	assert_true(locs.has("BarGroup/Row3"), "the misaligned row was not located")
	misaligned.queue_free()

	var aligned := _bar_group([1439.0, 1439.0, 1439.0, 1439.0])
	add_child(aligned)
	assert_eq(UiRobotAudit.check_track_alignment("encyclopedia", aligned).size(), 0,
		"aligned bar tracks raised a finding")
	aligned.queue_free()


func test_column_alignment_catches_pole_label_and_readout_drift() -> void:
	var drifted := _bar_group([1439.0, 1439.0], [1439.0, 1475.0])
	add_child(drifted)
	var bad := UiRobotAudit.check_column_alignment("encyclopedia", drifted)
	assert_eq(bad.size(), 1, "a drifted pole label raised no finding")
	assert_eq(str(bad[0]["rule"]), "column_misaligned")
	assert_eq(str(bad[0]["locator"]), "BarGroup/Row1")
	drifted.queue_free()

	var aligned := _bar_group([1439.0, 1439.0], [1439.0, 1439.0])
	add_child(aligned)
	assert_eq(UiRobotAudit.check_column_alignment("encyclopedia", aligned).size(), 0,
		"aligned pole labels raised a finding")
	aligned.queue_free()


func test_sheet_columns_are_grouped_by_horizontal_lane() -> void:
	var root := Control.new()
	root.size = Vector2(1600.0, 400.0)
	var board := Control.new()
	board.name = "MarketBoard"
	root.add_child(board)
	for i in range(2):
		for col in range(2):
			var row := SheetRow.new()
			row.name = "Row%d" % (i * 2 + col)
			board.add_child(row)
			var x := 24.0 if col == 0 else 796.0
			row.show_row(Rect2(x, 24.0 + 46.0 * float(i), 760.0, 46.0),
				"CLUB %d" % i, "FEE %d" % i, {})
	add_child(root)
	assert_eq(UiRobotAudit.check_column_alignment("league-jobs", root).size(), 0,
		"a two-column board was compared as one column")
	var shifted := board.get_child(1) as SheetRow
	(shifted.get_node("Left") as Control).position.x += 12.0
	var bad := UiRobotAudit.check_column_alignment("league-jobs", root)
	assert_eq(bad.size(), 1, "a real column drift inside one lane was missed")
	assert_eq(str(bad[0]["rule"]), "column_misaligned")
	root.queue_free()


func test_sheet_column_rule_separates_trailing_action_split() -> void:
	var root := Control.new()
	root.size = Vector2(1600.0, 400.0)
	var board := Control.new()
	board.name = "MarketBoard"
	root.add_child(board)
	var full_row := SheetRow.new()
	full_row.name = "Row0"
	board.add_child(full_row)
	full_row.show_row(Rect2(24.0, 24.0, 509.0, 46.0), "FULL", "NOW", {})
	var split_row := SheetRow.new()
	split_row.name = "Row1"
	board.add_child(split_row)
	split_row.show_row(Rect2(24.0, 76.0, 463.0, 46.0), "SPLIT", "NOW", {})
	add_child(root)
	assert_eq(UiRobotAudit.check_column_alignment("league-transfers", root).size(), 0,
		"rows with a trailing action split were compared as one column")
	root.queue_free()


func test_sheet_column_rule_separates_row_layout_profiles() -> void:
	var root := Control.new()
	root.size = Vector2(800.0, 300.0)
	var board := Control.new()
	board.name = "MarketBoard"
	root.add_child(board)
	var plain := SheetRow.new()
	plain.name = "Plain"
	board.add_child(plain)
	plain.show_row(Rect2(24.0, 24.0, 610.0, 34.0), "PLAIN ROW", "NOW", {})
	var reserved := SheetRow.new()
	reserved.name = "Reserved"
	board.add_child(reserved)
	reserved.show_row(Rect2(24.0, 64.0, 610.0, 34.0), "RESERVED ROW", "NOW",
		{"left_inset": 14.0, "right_inset": 112.0})
	add_child(root)
	assert_eq(UiRobotAudit.check_column_alignment("league-jobs", root).size(), 0,
		"rows with different reserved insets were compared as one column")
	root.queue_free()


func test_global_overlap_flags_cross_parent_labels_and_controls() -> void:
	var root := Control.new()
	root.size = Vector2(800.0, 600.0)
	var p1 := Control.new()
	p1.name = "P1"
	p1.size = Vector2(400.0, 200.0)
	var p2 := Control.new()
	p2.name = "P2"
	p2.position = Vector2(0.0, 0.0)
	p2.size = Vector2(400.0, 200.0)
	root.add_child(p1)
	root.add_child(p2)
	_make_label(p1, "A", "ONE TWO THREE", Vector2(10.0, 10.0), Vector2(120.0, 20.0))
	_make_label(p2, "B", "FOUR FIVE SIX", Vector2(50.0, 12.0), Vector2(120.0, 20.0))
	var b1 := Button.new()
	b1.name = "BtnOne"
	b1.position = Vector2(200.0, 100.0)
	b1.size = Vector2(80.0, 40.0)
	p1.add_child(b1)
	var b2 := Button.new()
	b2.name = "BtnTwo"
	b2.position = Vector2(230.0, 110.0)
	b2.size = Vector2(80.0, 40.0)
	p2.add_child(b2)
	add_child(root)
	var found := UiRobotAudit.check_global_overlaps("settings", root, [])
	var rules: Array = []
	for f in found:
		rules.append(str(f["rule"]))
	assert_true(rules.has("overlapping_labels"), "cross-parent label overlap was missed")
	assert_true(rules.has("overlapping_controls"), "cross-parent control overlap was missed")
	root.queue_free()


func test_global_overlap_respects_clip_hidden_alpha_nested_and_scrollbars() -> void:
	var root := Control.new()
	root.size = Vector2(800.0, 600.0)
	var scroller := Control.new()
	scroller.name = "Body"
	scroller.clip_contents = true
	scroller.size = Vector2(200.0, 100.0)
	root.add_child(scroller)
	_make_label(scroller, "Top", "TOP", Vector2(10.0, 10.0), Vector2(120.0, 20.0))
	_make_label(scroller, "Below", "BELOW", Vector2(10.0, 250.0), Vector2(120.0, 20.0))
	var zero := _make_label(root, "Ghost", "GHOST", Vector2(10.0, 10.0), Vector2(120.0, 20.0))
	zero.modulate.a = 0.0
	var hidden := _make_label(root, "Hidden", "HIDDEN", Vector2(10.0, 10.0), Vector2(120.0, 20.0))
	hidden.visible = false
	var outer := Button.new()
	outer.name = "Outer"
	outer.position = Vector2(300.0, 10.0)
	outer.size = Vector2(200.0, 100.0)
	root.add_child(outer)
	var inner := Button.new()
	inner.name = "Inner"
	inner.position = Vector2(20.0, 20.0)
	inner.size = Vector2(80.0, 40.0)
	outer.add_child(inner)
	var bar := Button.new()
	bar.name = "VScrollBar"
	bar.position = Vector2(600.0, 10.0)
	bar.size = Vector2(40.0, 100.0)
	root.add_child(bar)
	var bar_hit := Button.new()
	bar_hit.name = "EdgeHandle"
	bar_hit.position = Vector2(610.0, 20.0)
	bar_hit.size = Vector2(40.0, 100.0)
	root.add_child(bar_hit)
	add_child(root)
	assert_eq(UiRobotAudit.check_global_overlaps("league-hub", root, []).size(), 0,
		"a clipped, hidden, zero-alpha, nested or scrollbar control raised a finding")
	root.queue_free()


func test_global_overlap_excludes_sticky_headers_and_pinned_chrome() -> void:
	var board := _StickyBoard.new()
	board.name = "RulesBoard"
	board.size = Vector2(400.0, 200.0)
	var heads := Control.new()
	heads.name = "Heads"
	board.add_child(heads)
	var scroll := Control.new()
	scroll.name = "Scrolling"
	board.add_child(scroll)
	_make_label(heads, "HeadClub0", "CLUB", Vector2(10.0, 10.0), Vector2(100.0, 20.0))
	_make_label(scroll, "Club", "CLUB", Vector2(10.0, 18.0), Vector2(100.0, 20.0))
	var direct := _make_label(board, "HeadPos0", "POS", Vector2(200.0, 10.0), Vector2(60.0, 20.0))
	var row := Panel.new()
	row.name = "Row0"
	row.position = Vector2(200.0, 18.0)
	row.size = Vector2(60.0, 20.0)
	board.add_child(row)
	_make_label(row, "Pos", "POS", Vector2.ZERO, Vector2(60.0, 20.0))
	add_child(board)
	assert_eq(UiRobotAudit.check_global_overlaps("league-rules", board, []).size(), 0,
		"a sticky header overlapping a scrolling row raised a finding")
	board.queue_free()

	var plain := Control.new()
	plain.size = Vector2(400.0, 200.0)
	var plain_heads := Control.new()
	plain_heads.name = "Heads"
	plain.add_child(plain_heads)
	_make_label(plain_heads, "HeadClub0", "CLUB", Vector2(10.0, 10.0), Vector2(100.0, 20.0))
	_make_label(plain, "Club", "CLUB", Vector2(10.0, 18.0), Vector2(100.0, 20.0))
	add_child(plain)
	assert_eq(UiRobotAudit.check_global_overlaps("league-rules", plain, []).size(), 1,
		"an unrelated overlap under a Heads node was hidden")
	plain.queue_free()

	var cue_body := Control.new()
	cue_body.size = Vector2(400.0, 100.0)
	var cue := Control.new()
	cue.name = "ScrollCue"
	cue_body.add_child(cue)
	_make_label(cue, "Label", "MORE BELOW", Vector2(10.0, 10.0), Vector2(80.0, 20.0))
	_make_label(cue_body, "Row", "CONTENT", Vector2(10.0, 18.0), Vector2(100.0, 20.0))
	add_child(cue_body)
	assert_eq(UiRobotAudit.check_global_overlaps("league-table", cue_body, []).size(), 0,
		"a scroll cue label over scrolling content raised a finding")
	cue_body.queue_free()

	var chrome := Control.new()
	chrome.size = Vector2(400.0, 100.0)
	var painted := LeagueChromeView.new()
	chrome.add_child(painted)
	_make_label(painted, "PaintedBack", "BACK", Vector2(10.0, 10.0), Vector2(40.0, 20.0))
	var strip := PinnedStrip.new()
	chrome.add_child(strip)
	_make_label(strip, "StripCueTest", "›", Vector2(35.0, 10.0), Vector2(20.0, 20.0))
	var door := Panel.new()
	door.name = "Door0"
	strip.add_child(door)
	var pinned := _make_label(door, "Text", "BACK", Vector2(10.0, 10.0), Vector2(40.0, 20.0))
	add_child(chrome)
	assert_eq(UiRobotAudit.check_global_overlaps("new-league", chrome, []).size(), 0,
		"the pinned button over the painted chrome label raised a finding")
	pinned.text = "RULES"
	assert_eq(UiRobotAudit.check_global_overlaps("new-league", chrome, []).size(), 1,
		"a differing pinned label over painted chrome was hidden")
	chrome.queue_free()

	var pinned_root := Control.new()
	pinned_root.size = Vector2(400.0, 100.0)
	var menu_strip := PinnedStrip.new()
	pinned_root.add_child(menu_strip)
	_make_label(menu_strip, "StripLabel", "APPOINT", Vector2(10.0, 10.0), Vector2(80.0, 20.0))
	var scroller := _ScrollBody.new()
	scroller.name = "Body"
	scroller.size = Vector2(400.0, 80.0)
	pinned_root.add_child(scroller)
	_make_label(scroller, "Row", "APPOINT", Vector2(10.0, 10.0), Vector2(80.0, 20.0))
	add_child(pinned_root)
	assert_eq(UiRobotAudit.check_global_overlaps("league-table", pinned_root, []).size(), 0,
		"scrolling content under the pinned strip raised a finding")
	pinned_root.queue_free()


func test_wrapped_label_ink_uses_measured_text_bounds() -> void:
	var root := Control.new()
	root.size = Vector2(600.0, 200.0)
	var badge := _make_label(root, "Badge", "HOT SEAT", Vector2(10.0, 10.0),
		Vector2(400.0, 24.0))
	_make_label(root, "Date", "9 SEP", Vector2(200.0, 10.0), Vector2(100.0, 24.0))
	add_child(root)
	var ink := UiRobotAuditGeom.label_ink_rect(badge)["rect"] as Rect2
	assert_true(ink.size.x < 150.0, "a wrapped label was measured by its full box")
	assert_eq(UiRobotAudit.check_global_overlaps("league-pulse", root, []).size(), 0,
		"a wrapped labels empty box area collided with its neighbour")
	assert_eq(UiRobotAudit.check_overlaps("league-pulse", [],
		UiRobotAudit.collect_sibling_labels(root)).size(), 0,
		"the legacy sibling overlap check measured a wrapped label by its full box")
	badge.text = "HOT SEAT ON THE BRINK FOR THE VISITING MANAGER TODAY"
	badge.size = Vector2(120.0, 80.0)
	var wrapped := UiRobotAuditGeom.label_ink_rect(badge)["rect"] as Rect2
	assert_gt(wrapped.size.y, float(badge.get_theme_font_size("font_size")),
		"a wrapped multi-line label did not measure its wrapped height")
	root.queue_free()


func test_row_containment_checks_non_panel_rows_and_row_bands() -> void:
	var root := Control.new()
	root.size = Vector2(800.0, 300.0)
	var card := Control.new()
	card.name = "Card"
	card.size = Vector2(200.0, 40.0)
	var bg := ColorRect.new()
	bg.name = "Bg"
	bg.position = Vector2.ZERO
	bg.size = card.size
	card.add_child(bg)
	root.add_child(card)
	var lbl := _make_label(card, "Value", "TEXT", Vector2(8.0, 30.0), Vector2(100.0, 20.0))
	var band := Control.new()
	band.name = "Band"
	band.position = Vector2(0.0, 100.0)
	band.size = Vector2(400.0, 80.0)
	root.add_child(band)
	var row := SheetRow.new()
	row.name = "Row"
	row.position = Vector2(0.0, 60.0)
	row.size = Vector2(200.0, 40.0)
	band.add_child(row)
	add_child(root)
	var found := UiRobotAudit.check_row_containment("league-system", root)
	var label_hits := 0
	var row_hits := 0
	for f in found:
		if str(f["rule"]) == "label_overflows_parent":
			label_hits += 1
		if str(f["rule"]) == "row_overflows_parent":
			row_hits += 1
	assert_eq(label_hits, 1, "a non-panel plate overflow was missed")
	assert_eq(row_hits, 1, "a row escaping its parent band was missed")
	lbl.position = Vector2(8.0, 6.0)
	row.position = Vector2(0.0, 10.0)
	assert_eq(UiRobotAudit.check_row_containment("league-system", root).size(), 0,
		"contained rows raised a finding")
	var scroller := _ScrollBody.new()
	scroller.name = "Body"
	scroller.size = Vector2(400.0, 80.0)
	root.add_child(scroller)
	var scrolled_band := Control.new()
	scrolled_band.name = "MarketBoard"
	scrolled_band.size = Vector2(400.0, 80.0)
	scroller.add_child(scrolled_band)
	var tall_row := SheetRow.new()
	tall_row.name = "TallRow"
	tall_row.position = Vector2(0.0, 60.0)
	tall_row.size = Vector2(200.0, 40.0)
	scrolled_band.add_child(tall_row)
	assert_eq(UiRobotAudit.check_row_containment("league-transfers", root).size(), 0,
		"scrollable sheet content overflowing its viewport band raised a finding")
	root.queue_free()


func test_outer_margin_and_band_clearance_rules() -> void:
	var root := Control.new()
	root.size = Vector2(800.0, 600.0)
	var edge := _make_label(root, "Edge", "EDGE", Vector2(10.0, 10.0), Vector2(100.0, 20.0))
	var top := Panel.new()
	top.name = "Header"
	top.size = Vector2(700.0, 100.0)
	root.add_child(top)
	var next_band := Panel.new()
	next_band.name = "Body"
	next_band.position = Vector2(0.0, 104.0)
	next_band.size = Vector2(700.0, 100.0)
	root.add_child(next_band)
	add_child(root)
	var margins := UiRobotAudit.check_outer_margins("settings", root)
	assert_eq(margins.size(), 1, "a broken outer margin was missed")
	assert_eq(str(margins[0]["rule"]), "outer_margin")
	var bands := UiRobotAudit.check_band_clearance("settings", root)
	assert_eq(bands.size(), 1, "a tight band clearance was missed")
	assert_eq(str(bands[0]["rule"]), "band_clearance")
	assert_eq(UiRobotAudit.check_outer_margins("match-hud", root).size(), 0,
		"the match HUD margin exemption was not applied")
	assert_eq(UiRobotAudit.check_band_clearance("match-hud-hidden", root).size(), 0,
		"the match HUD band exemption was not applied")
	edge.position = Vector2(40.0, 10.0)
	next_band.position = Vector2(0.0, 130.0)
	assert_eq(UiRobotAudit.check_outer_margins("settings", root).size(), 0,
		"a clean outer margin raised a finding")
	assert_eq(UiRobotAudit.check_band_clearance("settings", root).size(), 0,
		"a clean band clearance raised a finding")
	next_band.modulate.a = 0.0
	next_band.position = Vector2(0.0, 104.0)
	assert_eq(UiRobotAudit.check_band_clearance("settings", root).size(), 0,
		"a zero-alpha band raised a finding")
	root.queue_free()


func test_scroll_sweep_audits_below_fold_stops_and_restores_scroll() -> void:
	var root := Control.new()
	root.size = Vector2(400.0, 300.0)
	var surface := _ScrollSurface.new()
	surface.size = Vector2(400.0, 200.0)
	surface.content = 500.0
	root.add_child(surface)
	add_child(root)
	var seen: Array = []
	var audit := func() -> Array:
		seen.append(surface.scroll)
		return [UiRobotAudit.make_finding("encyclopedia-club", "outer_margin", "Row", "detail")]
	var findings: Array = await UiRobotAuditScroll.sweep("encyclopedia-club", root, audit)
	assert_eq(seen, [0.0, 150.0, 300.0], "the scroll sweep did not step 0.75x through max_scroll")
	assert_eq(surface.scroll, 0.0, "the sweep did not restore the scroll offset")
	assert_eq(findings.size(), 3)
	assert_true(str(findings[0]["detail"]).contains("offset=0"))
	assert_true(str(findings[2]["detail"]).contains("offset=300"))
	root.queue_free()


func test_the_simulation_detail_screen_joins_the_robot_route_and_catalogue() -> void:
	var cat := UiRobotAudit.load_screens_yaml()
	var off := UiRobotAudit.load_coverage_yaml()
	assert_true((cat["ids"] as Array).has("league-detail"),
		"the visual catalogue lost league-detail")
	assert_false(off.has("league-detail"),
		"league-detail was hidden as an off-main-path screen")
	assert_eq(str(UiRobotAudit.LEAGUE_MODE_MAP.get("detail", "")), "league-detail",
		"the detail mode did not resolve to its catalogue screen")


func test_scroll_sweep_audits_a_fitting_surface_once() -> void:
	var root := Control.new()
	root.size = Vector2(400.0, 300.0)
	var surface := _ScrollSurface.new()
	surface.size = Vector2(400.0, 200.0)
	surface.content = 200.0
	root.add_child(surface)
	add_child(root)
	var calls: Array = []
	var audit := func() -> Array:
		calls.append(surface.scroll)
		return []
	var findings: Array = await UiRobotAuditScroll.sweep("encyclopedia-club", root, audit)
	assert_eq(calls.size(), 1, "a fitting surface was not audited exactly once")
	assert_eq(findings.size(), 0)
	root.queue_free()


func test_off_main_route_targets_cover_contract_and_scope_by_screens() -> void:
	var off_screens := ["league-podium", "league-conmebol", "league-afc", "league-afc-stage",
		"league-jobs-pick", "league-interest-news", "league-news-hub", "league-news-article"]
	var cat := UiRobotAudit.load_screens_yaml()
	var off := UiRobotAudit.load_coverage_yaml()
	assert_true(off.has("league-news"), "market news sheet exemption lost")
	assert_eq(off.size(), 1, "coverage.yaml exemptions grew beyond league-news")
	for sid in off_screens:
		assert_true((cat["ids"] as Array).has(sid), "catalogue lost %s" % str(sid))
		assert_false(off.has(sid), "coverage.yaml still exempts %s" % str(sid))
		var cf := UiRobotAudit.reconcile_coverage([str(sid), "league-news"], {}, off)
		assert_eq(cf.size(), 1, "a skipped off-main sub-route was not caught for %s" % str(sid))
		assert_eq(str(cf[0]["rule"]), "coverage_unmapped")
	assert_eq(str(UiRobotAudit.LEAGUE_MODE_MAP.get("afc", "")), "league-afc")
	assert_eq(str(UiRobotAudit.LEAGUE_MODE_MAP.get("afc_stage", "")), "league-afc-stage")
	assert_eq(str(UiRobotAudit.LEAGUE_MODE_MAP.get("news_hub", "")), "league-news-hub")
	assert_eq(str(UiRobotAudit.LEAGUE_MODE_MAP.get("news_article", "")), "league-news-article")
	var all_routes := UiRobotRouteOffMain.routes_for({})
	assert_eq(all_routes, ["jobs", "interest", "conmebol", "afc", "podium"])
	assert_eq(UiRobotRouteOffMain.routes_for({"league-jobs-pick": true}), ["jobs"])
	assert_eq(UiRobotRouteOffMain.routes_for({"league-interest-news": true}), ["interest"])
	assert_eq(UiRobotRouteOffMain.routes_for({"league-news-hub": true}), ["interest"])
	assert_eq(UiRobotRouteOffMain.routes_for({"league-news-article": true}), ["interest"])
	assert_eq(UiRobotRouteOffMain.routes_for({"league-conmebol": true}), ["conmebol"])
	assert_eq(UiRobotRouteOffMain.routes_for({"league-afc-stage": true}), ["afc"])
	assert_eq(UiRobotRouteOffMain.routes_for({"league-podium": true}), ["podium"])
	assert_false(UiRobotRouteOffMain.needs_main_visit({}))
	assert_false(UiRobotRouteOffMain.needs_main_visit({"league-podium": true}))
	assert_false(UiRobotRouteOffMain.needs_main_visit({
		"league-conmebol": true, "league-jobs-pick": true, "league-podium": true}))
	assert_true(UiRobotRouteOffMain.needs_main_visit({"league-hub": true}))
	assert_true(UiRobotRouteOffMain.needs_main_visit({
		"league-conmebol": true, "league-hub": true}))
	var covered := {}
	for key in UiRobotRouteOffMain.ROUTE_TARGETS:
		for sid in UiRobotRouteOffMain.ROUTE_TARGETS[key]:
			covered[str(sid)] = true
	for sid in off_screens:
		assert_true(covered.has(str(sid)), "no off-main sub-route targets %s" % str(sid))
	assert_eq(covered, UiRobotRouteOffMain.off_main_targets())


func _color_is(actual: Color, want: Color) -> bool:
	return absf(actual.r - want.r) < 0.02 and absf(actual.g - want.g) < 0.02 \
		and absf(actual.b - want.b) < 0.02


func test_audit_report_stamps_structured_bounds_and_replay_commands() -> void:
	var f := UiRobotAudit.make_finding("league-hub", "overlapping_labels", "A+B",
		"labels collide", "", 0, Rect2(10, 20, 30, 40), Rect2(50, 20, 30, 40), "sibling")
	assert_eq(f["actual_rect"], {"x": 10.0, "y": 20.0, "w": 30.0, "h": 40.0})
	assert_eq(f["allowed_rect"], {"x": 50.0, "y": 20.0, "w": 30.0, "h": 40.0})
	assert_eq(str(f["allowed_kind"]), "sibling")
	assert_true(UiRobotAuditReport.has_bounds(f))
	var desktop := f.duplicate(true)
	UiRobotAuditReport.stamp_catalogue(desktop, "desktop", "1600x900", "1x", "league-hub", "")
	assert_eq(str(desktop["viewport"]), "desktop")
	assert_eq(str(desktop["viewport_size"]), "1600x900")
	assert_eq(str(desktop["density"]), "1x")
	assert_eq(str(desktop["parent_screen_id"]), "league-hub")
	assert_eq(str(desktop["replay_cmd"]),
		"godot --path . --resolution 1600x900 --script res://tools/shots/run.gd -- --theme=ux_catalogue_shots --screens=league-hub --audit-only")
	var retina := f.duplicate(true)
	UiRobotAuditReport.stamp_catalogue(retina, "desktop", "1600x900", "2x_retina",
		"league-hub", "tools/e2e/ui_robot/known_findings.json")
	assert_true(str(retina["replay_cmd"]).contains(
		"--audit-baseline=tools/e2e/ui_robot/known_findings.json"))
	assert_false(str(retina["replay_cmd"]).contains("--audit-viewport="))
	var phone := f.duplicate(true)
	UiRobotAuditReport.stamp_catalogue(phone, "phone_portrait", "411x914",
		"phone_portrait", "league-hub", "")
	assert_true(str(phone["replay_cmd"]).contains("--resolution 411x914"))
	assert_true(str(phone["replay_cmd"]).contains("--audit-viewport=phone_portrait"))
	var landscape := f.duplicate(true)
	UiRobotAuditReport.stamp_catalogue(landscape, "phone_landscape", "913x411",
		"phone_landscape", "league-hub", "")
	assert_true(str(landscape["replay_cmd"]).contains("--resolution 913x411"))
	assert_true(str(landscape["replay_cmd"]).contains("--audit-viewport=phone_landscape"))
	var sub := UiRobotAudit.make_finding("league-hub-headlines", "label_overflows_parent",
		"x/y", "d", "", 0, Rect2(1, 2, 3, 4), Rect2(0, 0, 10, 10), "parent_outer")
	UiRobotAuditReport.stamp_catalogue(sub, "desktop", "1600x900", "1x", "league-hub", "")
	assert_eq(str(sub["parent_screen_id"]), "league-hub")
	assert_true(str(sub["replay_cmd"]).contains("--screens=league-hub"))
	assert_false(str(sub["replay_cmd"]).contains("--screens=league-hub-headlines"))
	var global_cat := f.duplicate(true)
	UiRobotAuditReport.stamp_catalogue(global_cat, "desktop", "1600x900", "1x", "", "")
	assert_false(str(global_cat["replay_cmd"]).contains("--screens="))
	var play := UiRobotAudit.make_finding("league-hub", "overlapping_labels", "A+B",
		"labels collide", "desktop", 1400, Rect2(10, 20, 30, 40), Rect2(50, 20, 30, 40), "sibling")
	UiRobotAuditReport.stamp_playtest(play, "desktop", "1x", 1400)
	assert_eq(str(play["viewport_size"]), "1600x900")
	assert_eq(str(play["density"]), "1x")
	assert_eq(str(play["replay_cmd"]),
		"godot --headless --path . --script res://tools/e2e/ui_playtest.gd -- --viewport=desktop --seed=1400")
	var play_retina := UiRobotAudit.make_finding("league-hub", "overlapping_labels", "A+B",
		"labels collide", "phone_portrait", 1402)
	UiRobotAuditReport.stamp_playtest(play_retina, "phone_portrait", "2x_retina", 1402)
	assert_eq(str(play_retina["viewport_size"]), "411x914")
	assert_eq(str(play_retina["density"]), "2x_retina")
	assert_true(str(play_retina["replay_cmd"]).contains("--viewport=phone_portrait --seed=1402"))
	var coverage := UiRobotAudit.make_finding("league-detail", "coverage_unmapped",
		"league-detail", "unmapped")
	UiRobotAuditReport.finish_playtest(coverage)
	assert_eq(str(coverage["replay_cmd"]),
		"godot --headless --path . --script res://tools/e2e/ui_playtest.gd")
	assert_false(str(coverage["replay_cmd"]).contains("--viewport"))


func test_audit_report_console_lines_cover_spatial_and_global_findings() -> void:
	var f := UiRobotAudit.make_finding("league-hub", "overlapping_labels", "A+B",
		"labels collide", "", 0, Rect2(10, 20, 30, 40), Rect2(50, 20, 30, 40), "sibling")
	UiRobotAuditReport.stamp_catalogue(f, "desktop", "1600x900", "1x", "league-hub", "")
	f["crop_path"] = ".gd-tools/layout-audit-crops/league-hub_1x_00.png"
	var lines := UiRobotAuditReport.console_lines(f)
	assert_eq(str(lines[0]),
		"[viewport=desktop (1600x900) density=1x] screen=league-hub rule=overlapping_labels locator=A+B")
	assert_eq(str(lines[1]), "detail: labels collide")
	assert_eq(str(lines[2]),
		"bounds: actual=(10.0,20.0,30.0,40.0) allowed[sibling]=(50.0,20.0,30.0,40.0)")
	assert_eq(str(lines[3]), "crop: .gd-tools/layout-audit-crops/league-hub_1x_00.png")
	assert_true(str(lines[4]).begins_with("replay: godot --path . --resolution 1600x900"))
	var non_spatial := UiRobotAudit.make_finding("league-hub", "pose_unpopulated", "x", "empty pose")
	UiRobotAuditReport.stamp_catalogue(non_spatial, "desktop", "1600x900", "1x", "league-hub", "")
	var flat := UiRobotAuditReport.console_lines(non_spatial)
	assert_eq(flat.size(), 3)
	assert_false(str(flat[2]).begins_with("bounds:"))
	assert_true(str(flat[2]).begins_with("replay: "))


func test_spatial_audit_rules_emit_structured_bounds() -> void:
	var doors := [
		{"id": "a", "rect": Rect2(-20.0, 10.0, 60.0, 48.0), "visible": true},
		{"id": "b", "rect": Rect2(20.0, 10.0, 60.0, 48.0), "visible": true},
	]
	var clipped := UiRobotAudit.check_clipped_controls("settings", doors,
		Rect2(0.0, 0.0, 200.0, 100.0))
	assert_eq(clipped.size(), 1)
	assert_eq(str(clipped[0]["allowed_kind"]), "viewport")
	assert_eq(clipped[0]["actual_rect"], {"x": -20.0, "y": 10.0, "w": 60.0, "h": 48.0})
	assert_eq(clipped[0]["allowed_rect"], {"x": 0.0, "y": 0.0, "w": 200.0, "h": 100.0})
	var overlaps := UiRobotAudit.check_overlaps("settings", doors)
	assert_eq(overlaps.size(), 1)
	assert_eq(str(overlaps[0]["rule"]), "overlapping_controls")
	assert_eq(str(overlaps[0]["allowed_kind"]), "sibling")
	assert_eq(overlaps[0]["actual_rect"], {"x": -20.0, "y": 10.0, "w": 60.0, "h": 48.0})
	assert_eq(overlaps[0]["allowed_rect"], {"x": 20.0, "y": 10.0, "w": 60.0, "h": 48.0})


func test_audit_crop_renders_padded_annotated_png() -> void:
	var dir := "user://ui_robot_crop_test_%d" % OS.get_process_id()
	var helper := UiRobotAuditCrop.new()
	helper.configure(dir)
	helper.clear_stale()
	var img := Image.create_empty(320, 180, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.12, 0.12, 0.12, 1.0))
	var actual := Rect2(100.0, 60.0, 60.0, 40.0)
	var allowed := Rect2(80.0, 40.0, 120.0, 80.0)
	assert_eq(helper.crop(null, actual, allowed, "sibling", Vector2(160.0, 90.0)), null)
	assert_eq(helper.crop(img, Rect2(), Rect2(), "none", Vector2(160.0, 90.0)), null)
	var path := helper.crop_and_save(img, "league-hub/headlines", "2x_retina",
		actual, allowed, "sibling", Vector2(160.0, 90.0))
	assert_true(path.ends_with("league-hub_headlines_2x_retina_00.png"))
	assert_true(FileAccess.file_exists(path))
	var saved := Image.new()
	assert_eq(saved.load(ProjectSettings.globalize_path(path)), OK)
	assert_eq(saved.get_size(), Vector2i(208, 148))
	assert_true(_color_is(saved.get_pixel(48, 60), UiRobotAuditCrop.OUTLINE_AMBER),
		"sibling allowed outline was not drawn in amber")
	assert_true(_color_is(saved.get_pixel(88, 100), UiRobotAuditCrop.OUTLINE_RED),
		"actual failure outline was not drawn in red")
	var cyan_helper := UiRobotAuditCrop.new()
	cyan_helper.configure(dir + "_cyan")
	cyan_helper.clear_stale()
	var img2 := Image.create_empty(320, 180, false, Image.FORMAT_RGBA8)
	img2.fill(Color(0.12, 0.12, 0.12, 1.0))
	var p2 := cyan_helper.crop_and_save(img2, "league-hub", "1x",
		Rect2(120.0, 60.0, 40.0, 40.0), Rect2(80.0, 40.0, 80.0, 80.0),
		"parent_outer", Vector2(320.0, 180.0))
	assert_true(p2.ends_with("league-hub_1x_00.png"))
	var saved2 := Image.new()
	assert_eq(saved2.load(ProjectSettings.globalize_path(p2)), OK)
	assert_eq(saved2.get_size(), Vector2i(128, 128))
	assert_true(_color_is(saved2.get_pixel(24, 50), UiRobotAuditCrop.OUTLINE_CYAN),
		"reference allowed outline was not drawn in cyan")
	assert_true(_color_is(saved2.get_pixel(64, 60), UiRobotAuditCrop.OUTLINE_RED),
		"actual failure outline was not drawn in red at 1x")


func test_audit_crop_caps_at_thirty_and_skips_null_inputs() -> void:
	var dir := "user://ui_robot_crop_cap_%d" % OS.get_process_id()
	var helper := UiRobotAuditCrop.new()
	helper.configure(dir)
	helper.clear_stale()
	var img := Image.create_empty(80, 80, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.2, 0.2, 0.2, 1.0))
	var written := 0
	for i in range(31):
		var path := helper.crop_and_save(img, "screen", "1x",
			Rect2(20.0, 20.0, 10.0, 10.0), Rect2(10.0, 10.0, 40.0, 40.0),
			"sibling", Vector2(80.0, 80.0))
		if path != "":
			written += 1
	assert_eq(written, 30, "crop cap did not stop at 30 PNGs")
	assert_eq(helper.saved_count, 30)
	assert_eq(helper.crop_and_save(img, "screen", "1x",
		Rect2(20.0, 20.0, 10.0, 10.0), Rect2(10.0, 10.0, 40.0, 40.0),
		"sibling", Vector2(80.0, 80.0)), "")
	var files := 0
	for name in DirAccess.get_files_at(ProjectSettings.globalize_path(dir)):
		if name.ends_with(".png"):
			files += 1
	assert_eq(files, 30, "more than 30 crop PNGs were written")
	var null_helper := UiRobotAuditCrop.new()
	null_helper.configure(dir + "_null")
	null_helper.clear_stale()
	assert_eq(null_helper.crop_and_save(null, "screen", "1x",
		Rect2(20.0, 20.0, 10.0, 10.0), Rect2(10.0, 10.0, 40.0, 40.0),
		"sibling", Vector2(80.0, 80.0)), "")
	assert_eq(null_helper.apply_findings(null, "1x",
		[UiRobotAudit.make_finding("screen", "overlap", "a", "d", "", 0,
			Rect2(1.0, 1.0, 2.0, 2.0), Rect2(), "none")], Vector2(80.0, 80.0)), 0)
	var dead := UiRobotAudit.make_finding("screen", "dead_control", "a", "d")
	assert_false(UiRobotAuditReport.has_bounds(dead))
	assert_eq(null_helper.crop_and_save(img, "screen", "1x",
		Rect2(), Rect2(), "none", Vector2(80.0, 80.0)), "")
func test_label_border_crowded_checks_padding_floors_borders_and_tolerance() -> void:
	var root := Control.new()
	root.size = Vector2(1200.0, 900.0)
	root.theme = UiTheme.theme()
	add_child(root)
	var font := UiTheme.bold()
	var px := 14
	var ink_h := UiRobotAuditGeom.line_height(font, px)
	var box_h := ink_h + 2.0
	var single := _flat_panel(root, "Single", Vector2(10.0, 10.0), Vector2(240.0, 60.0))
	var sl := _single_label(single, "L", "SINGLE", Vector2(2.4, 20.0),
		Vector2(120.0, box_h), px, font)
	assert_eq(UiRobotAudit.check_label_border_crowded("league-hub", root).size(), 0,
		"a comfortable single-line pad raised a finding")
	sl.position = Vector2(1.4, 20.0)
	var tight := UiRobotAudit.check_label_border_crowded("league-hub", root)
	assert_eq(tight.size(), 1, "a single-line label crowding its border was missed")
	assert_eq(str(tight[0]["rule"]), "label_border_crowded")
	assert_eq(str(tight[0]["locator"]), "Single/L")
	assert_eq(str(tight[0]["allowed_kind"]), "parent_inner")
	assert_true(UiRobotAuditReport.has_bounds(tight[0]),
		"label_border_crowded emitted no spatial bounds")
	var single_ink := UiRobotAuditGeom.label_ink_rect(sl)["rect"] as Rect2
	assert_eq(tight[0]["actual_rect"], UiRobotAuditReport.rect_dict(single_ink),
		"label_border_crowded actual_rect did not match the label ink rect")
	assert_eq(tight[0]["allowed_rect"], {"x": 12.0, "y": 12.0, "w": 236.0, "h": 56.0},
		"label_border_crowded allowed_rect did not match the parent inner rect")
	sl.position = Vector2(2.4, 20.0)

	var multi := _flat_panel(root, "Multi", Vector2(10.0, 80.0), Vector2(240.0, 80.0))
	_single_label(multi, "A", "MULTI", Vector2(2.4, 12.0), Vector2(120.0, box_h), px, font)
	_single_label(multi, "B", "MULTI", Vector2(20.0, 22.0), Vector2(120.0, box_h), px, font)
	var multi_found := UiRobotAudit.check_label_border_crowded("league-hub", root)
	assert_eq(multi_found.size(), 1, "a multi-line container kept the 2px pad floor")
	assert_eq(str(multi_found[0]["locator"]), "Multi/A")

	var close := _flat_panel(root, "Close", Vector2(10.0, 170.0), Vector2(240.0, 80.0))
	_single_label(close, "A", "CLOSE", Vector2(2.3, 12.0), Vector2(120.0, box_h), px, font)
	_single_label(close, "B", "CLOSE", Vector2(20.0, 15.0), Vector2(120.0, box_h), px, font)
	var close_found := UiRobotAudit.check_label_border_crowded("league-hub", root)
	assert_eq(close_found.size(), 1, "labels within 4px counted as separate baselines")

	var bordered := _flat_panel(root, "Bordered", Vector2(10.0, 260.0), Vector2(240.0, 80.0),
		{"left": 4, "right": 2, "top": 3, "bottom": 5})
	_single_label(bordered, "L", "BORDER", Vector2(2.4, 20.0), Vector2(120.0, box_h), px, font)
	var border_found := UiRobotAudit.check_label_border_crowded("league-hub", root)
	assert_eq(border_found.size(), 2, "StyleBoxFlat border widths were ignored")
	var border_locs := _finding_locators(border_found)
	assert_true(border_locs.has("Bordered/L"), "the bordered label was not located")
	for bf in border_found:
		if str(bf.get("locator", "")) != "Bordered/L":
			continue
		assert_eq(str(bf["allowed_kind"]), "parent_inner")
		assert_eq(bf["allowed_rect"], {"x": 16.0, "y": 265.0, "w": 230.0, "h": 68.0},
			"label_border_crowded inner bounds ignored the StyleBoxFlat border widths")

	var outer := _flat_panel(root, "Outer", Vector2(10.0, 350.0), Vector2(100.0, 40.0))
	_single_label(outer, "O", "OUTER", Vector2(8.0, 32.0), Vector2(80.0, box_h), px, font)
	var outer_crowd := UiRobotAudit.check_label_border_crowded("league-hub", root)
	assert_eq(outer_crowd.size(), 2, "outer overflow also emitted border crowded")
	assert_eq(UiRobotAudit.check_label_containment("league-hub", root).size(), 1,
		"outer overflow was not emitted for the same label")
	assert_eq(str(UiRobotAudit.check_label_containment("league-hub", root)[0]["locator"]),
		"Outer/O")

	var tiny := _flat_panel(root, "Tiny", Vector2(300.0, 10.0), Vector2(10.0, 10.0),
		{"left": 4, "right": 4, "top": 4, "bottom": 4})
	_single_label(tiny, "T", "T", Vector2(2.0, 2.0), Vector2(6.0, 6.0), 4, font)
	var tiny_found := UiRobotAudit.check_label_border_crowded("league-hub", root)
	assert_eq(tiny_found.size(), 3, "a container smaller than its padding was missed")
	assert_true(_finding_locators(tiny_found).has("Tiny/T"))
	root.queue_free()


func test_label_box_overflow_respects_clip_and_floating_caption() -> void:
	var root := Control.new()
	root.size = Vector2(800.0, 600.0)
	root.theme = UiTheme.theme()
	add_child(root)
	var font := UiTheme.bold()
	var panel := _flat_panel(root, "BoxPanel", Vector2(20.0, 20.0), Vector2(200.0, 40.0))
	var lbl := _single_label(panel, "Box", "A", Vector2(188.0, 10.0),
		Vector2(30.0, 20.0), 14, font)
	var found := UiRobotAudit.check_label_box_overflow("league-hub", root)
	assert_eq(found.size(), 1, "a label control protruding from its plate was missed")
	assert_eq(str(found[0]["rule"]), "label_box_overflows_parent")
	assert_eq(str(found[0]["locator"]), "BoxPanel/Box")
	assert_eq(str(found[0]["allowed_kind"]), "parent_outer")
	assert_true(UiRobotAuditReport.has_bounds(found[0]),
		"label_box_overflows_parent emitted no spatial bounds")
	assert_eq(found[0]["actual_rect"], UiRobotAuditReport.rect_dict(lbl.get_global_rect()),
		"label_box_overflows_parent actual_rect did not match the label box")
	assert_eq(found[0]["allowed_rect"], {"x": 20.0, "y": 20.0, "w": 200.0, "h": 40.0},
		"label_box_overflows_parent allowed_rect did not match the parent plate")
	panel.clip_contents = true
	assert_eq(UiRobotAudit.check_label_box_overflow("league-hub", root).size(), 0,
		"a clipping plate was still flagged for box overflow")
	panel.clip_contents = false
	lbl.position = Vector2(171.4, 10.0)
	assert_eq(UiRobotAudit.check_label_box_overflow("league-hub", root).size(), 0,
		"a 1.4px control overhang was flagged")
	lbl.position = Vector2(171.8, 10.0)
	assert_eq(UiRobotAudit.check_label_box_overflow("league-hub", root).size(), 1,
		"a 1.8px control overhang was missed")
	lbl.position = Vector2(0.0, 10.0)

	var wrapper := _flat_panel(root, "ClipWrapper", Vector2(300.0, 20.0), Vector2(200.0, 40.0))
	var clipper := Control.new()
	clipper.name = "Clipper"
	clipper.size = wrapper.size
	clipper.clip_contents = true
	wrapper.add_child(clipper)
	_single_label(clipper, "Box", "A", Vector2(188.0, 10.0), Vector2(30.0, 20.0), 14, font)
	assert_eq(UiRobotAudit.check_label_box_overflow("league-hub", root).size(), 0,
		"an intermediate clip ancestor was ignored")
	clipper.clip_contents = false
	var clip_found := UiRobotAudit.check_label_box_overflow("league-hub", root)
	assert_eq(clip_found.size(), 1, "a clipped wrapper hid a real box overhang")
	assert_eq(str(clip_found[0]["locator"]), "ClipWrapper/Box")
	assert_eq(str(clip_found[0]["allowed_kind"]), "parent_outer")
	assert_eq(clip_found[0]["allowed_rect"], {"x": 300.0, "y": 20.0, "w": 200.0, "h": 40.0},
		"label_box_overflows_parent allowed_rect missed the clipping plate bounds")
	clipper.clip_contents = true

	var floating := _flat_panel(root, "FloatPanel", Vector2(20.0, 100.0), Vector2(200.0, 40.0))
	_single_label(floating, "Cap", "CAPTION", Vector2(10.0, -20.0),
		Vector2(100.0, 14.0), 11, font)
	assert_eq(UiRobotAudit.check_label_box_overflow("league-hub", root).size(), 0,
		"a floating caption above the plate raised a box finding")
	assert_eq(UiRobotAudit.check_label_containment("league-hub", root).size(), 0,
		"a floating caption above the plate raised a containment finding")
	root.queue_free()


func test_font_metric_mismatch_checks_floors_glyphs_accented_text_records_and_art() -> void:
	var root := Control.new()
	root.size = Vector2(800.0, 600.0)
	root.theme = UiTheme.theme()
	add_child(root)
	TestTypographyProbe.sync(1.0)
	var font := UiTheme.bold()
	var lbl := _single_label(root, "Small", "SMALL", Vector2(10.0, 10.0),
		Vector2(120.0, 30.0), 9, font)
	var small := UiRobotAudit.check_font_metrics("league-hub", root, &"chrome")
	assert_eq(small.size(), 1, "a font under the readability floor was missed")
	assert_eq(str(small[0]["rule"]), "font_metric_mismatch")
	assert_eq(str(small[0]["locator"]), "Small")
	assert_eq(str(small[0]["allowed_kind"]), "control_box")
	assert_true(UiRobotAuditReport.has_bounds(small[0]),
		"font_metric_mismatch emitted no spatial bounds")
	assert_eq(small[0]["actual_rect"], {"x": 10.0, "y": 10.0, "w": 120.0, "h": 30.0},
		"font_metric_mismatch actual_rect did not match the label box")
	assert_eq(small[0]["allowed_rect"], {"x": 10.0, "y": 10.0, "w": 120.0, "h": 30.0},
		"font_metric_mismatch allowed_rect did not match the label control box")
	lbl.add_theme_font_size_override("font_size", 14)
	assert_eq(UiRobotAudit.check_font_metrics("league-hub", root, &"chrome").size(), 0,
		"a readable 14px label raised a finding")
	lbl.add_theme_font_size_override("font_size", 12)
	TestTypographyProbe.sync_layers(2.0, 2.0)
	assert_eq(UiRobotAudit.check_font_metrics("league-hub", root, &"chrome").size(), 1,
		"the chrome floor did not scale with 2x density")
	assert_eq(UiRobotAudit.check_font_metrics("match-hud", root, &"hud").size(), 0,
		"the HUD scale did not use its own floor")
	lbl.add_theme_font_size_override("font_size", 8)
	assert_eq(UiRobotAudit.check_font_metrics("match-hud", root, &"hud").size(), 1,
		"the HUD floor missed an unreadable label")

	TestTypographyProbe.sync(1.0)
	lbl.add_theme_font_size_override("font_size", 20)
	lbl.text = "OK"
	lbl.size = Vector2(120.0, 30.0)
	var glyph_h := UiRobotAuditGeom.line_height(font, 24)
	var detached := Control.new()
	detached.size = Vector2(800.0, 600.0)
	detached.theme = UiTheme.theme()
	var squeezed := Label.new()
	squeezed.name = "Squeezed"
	squeezed.text = "ÅÄÖÉÎȘȚgjpqy"
	squeezed.autowrap_mode = TextServer.AUTOWRAP_OFF
	squeezed.add_theme_font_override("font", font)
	squeezed.add_theme_font_size_override("font_size", 24)
	squeezed.position = Vector2(10.0, 10.0)
	detached.add_child(squeezed)
	squeezed.size = Vector2(300.0, glyph_h - 4.0)
	var ink := UiRobotAuditGeom.label_ink_rect(squeezed)["rect"] as Rect2
	assert_gte(ink.size.y, font.get_ascent(24) + font.get_descent(24) - 0.01,
		"accented capitals and descenders did not use full glyph ink")
	var glyph := UiRobotAudit.check_font_metrics("league-hub", detached, &"chrome")
	assert_eq(glyph.size(), 1, "a glyph taller than its box was missed")
	assert_eq(str(glyph[0]["locator"]), "Squeezed")
	assert_true(str(glyph[0]["detail"]).contains("glyph height"))
	assert_eq(str(glyph[0]["allowed_kind"]), "control_box")
	assert_true(UiRobotAuditReport.has_bounds(glyph[0]),
		"glyph height mismatch emitted no spatial bounds")
	var glyph_actual: Dictionary = glyph[0]["actual_rect"]
	var glyph_allowed: Dictionary = glyph[0]["allowed_rect"]
	assert_gt(float(glyph_actual.get("h", 0.0)), float(glyph_allowed.get("h", 0.0)),
		"glyph height mismatch actual_rect did not extend past the label box")
	assert_eq(float(glyph_allowed.get("h", 0.0)), round((glyph_h - 4.0) * 10.0) / 10.0,
		"glyph height mismatch allowed_rect did not match the label box height")
	detached.free()

	var bare := Control.new()
	bare.size = Vector2(100.0, 100.0)
	root.add_child(bare)
	TestTypographyProbe.sync_layers(2.0, 2.0)
	UiTypography.set_audit(true)
	UiTypography.clear_records()
	UiTypography.record(&"hud", &"caption", 8, Rect2(0.0, 0.0, 20.0, 10.0))
	var rec := UiRobotAudit.check_font_metrics("match-hud", bare, &"hud")
	assert_eq(rec.size(), 1, "a painted HUD record under the floor was missed")
	assert_true(str(rec[0]["locator"]).begins_with("painted/caption/"))
	assert_eq(str(rec[0]["allowed_kind"]), "control_box")
	assert_true(UiRobotAuditReport.has_bounds(rec[0]),
		"painted HUD font metric mismatch emitted no spatial bounds")
	assert_eq(rec[0]["actual_rect"], {"x": 0.0, "y": 0.0, "w": 20.0, "h": 10.0},
		"painted HUD font metric mismatch actual_rect did not match the painted rect")
	assert_eq(rec[0]["allowed_rect"], {"x": 0.0, "y": 0.0, "w": 20.0, "h": 10.0},
		"painted HUD font metric mismatch allowed_rect did not match the painted rect")
	assert_eq(UiRobotAudit.check_font_metrics("match-hud", bare, &"chrome").size(), 0,
		"chrome surface checked painted HUD records")
	UiTypography.clear_records()
	UiTypography.record(&"hud", &"caption", 12, Rect2(0.0, 0.0, 20.0, 10.0))
	assert_eq(UiRobotAudit.check_font_metrics("match-hud", bare, &"hud").size(), 0,
		"a readable painted HUD record raised a finding")
	UiTypography.set_audit(false)
	UiTypography.clear_records()

	TestTypographyProbe.sync(1.0)
	var crest := CustomClubCrest.new()
	root.add_child(crest)
	crest.size = Vector2(30.0, 36.0)
	crest.show_club({"colours": {"primary": "#c8102e", "shorts": "#ffffff",
		"pattern": "solid"}, "identity": {"abbr": "ABC"}})
	assert_not_null(crest.get_node_or_null("Plate/Abbr"), "the crest lost its abbr label")
	_single_label(root, "Tiny", "X", Vector2(400.0, 10.0), Vector2(60.0, 20.0), 9, font)
	var art := UiRobotAudit.check_font_metrics("league-hub", root, &"chrome")
	assert_eq(art.size(), 1, "the crest abbr was not exempted from font metrics")
	assert_eq(str(art[0]["locator"]), "Tiny")
	root.queue_free()
	TestTypographyProbe.sync(1.0)


func test_overlap_and_containment_cover_open_modal_confirm_sheet() -> void:
	var root := Control.new()
	root.size = Vector2(800.0, 600.0)
	root.theme = UiTheme.theme()
	add_child(root)
	var sheet := ConfirmSheet.new()
	root.add_child(sheet)
	sheet.open("TITLE", "BODY TEXT", "CONFIRM", "CANCEL", Vector2(800.0, 600.0), false)
	var title_rect := sheet._title_label.get_global_rect()
	var bg := _single_label(root, "Bg", "BACKGROUND TITLE", title_rect.position,
		title_rect.size, 20, UiTheme.bold())
	bg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var plate := UiRobotAuditGeom.nearest_plate(sheet._title_label)
	assert_not_null(plate, "a label nested inside the modal lost its enclosing plate")
	if plate != null:
		assert_eq(plate.name, "Sheet", "the modal label did not resolve to its sheet plate")
	var dup := _single_label(sheet._panel, "Dup", "TITLE", Vector2.ZERO, title_rect.size,
		20, UiTheme.bold())
	dup.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dup.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	dup.position = title_rect.position - sheet._panel.get_global_rect().position
	var with_scrim := UiRobotAudit.check_global_overlaps("league-system", root, [])
	var scrim_locs := _finding_locators(with_scrim)
	var bg_flagged := false
	var dup_flagged := false
	for loc in scrim_locs:
		if loc.contains("Bg"):
			bg_flagged = true
		if loc.contains("Dup"):
			dup_flagged = true
	assert_false(bg_flagged, "a background label overlapped the open modal layer")
	assert_true(dup_flagged, "an overlap inside the active modal layer was missed")
	sheet._scrim.visible = false
	var no_scrim := _finding_locators(
		UiRobotAudit.check_global_overlaps("league-system", root, []))
	var bg_now := false
	for loc in no_scrim:
		if loc.contains("Bg"):
			bg_now = true
	assert_true(bg_now, "hiding the scrim did not restore background overlap audit")
	root.queue_free()


func test_overlap_checks_open_drawer_league_panel_view_scrim() -> void:
	var root := Control.new()
	root.size = Vector2(1600.0, 900.0)
	root.theme = UiTheme.theme()
	add_child(root)
	var view := LeaguePanelView.new()
	root.add_child(view)
	var panel := LeaguePanel.new()
	panel.active = "hub"
	panel.touch = false
	panel.slide = 1.0
	panel.target = 1.0
	view.sync(Vector2(1600.0, 900.0), panel, panel.active)
	var target := view._league.get_global_rect()
	_single_label(root, "Bg", "LEAGUE", target.position, target.size, 12, UiTheme.bold())
	var closed_locs := _finding_locators(
		UiRobotAudit.check_global_overlaps("league-system", root, []))
	var bg_flagged := false
	for loc in closed_locs:
		if loc.contains("Bg"):
			bg_flagged = true
	assert_false(bg_flagged, "a background label overlapped the open drawer layer")
	view._scrim.visible = false
	var open_locs := _finding_locators(
		UiRobotAudit.check_global_overlaps("league-system", root, []))
	var bg_now := false
	for loc in open_locs:
		if loc.contains("Bg"):
			bg_now = true
	assert_true(bg_now, "hiding the drawer scrim did not restore background overlap audit")
	root.queue_free()


func test_hud_screens_keep_new_label_rules_while_exempting_margins() -> void:
	var root := Control.new()
	root.size = Vector2(800.0, 500.0)
	root.theme = UiTheme.theme()
	add_child(root)
	var font := UiTheme.bold()
	var plate := _flat_panel(root, "HudPlate", Vector2(20.0, 20.0), Vector2(160.0, 60.0))
	_single_label(plate, "HudLbl", "SPEED", Vector2(1.4, 12.0),
		Vector2(120.0, 24.0), 9, font)
	var overflow := _flat_panel(root, "HudOverflow", Vector2(20.0, 120.0), Vector2(120.0, 30.0))
	_single_label(overflow, "Nested", "OVERFLOW", Vector2(8.0, 25.0),
		Vector2(100.0, 18.0), 14, font)
	var box := _flat_panel(root, "HudBox", Vector2(20.0, 200.0), Vector2(120.0, 40.0))
	_single_label(box, "Box", "A", Vector2(105.0, 10.0), Vector2(30.0, 18.0), 14, font)
	for sid in ["match-hud", "match-hud-hidden"]:
		var crowded := UiRobotAudit.check_label_border_crowded(sid, root)
		assert_eq(crowded.size(), 1, "HUD border crowding was missed on %s" % sid)
		assert_eq(str(crowded[0]["rule"]), "label_border_crowded")
		var contain := UiRobotAudit.check_label_containment(sid, root)
		assert_eq(contain.size(), 1, "HUD containment was missed on %s" % sid)
		assert_eq(str(contain[0]["rule"]), "label_overflows_parent")
		var boxed_loc := _finding_locators(UiRobotAudit.check_label_box_overflow(sid, root))
		assert_true(boxed_loc.has("HudBox/Box"),
			"HUD box overflow was missed on %s" % sid)
		var metrics := UiRobotAudit.check_font_metrics(sid, root, &"hud")
		assert_eq(metrics.size(), 1, "HUD font metrics were missed on %s" % sid)
		assert_eq(UiRobotAudit.check_outer_margins(sid, root).size(), 0,
			"HUD outer margin exemption was lost on %s" % sid)
		assert_eq(UiRobotAudit.check_band_clearance(sid, root).size(), 0,
			"HUD band exemption was lost on %s" % sid)
	root.queue_free()


func test_headline_card_and_plan_row_clear_new_label_rules_at_both_densities() -> void:
	var root := Control.new()
	root.size = Vector2(1600.0, 900.0)
	root.theme = UiTheme.theme()
	add_child(root)
	var entry := {
		"tag": "DERBY", "phase": "pre", "rank": 0, "weight": 10.0,
		"fixture": {"id": "head-density", "competition_id": "PL", "stage": "",
			"status": "pending", "kickoff": "2026-09-01", "kickoff_time": "15:00",
			"matchday": 1, "home_club_id": "ENG-ARS1", "away_club_id": "ENG-CHE1",
			"home_name": "Arsenal", "away_name": "Chelsea", "home_goals": 0,
			"away_goals": 0, "watched": 0, "suggested": 0},
		"home_name": "Arsenal", "away_name": "Chelsea",
		"competition_short": "PREMIER LEAGUE", "hook": "Derby day", "facts": {},
	}
	var fx := entry["fixture"] as Dictionary
	for density in [1.0, 2.0]:
		TestTypographyProbe.sync_view(Vector2(1600.0, 900.0), density)
		var card := HeadlineCard.new()
		root.add_child(card)
		card.size = Vector2(520.0, HeadlineCard.min_height(true, false))
		card.show_entry(entry, true, UiTheme.color(&"text"), UiTheme.color(&"text"), false)
		var cf: Array = []
		cf.append_array(UiRobotAudit.check_label_containment("league-hub", card))
		cf.append_array(UiRobotAudit.check_label_border_crowded("league-hub", card))
		cf.append_array(UiRobotAudit.check_label_box_overflow("league-hub", card))
		cf.append_array(UiRobotAudit.check_font_metrics("league-hub", card, &"chrome"))
		assert_eq(cf.size(), 0,
			"HeadlineCard raised new label findings at x%.1f: %s" % [density, str(cf)])
		card.queue_free()
		var row := PlanRow.new()
		root.add_child(row)
		row.size = Vector2(760.0, LeagueBlock.BASE)
		row.show_fixture(fx, [], false)
		var rf: Array = []
		rf.append_array(UiRobotAudit.check_label_containment("league-hub", row))
		rf.append_array(UiRobotAudit.check_label_border_crowded("league-hub", row))
		rf.append_array(UiRobotAudit.check_label_box_overflow("league-hub", row))
		rf.append_array(UiRobotAudit.check_font_metrics("league-hub", row, &"chrome"))
		assert_eq(rf.size(), 0,
			"PlanRow raised new label findings at x%.1f: %s" % [density, str(rf)])
		row.queue_free()
	TestTypographyProbe.sync(1.0)
	root.queue_free()


func test_pose_manifest_requires_rendered_populated_widgets() -> void:
	var manifest := _pose_manifest_headlines()
	var root := Control.new()
	root.size = Vector2(1600.0, 900.0)
	add_child(root)
	var empty_findings := UiRobotAudit.check_pose_manifest("league-hub-headlines", root, manifest, {})
	assert_eq(empty_findings.size(), manifest.size(),
		"empty tree must fail every manifest requirement")
	for f in empty_findings:
		assert_eq(str(f["rule"]), "pose_unpopulated")
		assert_eq(str(f["screen_id"]), "league-hub-headlines")
		assert_true(str(f["detail"]).begins_with("expected >= "), "detail shape changed")
	var tree := _hub_manifest_tree(root)
	var populated := UiRobotAudit.check_pose_manifest("league-hub-headlines", root, manifest, {})
	assert_eq(populated.size(), 0,
		"populated hub tree raised pose_unpopulated: %s" % str(populated))
	(tree["card"] as Control).visible = false
	var hidden := UiRobotAudit.check_pose_manifest("league-hub-headlines", root, manifest, {})
	assert_eq(hidden.size(), 1, "hidden required widget must fail closed")
	assert_eq(str(hidden[0]["locator"]), "visible HeadlineCard")
	assert_true(str(hidden[0]["detail"]).contains("found 0"),
		"hidden node was counted as rendered")
	(tree["card"] as Control).visible = true
	(tree["kick"] as Label).text = "   "
	var blank := UiRobotAudit.check_pose_manifest("league-hub-headlines", root, manifest, {})
	assert_eq(blank.size(), 1, "blank Kick label must not satisfy populated manifest")
	assert_eq(str(blank[0]["locator"]), "visible PlanRow with non-empty Kick label")
	root.queue_free()


func test_pose_manifest_checks_active_hud_canvas_context() -> void:
	var manifest := [
		{"kind": "context_bool", "key": "hud_visible", "label": "active HUD slide"},
		{"kind": "context_bool", "key": "dugout_open", "label": "open tactical dugout"},
		{"kind": "context_bool", "key": "commentary_active", "label": "active commentary ticker"},
		{"kind": "context_bool", "key": "added_time_clock", "label": "added-time match clock"},
		{"kind": "hud_records", "min": 4, "label": "painted hud typography records"},
	]
	var prev := UiTypography.audit_enabled()
	UiTypography.set_audit(true)
	UiTypography.clear_records()
	for i in range(4):
		UiTypography.record(&"hud", &"label", 11, Rect2(float(i) * 12.0, 0.0, 10.0, 10.0))
	var ctx := {"hud_visible": true, "dugout_open": true, "commentary_active": true,
		"added_time_clock": true}
	assert_eq(UiRobotAudit.check_pose_manifest("match-hud-active", null, manifest, ctx).size(),
		0, "active HUD context should satisfy the manifest")
	ctx["dugout_open"] = false
	var off := UiRobotAudit.check_pose_manifest("match-hud-active", null, manifest, ctx)
	assert_eq(off.size(), 1, "closed dugout must fail the active HUD manifest")
	assert_eq(str(off[0]["locator"]), "open tactical dugout")
	UiTypography.clear_records()
	var missing := UiRobotAudit.check_pose_manifest("match-hud-active", null, manifest, {
		"hud_visible": true, "dugout_open": true, "commentary_active": true,
		"added_time_clock": true})
	assert_eq(missing.size(), 1, "missing HUD typography records must fail the manifest")
	assert_eq(str(missing[0]["locator"]), "painted hud typography records")
	UiTypography.clear_records()
	UiTypography.set_audit(prev)


func test_pose_unpopulated_is_never_baseline_suppressed() -> void:
	var finding := UiRobotAudit.make_finding("league-hub-headlines", "pose_unpopulated",
		"visible HeadlineCard", "expected >= 1 rendered visible HeadlineCard, found 0")
	var baseline := [{"screen_id": "league-hub-headlines", "rule": "pose_unpopulated",
		"locator": "visible HeadlineCard", "tool": "", "viewport": "desktop"}]
	for pair in [["shots", "desktop"], ["robot", ""]]:
		var rec := UiRobotAudit.reconcile_baseline([finding], baseline, str(pair[0]),
			str(pair[1]))
		assert_eq((rec["new_findings"] as Array).size(), 1,
			"pose_unpopulated was suppressed by known_findings")
		assert_eq((rec["stale_baseline"] as Array).size(), 0,
			"pose_unpopulated baseline row must be ignored, not reported stale")
	var normal := UiRobotAudit.make_finding("league-hub", "label_overflows_parent",
		"Row0/Home", "x")
	var normal_base := [{"screen_id": "league-hub", "rule": "label_overflows_parent",
		"locator": "Row0/Home", "tool": "shots"}]
	var normal_rec := UiRobotAudit.reconcile_baseline([normal], normal_base, "shots", "desktop")
	assert_eq((normal_rec["new_findings"] as Array).size(), 0,
		"regular geometry baseline suppression was lost")


func test_dbg_u7r4f_fixed_height_overflow_fails_populated_headlines_at_2x() -> void:
	var root := Control.new()
	root.size = Vector2(1600.0, 900.0)
	root.theme = UiTheme.theme()
	add_child(root)
	TestTypographyProbe.sync_view(Vector2(1600.0, 900.0), 2.0)
	var tree := _hub_manifest_tree(root)
	var entry := _headline_entry()
	var card := tree["card"] as HeadlineCard
	card.size = Vector2(360.0, 24.0)
	card.show_entry(entry, true, UiTheme.color(&"text"), UiTheme.color(&"text"), false)
	var row := tree["row"] as PlanRow
	row.size = Vector2(520.0, 14.0)
	row.show_fixture(entry["fixture"] as Dictionary, [], false)
	var manifest_findings := UiRobotAudit.check_pose_manifest("league-hub-headlines", root,
		_pose_manifest_headlines(), {})
	assert_eq(manifest_findings.size(), 0,
		"populated fixture tree tripped pose_unpopulated: %s" % str(manifest_findings))
	var findings: Array = []
	findings.append_array(UiRobotAudit.check_label_containment("league-hub-headlines", card))
	findings.append_array(UiRobotAudit.check_label_box_overflow("league-hub-headlines", card))
	findings.append_array(UiRobotAudit.check_label_border_crowded("league-hub-headlines", card))
	findings.append_array(UiRobotAudit.check_font_metrics("league-hub-headlines", card, &"chrome"))
	findings.append_array(UiRobotAudit.check_label_containment("league-hub-headlines", row))
	findings.append_array(UiRobotAudit.check_label_box_overflow("league-hub-headlines", row))
	findings.append_array(UiRobotAudit.check_font_metrics("league-hub-headlines", row, &"chrome"))
	assert_true(not findings.is_empty(), "fixed-height 2x overflow produced no gating finding")
	TestTypographyProbe.sync(1.0)
	root.queue_free()


func test_ui_robot_route_reads_populated_pose_manifests() -> void:
	var route := UiRobotRoute.new(null, {}, 0)
	for sid in ["league-hub-headlines", "league-hub-banner", "league-hub-drawer",
			"league-hub-modal", "match-report-stories", "match-hud-active"]:
		var manifest := route._pose_manifest(sid)
		assert_true(not manifest.is_empty(), "route lost pose manifest %s" % sid)


func _pose_manifest_headlines() -> Array:
	return [
		{"type": "HeadlineCard", "min": 1, "label": "visible HeadlineCard"},
		{"type": "StoryPill", "min": 1, "label": "visible StoryPill"},
		{"type": "PlanRow", "min": 1, "label": "visible PlanRow with non-empty Kick label",
			"child": {"type": "Label", "names": ["Kick"], "nonempty": true}},
		{"type": "Label", "prefixes": ["Head"], "scope": "PlanRowStrip", "nonempty": true,
			"min": 1, "label": "visible competition header Label in PlanRowStrip"},
		{"type": "PlanChip", "min": 1, "label": "visible PlanChip"},
		{"type": "Panel", "prefixes": ["Suggest"], "scope": "PlanRowStrip", "min": 1,
			"label": "visible SUGGEST WATCHES chip in PlanRowStrip",
			"child": {"type": "Label", "names": ["Text"], "nonempty": true,
				"contains": "SUGGEST"}},
	]


func _hub_manifest_tree(root: Control) -> Dictionary:
	root.theme = UiTheme.theme()
	var card := HeadlineCard.new()
	card.name = "Headline0"
	card.size = Vector2(520.0, 84.0)
	root.add_child(card)
	var pill := StoryPill.new()
	pill.name = "StoryPill"
	pill.show_tag("DERBY")
	root.add_child(pill)
	var strip := PlanRowStrip.new()
	strip.name = "Plan"
	strip.size = Vector2(900.0, 400.0)
	root.add_child(strip)
	var row := PlanRow.new()
	row.name = "Row0"
	row.position = Vector2(10.0, 60.0)
	row.size = Vector2(700.0, 40.0)
	strip.add_child(row)
	var kick := row.get_node("Kick") as Label
	kick.text = "15:00"
	kick.size = Vector2(48.0, 16.0)
	var head := Label.new()
	head.name = "Head0"
	head.text = "PREMIER LEAGUE"
	head.position = Vector2(10.0, 10.0)
	head.size = Vector2(200.0, 18.0)
	strip.add_child(head)
	var chip := PlanChip.new()
	chip.name = "Chip0"
	chip.position = Vector2(720.0, 20.0)
	chip.size = Vector2(74.0, 26.0)
	chip.setup(true, false)
	strip.add_child(chip)
	var suggest := Panel.new()
	suggest.name = "Suggest0"
	suggest.position = Vector2(600.0, 10.0)
	suggest.size = Vector2(150.0, 24.0)
	strip.add_child(suggest)
	var stext := Label.new()
	stext.name = "Text"
	stext.text = "SUGGEST WATCHES"
	stext.position = Vector2(4.0, 4.0)
	stext.size = Vector2(140.0, 16.0)
	suggest.add_child(stext)
	return {"card": card, "pill": pill, "strip": strip, "row": row, "kick": kick,
		"head": head, "chip": chip, "suggest": suggest, "text": stext}


func _headline_entry() -> Dictionary:
	return {
		"tag": "DERBY", "phase": "pre", "rank": 0, "weight": 10.0,
		"fixture": {"id": "head-density", "competition_id": "PL", "stage": "",
			"status": "pending", "kickoff": "2026-09-01", "kickoff_time": "15:00",
			"matchday": 1, "home_club_id": "ENG-ARS1", "away_club_id": "ENG-CHE1",
			"home_name": "Arsenal", "away_name": "Chelsea", "home_goals": 0,
			"away_goals": 0, "watched": 0, "suggested": 0},
		"home_name": "Arsenal", "away_name": "Chelsea",
		"competition_short": "PREMIER LEAGUE", "hook": "Derby day", "facts": {},
	}


func _flat_box(border: Dictionary) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.border_width_left = int(border.get("left", 0))
	sb.border_width_right = int(border.get("right", 0))
	sb.border_width_top = int(border.get("top", 0))
	sb.border_width_bottom = int(border.get("bottom", 0))
	return sb


func _flat_panel(parent: Control, nm: String, pos: Vector2, box: Vector2,
		border: Dictionary = {}) -> Panel:
	var panel := Panel.new()
	panel.name = nm
	panel.position = pos
	panel.size = box
	panel.add_theme_stylebox_override("panel", _flat_box(border))
	parent.add_child(panel)
	return panel


func _single_label(parent: Control, nm: String, text: String, pos: Vector2,
		box: Vector2, px: int, font: Font = null) -> Label:
	var lbl := Label.new()
	lbl.name = nm
	lbl.text = text
	lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	lbl.add_theme_font_size_override("font_size", px)
	if font != null:
		lbl.add_theme_font_override("font", font)
	lbl.position = pos
	lbl.size = box
	parent.add_child(lbl)
	return lbl


func _finding_locators(found: Array) -> Array:
	var out: Array = []
	for f in found:
		out.append(str(f.get("locator", "")))
	return out
