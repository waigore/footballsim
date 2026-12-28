class_name MatchCamera
extends RefCounted


const L := 105.0
const W := 68.0
const MID := Vector2(L * 0.5, W * 0.5)
const USER_ZOOM_MIN := 1.0
const USER_ZOOM_MAX := 3.0
const ZOOM_STEP := 1.08
const LEAD_TIME := 0.25
const LEAD_MAX := 5.0
const DEADZONE := 3.0
const EASE := 4.0
const PAN_THRESHOLD := 8.0
const FOLLOW_WIDE := 60.0
const FOLLOW_PHONE := 46.0
const PORTRAIT_MIN := 35.0
const PORTRAIT_MAX := 42.0

var game = null

var mode := "full"
var free_anchor := "full"
var user_zoom := 1.0
var aim := MID
var target := MID
var base_zoom := 11.0
var pitch_shift := 0.0
var zoom := 11.0

var view_px := Vector2(1600.0, 900.0)
var band_px := Rect2(24.0, 127.0, 1552.0, 651.0)
var design_vp := Vector2(1600.0, 900.0)
var hud_scale := 1.0
var compact := false
var touch := false

var _centre := MID


func _init(host) -> void:
	game = host
	mode = MatchView.default_camera_mode()
	free_anchor = mode


func reset_for_match() -> void:
	mode = MatchView.default_camera_mode()
	free_anchor = mode
	user_zoom = 1.0
	aim = MID
	_refresh_aim()
	snap()


func apply_fit(geo: Dictionary) -> void:
	base_zoom = clampf(float(geo.get("zoom", 11.0)), 3.0, 16.0)
	view_px = geo.get("vp_px", view_px)
	hud_scale = maxf(float(geo.get("hud_scale", 1.0)), 0.001)
	design_vp = geo.get("design_vp", view_px / hud_scale)
	touch = bool(geo.get("touch", false))
	compact = bool(geo.get("compact", false))
	var band: Rect2 = geo.get("band", Rect2(Vector2.ZERO, design_vp))
	band_px = Rect2(band.position * hud_scale, band.size * hud_scale)
	pitch_shift = view_px.y * 0.5 - (band_px.position.y + band_px.size.y * 0.5)
	pitch_shift /= maxf(base_zoom, 0.001)
	_refresh_aim()
	snap()


func set_mode(next_mode: String) -> void:
	mode = next_mode if next_mode in ["full", "follow", "free"] else "full"
	free_anchor = mode if mode != "free" else MatchView.default_camera_mode()
	user_zoom = 1.0
	if mode == "full":
		aim = MID
	elif mode == "follow":
		aim = _desired_focus()
	_refresh_aim()
	snap()


func snap() -> void:
	zoom = _zoom_target()
	target = _clamped(aim, zoom)
	_centre = target
	_write_cam()


func tick(delta: float) -> void:
	_refresh_aim()
	var k := clampf(1.0 - exp(-EASE * delta), 0.0, 1.0)
	zoom = lerpf(zoom, _zoom_target(), k)
	target = _clamped(aim, zoom)
	_centre = _centre.lerp(target, k)
	_centre = _clamped(_centre, zoom)
	_write_cam()


func update_target() -> void:
	_refresh_aim()
	target = _clamped(aim, zoom)


func _refresh_aim() -> void:
	if mode == "full":
		aim = MID
		return
	if mode != "follow":
		return
	if bool(game.get("fast_mode")) or bool(game.get("skip_armed")):
		aim = MID
		return
	var engine = game.get("engine") if game != null else null
	if engine == null:
		return
	var restart = engine.get("restart")
	if str(engine.get("phase")) == "restart" and restart is Dictionary \
			and not (restart as Dictionary).is_empty():
		aim = _desired_focus()
		return
	var desired := _desired_focus()
	if desired.distance_to(aim) > DEADZONE:
		aim = desired


func _desired_focus() -> Vector2:
	var engine = game.get("engine") if game != null else null
	if engine == null:
		return MID
	var restart = engine.get("restart")
	if str(engine.get("phase")) == "restart" and restart is Dictionary \
			and not (restart as Dictionary).is_empty():
		return MatchOutSheet.camera_pos(restart)
	var ball = engine.get("ball")
	if ball == null:
		return MID
	var lead: Vector2 = (ball.get("vel") as Vector2) * LEAD_TIME
	if lead.length() > LEAD_MAX:
		lead = lead.normalized() * LEAD_MAX
	return (ball.get("pos") as Vector2) + lead


func _follow_span() -> float:
	if design_vp.x < design_vp.y:
		var px_per_m: float = band_px.size.y / W
		return clampf(view_px.x / maxf(px_per_m, 0.001), PORTRAIT_MIN, PORTRAIT_MAX)
	if compact:
		return FOLLOW_PHONE
	return FOLLOW_WIDE


func _follow_zoom() -> float:
	var full_span: float = view_px.x / maxf(base_zoom, 0.001)
	var span: float = minf(_follow_span(), full_span)
	return maxf(base_zoom, view_px.x / maxf(span, 0.001))


func _zoom_target() -> float:
	if mode == "free":
		var basis := base_zoom
		if free_anchor == "follow":
			basis = _follow_zoom()
		return basis * user_zoom
	if mode == "follow":
		if bool(game.get("fast_mode")) or bool(game.get("skip_armed")):
			return base_zoom
		return _follow_zoom() * user_zoom
	return base_zoom * user_zoom


func _clamped(point: Vector2, z: float) -> Vector2:
	var safe_z := maxf(z, 0.001)
	var half_w: float = view_px.x * 0.5 / safe_z
	var half_h: float = band_px.size.y * 0.5 / safe_z
	var x: float = MID.x if half_w * 2.0 >= L else clampf(point.x, half_w, L - half_w)
	var y: float = MID.y if half_h * 2.0 >= W else clampf(point.y, half_h, W - half_h)
	return Vector2(x, y)


func _write_cam() -> void:
	var cam = game.get("cam") if game != null else null
	if cam == null:
		return
	var safe_z := maxf(zoom, 0.001)
	cam.zoom = Vector2(safe_z, safe_z)
	var contact: float = pitch_shift * base_zoom / safe_z
	cam.position = Vector2(_centre.x, _centre.y + contact)


func zoom_by(factor: float) -> void:
	user_zoom = clampf(user_zoom * factor, USER_ZOOM_MIN, USER_ZOOM_MAX)


func can_pan() -> bool:
	return _zoom_target() > base_zoom + 0.0001


func begin_free() -> void:
	if mode == "free":
		return
	free_anchor = mode if mode in ["full", "follow"] else MatchView.default_camera_mode()
	mode = "free"
	aim = target


func pan_by(delta_design: Vector2) -> void:
	if not can_pan():
		return
	var metres: Vector2 = delta_design * hud_scale / maxf(zoom, 0.001)
	aim = _clamped(aim - metres, zoom)
	target = aim
	_centre = aim
	_write_cam()


func toggle_or_recenter() -> void:
	if mode == "free":
		mode = free_anchor if free_anchor in ["full", "follow"] else MatchView.default_camera_mode()
		user_zoom = USER_ZOOM_MIN
		aim = MID if mode == "full" else _desired_focus()
	elif mode == "full":
		if user_zoom > USER_ZOOM_MIN + 0.0001 and not (touch or compact):
			user_zoom = USER_ZOOM_MIN
			aim = MID
		else:
			mode = "follow"
			user_zoom = USER_ZOOM_MIN
			aim = _desired_focus()
	else:
		mode = "full"
		user_zoom = USER_ZOOM_MIN
		aim = MID
	_refresh_aim()


func pill_label(phone: bool) -> String:
	if mode == "follow":
		return "FULL PITCH"
	if mode == "free":
		return "RECENTER"
	if phone:
		return "FOLLOW"
	return "RECENTER" if user_zoom > USER_ZOOM_MIN + 0.0001 else ""


func pill_hint(phone: bool) -> String:
	return "" if phone else "C"
