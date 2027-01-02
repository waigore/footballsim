class_name SettingsPrefsLayout
extends RefCounted

const ROW_H := 44.0
const COMPACT_H := 620.0
const COMPACT_HEAD_H := 28.0
const FULL_HEAD_H := 76.0
const GROUP_X := 132.0
const MIN_BUTTON_W := 60.0
const EDGE := 24.0

var view = null


func _init(host: Control) -> void:
	view = host


static func currency_inline(inner: float) -> bool:
	return inner - GROUP_X >= MIN_BUTTON_W * 4.0 + SegmentButton.GAP * 3.0


static func currency_row_h(inner: float) -> float:
	if currency_inline(inner):
		return ROW_H
	return 22.0 + 4.0 + ROW_H


static func body_height(viewport_h: float, wide: float) -> float:
	var compact := viewport_h < COMPACT_H
	var inner: float = wide - 2.0 * EDGE
	if compact:
		return 6.0 + COMPACT_HEAD_H + 4.0 + ROW_H + 4.0 + 1.0 + 4.0 + ROW_H \
			+ 4.0 + 1.0 + 4.0 + ROW_H + 4.0 + 1.0 + 4.0 + currency_row_h(inner) + 6.0
	var total := 14.0
	total += FULL_HEAD_H + 8.0
	total += ROW_H + 4.0
	total += 18.0 + 18.0
	total += 8.0 + 1.0 + 8.0
	total += ROW_H + 8.0 + 8.0
	total += 1.0 + 8.0
	total += ROW_H + 8.0
	total += 1.0 + 8.0
	total += currency_row_h(inner) + 8.0
	total += 14.0
	return total


func lay_body(viewport_h: float, wide: float) -> void:
	var compact := viewport_h < COMPACT_H
	var inner: float = wide - 2.0 * EDGE
	if compact:
		_lay_compact(inner)
	else:
		_lay_full(inner)


func _lay_compact(inner: float) -> void:
	var left := 24.0
	var y := 6.0
	view._ascale_row.visible = false
	_place_head(left, y, inner, COMPACT_HEAD_H, 18.0)
	y += COMPACT_HEAD_H + 4.0
	_place_music(left, y, inner)
	y += ROW_H + 4.0
	_place_divider(view._top_divider, left, y, inner)
	y += 1.0 + 4.0
	_place_hud(left, y, inner, ROW_H, 0.0, 0.0)
	y += ROW_H + 4.0
	_place_divider(view._mid_divider, left, y, inner)
	y += 1.0 + 4.0
	_place_mode(left, y, inner, ROW_H, 0.0)
	y += ROW_H + 4.0
	_place_divider(view._currency_divider, left, y, inner)
	y += 1.0 + 4.0
	_place_currency(left, y, inner, currency_row_h(inner), 0.0)


func _lay_full(inner: float) -> void:
	var left := 24.0
	var y := 14.0
	view._ascale_row.visible = true
	_place_head(left, y, inner, FULL_HEAD_H, 22.0)
	y += FULL_HEAD_H + 8.0
	_place_music(left, y, inner)
	y += ROW_H + 4.0
	view._ascale_row.position = Vector2(left, y)
	view._ascale_row.size = Vector2(inner, 18.0)
	view.scale_low.position = Vector2.ZERO
	view.scale_low.size = Vector2(inner * 0.5, 18.0)
	view.scale_high.position = Vector2(inner * 0.5, 0.0)
	view.scale_high.size = Vector2(inner * 0.5, 18.0)
	y += 18.0
	view.audio_hint.position = Vector2(left, y)
	view.audio_hint.size = Vector2(inner, 18.0)
	y += 18.0 + 8.0
	_place_divider(view._top_divider, left, y, inner)
	y += 1.0 + 8.0
	_place_hud(left, y, inner, ROW_H + 8.0, 22.0, 4.0)
	y += ROW_H + 8.0 + 8.0
	_place_divider(view._mid_divider, left, y, inner)
	y += 1.0 + 8.0
	_place_mode(left, y, inner, ROW_H + 8.0, 4.0)
	y += ROW_H + 8.0
	_place_divider(view._currency_divider, left, y, inner)
	y += 1.0 + 8.0
	_place_currency(left, y, inner, currency_row_h(inner) + 8.0, 4.0)


static func head_title_h() -> float:
	return ceilf(ChromeRhythm.box_h(UiTheme.bold(), &"subhead"))


static func head_caption_h() -> float:
	return ceilf(ChromeRhythm.box_h(UiTheme.medium(), &"caption"))


func _place_head(left: float, y: float, inner: float, head_h: float, _caption_y: float) -> void:
	view._music_head_row.position = Vector2(left, y)
	view._music_head_row.size = Vector2(inner, head_h)
	var title_height: float = head_title_h()
	view.music_title.position = Vector2(0.0, 0.0)
	view.music_title.size = Vector2(inner - 110.0, title_height)
	view.music_caption.position = Vector2(0.0, title_height)
	view.music_caption.size = Vector2(inner - 110.0, head_caption_h())
	view.music_value.position = Vector2(inner - 106.0, 0.0)
	view.music_value.size = Vector2(106.0, 34.0)


func _place_music(left: float, y: float, inner: float) -> void:
	view._music_row.position = Vector2(left, y)
	view._music_row.size = Vector2(inner, ROW_H)
	view.minus.position = Vector2.ZERO
	view.minus.size = Vector2(ROW_H, ROW_H)
	view.plus.position = Vector2(inner - ROW_H, 0.0)
	view.plus.size = Vector2(ROW_H, ROW_H)
	view.slider.position = Vector2(ROW_H + 18.0, 0.0)
	view.slider.size = Vector2(maxf(inner - 2.0 * (ROW_H + 18.0), 40.0), ROW_H)


func _place_divider(line: ColorRect, left: float, y: float, inner: float) -> void:
	line.position = Vector2(left - 10.0, y)
	line.size = Vector2(inner + 20.0, 1.0)


func _place_hud(left: float, y: float, inner: float, row_h: float, title_h: float,
		switch_y: float) -> void:
	view._hud_row.position = Vector2(left, y)
	view._hud_row.size = Vector2(inner, row_h)
	view.hud_title.position = Vector2.ZERO
	var text_w: float = maxf(inner - SwitchButton.WIDTH - 12.0, 1.0)
	var title_height: float = head_title_h()
	view.hud_title.size = Vector2(text_w, title_height if title_h > 0.0 else ROW_H)
	view.hud_hint.position = Vector2(0.0, title_height)
	view.hud_hint.size = Vector2(text_w, head_caption_h())
	view.switch.position = Vector2(inner - SwitchButton.WIDTH, switch_y)
	view.switch.size = Vector2(SwitchButton.WIDTH, SwitchButton.HEIGHT)


func _place_mode(left: float, y: float, inner: float, row_h: float, offset_y: float) -> void:
	view._mode_row.position = Vector2(left, y)
	view._mode_row.size = Vector2(inner, row_h)
	view.mode_title.position = Vector2(0.0, offset_y)
	view.mode_title.size = Vector2(GROUP_X - 12.0, ROW_H)
	var group_w := inner - GROUP_X
	var each: float = (group_w - SegmentButton.GAP * 2.0) / 3.0
	for i in range(view.segments.size()):
		var seg: SegmentButton = view.segments[i]
		seg.position = Vector2(GROUP_X + float(i) * (each + SegmentButton.GAP), offset_y)
		seg.size = Vector2(each, ROW_H)


func _place_currency(left: float, y: float, inner: float, row_h: float, offset_y: float) -> void:
	view._currency_row.position = Vector2(left, y)
	view._currency_row.size = Vector2(inner, row_h)
	if currency_inline(inner):
		view.currency_title.position = Vector2(0.0, offset_y)
		view.currency_title.size = Vector2(GROUP_X - 12.0, ROW_H)
		var each: float = (inner - GROUP_X - SegmentButton.GAP * 3.0) / 4.0
		for i in range(view.currency_segments.size()):
			var seg: SegmentButton = view.currency_segments[i]
			seg.position = Vector2(GROUP_X + float(i) * (each + SegmentButton.GAP), offset_y)
			seg.size = Vector2(each, ROW_H)
		return
	view.currency_title.position = Vector2.ZERO
	view.currency_title.size = Vector2(inner, 22.0)
	var each: float = (inner - SegmentButton.GAP * 3.0) / 4.0
	for i in range(view.currency_segments.size()):
		var seg: SegmentButton = view.currency_segments[i]
		seg.position = Vector2(float(i) * (each + SegmentButton.GAP), 26.0)
		seg.size = Vector2(each, ROW_H)
