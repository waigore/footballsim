class_name DevExamplesSheet
extends Control


const TITLE_TEXT := "EXAMPLE CURVES"

var _open := false
var _screen = null
var _vp := Vector2.ZERO
var _touch := false
var _scroll := 0.0
var _palette: Dictionary = {}
var _accent: Color = Color(1.0, 1.0, 1.0)
var _geom: Dictionary = {}
var _rows: Array = []
var _cards: Array = []
var _scrim: ColorRect = null
var _panel: Panel = null
var _accent_bar: ColorRect = null
var _title: Label = null
var _close: Panel = null
var _close_label: Label = null
var _intro: Label = null
var _legend: Control = null
var _body: Control = null
var _track: ColorRect = null
var _thumb: ColorRect = null


func _init() -> void:
	name = "DevExamples"
	theme = UiTheme.theme()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	visible = false
	_scrim = ColorRect.new()
	_scrim.name = "Scrim"
	_scrim.color = UiTheme.color(&"scrim")
	_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_scrim)
	_panel = Panel.new()
	_panel.name = "Panel"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := UiTheme.box(&"Panel", &"sheet")
	if box != null:
		_panel.add_theme_stylebox_override("panel", box)
	else:
		WikiText.style_panel(_panel, UiTokens.C_PANEL, 8, Color(1.0, 1.0, 1.0, 0.18), 1)
	add_child(_panel)
	_accent_bar = ColorRect.new()
	_accent_bar.name = "Accent"
	_accent_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_accent_bar)
	_title = WikiText.label(self, "Title", &"lead", true, UiTheme.color(&"text"))
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_close = Panel.new()
	_close.name = "Close"
	_close.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_close)
	_close_label = WikiText.label(self, "CloseLabel", &"lead", true, UiTheme.color(&"text"))
	_close_label.text = "✕"
	_close_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_close_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_intro = WikiText.label(self, "Intro", &"caption", false,
		UiTheme.color(&"dim"))
	_intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_intro.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	_intro.clip_text = false
	_intro.text = DevExamplesLayout.INTRO_TEXT
	_legend = Control.new()
	_legend.name = "Legend"
	_legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_legend)
	_body = Control.new()
	_body.name = "Body"
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.clip_contents = true
	add_child(_body)
	for i in range(4):
		var card := WikiRow.new()
		card.name = "Card%d" % i
		card.visible = false
		_body.add_child(card)
		_cards.append(card)
	_track = ColorRect.new()
	_track.name = "Track"
	_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_track.color = Color(1.0, 1.0, 1.0, 0.08)
	_track.visible = false
	add_child(_track)
	_thumb = ColorRect.new()
	_thumb.name = "Thumb"
	_thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_thumb.color = Color(1.0, 1.0, 1.0, 0.34)
	_thumb.visible = false
	add_child(_thumb)


static func curve_rows(accent: String) -> Array:
	return DevExamplesLayout.curve_rows(accent)


static func legend_plan(inner_w: float) -> Dictionary:
	return DevExamplesLayout.legend_plan(inner_w)


static func build_layout(vp: Vector2, is_touch: bool) -> Dictionary:
	return DevExamplesLayout.build_layout(vp, is_touch)


func is_open() -> bool:
	return _open


func open(screen: Object) -> bool:
	if screen == null:
		return false
	_screen = screen
	WikiPickerChrome.dismiss_overlays(screen, true, true)
	if screen.get("radar_picker") != null and screen.radar_picker.is_open():
		screen.radar_picker.close()
	var page: Dictionary = screen.page_data
	_palette = page.get("palette", WikiClubPalette.neutral()) \
		if page.has("palette") else WikiClubPalette.neutral()
	_accent = UiTheme.color(&"gold")
	if bool(_palette.get("themed", false)):
		_accent = _palette.get("active", _accent)
	_rows = curve_rows(_accent.to_html(false))
	_scroll = 0.0
	_open = true
	visible = true
	_sync_geometry(screen.design_vp(), bool(screen.touch))
	return true


func close() -> void:
	_open = false
	visible = false
	_screen = null


func sync() -> void:
	if not _open or _screen == null:
		return
	var vp: Vector2 = _screen.design_vp()
	var is_touch := bool(_screen.touch)
	if vp.is_equal_approx(_vp) and is_touch == _touch:
		return
	_sync_geometry(vp, is_touch)


func button_at(p: Vector2) -> String:
	if not _open or _geom.is_empty():
		return ""
	if (_geom["close"] as Rect2).has_point(p):
		return "dev_examples:close"
	if not (_geom["panel"] as Rect2).has_point(p):
		return "dev_examples:outside"
	return ""


func scroll_by(delta: float) -> void:
	if not _open or _geom.is_empty():
		return
	var top := float(_geom.get("max_scroll", 0.0))
	var next_scroll := clampf(_scroll + delta, 0.0, top)
	if is_equal_approx(next_scroll, _scroll):
		return
	_scroll = next_scroll
	_place_cards()


func key(code: int) -> void:
	if not _open:
		return
	match code:
		KEY_ESCAPE, KEY_BACKSPACE:
			close()
		KEY_UP, KEY_W:
			scroll_by(-60.0)
		KEY_DOWN, KEY_S:
			scroll_by(60.0)
		KEY_PAGEUP:
			scroll_by(-_page_step())
		KEY_PAGEDOWN:
			scroll_by(_page_step())
		KEY_HOME:
			scroll_by(-INF)
		KEY_END:
			scroll_by(INF)


func panel_rect() -> Rect2:
	return _geom.get("panel", Rect2()) as Rect2


func close_rect() -> Rect2:
	return _geom.get("close", Rect2()) as Rect2


func body_rect() -> Rect2:
	return _geom.get("body", Rect2()) as Rect2


func card_rects() -> Array:
	var out: Array = []
	for card in _cards:
		var node: Control = card
		out.append(Rect2((_geom["body"] as Rect2).position + node.position, node.size))
	return out


func scroll_position() -> float:
	return _scroll


func _page_step() -> float:
	var h: float = body_rect().size.y
	return maxf(h * 0.9, 40.0)


func _sync_geometry(vp: Vector2, is_touch: bool) -> void:
	_vp = vp
	_touch = is_touch
	_geom = build_layout(vp, is_touch)
	_scroll = clampf(_scroll, 0.0, float(_geom["max_scroll"]))
	_apply()
	_paint_cards()


func _paint_cards() -> void:
	for i in range(_cards.size()):
		var card: WikiRow = _cards[i]
		if i >= _rows.size():
			card.visible = false
			continue
		card.visible = true
		card.show_row(_rows[i], false, _palette)


func _apply() -> void:
	var vp: Vector2 = _geom["vp"]
	var panel: Rect2 = _geom["panel"]
	var pad: float = float(_geom["pad"])
	_scrim.position = Vector2.ZERO
	_scrim.size = vp
	_panel.position = panel.position
	_panel.size = panel.size
	_accent_bar.color = _accent
	_accent_bar.position = panel.position
	_accent_bar.size = Vector2(panel.size.x, DevExamplesLayout.ACCENT_H)
	var title_rect: Rect2 = _geom["title"]
	_title.text = WikiChrome.fit(UiTheme.bold(), TITLE_TEXT, &"lead", title_rect.size.x)
	_title.position = title_rect.position
	_title.size = title_rect.size
	var close_rect: Rect2 = _geom["close"]
	_close.position = close_rect.position
	_close.size = close_rect.size
	WikiText.style_panel(_close, Color(1.0, 1.0, 1.0, 0.05), 4,
		Color(1.0, 1.0, 1.0, 0.30), 1)
	_close_label.position = close_rect.position
	_close_label.size = close_rect.size
	var intro_rect: Rect2 = _geom["intro"]
	_intro.position = intro_rect.position
	_intro.size = intro_rect.size
	var legend_rect: Rect2 = _geom["legend"]
	_legend.position = legend_rect.position
	_legend.size = legend_rect.size
	_build_legend(_geom["legend_plan"])
	var body: Rect2 = _geom["body"]
	_body.position = body.position
	_body.size = body.size
	var overflow := float(_geom["max_scroll"]) > 0.5
	_track.visible = overflow
	_thumb.visible = overflow
	if overflow:
		var track_x: float = panel.end.x - pad + 4.0
		_track.position = Vector2(track_x, body.position.y)
		_track.size = Vector2(2.0, body.size.y)
	_place_cards()


func _place_cards() -> void:
	var cards: Array = _geom.get("cards", [])
	for i in range(_cards.size()):
		var card: Control = _cards[i]
		if i >= cards.size():
			continue
		var rect: Rect2 = cards[i]
		card.position = Vector2(rect.position.x, rect.position.y - _scroll)
		card.size = rect.size
	if not _thumb.visible:
		return
	var body: Rect2 = _geom["body"]
	var content_h: float = float(_geom["content_h"])
	var top := float(_geom["max_scroll"])
	if top <= 0.0 or content_h <= 0.0:
		return
	var thumb_h: float = maxf(24.0, body.size.y * body.size.y / content_h)
	thumb_h = minf(thumb_h, body.size.y)
	var offset: float = clampf(_scroll / top, 0.0, 1.0) * (body.size.y - thumb_h)
	_thumb.position = Vector2(_track.position.x, body.position.y + offset)
	_thumb.size = Vector2(2.0, thumb_h)


func _build_legend(plan: Dictionary) -> void:
	WikiText.clear(_legend)
	var gold := UiTheme.color(&"gold")
	var legend_px: int = UiTypography.size(&"caption")
	var row_h: float = DevExamplesLayout.legend_row_h()
	var label_h: float = float(legend_px) * 1.4
	var baseline: float = maxf((row_h - label_h) * 0.5, 0.0) \
		+ ChromeRhythm.ascent(UiTheme.bold(), &"caption")
	var rows: Array = plan["rows"]
	for row_index in range(rows.size()):
		var row_y: float = float(row_index) * row_h
		var items: Array = rows[row_index]
		for raw in items:
			var item: Dictionary = raw
			var x := float(item["x"])
			var key := str(item["label"])
			_swatch(item, x, row_y, gold)
			var ink: Color = gold if str(item["ink"]) == "gold" \
				else UiTheme.color(&"dim") if str(item["ink"]) == "dim" \
				else UiTheme.color(&"text")
			WikiRowPaint.text(_legend, "LegendLabel_%s" % key,
				legend_px, true, ink, key,
				Vector2(x + DevExamplesLayout.SWATCH_W + DevExamplesLayout.SWATCH_GAP,
					row_y + baseline),
				float(item["label_w"]) + 2.0)


func _swatch(item: Dictionary, x: float, row_y: float, gold: Color) -> void:
	var key := str(item["label"])
	var swatch_w: float = DevExamplesLayout.SWATCH_W
	match str(item["kind"]):
		"line":
			WikiText.block(_legend, "Swatch_%s" % key, _accent,
				Vector2(x, row_y + 7.0), Vector2(swatch_w, 2.0))
		"dash":
			for i in range(3):
				WikiText.block(_legend, "Swatch_%s_%d" % [key, i],
					Color(_accent, 0.72), Vector2(x + float(i) * 6.0, row_y + 7.0),
					Vector2(4.0, 2.0))
		"dot":
			WikiText.dot(_legend, "Swatch_%s" % key, gold,
				Vector2(x + swatch_w * 0.5, row_y + 8.0), 4.0)
		"tick":
			WikiText.block(_legend, "Swatch_%s" % key, UiTheme.color(&"dim"),
				Vector2(x + swatch_w * 0.5 - 1.0, row_y + 2.0), Vector2(2.0, 11.0))
