class_name WikiRowInk
extends RefCounted


const CHIP := Color(0.35, 0.45, 0.5)


static func accent(row: Dictionary, fallback: Color) -> Color:
	var raw := str(row.get("accent", ""))
	return Color(raw) if raw != "" else fallback


static func fill() -> Color:
	return UiTheme.color(&"uecl")


static func chip(dim: Variant) -> Color:
	var base := UiTheme.color(&"panel_light")
	if dim is bool:
		return Color(base.r, base.g, base.b, 1.0 if dim else 0.95)
	return Color(base.r, base.g, base.b, float(dim))
