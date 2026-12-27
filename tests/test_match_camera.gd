extends GdToolsTest


class FakeBall:
	var pos := Vector2(52.5, 34.0)
	var vel := Vector2.ZERO


class FakeEngine:
	var ball := FakeBall.new()
	var phase := "play"
	var restart := {}


class FakeCam:
	var zoom := Vector2.ONE
	var position := Vector2.ZERO


class CameraHost:
	var engine = null
	var cam = null
	var fast_mode := false
	var skip_armed := false
	var hud_scale := 1.0
	var touch := false
	var vp := Vector2(1600.0, 900.0)

	func get_viewport_rect() -> Rect2:
		return Rect2(Vector2.ZERO, vp)


func _geo(vp: Vector2, touch: bool, scale: float = 1.0) -> Dictionary:
	var design: Vector2 = vp / scale
	var geo := HudLayout.pitch_fit(vp, scale, touch)
	geo["vp_px"] = vp
	geo["hud_scale"] = scale
	geo["design_vp"] = design
	geo["touch"] = touch
	geo["compact"] = HudLayout.is_compact(design)
	geo["band"] = HudLayout.pitch_band(design, touch)
	return geo


func _camera(vp: Vector2, touch := false, scale := 1.0) -> Dictionary:
	var host := CameraHost.new()
	host.vp = vp
	host.touch = touch
	host.hud_scale = scale
	host.engine = FakeEngine.new()
	host.cam = FakeCam.new()
	var cam := MatchCamera.new(host)
	cam.apply_fit(_geo(vp, touch, scale))
	cam.reset_for_match()
	return {"host": host, "camera": cam, "engine": host.engine, "cam": host.cam}


func _settle(cam: MatchCamera, host: CameraHost, frames := 60, delta := 0.1) -> void:
	for i in range(frames):
		cam.tick(delta)


func test_default_camera_mode_matches_the_platform_and_resets_to_it() -> void:
	assert_eq(MatchView.default_camera_mode(),
		"follow" if DisplayCaps.is_mobile() else "full",
		"the opening camera is not the platform rule")
	var built := _camera(Vector2(1600.0, 900.0))
	var cam: MatchCamera = built["camera"]
	assert_eq(cam.mode, MatchView.default_camera_mode(), "reset did not open on the default")
	assert_almost_eq(cam.user_zoom, 1.0, 0.0001, "a new match opened zoomed")
	assert_eq(cam.aim, MatchCamera.MID, "a new match did not aim at the centre spot")


func test_follow_action_aims_at_a_non_centre_ball_on_every_layout() -> void:
	var layouts := [
		[Vector2(1600.0, 900.0), false],
		[Vector2(1096.0, 493.0), true],
		[Vector2(493.0, 1096.0), true],
	]
	var spot := Vector2(57.4, 12.29)
	for entry in layouts:
		var vp: Vector2 = entry[0]
		var touch: bool = entry[1]
		var built := _camera(vp, touch)
		var cam: MatchCamera = built["camera"]
		var engine: FakeEngine = built["engine"]
		engine.ball.pos = spot
		engine.ball.vel = Vector2.ZERO
		cam.set_mode("follow")
		assert_almost_eq(cam.aim.distance_to(spot), 0.0, 0.001,
			"follow did not aim at the ball at %s" % vp)
		assert_ne(cam.target, MatchCamera.MID, "follow stuck on the centre at %s" % vp)
		var half_w: float = vp.x * 0.5 / cam.zoom
		var band_h: float = cam.band_px.size.y
		var half_h: float = band_h * 0.5 / cam.zoom
		var want_x: float = MatchCamera.MID.x if half_w * 2.0 >= MatchCamera.L \
			else clampf(spot.x, half_w, MatchCamera.L - half_w)
		var want_y: float = MatchCamera.MID.y if half_h * 2.0 >= MatchCamera.W \
			else clampf(spot.y, half_h, MatchCamera.W - half_h)
		assert_almost_eq(cam.target.x, want_x, 0.001,
			"the x clamp did not use the effective zoom at %s" % vp)
		assert_almost_eq(cam.target.y, want_y, 0.001,
			"the y clamp did not use the effective zoom at %s" % vp)
		assert_ne(cam.target.x, MatchCamera.MID.x,
			"the non-centre ball lost its horizontal framing at %s" % vp)


func test_follow_span_matches_each_layout_and_caps_at_full_pitch() -> void:
	var desk := _camera(Vector2(1600.0, 900.0))
	var desk_cam: MatchCamera = desk["camera"]
	desk_cam.set_mode("follow")
	assert_almost_eq(desk_cam.zoom, 1600.0 / 60.0, 0.001, "desktop follow is not a 60 m span")

	var phone := _camera(Vector2(1096.0, 493.0), true)
	var phone_cam: MatchCamera = phone["camera"]
	phone_cam.set_mode("follow")
	assert_almost_eq(phone_cam.zoom, 1096.0 / 46.0, 0.001, "phone landscape follow is not 46 m")

	var portrait := _camera(Vector2(493.0, 1096.0), true)
	var portrait_cam: MatchCamera = portrait["camera"]
	portrait_cam.set_mode("follow")
	var band: Rect2 = portrait_cam.band_px
	var px_per_m: float = band.size.y / 68.0
	var span: float = clampf(493.0 / px_per_m, 35.0, 42.0)
	assert_almost_eq(span, 493.0 / portrait_cam.zoom, 0.01,
		"phone portrait follow did not fit the band height into its span")

	var narrow := _camera(Vector2(400.0, 300.0), true)
	var narrow_cam: MatchCamera = narrow["camera"]
	narrow_cam.apply_fit({"zoom": 10.0, "offset": 0.0, "vp_px": Vector2(400.0, 300.0),
		"hud_scale": 1.0, "design_vp": Vector2(400.0, 300.0), "touch": true,
		"compact": true, "band": Rect2(24.0, 125.0, 352.0, 15.0)})
	narrow_cam.set_mode("follow")
	assert_almost_eq(narrow_cam.zoom, 10.0, 0.001,
		"follow zoomed out further than the full pitch span")


func test_the_ball_lead_is_capped_and_dribbling_inside_the_deadzone_does_not_jitter() -> void:
	var built := _camera(Vector2(1600.0, 900.0))
	var cam: MatchCamera = built["camera"]
	var engine: FakeEngine = built["engine"]
	cam.set_mode("follow")
	engine.ball.pos = Vector2(60.0, 34.0)
	engine.ball.vel = Vector2.ZERO
	cam.update_target()
	assert_eq(cam.aim, Vector2(60.0, 34.0), "the camera did not settle on the ball")
	engine.ball.pos = Vector2(62.5, 34.0)
	cam.update_target()
	assert_eq(cam.aim, Vector2(60.0, 34.0), "a 2.5 m dribble moved the camera")
	engine.ball.pos = Vector2(63.5, 34.0)
	cam.update_target()
	assert_eq(cam.aim, Vector2(63.5, 34.0), "a move past 3 m did not update the aim")
	engine.ball.pos = Vector2(63.5, 34.0)
	engine.ball.vel = Vector2(40.0, 0.0)
	cam.aim = Vector2(20.0, 34.0)
	cam.update_target()
	assert_almost_eq(cam.aim.x, 68.5, 0.001, "the vel lead was not capped at 5 m")


func test_fast_forward_and_skip_pull_follow_back_to_full_pitch() -> void:
	var built := _camera(Vector2(1096.0, 493.0), true)
	var host: CameraHost = built["host"]
	var cam: MatchCamera = built["camera"]
	var engine: FakeEngine = built["engine"]
	engine.ball.pos = Vector2(60.0, 30.0)
	cam.set_mode("follow")
	cam.zoom_by(1.2)
	cam.snap()
	var follow_zoom: float = cam.zoom
	var follow_mode: String = cam.mode
	host.fast_mode = true
	_settle(cam, host)
	assert_almost_eq(cam.zoom, cam.base_zoom, 0.01, "fast forward did not pull back to full pitch")
	assert_eq(cam.mode, follow_mode, "fast forward changed the camera mode")
	assert_almost_eq(cam.user_zoom, 1.2, 0.001, "fast forward dropped the manual zoom")
	assert_almost_eq(cam.target.distance_to(MatchCamera.MID), 0.0, 0.01,
		"the pulled back camera did not sit on the pitch centre")
	host.fast_mode = false
	_settle(cam, host)
	assert_almost_eq(cam.zoom, follow_zoom, 0.01, "follow did not resume after fast forward")
	host.skip_armed = true
	_settle(cam, host)
	assert_almost_eq(cam.zoom, cam.base_zoom, 0.01, "skip did not pull back to full pitch")
	host.skip_armed = false
	_settle(cam, host)
	assert_almost_eq(cam.zoom, follow_zoom, 0.01, "follow did not resume after skip")

	var free_built := _camera(Vector2(1096.0, 493.0), true)
	var free_host: CameraHost = free_built["host"]
	var free_cam: MatchCamera = free_built["camera"]
	var free_engine: FakeEngine = free_built["engine"]
	free_engine.ball.pos = Vector2(60.0, 30.0)
	free_cam.set_mode("follow")
	free_cam.snap()
	free_cam.begin_free()
	var free_zoom: float = free_cam.zoom
	free_host.fast_mode = true
	_settle(free_cam, free_host)
	assert_eq(free_cam.mode, "free", "fast forward left the free camera")
	assert_almost_eq(free_cam.zoom, free_zoom, 0.01, "fast forward pulled a free camera back")


func test_manual_zoom_clamps_and_follow_keeps_tracking() -> void:
	var built := _camera(Vector2(1096.0, 493.0), true)
	var cam: MatchCamera = built["camera"]
	var engine: FakeEngine = built["engine"]
	cam.set_mode("follow")
	cam.zoom_by(MatchCamera.ZOOM_STEP)
	assert_almost_eq(cam.user_zoom, 1.08, 0.0001, "one wheel notch is not 1.08x")
	for i in range(40):
		cam.zoom_by(MatchCamera.ZOOM_STEP)
	assert_almost_eq(cam.user_zoom, 3.0, 0.0001, "manual zoom left the 3x ceiling")
	for i in range(80):
		cam.zoom_by(1.0 / MatchCamera.ZOOM_STEP)
	assert_almost_eq(cam.user_zoom, 1.0, 0.0001, "manual zoom left the 1x floor")
	assert_eq(cam.mode, "follow", "manual zoom changed the camera mode")
	cam.zoom_by(1.5)
	cam.snap()
	engine.ball.pos = Vector2(70.0, 40.0)
	for i in range(60):
		cam.tick(0.1)
	assert_almost_eq(cam.aim.distance_to(engine.ball.pos), 0.0, 0.01,
		"follow stopped tracking after a manual zoom")
	assert_gt(cam.zoom, cam.base_zoom, "follow lost the manual zoom relief")


func test_manual_pan_enters_free_and_recenter_returns_to_the_anchor() -> void:
	var built := _camera(Vector2(1096.0, 493.0), true)
	var cam: MatchCamera = built["camera"]
	var engine: FakeEngine = built["engine"]
	engine.ball.pos = Vector2(60.0, 30.0)
	cam.set_mode("follow")
	cam.snap()
	assert_true(cam.can_pan(), "a narrow follow view should accept a pan")
	var before: Vector2 = cam.aim
	cam.begin_free()
	cam.pan_by(Vector2(12.0, 0.0))
	assert_eq(cam.mode, "free", "panning did not enter free")
	assert_lt(cam.aim.x, before.x, "dragging right did not move the camera left")
	assert_eq(cam.free_anchor, "follow", "free lost its follow anchor")
	cam.pan_by(Vector2(0.0, 12.0))
	assert_lt(cam.aim.y, 30.0, "dragging down did not move the camera up")
	cam.toggle_or_recenter()
	assert_eq(cam.mode, "follow", "recenter from free did not return to follow")
	assert_almost_eq(cam.user_zoom, 1.0, 0.0001, "recenter kept a manual zoom")
	cam.zoom_by(1.2)
	cam.toggle_or_recenter()
	assert_eq(cam.mode, "full", "follow did not toggle back to full pitch")
	assert_almost_eq(cam.user_zoom, 1.0, 0.0001, "the toggle kept the zoom")
	cam.toggle_or_recenter()
	assert_eq(cam.mode, "follow", "full at default framing did not switch to follow")

	var full := _camera(Vector2(1600.0, 900.0))
	var full_cam: MatchCamera = full["camera"]
	assert_false(full_cam.can_pan(), "an unzoomed desktop full pitch should not accept a pan")
	full_cam.zoom_by(1.5)
	assert_true(full_cam.can_pan(), "a zoomed full pitch should accept a pan")
	full_cam.toggle_or_recenter()
	assert_eq(full_cam.mode, "full", "recentering a zoomed full pitch switched to follow")
	assert_almost_eq(full_cam.user_zoom, 1.0, 0.0001, "recentering kept the zoom")
	full_cam.toggle_or_recenter()
	assert_eq(full_cam.mode, "follow", "full at default framing did not switch to follow")
	assert_almost_eq(full_cam.user_zoom, 1.0, 0.0001, "the switch carried a zoom")
	full_cam.toggle_or_recenter()
	assert_eq(full_cam.mode, "full", "follow did not toggle back to full pitch")
	full_cam.zoom_by(2.5)
	full_cam.snap()
	if full_cam.can_pan():
		full_cam.begin_free()
		assert_eq(full_cam.free_anchor, "full", "free lost its full pitch anchor")
		full_cam.toggle_or_recenter()
		assert_eq(full_cam.mode, "full", "free from full did not recenter to full")


func test_a_zoomed_phone_full_pitch_toggles_to_follow_while_desktop_recenters() -> void:
	var phone := _camera(Vector2(493.0, 1096.0), true)
	var phone_cam: MatchCamera = phone["camera"]
	phone_cam.set_mode("full")
	phone_cam.zoom_by(1.5)
	phone_cam.toggle_or_recenter()
	assert_eq(phone_cam.mode, "follow",
		"a zoomed phone full pitch pill offered FOLLOW but stayed in full pitch")
	assert_almost_eq(phone_cam.user_zoom, 1.0, 0.0001,
		"the phone FOLLOW switch carried the manual zoom")
	var desk := _camera(Vector2(1600.0, 900.0))
	var desk_cam: MatchCamera = desk["camera"]
	desk_cam.set_mode("full")
	desk_cam.zoom_by(1.5)
	desk_cam.toggle_or_recenter()
	assert_eq(desk_cam.mode, "full", "a zoomed desktop full pitch left full pitch instead of recentering")
	assert_almost_eq(desk_cam.user_zoom, 1.0, 0.0001,
		"desktop recenter kept the manual zoom")
	desk_cam.toggle_or_recenter()
	assert_eq(desk_cam.mode, "follow", "desktop full at default framing did not enter follow")


func test_camera_pill_labels_name_the_next_action() -> void:
	var built := _camera(Vector2(1600.0, 900.0))
	var cam: MatchCamera = built["camera"]
	cam.set_mode("full")
	assert_eq(cam.pill_label(false), "", "desktop full pitch should hide the pill")
	assert_eq(cam.pill_label(true), "FOLLOW", "phone full pitch should offer follow")
	assert_eq(cam.pill_hint(false), "C", "desktop lost its key hint")
	assert_eq(cam.pill_hint(true), "", "phone gained a key hint")
	cam.zoom_by(1.2)
	assert_eq(cam.pill_label(false), "RECENTER", "zoomed desktop full should offer recenter")
	assert_eq(cam.pill_label(true), "FOLLOW", "zoomed phone full should still offer follow")
	cam.set_mode("follow")
	assert_eq(cam.pill_label(false), "FULL PITCH", "desktop follow should offer full pitch")
	assert_eq(cam.pill_label(true), "FULL PITCH", "phone follow should offer full pitch")
	built["host"].fast_mode = true
	assert_eq(cam.pill_label(true), "FULL PITCH",
		"the fast-forward pullback changed the pill label")
	cam.begin_free()
	assert_eq(cam.pill_label(false), "RECENTER", "free should offer recenter on desktop")
	assert_eq(cam.pill_label(true), "RECENTER", "free should offer recenter on phone")
