class_name LeagueTableHead
extends RefCounted


const CAPTION_H := 12.0

const TAP_H := 48.0

const GROUPS_H := 12.0

const GAP := 4.0
const ARROW_GAP := 3.0
const ARROW_UP := "▲"
const ARROW_DOWN := "▼"


static func line_h(px: Variant) -> float:
	return UiTheme.bold().get_height(UiTypography.resolve(px))


static func groups_h() -> float:
	return maxf(GROUPS_H, line_h(TableBoard.CAPTION_SIZE) + ChromeRhythm.CLEAR)


static func height(touch: bool) -> float:
	if touch:
		return maxf(TAP_H, line_h(TableBoard.TAP_HEAD_SIZE) + 8.0)
	return maxf(CAPTION_H, line_h(TableBoard.HEAD_SIZE))


static func top(full: bool, offset: float = 0.0, base: float = LeagueChrome.HEADER) -> float:
	return base + offset + 6.0 + (groups_h() if full else 0.0)


static func rows_top(full: bool, touch: bool, offset: float = 0.0, extra: float = 0.0,
		base: float = LeagueChrome.HEADER) -> float:
	return top(full, offset, base) + height(touch) + extra + GAP


static func arrow_glyph(dir: int) -> String:
	return ARROW_UP if dir > 0 else ARROW_DOWN


static func arrow_extra(places: Dictionary, full: bool, sort: String, dir: int,
		touch: bool) -> float:
	if sort == "":
		return 0.0
	for item in cells(places, full, sort, touch, 0.0, dir):
		if bool(item.get("arrow_below", false)):
			return height(touch)
	return 0.0


static func cells(places: Dictionary, full: bool, sort: String, touch: bool,
		offset: float = 0.0, dir: int = -1, extra: float = 0.0,
		base: float = LeagueChrome.HEADER) -> Array:
	var items: Array = []
	var y := top(full, offset, base)
	var band := height(touch) + extra
	if full:
		items.append_array(captions(places, y - groups_h()))
	items.append(cell(y, float(places["pos_x"]), 20.0, "#", "", false, sort, band, touch,
		dir, extra))
	items.append(cell(y, float(places["club_x"]), float(places["club_w"]),
		"CLUB", "club", false, sort, band, touch, dir, extra))
	for col in places["cols"]:
		var key := str(col["key"]) if bool(col.get("sort", true)) else ""
		items.append(cell(y, float(col["right"]) - float(col["w"]), float(col["w"]),
			str(col["label"]), key, true, sort, band, touch, dir, extra))
	return items


static func captions(places: Dictionary, y: float) -> Array:
	var out: Array = []
	var bands: Array = []
	for col in places["cols"]:
		var group := str(col["group"])
		if group == "":
			continue
		var left := float(col["right"]) - float(col["w"])
		if bands.is_empty() or str(bands[bands.size() - 1]["label"]) != group:
			bands.append({"label": group, "left": left, "right": float(col["right"])})
		else:
			bands[bands.size() - 1]["right"] = float(col["right"])
	for band in bands:
		out.append({"id": "", "kind": "caption", "label": str(band["label"]),
			"sticky": true,
			"rect": Rect2(float(band["left"]), y, float(band["right"]) - float(band["left"]),
				groups_h())})
	return out


static func cell(y: float, x: float, w: float, label: String, key: String,
		right_align: bool, sort: String, band_h: float, touch: bool,
		dir: int = -1, extra: float = 0.0) -> Dictionary:
	var id: String = "" if key == "" else "tbl:sort:" + key
	var active: bool = key != "" and key == sort
	var below := false
	if active:
		var px: Variant = TableBoard.TAP_HEAD_SIZE if touch else TableBoard.HEAD_SIZE
		var font: Font = UiTheme.bold()
		var text_w: float = ChromeRhythm.width(font, label, px)
		var arrow_w: float = ChromeRhythm.width(font, arrow_glyph(dir), px)
		below = text_w + ARROW_GAP + arrow_w > w
	return {"id": id, "kind": "head", "label": label, "align_right": right_align,
		"sorted": active, "sortable": key != "", "sort_dir": dir, "arrow_below": below,
		"arrow_glyph": arrow_glyph(dir) if active else "",
		"touch": touch, "sticky": true, "band_extra": extra,
		"rect": Rect2(x, y, w, band_h)}
