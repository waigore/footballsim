class_name HudPrimitives
extends RefCounted


static func _px(role: Variant) -> int:
	if role is StringName or role is String:
		return UiTypography.size(StringName(role))
	return UiTypography.legacy_size(int(role))


static func _record(role: Variant, px: int, pos: Vector2, s: String, font: Font) -> void:
	if not UiTypography.audit_enabled():
		return
	var r := StringName(role) if (role is StringName or role is String) else UiTypography.role_at(px)
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var h := font.get_height(px)
	UiTypography.record(&"chrome", r, px, Rect2(pos.x, pos.y - font.get_ascent(px), w, h))


static func panel(c: CanvasItem, cache: Dictionary, r: Rect2, fill: Color, radius: int = 10,
		border: Color = UiChrome.C_BORDER, width: int = 1) -> void:
	c.draw_style_box(UiChrome.style(cache, fill, radius, border, width), r)


static func text_px(c: CanvasItem, pos: Vector2, s: String, px: int,
		color: Color = UiChrome.C_TEXT, font: Font = null, outline: int = 0,
		outline_col: Color = Color(0, 0, 0, 0.5)) -> void:
	var f: Font = font if font != null else UiChrome.fonts()["med"]
	if outline > 0:
		c.draw_string_outline(f, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, outline, outline_col)
	c.draw_string(f, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)


static func text(c: CanvasItem, pos: Vector2, s: String, size: Variant,
		color: Color = UiChrome.C_TEXT, font: Font = null, outline: int = 0,
		outline_col: Color = Color(0, 0, 0, 0.5)) -> void:
	var f: Font = font if font != null else UiChrome.fonts()["med"]
	var px := _px(size)
	text_px(c, pos, s, px, color, f, outline, outline_col)
	_record(size, px, pos, s, f)


static func text_c(c: CanvasItem, center_x: float, y: float, s: String, size: Variant,
		color: Color = UiChrome.C_TEXT, font: Font = null) -> void:
	var f: Font = font if font != null else UiChrome.fonts()["med"]
	var px := _px(size)
	var w: float = f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	text(c, Vector2(center_x - w * 0.5, y), s, size, color, f)


static func text_r(c: CanvasItem, right_x: float, y: float, s: String, size: Variant,
		color: Color = UiChrome.C_TEXT, font: Font = null) -> void:
	var f: Font = font if font != null else UiChrome.fonts()["med"]
	var px := _px(size)
	var w: float = f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	text(c, Vector2(right_x - w, y), s, size, color, f)


static func rule(c: CanvasItem, center_x: float, y: float, w: float = 64.0,
		col: Color = UiChrome.C_GOLD) -> void:
	c.draw_rect(Rect2(center_x - w * 0.5, y, w, 3.0), col)


const WORDMARK_GAP := 0.22


static func wordmark_span(size: Variant, font: Font) -> Dictionary:
	return span_at(_px(size), font)


static func span_at(px: int, font: Font) -> Dictionary:
	var head: float = font.get_string_size(UiChrome.PRODUCT, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var gap: float = float(px) * WORDMARK_GAP
	var tail: float = font.get_string_size(UiChrome.PRODUCT_TAIL, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	return {"px": px, "head": head, "gap": gap, "tail": tail, "total": head + gap + tail}


static func wordmark(c: CanvasItem, pos: Vector2, size: Variant, font: Font) -> float:
	var span := wordmark_span(size, font)
	var tail_x: float = pos.x + float(span["head"]) + float(span["gap"])
	text(c, pos, UiChrome.PRODUCT, size, UiChrome.C_TEXT, font)
	text(c, Vector2(tail_x, pos.y), UiChrome.PRODUCT_TAIL, size, UiChrome.C_GOLD, font)
	return float(span["total"])


static func wordmark_c(c: CanvasItem, center_x: float, y: float, size: Variant,
		font: Font) -> void:
	var w := float(wordmark_span(size, font)["total"])
	wordmark(c, Vector2(center_x - w * 0.5, y), size, font)


static func sheet_header(c: CanvasItem, vp: Vector2, fonts: Dictionary, title: String,
		caption: String = "") -> void:
	var bold: Font = fonts["bold"]
	if caption != "":
		text_r(c, vp.x - 24.0, 40.0, caption, &"label", UiChrome.C_DIM, bold)
	if vp.y < 620.0:
		rule(c, vp.x * 0.5, vp.y * 0.135, 48.0)
		text_c(c, vp.x * 0.5, vp.y * 0.195, title, &"headline", UiChrome.C_TEXT, bold)
	else:
		rule(c, vp.x * 0.5, vp.y * 0.185, 54.0)
		text_c(c, vp.x * 0.5, vp.y * 0.235, title, &"hero", UiChrome.C_TEXT, bold)
