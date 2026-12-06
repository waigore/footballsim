class_name DisplayCaps
extends RefCounted


static func can_read_frame() -> bool:
	return DisplayServer.get_name() != "headless"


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
