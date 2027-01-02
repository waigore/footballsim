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
const HEADER_PX := &"label"
const HEADER_LINE := 15.0
const DETAIL_PX := &"caption"
const DETAIL_LINE := 14.0
const CLOSE_DESK := 28.0
const CLOSE_TOUCH := 44.0
const GLYPH_PX := &"label"
const TAG_PX := &"label"
const STACK_TAG_PX := &"label"
const CUE_PX := &"caption"
const READOUT_GAP := 6.0
const TRACK_GAP := 12.0
const TRACK_OFFSET := 12.0
const POLE_GAP := 6.0
const COL_GAP := 8.0
const PLAIN_BAR_MAX := 150.0
const PLAIN_BAR_SHARE := 0.30
const PLAIN_LABEL_GAP := 8.0
const PLAIN_TRACK_GAP := 10.0
const LEGACY_RIGHT := 46.0
const LINE_AIR := 2.0
const TRACK_TOP_GAP := 3.0
const TRACK_BOTTOM_GAP := 2.0


static func is_wide(width: float, compact: bool) -> bool:
	return width >= WIDE_MIN and not compact


static func wide_height(touch: bool) -> float:
	var design: float = SCALE_TOUCH_H if touch else SCALE_H
	return ChromeRhythm.stack_pitch(design, ChromeRhythm.INSET_Y, UiTheme.medium(),
		&"body", &"caption", LINE_AIR)


static func stack_height() -> float:
	return maxf(STACK_H, ChromeRhythm.INSET_Y * 2.0
		+ ChromeRhythm.box_h(UiTheme.medium(), &"body")
		+ TRACK_TOP_GAP + TRACK_H + TRACK_BOTTOM_GAP
		+ ChromeRhythm.box_h(UiTheme.medium(), &"caption"))


static func bar_height(width: float, compact: bool, touch: bool) -> float:
	if is_wide(width, compact):
		return wide_height(touch)
	return stack_height()


static func wide_baselines(height: float) -> Array:
	return ChromeRhythm.stack_baselines(height, ChromeRhythm.INSET_Y, UiTheme.medium(),
		&"body", &"caption", LINE_AIR)


static func wide_track_y(height: float) -> float:
	var font: Font = UiTheme.medium()
	var base: float = float(wide_baselines(height)[0])
	var box: float = ChromeRhythm.box_h(font, &"body")
	return base - ChromeRhythm.ascent(font, &"body") + (box - TRACK_H) * 0.5


static func stack_geometry(height: float) -> Dictionary:
	var font: Font = UiTheme.medium()
	var box_body: float = ChromeRhythm.box_h(font, &"body")
	var box_cap: float = ChromeRhythm.box_h(font, &"caption")
	var content: float = box_body + TRACK_TOP_GAP + TRACK_H + TRACK_BOTTOM_GAP + box_cap
	var top: float = maxf((height - content) * 0.5, ChromeRhythm.INSET_Y)
	var track_y: float = top + box_body + TRACK_TOP_GAP
	return {"first": top + ChromeRhythm.ascent(font, &"body"),
		"second": track_y + TRACK_H + TRACK_BOTTOM_GAP
			+ ChromeRhythm.ascent(font, &"caption"),
		"track_y": track_y}


static func plain_height(touch: bool) -> float:
	var base: float = WikiBodyLayout.TAP_ROW_H if touch else WikiBodyLayout.BAR_H
	return ChromeRhythm.pitch(base, UiTheme.medium(), &"body")


static func plain_baseline(height: float) -> float:
	return ChromeRhythm.row_baseline(height, UiTheme.medium(), &"body")


static func plain_track_y(height: float) -> float:
	var font: Font = UiTheme.medium()
	return plain_baseline(height) - ChromeRhythm.ascent(font, &"body") \
		+ (ChromeRhythm.box_h(font, &"body") - TRACK_H) * 0.5


static func header_line() -> float:
	return ChromeRhythm.pitch(HEADER_LINE, UiTheme.bold(), HEADER_PX, 0.0)


static func detail_line() -> float:
	return ChromeRhythm.pitch(DETAIL_LINE, UiTheme.medium(), DETAIL_PX, 0.0)


static func text_width(font: Font, text: String, px: Variant) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		UiTypography.resolve(px)).x


static func glyph_width() -> float:
	var font: Font = UiTheme.bold()
	return maxf(text_width(font, "▾", GLYPH_PX), text_width(font, "▴", GLYPH_PX))


static func tag_text(row: Dictionary) -> String:
	return "%s · %d" % [str(row.get("tag", "")),
		roundi(float(row.get("value", 0.0)) * 100.0)]


static func tag_width(row: Dictionary, px: Variant = TAG_PX) -> float:
	return text_width(UiTheme.bold(), tag_text(row), px)


static func cue_base(meta: Variant) -> String:
	if not (meta is Dictionary):
		return ""
	var out := str((meta as Dictionary).get("cue", ""))
	if out.begins_with("· "):
		out = out.substr(2)
	elif out.begins_with("·"):
		out = out.substr(1).strip_edges()
	if out.ends_with(" ▲"):
		out = out.substr(0, out.length() - 2)
	return out


static func open_cue_text(meta: Variant) -> String:
	var base := cue_base(meta)
	if base == "":
		return ""
	return "· " + base + " ▲"


static func cue_display(meta: Variant) -> String:
	if not (meta is Dictionary):
		return ""
	var raw := str((meta as Dictionary).get("cue", ""))
	if raw == "":
		return ""
	return raw if raw.begins_with("·") else "· " + raw


static func open_cue_width(meta: Variant) -> float:
	var text := open_cue_text(meta)
	if text == "":
		return 0.0
	return text_width(UiTheme.bold(), text, CUE_PX)


static func wide_cols(rows: Array) -> Dictionary:
	var glyph_w := glyph_width()
	var tag_w := 0.0
	var cue_w := 0.0
	for raw in rows:
		if not (raw is Dictionary):
			continue
		var row: Dictionary = raw
		tag_w = maxf(tag_w, tag_width(row))
		cue_w = maxf(cue_w, open_cue_width(row.get("meta", null)))
	var readout_w: float = tag_w + READOUT_GAP + glyph_w
	if cue_w > 0.0:
		readout_w += READOUT_GAP + cue_w
	return {"glyph_w": glyph_w, "tag_w": tag_w, "cue_w": cue_w,
		"readout_w": readout_w}


static func plain_cols(rows: Array) -> Dictionary:
	var any_meta := false
	var widths := {"val": 0.0, "cmp": 0.0, "delta": 0.0, "cue": 0.0}
	for raw in rows:
		if not (raw is Dictionary):
			continue
		var row: Dictionary = raw
		var value := clampf(float(row.get("value", 0.0)), 0.0, 1.0)
		var meta_raw: Variant = row.get("meta", null)
		var meta: Dictionary = meta_raw if meta_raw is Dictionary else {}
		var has_meta := not meta.is_empty()
		if has_meta:
			any_meta = true
		var val_text: String = str(int(round(value * 100.0)))
		if has_meta and meta.has("value"):
			val_text = str(int(meta.get("value", 0)))
		widths["val"] = maxf(widths["val"], text_width(UiTheme.bold(), val_text, &"body"))
		if has_meta and meta.has("compared"):
			widths["cmp"] = maxf(widths["cmp"],
				text_width(UiTheme.medium(), "vs %d" % int(meta.get("compared", 0)),
					&"meta"))
			widths["delta"] = maxf(widths["delta"],
				text_width(UiTheme.bold(), AttrView.delta_text(int(meta.get("delta", 0))),
					&"meta"))
		if has_meta:
			widths["cue"] = maxf(widths["cue"], open_cue_width(meta))
	if not any_meta:
		return {}
	var present: Array = []
	var total := 0.0
	for kind in ["val", "cmp", "delta", "cue"]:
		var w := float(widths[kind])
		if w <= 0.0:
			continue
		if not present.is_empty():
			total += COL_GAP
		present.append(kind)
		total += w
	return {"right_w": total, "widths": widths, "present": present}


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
	var header_h: float = maxf(float(header_lines) * header_line(), close_size)
	var detail_h := float(detail_lines) * detail_line()
	return {
		"close": close, "header_h": header_h, "detail_h": detail_h,
		"height": DRAWER_PAD_Y + header_h + DRAWER_GAP + detail_h + DRAWER_PAD_Y,
	}
