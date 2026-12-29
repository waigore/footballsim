class_name SettingsPrefsLayout
extends RefCounted

const ROW_H := 44.0
const COMPACT_H := 620.0
const COMPACT_HEAD_H := 28.0
const FULL_HEAD_H := 76.0
const GROUP_X := 132.0
const MIN_BUTTON_W := 60.0
const EDGE := 24.0
const CARD_PAD := 14.0
const CARD_HEAD_H := 22.0
const CARD_HEAD_GAP := 6.0
const STACK_TITLE_H := 22.0
const STACK_GAP := 4.0
const STACK_ROW_H := STACK_TITLE_H + STACK_GAP + ROW_H

var view = null


func _init(host: Control) -> void:
	view = host


static func audio_group_h(compact: bool) -> float:
	if compact:
		return CARD_HEAD_H + CARD_HEAD_GAP + COMPACT_HEAD_H + 4.0 + ROW_H
	return CARD_HEAD_H + CARD_HEAD_GAP + FULL_HEAD_H + 8.0 + ROW_H + 4.0 + 18.0 + 18.0


static func match_group_h(compact: bool) -> float:
	if compact:
		return CARD_HEAD_H + CARD_HEAD_GAP + ROW_H + 4.0 + 1.0 + 4.0 + STACK_ROW_H
	return CARD_HEAD_H + CARD_HEAD_GAP + ROW_H + 8.0 + 8.0 + 1.0 + 8.0 + STACK_ROW_H


static func display_group_h(compact: bool) -> float:
	return CARD_HEAD_H + CARD_HEAD_GAP + STACK_ROW_H + (0.0 if compact else 8.0)


static func grid_cards(viewport_h: float, grid: Dictionary) -> Array:
	var compact := viewport_h < COMPACT_H
	var cols: int = maxi(int(grid["cols"]), 1)
	var cell_w: float = float(grid["cell_w"])
	var gutter: float = float(grid["gutter"])
	var heights := [audio_group_h(compact), match_group_h(compact),
		display_group_h(compact)]
	var out: Array = []
	var y := 0.0
	var idx := 0
	while idx < heights.size():
		var end: int = mini(idx + cols, heights.size())
		var row_h := 0.0
		for j in range(idx, end):
			row_h = maxf(row_h, float(heights[j]) + 2.0 * CARD_PAD)
		for j in range(idx, end):
			out.append({"index": j, "x": float(j - idx) * (cell_w + gutter), "y": y,
				"w": cell_w, "h": row_h})
		y += row_h + gutter
		idx = end
	return out


static func grid_height(viewport_h: float, grid: Dictionary) -> float:
	var bottom := 0.0
	for raw in grid_cards(viewport_h, grid):
		var card: Dictionary = raw
		bottom = maxf(bottom, float(card["y"]) + float(card["h"]))
	return maxf(bottom, 1.0)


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


func _place_head(left: float, y: float, inner: float, head_h: float, caption_y: float) -> void:
	view._music_head_row.position = Vector2(left, y)
	view._music_head_row.size = Vector2(inner, head_h)
	view.music_title.position = Vector2(0.0, 0.0)
	view.music_title.size = Vector2(inner - 110.0, 22.0)
	view.music_caption.position = Vector2(0.0, caption_y)
	view.music_caption.size = Vector2(inner - 110.0, 16.0)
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
	view.hud_title.size = Vector2(text_w, title_h if title_h > 0.0 else ROW_H)
	view.hud_hint.position = Vector2(0.0, 22.0)
	view.hud_hint.size = Vector2(text_w, 16.0)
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


func _place_mode_stacked(left: float, y: float, inner: float) -> void:
	view._mode_row.position = Vector2(left, y)
	view._mode_row.size = Vector2(inner, STACK_ROW_H)
	view.mode_title.position = Vector2.ZERO
	view.mode_title.size = Vector2(inner, STACK_TITLE_H)
	var each: float = (inner - SegmentButton.GAP * 2.0) / 3.0
	for i in range(view.segments.size()):
		var seg: SegmentButton = view.segments[i]
		seg.position = Vector2(float(i) * (each + SegmentButton.GAP), STACK_TITLE_H + STACK_GAP)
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


func _place_currency_stacked(left: float, y: float, inner: float) -> void:
	view._currency_row.position = Vector2(left, y)
	view._currency_row.size = Vector2(inner, STACK_ROW_H)
	view.currency_title.position = Vector2.ZERO
	view.currency_title.size = Vector2(inner, STACK_TITLE_H)
	var each: float = (inner - SegmentButton.GAP * 3.0) / 4.0
	for i in range(view.currency_segments.size()):
		var seg: SegmentButton = view.currency_segments[i]
		seg.position = Vector2(float(i) * (each + SegmentButton.GAP), STACK_TITLE_H + STACK_GAP)
		seg.size = Vector2(each, ROW_H)


func lay_grid(viewport_h: float, grid: Dictionary) -> void:
	var compact := viewport_h < COMPACT_H
	var cards := grid_cards(viewport_h, grid)
	if cards.size() < 3:
		return
	_lay_audio_card(cards[0] as Dictionary, compact)
	_lay_match_card(cards[1] as Dictionary, compact)
	_lay_display_card(cards[2] as Dictionary, compact)
	_place_accent(view._audio_accent, cards[0] as Dictionary)
	_place_accent(view._match_accent, cards[1] as Dictionary)
	_place_accent(view._display_accent, cards[2] as Dictionary)


static func _place_accent(node: ColorRect, card: Dictionary) -> void:
	node.position = Vector2(float(card["x"]) + 1.0, float(card["y"]) + 12.0)
	node.size = Vector2(3.0, 34.0)


func _lay_audio_card(card: Dictionary, compact: bool) -> void:
	var cx: float = float(card["x"])
	var cy: float = float(card["y"])
	var cw: float = float(card["w"])
	view._audio_card.position = Vector2(cx, cy)
	view._audio_card.size = Vector2(cw, float(card["h"]))
	var left := cx + CARD_PAD
	var inner := cw - 2.0 * CARD_PAD
	view._audio_head.position = Vector2(left, cy + CARD_PAD)
	view._audio_head.size = Vector2(inner, CARD_HEAD_H)
	var y := cy + CARD_PAD + CARD_HEAD_H + CARD_HEAD_GAP
	var head_h: float = COMPACT_HEAD_H if compact else FULL_HEAD_H
	_place_head(left, y, inner, head_h, 18.0 if compact else 22.0)
	y += head_h + (4.0 if compact else 8.0)
	_place_music(left, y, inner)
	y += ROW_H + 4.0
	view._ascale_row.visible = not compact
	if compact:
		return
	view._ascale_row.position = Vector2(left, y)
	view._ascale_row.size = Vector2(inner, 18.0)
	view.scale_low.position = Vector2.ZERO
	view.scale_low.size = Vector2(inner * 0.5, 18.0)
	view.scale_high.position = Vector2(inner * 0.5, 0.0)
	view.scale_high.size = Vector2(inner * 0.5, 18.0)
	y += 18.0
	view.audio_hint.position = Vector2(left, y)
	view.audio_hint.size = Vector2(inner, 18.0)


func _lay_match_card(card: Dictionary, compact: bool) -> void:
	var cx: float = float(card["x"])
	var cy: float = float(card["y"])
	var cw: float = float(card["w"])
	view._match_card.position = Vector2(cx, cy)
	view._match_card.size = Vector2(cw, float(card["h"]))
	var left := cx + CARD_PAD
	var inner := cw - 2.0 * CARD_PAD
	view._match_head.position = Vector2(left, cy + CARD_PAD)
	view._match_head.size = Vector2(inner, CARD_HEAD_H)
	var y := cy + CARD_PAD + CARD_HEAD_H + CARD_HEAD_GAP
	var row_h: float = ROW_H if compact else ROW_H + 8.0
	var gap: float = 4.0 if compact else 8.0
	_place_hud(left, y, inner, row_h, 0.0 if compact else 22.0, 0.0 if compact else 4.0)
	y += row_h + gap
	_place_divider(view._mid_divider, left, y, inner)
	y += 1.0 + gap
	_place_mode_stacked(left, y, inner)
	view._top_divider.visible = false
	view._currency_divider.visible = false


func _lay_display_card(card: Dictionary, compact: bool) -> void:
	var cx: float = float(card["x"])
	var cy: float = float(card["y"])
	var cw: float = float(card["w"])
	view._display_card.position = Vector2(cx, cy)
	view._display_card.size = Vector2(cw, float(card["h"]))
	var left := cx + CARD_PAD
	var inner := cw - 2.0 * CARD_PAD
	view._display_head.position = Vector2(left, cy + CARD_PAD)
	view._display_head.size = Vector2(inner, CARD_HEAD_H)
	var y := cy + CARD_PAD + CARD_HEAD_H + CARD_HEAD_GAP
	_place_currency_stacked(left, y, inner)
