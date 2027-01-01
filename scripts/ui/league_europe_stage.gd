class_name LeagueEuropeStage
extends RefCounted


const HEADER := LeagueChrome.HEADER
const CHIP_H := 24.0
const TAB_H := 24.0
const TIE_H := 62.0
const TIE_TOUCH_H := 68.0
const ROW_H := 18.0
const ROW_TOUCH_H := 26.0


static func chip_height() -> float:
	return maxf(CHIP_H, ChromeRhythm.box_h(UiTypography.font(EuropeChromeParts.TAB_ON_SIZE),
		EuropeChromeParts.TAB_ON_SIZE) + 8.0)


static func tab_height() -> float:
	return maxf(TAB_H, ChromeRhythm.box_h(UiTypography.font(EuropeChromeParts.TAB_ON_SIZE),
		EuropeChromeParts.TAB_ON_SIZE) + 8.0)


static func row_height(touch: bool) -> float:
	var base_h: float = ROW_TOUCH_H if touch else ROW_H
	return maxf(base_h, ChromeRhythm.box_h(UiTypography.font(EuropeChromeParts.TABLE_NAME_SIZE),
		EuropeChromeParts.TABLE_NAME_SIZE) + 4.0)


static func tie_line(touch: bool) -> float:
	var font: Font = UiTypography.font(EuropeChromeParts.TIE_NAME_SIZE)
	return maxf(18.0 if touch else 16.0,
		ChromeRhythm.ascent(font, EuropeChromeParts.TIE_NAME_SIZE) + 5.0)


static func tie_step(touch: bool) -> float:
	var font: Font = UiTypography.font(EuropeChromeParts.TIE_NAME_SIZE)
	return maxf(20.0 if touch else 16.0,
		ChromeRhythm.box_h(font, EuropeChromeParts.TIE_NAME_SIZE) + 2.0)


static func tie_height(touch: bool) -> float:
	var name_font: Font = UiTypography.font(EuropeChromeParts.TIE_NAME_SIZE)
	var tail_font: Font = UiTypography.font(EuropeChromeParts.TIE_TAIL_SIZE)
	var second: float = tie_line(touch) + tie_step(touch)
	var used: float = 8.0 + ChromeRhythm.ascent(tail_font, EuropeChromeParts.TIE_TAIL_SIZE) \
		+ second + ChromeRhythm.descent(name_font, EuropeChromeParts.TIE_NAME_SIZE) + 6.0
	return UiChrome.tap_h(maxf(TIE_TOUCH_H if touch else TIE_H, used), touch)

var cache := {}
var hints := DateHints.new()
var names := InterestNames.new()
var board := EuropeStageBoard.new()


func layout(vp: Vector2, view: Dictionary) -> Array:
	var touch := bool(view.get("touch", false))
	var width := vp.x - 48.0
	var items: Array = []
	var y := HEADER + 6.0
	if bool(view.get("fast_notice", false)):
		items.append({"id": "", "kind": "note",
			"label": LeagueColumns.fit_name(LeagueTableChrome.fast_notice(vp),
				UiTypography.font(&"caption"), &"caption", width),
			"rect": Rect2(24.0, y, width, 18.0)})
		y += 24.0
	items.append_array(_comps(vp, view, y, touch))
	y += UiChrome.tap_h(chip_height(), touch) + 6.0
	items.append_array(_tabs(vp, view, y, touch))
	y += UiChrome.tap_h(tab_height(), touch) + 8.0
	var draw_round := str(view.get("draw_round", ""))
	var comp := str(view.get("comp", ""))
	var chip_y := y
	var chipped := false
	var chip_px: float = UiChrome.tap_h(chip_height(), touch)
	if comp != "":
		items.append({"id": "rules:competition:" + comp, "kind": "chip",
			"label": "QUALIFICATION", "rect": Rect2(24.0, chip_y, minf(168.0, width * 0.46),
				chip_px)})
		chipped = true
	if draw_round != "":
		items.append({"id": "europe:draw:%s:%s" % [str(view.get("comp", "")), draw_round],
			"kind": "chip", "label": "DRAW", "selected": false,
			"rect": Rect2(vp.x - 24.0 - 76.0, chip_y, 76.0, chip_px)})
		chipped = true
	if chipped:
		y += chip_px + 6.0
	var tab := str(view.get("tab", ""))
	if tab == "table":
		items.append_array(LeagueEuropeTable.layout(vp, view, y))
	elif tab == "bracket":
		items.append_array(_rounds(vp, view, view.get("bracket", []), "BRACKET", y, touch))
	elif tab == "entrants":
		items.append_array(_entrants(vp, view, y, touch))
	elif tab == "rankings":
		items.append_array(_rankings(vp, view, y, touch))
	else:
		items.append_array(_rounds(vp, view, view.get("qualifying", []), "QUALIFYING", y, touch))
	items.append(LeagueExtra.back_item(touch))
	board.view = view
	board.names = names
	names.clear()
	board.size = vp
	board.settle(items)
	return items


func _comps(vp: Vector2, view: Dictionary, y: float, touch: bool) -> Array:
	var width := vp.x - 48.0
	var comps: Array = view.get("comps", [])
	var out: Array = []
	var count := maxi(comps.size(), 1)
	var gap := 8.0
	var w: float = minf(140.0, (width - gap * float(count - 1)) / float(count))
	for i in range(comps.size()):
		var comp: Dictionary = comps[i]
		out.append({"id": "europe:comp:" + str(comp.get("id", "")), "kind": "chip",
			"label": str(comp.get("short", "")), "selected": str(comp.get("id", "")) == str(view.get("comp", "")),
			"rect": Rect2(24.0 + float(i) * (w + gap), y, w, UiChrome.tap_h(chip_height(), touch))})
	return out


func _tabs(vp: Vector2, view: Dictionary, y: float, touch: bool) -> Array:
	var width := vp.x - 48.0
	var tabs: Array = view.get("tabs", [])
	var out: Array = []
	var gap := 8.0
	var w: float = minf(160.0, (width - gap * float(maxi(tabs.size() - 1, 1))) / float(maxi(tabs.size(), 1)))
	for i in range(tabs.size()):
		var tab: Dictionary = tabs[i]
		out.append({"id": "europe:tab:" + str(tab.get("id", "")), "kind": "tab",
			"label": str(tab.get("label", "")), "selected": str(tab.get("id", "")) == str(view.get("tab", "")),
			"rect": Rect2(24.0 + float(i) * (w + gap), y, w, UiChrome.tap_h(tab_height(), touch))})
	return out


func _rounds(vp: Vector2, view: Dictionary, rounds: Array, empty_label: String, y: float,
		touch: bool) -> Array:
	var out: Array = []
	var width := vp.x - 48.0
	if rounds.is_empty():
		out.append({"id": "", "kind": "note", "label": "NO %s TIES YET" % empty_label,
			"rect": Rect2(24.0, y, width, 20.0)})
		return out
	var grid := ResponsiveGrid.layout(vp)
	var cols := int(grid["cols"])
	var xs: Array = grid["xs"]
	var cell_w := float(grid["cell_w"])
	var gutter := float(grid["gutter"])
	var show := rounds
	if touch:
		var selected := str(view.get("round", ""))
		if not _has_round(rounds, selected):
			selected = str((rounds[0] as Dictionary).get("id", ""))
		var gap := 6.0
		var w: float = minf(120.0, (width - gap * float(maxi(rounds.size() - 1, 1)))
			/ float(maxi(rounds.size(), 1)))
		for i in range(rounds.size()):
			var row: Dictionary = rounds[i]
			out.append({"id": "europe:round:" + str(row.get("id", "")), "kind": "tab",
				"label": LeagueEurope.badge(str(row.get("id", ""))),
				"selected": str(row.get("id", "")) == selected,
				"rect": Rect2(24.0 + float(i) * (w + gap), y, w,
					UiChrome.tap_h(tab_height(), touch))})
		y += UiChrome.tap_h(tab_height(), touch) + 8.0
		for row in rounds:
			if str(row.get("id", "")) == selected:
				show = [row]
		out.append_array(_column(float(xs[0]), y, cell_w, show[0] as Dictionary, touch))
		return out
	var tie_h: float = TIE_TOUCH_H if touch else TIE_H
	var start := 0
	while start < show.size():
		var count := mini(cols, show.size() - start)
		var tallest := 0.0
		for j in range(count):
			var round: Dictionary = show[start + j]
			out.append_array(_column(float(xs[j]), y, cell_w, round, touch))
			tallest = maxf(tallest, 24.0 + float((round.get("ties", []) as Array).size())
				* (tie_h + 6.0))
		y += tallest + gutter
		start += cols
	return out


static func _has_round(rounds: Array, round_id: String) -> bool:
	for row in rounds:
		if str((row as Dictionary).get("id", "")) == round_id:
			return true
	return false


func _rankings(vp: Vector2, view: Dictionary, y: float, touch: bool) -> Array:
	var out: Array = []
	var width := vp.x - 48.0
	var rows: Array = view.get("rankings", [])
	y += 22.0
	if rows.is_empty():
		out.append({"id": "", "kind": "note", "label": "NO COEFFICIENT LEDGER YET",
			"rect": Rect2(24.0, y, width, 20.0)})
		y += 22.0
	else:
		out.append({"id": "", "kind": "eu_group",
			"label": "RANK · ASSOCIATION · FIVE-SEASON · THIS SEASON · PLACES N+1 · N+2",
			"rect": Rect2(24.0, y, width, 18.0)})
		y += 22.0
		var row_h: float = row_height(touch)
		for i in range(rows.size()):
			var row: Dictionary = rows[i]
			out.append({"id": "europe:rank:" + str(row.get("association", "")),
				"kind": "eu_rank", "row": row,
				"rect": Rect2(24.0, y + float(i) * row_h, width, row_h - 1.0)})
		y += float(rows.size()) * row_h
	out.append({"id": "statjump:club.uefa_five_year:continent", "kind": "door",
		"label": "VIEW LEADERBOARD", "rect": Rect2(24.0, y + 12.0, minf(280.0, width), 44.0)})
	return out


func _entrants(vp: Vector2, view: Dictionary, y: float, touch: bool) -> Array:
	var out: Array = []
	var width := vp.x - 48.0
	var rows: Array = view.get("entrants", [])
	if rows.is_empty():
		out.append({"id": "", "kind": "note", "label": "NO ENTRANTS YET",
			"rect": Rect2(24.0, y, width, 20.0)})
		return out
	var caption := str(view.get("entrants_caption", ""))
	if caption != "":
		out.append({"id": "", "kind": "eu_caption", "label": caption,
			"rect": Rect2(24.0, y, width, 18.0)})
		y += 22.0
	var grid := ResponsiveGrid.layout(vp)
	var cols := int(grid["cols"])
	var xs: Array = grid["xs"]
	var cell_w := float(grid["cell_w"])
	var row_h: float = UiChrome.tap_h(row_height(false), touch)
	var round := ""
	var col := 0
	var row_top := y
	for row in rows:
		var rid := str((row as Dictionary).get("round", ""))
		if rid != round:
			if col > 0:
				y = row_top + row_h + 6.0
				col = 0
			round = rid
			out.append({"id": "", "kind": "eu_group",
				"label": "%s · %d CLUBS" % [LeagueEurope.badge(rid), _in_round(rows, rid)],
				"rect": Rect2(24.0, y, width, 18.0)})
			y += 22.0
			row_top = y
		if col == 0:
			row_top = y
		out.append({"id": EntityLabel.club_door(str((row as Dictionary).get("club", ""))),
			"kind": "eu_entrant", "row": row,
			"rect": Rect2(float(xs[col]), row_top, cell_w, row_h)})
		col += 1
		if col >= cols:
			col = 0
			y = row_top + row_h + 6.0
	if col > 0:
		y = row_top + row_h + 6.0
	for raw_note in view.get("entrants_notes", []):
		out.append({"id": "", "kind": "note", "label": str(raw_note),
			"rect": Rect2(24.0, y, width, 18.0)})
		y += 22.0
	return out


static func _in_round(rows: Array, round_id: String) -> int:
	var count := 0
	for row in rows:
		if str((row as Dictionary).get("round", "")) == round_id:
			count += 1
	return count


func _column(x: float, y: float, w: float, round: Dictionary, touch: bool) -> Array:
	var out: Array = []
	out.append({"id": "", "kind": "eu_col", "round": round,
		"rect": Rect2(x, y, w, 20.0)})
	var top := y + 24.0
	var h: float = tie_height(touch)
	for tie in round.get("ties", []):
		var id := ""
		if bool((tie as Dictionary).get("played", false)):
			id = "match:" + str((tie as Dictionary).get("report_leg", ""))
		else:
			id = "fixture:" + str((tie as Dictionary).get("fixture", ""))
		out.append({"id": id, "kind": "eu_tie", "tie": tie,
			"rect": Rect2(x, top, w, h)})
		out.append_array(_names(Rect2(x, top, w, h), tie, touch))
		var badge := LeagueEuropeTies.drop_label(tie.get("drop", {}))
		var target := str((tie.get("drop", {}) as Dictionary).get("to", ""))
		if badge == "":
			badge = LeagueEuropeTies.arrival_label(tie.get("arrival", {}))
			target = str((tie.get("arrival", {}) as Dictionary).get("competition", ""))
		if badge != "" and target != "":
			var bw: float = UiChrome.text_width(UiTypography.font(&"caption"), badge, &"caption")
			var badge_h: float = maxf(12.0, float(UiTypography.size(&"caption")) + 2.0)
			out.append({"id": "europe:comp:" + target, "kind": "eu_badge",
				"rect": Rect2(x + w - 8.0 - bw, top + h - maxf(16.0, badge_h + 4.0), bw,
				badge_h)})
		top += h + 6.0
	return out


func _names(rect: Rect2, tie: Dictionary, touch: bool) -> Array:
	var out: Array = []
	var line: float = rect.position.y + tie_line(touch)
	var step: float = tie_step(touch)
	for side in ["home", "away"]:
		var club := str(tie.get(side, ""))
		if club == "":
			continue
		var name := str(tie.get(side + "_name", club))
		var room: float = maxf(rect.size.x - 80.0, 40.0)
		var name_font: Font = UiTypography.font(EuropeChromeParts.TIE_NAME_SIZE)
		var name_px: float = float(UiTypography.size(EuropeChromeParts.TIE_NAME_SIZE))
		var sized: String = LeagueColumns.fit_name(name, name_font,
			EuropeChromeParts.TIE_NAME_SIZE, room)
		var w: float = UiChrome.text_width(name_font, sized, EuropeChromeParts.TIE_NAME_SIZE)
		out.append({"id": EntityLabel.club_door(club), "kind": "eu_name", "club": club,
			"rect": Rect2(rect.position.x + 8.0, line - name_px * 1.1, minf(w + 20.0, room),
				name_px + 2.0)})
		line += step
	return out


# gd-tools: no cover start


func draw_chrome(c: CanvasItem, vp: Vector2, fonts: Dictionary, view: Dictionary,
		_hints_out: DateHints) -> void:
	var touch := bool(view.get("touch", false))
	var comp := str(view.get("short", ""))
	var caption := str(view.get("stage", ""))
	if str(view.get("detail", "full")) == "fast":
		caption = "FAST SIM  ·  " + caption
	LeagueExtra.header(c, vp, fonts, "EUROPE · " + comp, caption, 0.0, true, touch)

func stage_layer() -> Control:
	return board

static func _legs(tie: Dictionary) -> String:
	var parts: Array = []
	for leg in tie.get("legs", []):
		var row: Dictionary = leg
		if not bool(row.get("played", false)):
			continue
		parts.append("%d–%d" % [int(row.get("home_goals", 0)), int(row.get("away_goals", 0))])
	return "  ·  ".join(PackedStringArray(parts))


static func _status(tie: Dictionary) -> String:
	if bool(tie.get("played", false)):
		return ChromeRhythm.PLAY
	return "WATCH" if int(tie.get("watched", 0)) == 1 else "AUTO"

# gd-tools: no cover end
