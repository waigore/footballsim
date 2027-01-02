class_name HudChrome
extends RefCounted


const BORDER := UiChrome.C_BORDER

var buttons: Array = []
var _panel_cache := {}

func _style(fill: Color, radius: int, border: Color, width: int) -> StyleBoxFlat:
	var key := "%s|%d|%s|%d" % [fill.to_html(), radius, border.to_html(), width]
	if _panel_cache.has(key):
		return _panel_cache[key]
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.set_corner_radius_all(radius)
	sb.border_color = border
	sb.set_border_width_all(width)
	_panel_cache[key] = sb
	return sb

func panel(c: CanvasItem, fill: Color, r: Rect2, radius: int = 10, border: Color = BORDER) -> void:
	c.draw_style_box(_style(fill, radius, border, 1), r)

func _px(role: Variant) -> int:
	if role is StringName or role is String:
		return UiTypography.hud_size(StringName(role))
	return int(role)

var quiet := false

func _record(role: Variant, px: int, pos: Vector2, s: String, font: Font) -> void:
	if quiet or not UiTypography.audit_enabled():
		return
	var r := StringName(role) if (role is StringName or role is String) else UiTypography.role_at(px, true)
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var h := font.get_height(px)
	UiTypography.record(&"hud", r, px, Rect2(pos.x, pos.y - font.get_ascent(px), w, h))

func text_px(c: CanvasItem, pos: Vector2, s: String, px: int, color: Color, font: Font,
		outline: int = 0, outline_col: Color = Color(0, 0, 0, 0.5)) -> void:
	if outline > 0:
		c.draw_string_outline(font, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, outline, outline_col)
	c.draw_string(font, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)

func text(c: CanvasItem, pos: Vector2, s: String, size: Variant, color: Color, font: Font, outline: int = 0, outline_col: Color = Color(0, 0, 0, 0.5)) -> void:
	var px := _px(size)
	text_px(c, pos, s, px, color, font, outline, outline_col)
	_record(size, px, pos, s, font)

func text_c(c: CanvasItem, center_x: float, y: float, s: String, size: Variant, color: Color, font: Font) -> void:
	var px := _px(size)
	var w: float = font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	text(c, Vector2(center_x - w * 0.5, y), s, size, color, font)

func text_r(c: CanvasItem, right_x: float, y: float, s: String, size: Variant, color: Color, font: Font) -> void:
	var px := _px(size)
	var w: float = font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	text(c, Vector2(right_x - w, y), s, size, color, font)

func wordmark(c: CanvasItem, pos: Vector2, size: Variant, font: Font) -> float:
	var span: Dictionary = HudPrimitives.span_at(_px(size), font)
	var tail_x: float = pos.x + float(span["head"]) + float(span["gap"])
	text(c, pos, UiChrome.PRODUCT, size, UiChrome.C_TEXT, font)
	text(c, Vector2(tail_x, pos.y), UiChrome.PRODUCT_TAIL, size, UiChrome.C_GOLD, font)
	return float(span["total"])

func add_button(id: String, r: Rect2, label: String, hint: String) -> void:
	buttons.append({"id": id, "rect": r, "label": label, "hint": hint})

func button_at(p: Vector2) -> String:
	for b in buttons:
		if (b["rect"] as Rect2).has_point(p):
			return b["id"]
	return ""
