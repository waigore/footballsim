class_name LeagueTableHead
extends RefCounted


const CAPTION_H := 12.0

const TAP_H := 48.0

const GROUPS_H := 12.0

const GAP := 4.0


static func line_h(px: int) -> float:
	return UiTheme.bold().get_height(ChromeDensity.read_size(px))


static func groups_h() -> float:
	return maxf(GROUPS_H, line_h(TableBoard.CAPTION_SIZE) + ChromeRhythm.CLEAR)


static func height(touch: bool) -> float:
	if touch:
		return maxf(TAP_H, line_h(TableBoard.TAP_HEAD_SIZE) + 8.0)
	return maxf(CAPTION_H, line_h(TableBoard.HEAD_SIZE))


static func top(full: bool, offset: float = 0.0) -> float:
	return LeagueChrome.HEADER + offset + 6.0 + (groups_h() if full else 0.0)


static func rows_top(full: bool, touch: bool, offset: float = 0.0) -> float:
	return top(full, offset) + height(touch) + GAP


static func cells(places: Dictionary, full: bool, sort: String, touch: bool,
		offset: float = 0.0) -> Array:
	var items: Array = []
	var y := top(full, offset)
	var band := height(touch)
	if full:
		items.append_array(captions(places, y - groups_h()))
	items.append(cell(y, float(places["pos_x"]), 20.0, "#", "", false, sort, band, touch))
	items.append(cell(y, float(places["club_x"]), float(places["club_w"]),
		"CLUB", "club", false, sort, band, touch))
	for col in places["cols"]:
		var key := str(col["key"]) if bool(col.get("sort", true)) else ""
		items.append(cell(y, float(col["right"]) - float(col["w"]), float(col["w"]),
			str(col["label"]), key, true, sort, band, touch))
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
		right_align: bool, sort: String, band_h: float, touch: bool) -> Dictionary:
	var id: String = "" if key == "" else "tbl:sort:" + key
	return {"id": id, "kind": "head", "label": label, "align_right": right_align,
		"sorted": key != "" and key == sort, "touch": touch, "sticky": true,
		"rect": Rect2(x, y, w, band_h)}
