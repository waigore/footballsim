class_name DevExamplesLayout
extends RefCounted


const ACCENT_H := 3.0
const EDGE_X := 24.0
const COMPACT_EDGE_X := 12.0
const EDGE_Y := 24.0
const COMPACT_EDGE_Y := 16.0
const PAD := 16.0
const COMPACT_PAD := 12.0
const GAP := 12.0
const INTRO_LINE_H := 14.0
const LEGEND_ROW_H := 16.0
const CARD_LINE_H := 14.0
const CARD_HEAD_GAP := 2.0
const CARD_PLOT_GAP := 20.0
const CARD_PLOT_MIN := 58.0
const CARD_AXIS_PAD := 8.0
const SWATCH_W := 18.0
const SWATCH_GAP := 6.0
const LEGEND_GAP := 14.0
const LEGEND_WRAP_W := 420.0
const MAX_W := 840.0
const GRID_MIN_W := 560.0
const COMPACT_W := 720.0
const CLOSE_DESK := 34.0
const CARD_H := 116.0
const INTRO_TEXT := "HOW FOUR TYPICAL PLAYERS DEVELOP UNDER THE SAME MODEL"
const LEGEND_ITEMS := [
	{"label": "HISTORY", "kind": "line", "ink": "text"},
	{"label": "PROJECTION", "kind": "dash", "ink": "text"},
	{"label": "NOW", "kind": "dot", "ink": "gold"},
	{"label": "PEAK", "kind": "tick", "ink": "dim"},
]


static func _line_box(role: StringName, floor_h: float) -> float:
	var font := UiTypography.font(role)
	var label_h := float(UiTypography.size(role)) * 1.4
	var pitch := ChromeRhythm.pitch(floor_h, font, role, 0.0)
	return maxf(floor_h, maxf(label_h, pitch))


static func legend_row_h() -> float:
	return _line_box(&"caption", LEGEND_ROW_H)


static func intro_line_h() -> float:
	return _line_box(&"caption", INTRO_LINE_H)


static func intro_height(width: float) -> float:
	var role := &"caption"
	var font := UiTypography.font(role)
	var line_h := intro_line_h()
	var lines := maxi(WikiWrap.lines(font, INTRO_TEXT, role, width), 1)
	var measured := 0.0
	if font != null:
		measured = ceilf(font.get_multiline_string_size(INTRO_TEXT,
			HORIZONTAL_ALIGNMENT_LEFT, maxf(width, 1.0), UiTypography.size(role)).y)
	return maxf(measured, float(lines) * line_h)


static func card_height() -> float:
	var line := _line_box(&"caption", CARD_LINE_H)
	return maxf(CARD_H, (line + CARD_HEAD_GAP) + CARD_PLOT_GAP + CARD_PLOT_MIN \
		+ (line + CARD_AXIS_PAD))


static func curve_rows(accent: String) -> Array:
	var out: Array = []
	for raw in DevelopmentArchetypes.curves():
		var item: Dictionary = (raw as Dictionary).duplicate(true)
		item["k"] = "curve"
		item["mini"] = true
		item["title"] = str(item.get("title", ""))
		item["accent"] = accent
		item["label"] = ""
		out.append(item)
	return out


static func legend_plan(inner_w: float) -> Dictionary:
	var font: Font = UiTheme.bold()
	var rows: Array = []
	var current: Array = []
	var x := 0.0
	var limit := 2 if inner_w < LEGEND_WRAP_W else 4
	for raw in LEGEND_ITEMS:
		var item: Dictionary = raw
		var label := str(item["label"])
		var label_w: float = WikiText.width(font, label, UiTypography.size(&"caption"))
		var w: float = SWATCH_W + SWATCH_GAP + label_w
		if not current.is_empty() and (x + w > inner_w or current.size() >= limit):
			rows.append(current)
			current = []
			x = 0.0
		current.append({"label": label, "kind": str(item["kind"]),
			"ink": str(item["ink"]), "x": x, "w": w, "label_w": label_w})
		x += w + LEGEND_GAP
	if not current.is_empty():
		rows.append(current)
	return {"rows": rows, "height": float(maxi(rows.size(), 1)) * legend_row_h()}


static func build_layout(vp: Vector2, is_touch: bool) -> Dictionary:
	var compact: bool = vp.x < COMPACT_W or HudLayout.is_compact(vp)
	var edge_x: float = COMPACT_EDGE_X if compact else EDGE_X
	var edge_y: float = COMPACT_EDGE_Y if compact else EDGE_Y
	var panel_w: float = maxf(vp.x - edge_x * 2.0, 1.0)
	if not compact:
		panel_w = minf(MAX_W, panel_w)
	var max_h: float = maxf(vp.y - edge_y * 2.0, 1.0)
	var pad: float = COMPACT_PAD if compact else PAD
	var inner_w: float = maxf(panel_w - pad * 2.0, 1.0)
	var close_h: float = UiChrome.tap_h(
		ChromeRhythm.pitch(CLOSE_DESK, UiTypography.font(&"lead"), &"lead", 4.0), is_touch)
	var intro_h := intro_height(inner_w)
	var legend := legend_plan(inner_w)
	var legend_h := float(legend["height"])
	var top_h: float = ACCENT_H + pad + close_h + 8.0 + intro_h + 8.0 + legend_h + 10.0
	var cols := 1
	if not compact and inner_w >= GRID_MIN_W:
		cols = 2
	var grid_rows: int = int(ceil(4.0 / float(cols)))
	var card_h := card_height()
	var card_w: float = maxf((inner_w - GAP * float(cols - 1)) / float(cols), 1.0)
	var content_h: float = float(grid_rows) * card_h + float(grid_rows - 1) * GAP
	var panel_h: float = minf(top_h + content_h + pad, max_h)
	var panel_x: float = (vp.x - panel_w) * 0.5
	var panel_y: float = (vp.y - panel_h) * 0.5
	var panel := Rect2(panel_x, panel_y, panel_w, panel_h)
	var inner_x: float = panel_x + pad
	var top: float = panel_y + ACCENT_H + pad
	var close := Rect2(panel_x + panel_w - pad - close_h, top, close_h, close_h)
	var title := Rect2(inner_x, top, maxf(inner_w - close_h - 8.0, 0.0), close_h)
	var intro := Rect2(inner_x, top + close_h + 8.0, inner_w, intro_h)
	var legend_rect := Rect2(inner_x, intro.end.y + 8.0, inner_w, legend_h)
	var body_h: float = maxf(panel_h - top_h - pad, 0.0)
	var body := Rect2(inner_x, legend_rect.end.y + 10.0, inner_w, body_h)
	var extent: float = ChromeRhythm.scroll_extent(content_h, body_h)
	var cards: Array = []
	for i in range(4):
		var col: int = i % cols
		var row: int = int(i / cols)
		cards.append(Rect2(float(col) * (card_w + GAP), float(row) * (card_h + GAP),
			card_w, card_h))
	return {
		"vp": vp, "compact": compact, "panel": panel, "pad": pad,
		"close": close, "title": title, "intro": intro, "legend": legend_rect,
		"legend_plan": legend, "body": body, "cols": cols, "card_w": card_w,
		"card_h": card_h, "cards": cards, "content_h": extent,
		"max_scroll": maxf(extent - body_h, 0.0),
	}
