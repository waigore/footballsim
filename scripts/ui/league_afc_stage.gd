class_name LeagueAfcStage
extends RefCounted


const CHIP_H := 24.0
const CAPTION_H := 22.0
const HEAD_H := 20.0
const HEAD_RECT_H := 18.0
const TIE_H := 62.0
const TIE_TOUCH_H := 68.0


static func line_h() -> float:
	return maxf(CAPTION_H, ceilf(ChromeRhythm.box_h(
		UiTheme.medium(), EuropeChromeParts.NOTE_SIZE)) + 4.0)


static func chip_height() -> float:
	return maxf(CHIP_H, ceilf(ChromeRhythm.box_h(
		UiTheme.bold(), EuropeChromeParts.CHIP_SIZE)) + 8.0)


static func head_height() -> float:
	return maxf(HEAD_RECT_H, ceilf(ChromeRhythm.box_h(
		UiTypography.font(EuropeChromeParts.TABLE_NAME_SIZE),
		EuropeChromeParts.TABLE_NAME_SIZE)) + 4.0)


static func col_h() -> float:
	return ChromeRhythm.box_h(UiTheme.medium(), EuropeChromeParts.COL_SIZE) + 2.0 \
		+ ChromeRhythm.box_h(UiTheme.medium(), EuropeChromeParts.COL_DATE_SIZE)


static func layout(vp: Vector2, view: Dictionary, top: float) -> Array:
	var touch := bool(view.get("touch", false))
	var width := vp.x - 48.0
	var items: Array = []
	var y := top
	items.append_array(_strip(view.get("comps", []), "afc:comp:", "short",
		str(view.get("comp", "")), "chip", y, width, 140.0, touch))
	y += UiChrome.tap_h(chip_height(), touch) + 6.0
	items.append_array(_strip(view.get("tabs", []), "afc:tab:", "label",
		str(view.get("tab", "")), "tab", y, width, 180.0, touch))
	y += UiChrome.tap_h(chip_height(), touch) + 8.0
	var comp := str(view.get("comp", ""))
	if comp != "":
		items.append({"id": "rules:competition:" + comp, "kind": "chip",
			"label": "QUALIFICATION",
			"rect": Rect2(24.0, y, minf(width, 320.0), UiChrome.tap_h(chip_height(), touch))})
		y += UiChrome.tap_h(chip_height(), touch) + 8.0
	if str(view.get("tab", "")) == LeagueAfcView.BRACKET:
		items.append_array(bracket(view.get("sections", []), y, width, touch))
	else:
		items.append_array(tables(view.get("zones", []), y, width, touch,
			str(view.get("short", ""))))
	return items


static func _strip(rows: Array, prefix: String, key: String, selected: String, kind: String,
		y: float, width: float, cap: float, touch: bool) -> Array:
	var out: Array = []
	var count := maxi(rows.size(), 1)
	var w: float = minf(cap, (width - 8.0 * float(count - 1)) / float(count))
	for i in range(rows.size()):
		var row: Dictionary = rows[i]
		out.append({"id": prefix + str(row.get("id", "")), "kind": kind,
			"label": str(row.get(key, "")), "selected": str(row.get("id", "")) == selected,
			"rect": Rect2(24.0 + float(i) * (w + 8.0), y, w, UiChrome.tap_h(chip_height(), touch))})
	return out


static func tables(zones: Array, y: float, width: float, touch: bool, short: String) -> Array:
	var out: Array = []
	if zones.is_empty():
		out.append({"id": "", "kind": "note",
			"label": "THE " + short + " TABLES OPEN WHEN THE DRAW IS MADE",
			"rect": Rect2(24.0, y, width, line_h())})
		return out
	var step: float = LeagueConmebolSheet.row_h(touch)
	for zone in zones:
		out.append({"id": "", "kind": "eu_group", "label": str(zone.get("label", "")),
			"rect": Rect2(24.0, y, width, line_h())})
		y += line_h()
		for block in zone.get("blocks", []):
			y = _block(out, block, y, width, step)
		y += 8.0
	return out


static func _block(out: Array, block: Dictionary, y: float, w: float, step: float) -> float:
	var rows: Array = block.get("rows", [])
	out.append({"id": "", "kind": "caption", "label": str(block.get("caption", "")),
		"rect": Rect2(24.0, y, w, line_h())})
	y += line_h()
	if rows.is_empty():
		return y
	var head_h: float = head_height()
	var head_gap: float = 2.0
	out.append({"id": "", "kind": "eu_head", "sticky": true,
		"table_end": y + head_h + head_gap + float(rows.size()) * step,
		"rect": Rect2(24.0, y, w, head_h)})
	y += head_h + head_gap
	for row in rows:
		out.append({"id": EntityLabel.club_door(str((row as Dictionary).get("club_id", ""))),
			"kind": "eu_row", "row": row, "zone": str((row as Dictionary).get("band", "")),
			"interested": bool((row as Dictionary).get("interested", false)),
			"rect": Rect2(24.0, y, w, step)})
		y += step
	return y + 8.0


static func bracket(sections: Array, y: float, width: float, touch: bool) -> Array:
	var out: Array = []
	var cols: int = ResponsiveGrid.columns(width)
	var cell_w: float = ResponsiveGrid.cell_width(width, cols)
	var gutter: float = ResponsiveGrid.GUTTER
	var tie_h: float = TIE_TOUCH_H if touch else TIE_H
	for section in sections:
		out.append({"id": "", "kind": "eu_group", "label": str(section.get("label", "")),
			"rect": Rect2(24.0, y, width, line_h())})
		y += line_h()
		var rounds: Array = section.get("rounds", [])
		if rounds.is_empty():
			out.append({"id": "", "kind": "note", "label": "NO TIES DRAWN YET",
				"rect": Rect2(24.0, y, width, line_h())})
			y += line_h() + 6.0
			continue
		var start := 0
		while start < rounds.size():
			var tallest := 0.0
			for j in range(mini(cols, rounds.size() - start)):
				var round: Dictionary = rounds[start + j]
				var x: float = ResponsiveGrid.cell_x(j, cols, cell_w, gutter)
				out.append_array(_column(x, y, cell_w, round, tie_h, touch))
				tallest = maxf(tallest, col_h() + 4.0 					+ float((round.get("ties", []) as Array).size()) * (tie_h + 6.0))
			y += tallest + gutter
			start += cols
	return out


static func _column(x: float, y: float, w: float, round: Dictionary, h: float,
		touch: bool) -> Array:
	var out: Array = [{"id": "", "kind": "eu_col", "round": round,
		"rect": Rect2(x, y, w, col_h())}]
	var top := y + col_h() + 4.0
	for source in round.get("ties", []):
		var tie: Dictionary = source
		var id := "match:" + str(tie.get("report_leg", "")) if bool(tie.get("played", false)) \
			else "fixture:" + str(tie.get("fixture", ""))
		out.append({"id": id, "kind": "eu_tie", "tie": tie, "rect": Rect2(x, top, w, h)})
		var line: float = top + (18.0 if touch else 16.0)
		for side in ["home", "away"]:
			var club := str(tie.get(side, ""))
			if club != "":
				out.append({"id": EntityLabel.club_door(club), "kind": "eu_name", "club": club,
					"rect": Rect2(x + 8.0, line - 11.0, maxf(w - 80.0, 40.0), 13.0)})
			line += 20.0 if touch else 16.0
		top += h + 6.0
	return out
