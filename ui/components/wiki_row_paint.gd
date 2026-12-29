class_name WikiRowPaint
extends RefCounted


static func accent(row: Dictionary, fallback: Color) -> Color:
	var raw := str(row.get("accent", ""))
	return Color(raw) if raw != "" else fallback


static func muted() -> Color:
	return Color(0.62, 0.72, 0.78)


static func base_bg(palette: Dictionary) -> Color:
	if bool(palette.get("themed", false)):
		return palette.get("wash", UiChrome.C_BG)
	return UiChrome.C_BG


static func fill() -> Color:
	return UiTheme.color(&"uecl")


static func chip_accent() -> Color:
	return UiTheme.color(&"chip_accent")


static func chip(dim: Variant) -> Color:
	var base := UiTheme.color(&"panel_light")
	if dim is bool:
		return Color(base.r, base.g, base.b, 1.0 if dim else 0.95)
	return Color(base.r, base.g, base.b, float(dim))


static func text(parent: Node, node_name: String, px: int, bold: bool, ink: Color,
		s: String, baseline: Vector2, room: float) -> void:
	WikiText.fill(WikiText.label(parent, node_name, px, bold, ink), s, baseline, room)


static func text_right(parent: Node, node_name: String, px: int, bold: bool, ink: Color,
		s: String, right_x: float, baseline_y: float) -> void:
	WikiText.right(WikiText.label(parent, node_name, px, bold, ink), s, right_x, baseline_y)
