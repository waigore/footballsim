class_name WikiBarLayout
extends RefCounted


const WIDE_MIN := 520.0
const SCALE_H := 38.0
const SCALE_TOUCH_H := 44.0
const STACK_H := 48.0
const TRACK_H := 6.0
const LABEL_MAX := 124.0
const LABEL_SHARE := 0.24
const DRAWER_ACCENT := 3.0
const DRAWER_PAD_X := 12.0
const DRAWER_PAD_Y := 8.0
const DRAWER_GAP := 6.0
const HEADER_PX := 11
const HEADER_LINE := 15.0
const DETAIL_PX := 10
const DETAIL_LINE := 14.0
const CLOSE_DESK := 28.0
const CLOSE_TOUCH := 44.0


static func is_wide(width: float, compact: bool) -> bool:
	return width >= WIDE_MIN and not compact


static func bar_height(width: float, compact: bool, touch: bool) -> float:
	if is_wide(width, compact):
		return SCALE_TOUCH_H if touch else SCALE_H
	return STACK_H


static func append_bar(rows: Array, item: Dictionary, width: float, compact: bool,
		touch: bool, y: float, open_slot: String) -> float:
	var label := str(item.get("label", ""))
	var value := clampf(float(item.get("value", 0.5)), 0.0, 1.0)
	var wide := is_wide(width, compact)
	var h := bar_height(width, compact, touch)
	var slot := str(item.get("slot_key", ""))
	var row := {
		"k": "bar", "rect": Rect2(0.0, y, width, h),
		"label": label, "value": value,
		"tag": str(item.get("tag", "")), "low": str(item.get("low", "")),
		"high": str(item.get("high", "")), "header": str(item.get("header", "")),
		"detail": str(item.get("detail", "")), "slot_key": slot,
		"stack": not wide, "open": slot != "" and slot == open_slot,
	}
	var stat: Variant = item.get("stat", null)
	if stat is Dictionary and not (stat as Dictionary).is_empty():
		row["stat"] = stat
	var meta: Variant = item.get("meta", null)
	if meta is Dictionary and not (meta as Dictionary).is_empty():
		row["meta"] = meta
	rows.append(row)
	y += h
	if not bool(row["open"]):
		return y
	var metrics := drawer_metrics(width, str(row["header"]), str(row["detail"]), touch)
	var drawer := {
		"k": "drawer", "rect": Rect2(0.0, y, width, float(metrics["height"])),
		"slot_key": slot, "header": str(row["header"]), "detail": str(row["detail"]),
		"close": metrics["close"], "header_h": float(metrics["header_h"]),
		"detail_h": float(metrics["detail_h"]), "touch": touch,
	}
	rows.append(drawer)
	y += float(metrics["height"])
	return y


static func drawer_metrics(width: float, header: String, detail: String,
		touch: bool) -> Dictionary:
	var close_size: float = CLOSE_TOUCH if touch else CLOSE_DESK
	var close := Rect2(maxf(width - DRAWER_PAD_X - close_size, 0.0), DRAWER_PAD_Y,
		close_size, close_size)
	var left := DRAWER_PAD_X + DRAWER_ACCENT + 2.0
	var header_room := maxf(close.position.x - left - 8.0, 40.0)
	var detail_room := maxf(width - left - DRAWER_PAD_X, 20.0)
	var header_lines := WikiWrap.lines(UiTheme.bold(), header, HEADER_PX, header_room)
	var detail_lines := WikiWrap.lines(UiTheme.medium(), detail, DETAIL_PX, detail_room)
	var header_h: float = maxf(float(header_lines) * HEADER_LINE, close_size)
	var detail_h := float(detail_lines) * DETAIL_LINE
	return {
		"close": close, "header_h": header_h, "detail_h": detail_h,
		"height": DRAWER_PAD_Y + header_h + DRAWER_GAP + detail_h + DRAWER_PAD_Y,
	}
