class_name UiChrome
extends RefCounted


const C_BG := Color(0.012, 0.02, 0.026)
const C_PANEL := Color(0.035, 0.055, 0.07, 0.96)
const C_PANEL_LIGHT := Color(0.075, 0.105, 0.125, 0.96)
const C_BORDER := Color(1.0, 1.0, 1.0, 0.085)
const C_TEXT := Color(0.92, 0.95, 0.96)
const C_DIM := Color(0.55, 0.64, 0.69)
const C_SOFT := Color(0.66, 0.73, 0.77)
const C_GOLD := Color(0.96, 0.78, 0.3)
const C_LIVE := Color(0.62, 0.88, 0.66)
const C_DANGER := Color(0.78, 0.26, 0.22)


const PRODUCT := "FOOTBALL"
const PRODUCT_TAIL := "SIM"
const PRODUCT_FULL := "Football Sim"


const RISE := 5.0

const HINT_DROP := 14.0


const TAP_H := 44.0


static func tap_h(base: float, touch: bool) -> float:
	return maxf(base, TAP_H) if touch else base


static func button(c: CanvasItem, cache: Dictionary, r: Rect2, label: String, font: Font,
		primary: bool, size: int = -1, hint: String = "", enabled: bool = true) -> void:
	var px: int = size if size > 0 else (15 if primary else 12)
	var cx: float = r.get_center().x
	var middle: float = r.position.y + r.size.y * 0.5


	var mid: float = middle - RISE if hint != "" else middle + RISE
	var ink: Color = Color(0.06, 0.06, 0.05) if primary else C_TEXT
	if not enabled:
		HudPrimitives.panel(c, cache, r, C_PANEL, 7, C_BORDER, 1)
		HudPrimitives.text_c(c, cx, mid, label, px, Color(C_DIM.r, C_DIM.g, C_DIM.b, 0.55), font)
		return
	if primary:
		HudPrimitives.panel(c, cache, r, C_GOLD, 7, Color(0.96, 0.78, 0.30, 0.85), 1)
	else:
		HudPrimitives.panel(c, cache, r, C_PANEL_LIGHT, 7)
	HudPrimitives.text_c(c, cx, mid, label, px, ink, font)
	if hint != "":
		var hint_ink: Color = Color(0.06, 0.06, 0.05, 0.65) if primary else C_DIM
		HudPrimitives.text_c(c, cx, middle + HINT_DROP, hint, 10, hint_ink, font)


static func chip(c: CanvasItem, cache: Dictionary, r: Rect2, label: String, font: Font) -> void:
	HudPrimitives.panel(c, cache, r, C_PANEL_LIGHT, 5)
	HudPrimitives.text_c(c, r.get_center().x, r.position.y + r.size.y * 0.5 + RISE, label, 13,
		C_TEXT, font)


static func fonts() -> Dictionary:
	var from_theme := UiTheme.fonts()
	if from_theme.get("bold") != null and from_theme.get("med") != null \
			and from_theme.get("body") != null:
		return from_theme
	return {
		"bold": load("res://fonts/BarlowCondensed-SemiBold.ttf"),
		"med": load("res://fonts/BarlowCondensed-Medium.ttf"),
		"body": load("res://fonts/Inter-Regular.ttf"),
	}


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


static func text(c: CanvasItem, pos: Vector2, s: String, size: int, color: Color = C_TEXT,
		font: Font = null, outline: int = 0,
		outline_col: Color = Color(0, 0, 0, 0.5)) -> void:
	if c is LeagueChromeView:
		(c as LeagueChromeView).text(pos, s, size, color, font)
		return
	HudPrimitives.text(c, pos, s, size, color, font, outline, outline_col)


static func text_width(font: Font, s: String, size: int) -> float:
	return font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, ChromeDensity.read_size(size)).x


static func text_c(c: CanvasItem, center_x: float, y: float, s: String, size: int,
		color: Color = C_TEXT, font: Font = null) -> void:
	if c is LeagueChromeView:
		(c as LeagueChromeView).text_center(center_x, y, s, size, color,
			font if font != null else UiTheme.medium())
		return
	HudPrimitives.text_c(c, center_x, y, s, size, color, font)


static func text_r(c: CanvasItem, right_x: float, y: float, s: String, size: int,
		color: Color = C_TEXT, font: Font = null) -> void:
	if c is LeagueChromeView:
		(c as LeagueChromeView).text_right(right_x, y, s, size, color,
			font if font != null else UiTheme.medium())
		return
	HudPrimitives.text_r(c, right_x, y, s, size, color, font)


static func wordmark(c: CanvasItem, pos: Vector2, size: int, font: Font) -> float:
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


static func wordmark_width(size: int, font: Font) -> float:
	var hw: float = font.get_string_size(PRODUCT, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var gap: float = size * 0.22
	return hw + gap + font.get_string_size(PRODUCT_TAIL, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


static func wordmark_c(c: CanvasItem, center_x: float, y: float, size: int, font: Font) -> void:
	HudPrimitives.wordmark_c(c, center_x, y, size, font)


static func rule(c: CanvasItem, center_x: float, y: float, w: float = 64.0,
		col: Color = C_GOLD) -> void:
	HudPrimitives.rule(c, center_x, y, w, col)


static func sheet_header(c: CanvasItem, vp: Vector2, fonts: Dictionary, title: String,
		caption: String = "") -> void:
	HudPrimitives.sheet_header(c, vp, fonts, title, caption)
