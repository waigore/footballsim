class_name HudPlayerCardGeometry
extends RefCounted


const W := 286.0
const W_TOUCH := 340.0
const TOP := 176.0
const COMPACT_MIN_H := 96.0
const COMPACT_MAX_H := 132.0
const COMPACT_STATS_MIN_H := 108.0
const SHEET_COLS := 4
const NAME_ROLE := &"subhead"
const META_ROLE := &"caption"
const VALUE_ROLE := &"label"
const LABEL_ROLE := &"caption"
const STAT_VALUE_FULL := &"lead"
const STAT_VALUE_COMPACT := &"label"
const SHEET_ROWS := 9
const SIMPLE_ROWS := 6
const SECTION_GAP := 8.0
const BOTTOM_PAD := 6.0
const ITEM_PITCH_PAD := 5.0


static func _m(role: StringName) -> Dictionary:
	var font: Font = UiTypography.font(role)
	return {
		"box": ChromeRhythm.box_h(font, role, &"hud"),
		"asc": ChromeRhythm.ascent(font, role, &"hud"),
		"desc": ChromeRhythm.descent(font, role, &"hud"),
	}


static func header_bottom() -> float:
	return HudPlayerCardInk.meta_baseline() + float(_m(META_ROLE)["desc"])


static func attrs_layout() -> Dictionary:
	var label := _m(LABEL_ROLE)
	var value := _m(VALUE_ROLE)
	var title: float = header_bottom() + 8.0 + float(label["asc"])
	return {
		"title": title,
		"top": title + float(label["desc"]) + 6.0,
		"attr_base": float(value["asc"]),
		"simple_row": maxf(15.0, float(value["box"]) + 1.0),
		"sheet_row": float(value["box"]),
	}


static func stats_text_layout() -> Dictionary:
	var label := _m(LABEL_ROLE)
	var y: float = 4.0 + float(label["asc"])
	return {
		"label": y,
		"cells": y + float(label["desc"]) + float(label["asc"]) + 2.0,
	}


static func card_row_h(compact: bool) -> float:
	var label := _m(LABEL_ROLE)
	var value := _m(STAT_VALUE_COMPACT if compact else STAT_VALUE_FULL)
	return float(label["asc"]) + float(label["desc"]) + float(value["asc"]) \
		+ float(value["desc"]) + (0.0 if compact else 2.0)


static func card_label_role(_compact: bool = false) -> StringName:
	return LABEL_ROLE


static func card_value_role(compact: bool) -> StringName:
	return STAT_VALUE_COMPACT if compact else STAT_VALUE_FULL


static func card_value_lead(compact: bool) -> float:
	return float(_m(LABEL_ROLE)["desc"]) + float(_m(card_value_role(compact))["asc"])


static func strip_layout() -> Dictionary:
	var label := _m(LABEL_ROLE)
	var value := _m(VALUE_ROLE)
	var title: float = header_bottom() + 6.0 + float(label["asc"])
	var bar_label: float = title + float(label["desc"]) + 4.0 + float(label["asc"])
	var bar_value: float = bar_label + float(label["desc"]) + 2.0 + float(value["asc"])
	var stats_top: float = bar_value + float(value["desc"]) + 2.0
	return {
		"attrs_title": title,
		"bar_y": bar_label + 2.0,
		"bar_label": bar_label,
		"bar_value": bar_value,
		"stats_top": stats_top,
		"cells": stats_top + float(label["asc"]),
		"door_y": header_bottom() + 3.0,
		"door_h": maxf(16.0, float(label["box"]) + 4.0),
	}


static func wide_box(vp: Vector2) -> Rect2:
	var wide := Rect2(vp.x - 12.0 - W, HudStatsPage.rect(vp).end.y + 20.0, W, column_height())
	var pill: Rect2 = HudLayout.camera_pill_rect(vp, false)
	if wide.intersects(pill):
		wide.position.x = pill.position.x - 8.0 - wide.size.x
	return wide


static func uses_strip(vp: Vector2) -> bool:
	if HudLayout.is_compact(vp):
		return true
	var wide := wide_box(vp)
	if wide.position.x < HudLayout.PANEL_MARGIN:
		return true
	var bar: Rect2 = HudControlsPage.rect(vp, false)
	if wide.end.y > bar.position.y - 8.0:
		return true
	return wide.intersects(HudLayout.commentary_rect(vp))


static func rect_for(vp: Vector2) -> Rect2:
	if uses_strip(vp):
		var w: float = minf(W_TOUCH, vp.x - 48.0)
		var top: float = HudStatsPage.rect(vp).end.y + 2.0
		var bottom: float = HudLayout.commentary_rect(vp).position.y - 8.0
		var room: float = bottom - top
		if room < COMPACT_MIN_H:
			return Rect2()
		var h: float = clampf(room, COMPACT_MIN_H, COMPACT_MAX_H)
		var x: float = vp.x - 12.0 - w
		var r := Rect2(x, bottom - h, w, h)
		var pill: Rect2 = HudLayout.camera_pill_rect(vp, HudLayout.is_compact(vp))
		if r.intersects(pill):
			var clamped_w: float = pill.position.x - 8.0 - x
			if clamped_w < 200.0:
				return Rect2()
			r.size.x = clamped_w
		return r
	return wide_box(vp)


static func stats_y(mode: String) -> float:
	var attrs := attrs_layout()
	var y: float = float(attrs["top"])
	if mode == "FULL":
		y += float(SHEET_ROWS) * float(attrs["sheet_row"]) + 6.0
	else:
		y += float(SIMPLE_ROWS) * float(attrs["simple_row"]) + 8.0
	return y + TOP


static func column_involve_metrics(involve_top: float, items: int, bottom: float) -> Dictionary:
	var label := _m(LABEL_ROLE)
	var pitch: float = float(label["box"]) + ITEM_PITCH_PAD
	var first: float = involve_top + float(label["box"]) + 2.0 + float(label["asc"])
	return {
		"first": first,
		"pitch": pitch,
		"bottom": first + float(maxi(items - 1, 0)) * pitch + float(label["desc"]),
		"hint": bottom - BOTTOM_PAD - float(label["desc"]),
	}


static func column_height() -> float:
	var label := _m(LABEL_ROLE)
	var rows: int = int(ceil(8.0 / 3.0))
	var items: int = 9 - rows
	var full_top := column_involvement_top(stats_y("FULL"), rows)
	var simple_top := column_involvement_top(stats_y("SIMPLE"), rows)
	var full: float = float(column_involve_metrics(full_top, items, 0.0)["bottom"]) \
		+ SECTION_GAP + float(label["box"]) + BOTTOM_PAD
	var simple: float = float(column_involve_metrics(simple_top, items, 0.0)["bottom"]) \
		+ SECTION_GAP + float(label["box"]) + BOTTOM_PAD
	return maxf(full, simple) - TOP


static func stats_door(vp: Vector2) -> Rect2:
	var box := rect_for(vp)
	if box.size.x <= 0.0 or box.size.y <= 0.0:
		return Rect2()
	if uses_strip(vp):
		var st: float = float(strip_layout()["stats_top"])
		return Rect2(box.position.x + 10.0, box.position.y + st, box.size.x - 20.0,
			maxf(box.size.y - st - 2.0, 20.0))
	return Rect2(box.end.x - 26.0 - 64.0, stats_y("FULL") + 1.0, 64.0, 14.0)


static func profile_rect(vp: Vector2) -> Rect2:
	var box := rect_for(vp)
	if box.size.x <= 0.0 or box.size.y <= 0.0:
		return Rect2()
	if uses_strip(vp):
		var door: Dictionary = strip_layout()
		return Rect2(box.position.x + box.size.x - 100.0,
			box.position.y + float(door["door_y"]), 86.0, float(door["door_h"]))
	return Rect2(box.position.x + box.size.x - 118.0, box.position.y + box.size.y - 32.0, 104.0, 20.0)


static func attrs_rect(vp: Vector2) -> Rect2:
	var box := rect_for(vp)
	if box.size.x <= 0.0 or box.size.y <= 0.0:
		return Rect2()
	if uses_strip(vp):
		var door: Dictionary = strip_layout()
		return Rect2(box.position.x + 22.0, box.position.y + float(door["door_y"]),
			box.size.x - 128.0, float(door["door_h"]))
	return Rect2(box.position.x + 14.0, box.position.y + box.size.y - 56.0, box.size.x - 28.0, 18.0)


static func column_involvement_top(stats_y_value: float, rows: int) -> float:
	return stats_y_value + float(stats_text_layout()["cells"]) \
		+ (card_row_h(false) * float(rows) + 8.0 if rows > 0 else 0.0)


static func half_rect(box: Rect2, half: int) -> Rect2:
	var w: float = (box.size.x - 6.0) * 0.5
	return Rect2(box.position.x + (w + 6.0) * float(half), box.position.y, w, box.size.y)
