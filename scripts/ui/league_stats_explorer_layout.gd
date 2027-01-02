class_name LeagueStatsExplorerLayout
extends RefCounted


const Pager := preload("res://scripts/ui/league_stats_pager.gd")

const CHIP_H := 30.0
const CHIP_GAP := 8.0
const ROW_GAP := 2.0
const NOTE_AFTER := 6.0
const PAGER_GAP := 10.0
const PAGER_AFTER := 12.0
const TRAILING_AIR := 24.0
const MARGIN := 24.0


static func chip_h(touch: bool) -> float:
	return UiChrome.tap_h(ChromeRhythm.pitch(CHIP_H,
		UiTypography.font(StatsBoard.CHIP_SIZE), StatsBoard.CHIP_SIZE, 6.0), touch)


static func layout(items: Array, vp: Vector2, top: float, view: Dictionary, touch: bool,
		_names: InterestNames) -> Dictionary:
	var y := LeagueStatsBar.compact(items, vp, top, view, LeagueStatsTabs.EXPLORER, touch)
	var options: Array = []
	for raw in view.get("hub_kinds", []):
		var opt: Dictionary = raw
		options.append({"id": "statskind:" + str(opt.get("id", "")),
			"label": str(opt.get("label", "")),
			"selected": bool(opt.get("selected", false))})
	for raw in view.get("hub_families", []):
		var fam: Dictionary = raw
		options.append({"id": "statsfamily:" + str(fam.get("id", "")),
			"label": str(fam.get("label", "")),
			"selected": bool(fam.get("selected", false))})
	y = _chips(items, vp, y, options, touch)
	y = _chips(items, vp, y, _prefixed(view.get("hub_attr_groups", []),
		"statsattrgrp:"), touch)
	y = _chips(items, vp, y, _prefixed(view.get("hub_metrics", []), "statsmetric:"), touch)
	var kind := "players" if str(view.get("hub_kind", "clubs")) == "players" else "clubs"
	if kind == "players":
		y = _chips(items, vp, y, _prefixed(view.get("hub_positions", []), "statspos:",
			true), touch)
	var meaning := str(view.get("hub_meaning", ""))
	if meaning != "":
		y = _note(items, y, vp.x - MARGIN * 2.0, meaning)
	var focus := _table(items, vp, view, y, touch,
		"PLAYER" if kind == "players" else "CLUB")
	return {"y": y, "focus": focus}


static func _prefixed(options: Array, prefix: String, positions: bool = false) -> Array:
	var out: Array = []
	for raw in options:
		var option: Dictionary = raw
		var opt_id := str(option.get("id", ""))
		if positions and opt_id == "":
			opt_id = "all"
		out.append({"id": prefix + opt_id, "label": str(option.get("label", "")),
			"selected": bool(option.get("selected", false)),
			"disabled": bool(option.get("disabled", false))})
	return out


static func _chips(items: Array, vp: Vector2, top: float, options: Array,
		touch: bool) -> float:
	if options.is_empty():
		return top
	var h: float = chip_h(touch)
	var width := vp.x - MARGIN * 2.0
	var font: Font = UiTheme.bold()
	var x := MARGIN
	var row_y := top
	for raw in options:
		var option: Dictionary = raw
		var label := str(option.get("label", ""))
		var w: float = clampf(UiChrome.text_width(font, label, StatsBoard.CHIP_SIZE)
			+ 24.0, 44.0, width)
		if x > MARGIN and x + w > vp.x - MARGIN + 0.01:
			x = MARGIN
			row_y += h + CHIP_GAP
		items.append({"id": str(option.get("id", "")), "kind": "chip",
			"label": label, "selected": bool(option.get("selected", false)),
			"disabled": bool(option.get("disabled", false)),
			"rect": Rect2(x, row_y, w, h)})
		x += w + CHIP_GAP
	return row_y + h + CHIP_GAP


static func _table(items: Array, vp: Vector2, view: Dictionary, top: float, touch: bool,
		title: String) -> Rect2:
	var y := top
	var width := vp.x - MARGIN * 2.0
	var rows: Array = view.get("hub_rows", [])
	var available := bool(view.get("hub_available", false))
	var empty_note := str(view.get("hub_empty_note", ""))
	var compare_note := str(view.get("hub_compare_note", ""))
	if available:
		var head_h: float = chip_h(touch)
		var value_label := "VALUE ▼" if bool(view.get("hub_sort_desc", true)) else "VALUE ▲"
		items.append({"id": "statssort:value", "kind": "hubhead", "name_label": title,
			"value_label": value_label, "rect": Rect2(MARGIN, y, width, head_h)})
		y += head_h + ROW_GAP
	var row_h: float = UiChrome.tap_h(LeagueExtra.ROW_H, touch)
	var focus := Rect2()
	for raw in rows:
		var row: Dictionary = raw
		var box := Rect2(MARGIN, y, width, row_h)
		if title == "CLUB":
			var club_id := str(row.get("club_id", row.get("id", "")))
			items.append({"id": EntityLabel.club_door(club_id), "kind": "hubrow",
				"row": row, "player": false, "flag": EntityLabel.club_flag(club_id),
				"club_name": str(row.get("name", "")), "rect": box})
		else:
			items.append({"id": EntityLabel.player_door(str(row.get("id", ""))),
				"kind": "hubrow", "row": row, "player": true, "rect": box})
			var pclub := str(row.get("club_id", ""))
			if pclub != "":
				var bands: Dictionary = StatsBoardRows._hub_bands(width, true)
				var club_top := box.position.y + row_h * 0.5 + 2.0
				items.append({"id": EntityLabel.club_door(pclub), "kind": "",
					"nested": true, "rect": Rect2(MARGIN + float(bands["name_x"]),
						club_top, float(bands["name_w"]),
						maxf(row_h * 0.5 - 2.0, 0.0))})
		if bool(row.get("focus", false)):
			focus = box
		y += row_h + ROW_GAP
	if int(view.get("hub_total_pages", 0)) > 1:
		y += PAGER_GAP
		items.append_array(Pager.items(view, width, y, touch))
		y += Pager.chip_h(touch) + PAGER_AFTER
	if not rows.is_empty() and compare_note != "":
		y = _note(items, y, width, compare_note)
	elif rows.is_empty() and empty_note != "":
		y = _note(items, y, width, empty_note)
	items.append({"id": "", "kind": "", "rect": Rect2(MARGIN, y + TRAILING_AIR, 1.0, 0.0)})
	return focus


static func _note(items: Array, top: float, width: float, label: String) -> float:
	var h: float = SheetLane.line_h(SheetLane.NOTE_H, 6.0, UiTheme.medium(),
		SheetLane.NOTE_TEXT_SIZE)
	items.append({"id": "", "kind": "note", "label": label,
		"rect": Rect2(MARGIN, top, width, h)})
	return top + h + NOTE_AFTER
