class_name DisplayCaps
extends RefCounted


static var _simulated_margins := Vector4(-1.0, -1.0, -1.0, -1.0)


static func simulate_safe_margins(margins: Vector4) -> void:
	_simulated_margins = margins


static func clear_simulated_safe_margins() -> void:
	_simulated_margins = Vector4(-1.0, -1.0, -1.0, -1.0)


static func can_read_frame() -> bool:
	return DisplayServer.get_name() != "headless"


static func is_headless() -> bool:
	return DisplayServer.get_name() == "headless"


static func window_metrics_ready() -> bool:
	var bogus: int = int(is_headless()) * int(window_size() == Vector2(64.0, 64.0))
	return bogus == 0


static func is_mobile() -> bool:
	return OS.has_feature("mobile")


static func touchscreen() -> bool:
	return DisplayServer.is_touchscreen_available()


static func touch() -> bool:
	return is_mobile() or touchscreen()


static func primary_shortcut(key: String) -> String:
	if OS.get_name() == "macOS":
		return "⌘" + key
	return "CTRL " + key


static func window_size() -> Vector2:
	return Vector2(DisplayServer.window_get_size())


static func screen_size() -> Vector2i:
	return DisplayServer.screen_get_size()


static func screen_scale() -> float:
	return DisplayServer.screen_get_scale()


static func screen_dpi() -> float:
	return DisplayServer.screen_get_dpi()


static func safe_margins(screen: Vector2, area: Rect2, vp: Vector2) -> Vector4:
	if screen.x <= 0.0 or screen.y <= 0.0 or vp.x <= 0.0 or vp.y <= 0.0 \
			or area.size.x <= 0.0 or area.size.y <= 0.0:
		return Vector4.ZERO
	var sx := vp.x / screen.x
	var sy := vp.y / screen.y
	var left := clampf(area.position.x, 0.0, screen.x) * sx
	var top := clampf(area.position.y, 0.0, screen.y) * sy
	var right := clampf(screen.x - area.end.x, 0.0, screen.x) * sx
	var bottom := clampf(screen.y - area.end.y, 0.0, screen.y) * sy
	return Vector4(left, top, right, bottom)


static func insets_rect(margins: Vector4, vp: Vector2) -> Rect2:
	return Rect2(Vector2(margins.x, margins.y),
		Vector2(maxf(vp.x - margins.x - margins.z, 0.0), maxf(vp.y - margins.y - margins.w, 0.0)))


static func safe_area_margins(vp: Vector2) -> Vector4:
	if _simulated_margins.x >= 0.0:
		return _simulated_margins
	if not is_mobile():
		return Vector4.ZERO
	return safe_margins(Vector2(DisplayServer.screen_get_size()),
		Rect2(DisplayServer.get_display_safe_area()), vp)


static func safe_bottom(vp: Vector2) -> float:
	return safe_area_margins(vp).w


static func safe_rect(vp: Vector2) -> Rect2:
	return insets_rect(safe_area_margins(vp), vp)
