class_name UiChrome
extends RefCounted


const C_BG := UiTokens.C_BG
const C_PANEL := UiTokens.C_PANEL
const C_PANEL_LIGHT := UiTokens.C_PANEL_LIGHT
const C_BORDER := UiTokens.C_BORDER
const C_TEXT := UiTokens.C_TEXT
const C_DIM := UiTokens.C_DIM
const C_SOFT := UiTokens.C_SOFT
const C_GOLD := UiTokens.C_GOLD
const C_LIVE := UiTokens.C_LIVE
const C_DANGER := UiTokens.C_DANGER


const PRODUCT := UiTokens.PRODUCT
const PRODUCT_TAIL := UiTokens.PRODUCT_TAIL
const PRODUCT_FULL := UiTokens.PRODUCT_FULL

const FALLBACK_FONT_PATHS := {
	"bold": "res://fonts/BarlowCondensed-SemiBold.ttf",
	"med": "res://fonts/BarlowCondensed-Medium.ttf",
	"body": "res://fonts/Inter-Regular.ttf",
}

static var _fallback_fonts: Dictionary = {}


const RISE := UiTokens.RISE

const HINT_DROP := UiTokens.HINT_DROP


const TAP_H := UiTokens.TAP_H


static func tap_h(base: float, touch: bool) -> float:
	return maxf(base, TAP_H) if touch else base


static func _px(role: Variant) -> int:
	if role is StringName or role is String:
		return UiTypography.size(StringName(role))
	return UiTypography.legacy_size(int(role))


static func button(c: CanvasItem, cache: Dictionary, r: Rect2, label: String, font: Font,
		primary: bool, role: Variant = -1, hint: String = "", enabled: bool = true) -> void:
	var chosen: Variant = role
	if not (role is StringName or role is String) and (role == null or int(role) <= 0):
		chosen = &"lead" if primary else &"meta"
	var cx: float = r.get_center().x
	var middle: float = r.position.y + r.size.y * 0.5


	var mid: float = middle - RISE if hint != "" else middle + RISE
	var ink: Color = Color(0.06, 0.06, 0.05) if primary else C_TEXT
	if not enabled:
		HudPrimitives.panel(c, cache, r, C_PANEL, 7, C_BORDER, 1)
		HudPrimitives.text_c(c, cx, mid, label, chosen,
			Color(C_DIM.r, C_DIM.g, C_DIM.b, 0.55), font)
		return
	if primary:
		HudPrimitives.panel(c, cache, r, C_GOLD, 7, Color(0.96, 0.78, 0.30, 0.85), 1)
	else:
		HudPrimitives.panel(c, cache, r, C_PANEL_LIGHT, 7)
	HudPrimitives.text_c(c, cx, mid, label, chosen, ink, font)
	if hint != "":
		var hint_ink: Color = Color(0.06, 0.06, 0.05, 0.65) if primary else C_DIM
		HudPrimitives.text_c(c, cx, middle + HINT_DROP, hint, &"caption", hint_ink, font)


static func chip(c: CanvasItem, cache: Dictionary, r: Rect2, label: String, font: Font) -> void:
	HudPrimitives.panel(c, cache, r, C_PANEL_LIGHT, 5)
	HudPrimitives.text_c(c, r.get_center().x, r.position.y + r.size.y * 0.5 + RISE, label,
		&"body", C_TEXT, font)


static func fonts() -> Dictionary:
	var from_theme := UiTheme.fonts()
	if from_theme.get("bold") != null and from_theme.get("med") != null \
			and from_theme.get("body") != null:
		return from_theme
	if _fallback_fonts.is_empty():
		for key in FALLBACK_FONT_PATHS:
			_fallback_fonts[key] = load(FALLBACK_FONT_PATHS[key])
	return _fallback_fonts


static func theme() -> Theme:
	return UiTheme.theme()


static func style(cache: Dictionary, fill: Color, radius: int = 10, border: Color = C_BORDER,
		width: int = 1) -> StyleBoxFlat:
	var key := "%s|%d|%s|%d" % [fill.to_html(true), radius, border.to_html(true), width]
	if cache.has(key):
		return cache[key]
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.set_corner_radius_all(radius)
	sb.border_color = border
	sb.set_border_width_all(width)
	cache[key] = sb
	return sb


static func panel(c: CanvasItem, cache: Dictionary, r: Rect2, fill: Color, radius: int = 10,
		border: Color = C_BORDER, width: int = 1) -> void:
	if c is LeagueChromeView:
		(c as LeagueChromeView).panel(r, fill, radius, border, width)
		return
	HudPrimitives.panel(c, cache, r, fill, radius, border, width)


static func text_px(c: CanvasItem, pos: Vector2, s: String, px: int, color: Color = C_TEXT,
		font: Font = null, outline: int = 0,
		outline_col: Color = Color(0, 0, 0, 0.5)) -> void:
	if c is LeagueChromeView:
		(c as LeagueChromeView).text(pos, s, px, color, font)
		return
	HudPrimitives.text_px(c, pos, s, px, color, font, outline, outline_col)


static func text(c: CanvasItem, pos: Vector2, s: String, size: Variant, color: Color = C_TEXT,
		font: Font = null, outline: int = 0,
		outline_col: Color = Color(0, 0, 0, 0.5)) -> void:
	if c is LeagueChromeView:
		(c as LeagueChromeView).text(pos, s, _px(size), color, font)
		return
	HudPrimitives.text(c, pos, s, size, color, font, outline, outline_col)


static func text_width(font: Font, s: String, size: Variant) -> float:
	return font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, _px(size)).x


static func text_c(c: CanvasItem, center_x: float, y: float, s: String, size: Variant,
		color: Color = C_TEXT, font: Font = null) -> void:
	if c is LeagueChromeView:
		(c as LeagueChromeView).text_center(center_x, y, s, _px(size), color,
			font if font != null else UiTheme.medium())
		return
	HudPrimitives.text_c(c, center_x, y, s, size, color, font)


static func text_r(c: CanvasItem, right_x: float, y: float, s: String, size: Variant,
		color: Color = C_TEXT, font: Font = null) -> void:
	if c is LeagueChromeView:
		(c as LeagueChromeView).text_right(right_x, y, s, _px(size), color,
			font if font != null else UiTheme.medium())
		return
	HudPrimitives.text_r(c, right_x, y, s, size, color, font)


static func wordmark(c: CanvasItem, pos: Vector2, size: Variant, font: Font) -> float:
	return HudPrimitives.wordmark(c, pos, size, font)


static func make_scrim() -> GradientTexture2D:
	var grad := Gradient.new()
	grad.set_color(0, Color(0.008, 0.014, 0.018, 0.94))
	grad.set_color(1, Color(0.008, 0.014, 0.018, 0.10))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 256
	tex.height = 1
	tex.fill_from = Vector2(0.0, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	return tex


static func wordmark_width(size: Variant, font: Font) -> float:
	return float(HudPrimitives.wordmark_span(size, font)["total"])


static func wordmark_c(c: CanvasItem, center_x: float, y: float, size: Variant,
		font: Font) -> void:
	HudPrimitives.wordmark_c(c, center_x, y, size, font)


static func rule(c: CanvasItem, center_x: float, y: float, w: float = 64.0,
		col: Color = C_GOLD) -> void:
	HudPrimitives.rule(c, center_x, y, w, col)


static func sheet_header(c: CanvasItem, vp: Vector2, fonts: Dictionary, title: String,
		caption: String = "") -> void:
	HudPrimitives.sheet_header(c, vp, fonts, title, caption)
