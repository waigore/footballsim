class_name LeagueDetailSheet
extends RefCounted

const HEADER := LeagueChrome.HEADER
const BANNER_SIZE := &"caption"
const LINE_H := 16.0
const CARD_MIN := 460.0
const REGION_HEAD_H := 34.0
const CARD_PAD := 10.0
const CARD_GAP := 8.0
const CANCEL_W := 170.0
const CANCEL_H := 28.0
const BADGE_H := 18.0
const BADGE_PAD := 16.0

var hints := DateHints.new()
var names := InterestNames.new()
var board := LeagueDetailBoard.new()


static func banner_text(vp: Vector2, touch: bool) -> String:
	if touch or vp.x < 560.0:
		return "Changes apply at each league's next season boundary. " \
			+ "Custom-club leagues stay in Full."
	return "Changes take effect at each league's next season boundary. " \
		+ "Leagues hosting custom clubs stay in Full."


static func line_h() -> float:
	return ChromeRhythm.pitch(LINE_H, UiTheme.medium(), BANNER_SIZE, ChromeRhythm.ROW_PAD)


static func badge_h() -> float:
	return ChromeRhythm.pitch(BADGE_H, UiTypography.font(LeagueDetailBoard.CHIP_SIZE),
		LeagueDetailBoard.CHIP_SIZE, ChromeRhythm.ROW_PAD)


static func floor_top() -> float:
	return 6.0 + badge_h() + 2.0


func layout(vp: Vector2, view: Dictionary) -> Array:
	var touch := bool(view.get("touch", false))
	var pending_n := int(view.get("pending_count", 0))
	var items: Array = [LeagueExtra.back_item(touch)]
	items.append({"id": "detail:cancelall", "kind": "button",
		"label": "CANCEL ALL (%d)" % pending_n, "pinned": true,
		"disabled": pending_n <= 0, "primary": pending_n > 0,
		"rect": LeagueExtra.primary_rect(vp, CANCEL_W, touch)})
	var w := vp.x - 48.0
	var compact_mode := NationLabel.compact(w)
	var lh := line_h()
	var y := HEADER + 6.0
	for line in LeagueTableChrome.notice_lines(banner_text(vp, touch), UiTheme.medium(),
			w, BANNER_SIZE):
		items.append({"id": "", "kind": "caption", "label": str(line),
			"rect": Rect2(24.0, y, w, lh)})
		y += lh
	var error := str(view.get("error", ""))
	var status := error if error != "" else str(view.get("pending_summary", ""))
	for line in LeagueTableChrome.notice_lines(status, UiTheme.medium(), w, BANNER_SIZE):
		items.append({"id": "", "kind": "note",
			"tone": "danger" if error != "" else "soft",
			"label": str(line), "rect": Rect2(24.0, y, w, lh)})
		y += lh
	y += 6.0
	var floor_h: float = UiChrome.tap_h(FloorSelect.HEIGHT, touch)
	var chip_h: float = UiChrome.tap_h(CANCEL_H, touch)
	var head_h: float = UiChrome.tap_h(REGION_HEAD_H, touch)
	var open := str(view.get("floor_open", ""))
	var open_labels: Array = []
	var open_ids: Array = []
	var open_chosen := 0
	var anchor := Rect2()
	for raw in view.get("regions", []):
		var region: Dictionary = raw
		items.append({"id": "detail:fold:" + str(region["id"]), "kind": "region_head",
			"label": str(region["label"]).to_upper(),
			"summary": LeagueDetailView.region_summary(region),
			"expanded": bool(region["expanded"]), "rule_w": w,
			"rect": Rect2(24.0, y, w, head_h)})
		y += head_h + 8.0
		if not bool(region.get("expanded", true)):
			y += 4.0
			continue
		var nations: Array = region.get("nations", [])
		var cols := ResponsiveGrid.columns(w, CARD_MIN, 2)
		var cell_w := ResponsiveGrid.cell_width(w, cols, ResponsiveGrid.GUTTER)
		var col := 0
		var row_top := y
		var tallest := 0.0
		for raw_nation in nations:
			var nation: Dictionary = raw_nation
			if col == 0:
				row_top = y
				tallest = 0.0
			var x: float = ResponsiveGrid.cell_x(col, cols, cell_w, ResponsiveGrid.GUTTER,
				24.0)
			var rect := Rect2(x, row_top, cell_w,
				card_height(nation, floor_h, chip_h))
			items.append_array(nation_items(nation, rect, floor_h, chip_h,
				open == str(nation["country"]), compact_mode))
			if open == str(nation["country"]):
				anchor = floor_rect(rect, floor_h)
				open_labels = nation.get("labels", [])
				open_ids = nation.get("ids", [])
				open_chosen = int(nation.get("chosen", 0))
			tallest = maxf(tallest, rect.size.y)
			col += 1
			if col >= cols:
				y = row_top + tallest + CARD_GAP
				col = 0
		if col > 0:
			y = row_top + tallest + CARD_GAP
		y += 8.0
	if open != "" and anchor.size.y > 0.0 and not open_labels.is_empty():
		items.append(floor_list(open, anchor, open_labels, open_ids, open_chosen, vp, touch))
	board.size = Vector2(vp.x, maxf(vp.y, 1.0))
	board.settle(items)
	return items


static func floor_rect(rect: Rect2, floor_h: float) -> Rect2:
	return Rect2(rect.position.x + CARD_PAD, rect.position.y + floor_top(),
		rect.size.x - CARD_PAD * 2.0, floor_h)


static func card_height(nation: Dictionary, floor_h: float, chip_h: float) -> float:
	var lh := line_h()
	var h := floor_top() + floor_h + 4.0 + 8.0
	if str(nation.get("lock_reason", "")) != "":
		h += lh
	if bool(nation.get("has_pending", false)):
		h += maxf(chip_h, lh) + 2.0
	return h


static func nation_items(nation: Dictionary, rect: Rect2, floor_h: float, chip_h: float,
		open: bool, compact: bool) -> Array:
	var items: Array = [{"id": "", "kind": "panel", "locked": bool(nation.get("locked", false)),
		"rect": rect}]
	var badge := str(nation.get("badge", ""))
	var lh := line_h()
	var bh := badge_h()
	var badge_w: float = minf(
		ChromeRhythm.width(UiTheme.medium(), badge, LeagueDetailBoard.CHIP_SIZE) + BADGE_PAD,
		rect.size.x * 0.5)
	var badge_rect := Rect2(rect.end.x - CARD_PAD - badge_w, rect.position.y + 5.0,
		badge_w, bh)
	items.append({"id": "", "kind": "chip", "label": badge,
		"selected": str(nation.get("kind", "")) in ["full", "locked", "to_full"],
		"rect": badge_rect})
	var country := str(nation["country"])
	var title_rect := Rect2(rect.position.x + CARD_PAD, rect.position.y + 5.0,
		maxf(rect.size.x - CARD_PAD * 2.0 - badge_w - 8.0, 40.0), bh)
	var flag := NationLabel.flag_for(country)
	var lead := 0.0
	if flag != null:
		lead = EntityLabel.icon_size(title_rect.size.y).x + NationLabel.FLAG_GAP
	var shown := LeagueColumns.fit_name(NationLabel.text_for(country, compact),
		UiTheme.bold(), LeagueDetailBoard.TITLE_SIZE, maxf(title_rect.size.x - lead, 0.0))
	items.append({"id": "", "kind": "nation", "country": country, "compact": compact,
		"flag": flag, "label": shown, "rect": title_rect})
	var select := floor_rect(rect, floor_h)
	items.append({"id": "detail:floor:" + country, "kind": "floor",
		"options": nation.get("labels", []), "chosen": int(nation.get("chosen", 0)),
		"open": open, "rect": select})
	var note_y := select.end.y + 2.0
	var lock_reason := str(nation.get("lock_reason", ""))
	if lock_reason != "":
		items.append({"id": "", "kind": "note", "tone": "danger", "label": lock_reason,
			"rect": Rect2(rect.position.x + CARD_PAD, note_y,
				rect.size.x - CARD_PAD * 2.0, lh)})
		note_y += lh
	if bool(nation.get("has_pending", false)):
		items.append({"id": "", "kind": "note", "tone": "soft",
			"label": str(nation.get("pending_note", "")),
			"rect": Rect2(rect.position.x + CARD_PAD, note_y,
				maxf(rect.size.x - CARD_PAD * 2.0 - 96.0, 80.0), maxf(chip_h, lh))})
		items.append({"id": "detail:cancel:" + str(nation["country"]), "kind": "chip",
			"label": "CANCEL",
			"rect": Rect2(rect.end.x - CARD_PAD - 88.0, note_y, 88.0, chip_h)})
	return items


static func floor_list(country: String, anchor: Rect2, labels: Array, ids: Array,
		chosen: int, vp: Vector2, touch: bool) -> Dictionary:
	var fold: float = ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp)) - 4.0
	var panel := FloorListMetrics.place_for(anchor, vp, fold, labels.size(), touch)
	return {"id": "wlist:" + country, "kind": "floor_list", "label": "", "overlay": true,
		"pinned": true, "anchor": anchor, "options": labels, "touch": touch,
		"labels": labels, "ids": ids, "rect": panel, "nation": country, "chosen": chosen}


func detail_layer() -> Control:
	return board


func settle(items: Array, vp: Vector2) -> void:
	board.size = Vector2(vp.x, maxf(vp.y, 1.0))
	board.settle(items)

# gd-tools: no cover start


func draw_chrome(c: CanvasItem, vp: Vector2, fonts: Dictionary, view: Dictionary,
		hints_out: DateHints) -> void:
	var touch := bool(view.get("touch", false))
	var parts: Array = []
	if str(view.get("name", "")) != "":
		parts.append(str(view.get("name", "")))
	var label := str(view.get("day", ""))
	if label != "":
		parts.append(label)
	var right: float = LeagueExtra.primary_right(vp, CANCEL_W, touch)
	LeagueExtra.header(c, vp, fonts, "SIMULATION DETAIL",
		" · ".join(PackedStringArray(parts)), right, true, touch, false)
	var date := str(view.get("date", ""))
	if date != "" and label != "":
		hints_out.add(DateHints.strip(UiTheme.medium(), label, Vector2(24.0, 24.0),
			BANNER_SIZE), date)

# gd-tools: no cover end
