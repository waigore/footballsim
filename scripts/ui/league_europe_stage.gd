class_name LeagueEuropeStage
extends RefCounted


const HEADER := LeagueChrome.HEADER
const CHIP_H := 24.0
const TAB_H := 24.0
const COL_W := 300.0
const COL_MIN := 256.0
const COL_GAP := 10.0
const TIE_H := 62.0
const TIE_TOUCH_H := 68.0
const ROW_H := 18.0
const ROW_TOUCH_H := 26.0

var cache := {}
var hints := DateHints.new()
var names := InterestNames.new()
var board := EuropeStageBoard.new()


func layout(vp: Vector2, view: Dictionary) -> Array:
	var touch := bool(view.get("touch", false))
	var width := vp.x - 48.0
	var items: Array = []
	var y := HEADER + 6.0
	items.append_array(_comps(vp, view, y, touch))
	y += CHIP_H + 6.0
	items.append_array(_tabs(vp, view, y, touch))
	y += TAB_H + 8.0
	var draw_round := str(view.get("draw_round", ""))
	var comp := str(view.get("comp", ""))
	var chip_y := y
	var chipped := false
	var chip_px: float = UiChrome.tap_h(CHIP_H, touch)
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
			"rect": Rect2(24.0 + float(i) * (w + gap), y, w, UiChrome.tap_h(CHIP_H, touch))})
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
			"rect": Rect2(24.0 + float(i) * (w + gap), y, w, UiChrome.tap_h(TAB_H, touch))})
	return out


func _rounds(vp: Vector2, view: Dictionary, rounds: Array, empty_label: String, y: float,
		touch: bool) -> Array:
	var out: Array = []
	var width := vp.x - 48.0
	if rounds.is_empty():
		out.append({"id": "", "kind": "note", "label": "NO %s TIES YET" % empty_label,
			"rect": Rect2(24.0, y, width, 20.0)})
		return out
	var show := rounds
	var selected := ""
	if touch:
		selected = str(view.get("round", ""))
		if not _has_round(rounds, selected):
			selected = str((rounds[0] as Dictionary).get("id", ""))
		var gap := 6.0
		var w: float = minf(120.0, (width - gap * float(maxi(rounds.size() - 1, 1))) / float(maxi(rounds.size(), 1)))
		for i in range(rounds.size()):
			var row: Dictionary = rounds[i]
			out.append({"id": "europe:round:" + str(row.get("id", "")), "kind": "tab",
				"label": LeagueEurope.badge(str(row.get("id", ""))),
				"selected": str(row.get("id", "")) == selected,
				"rect": Rect2(24.0 + float(i) * (w + gap), y, w, UiChrome.tap_h(TAB_H, touch))})
		y += UiChrome.tap_h(TAB_H, touch) + 8.0
		for row in rounds:
			if str(row.get("id", "")) == selected:
				show = [row]
	var col_w: float = minf(vp.x - 48.0, 380.0) if touch \
		else clampf((width - COL_GAP * float(maxi(rounds.size() - 1, 0))) / float(maxi(rounds.size(), 1)), COL_MIN, COL_W)
	var x := 24.0
	for round in show:
		out.append_array(_column(x, y, col_w, round, touch))
		x += col_w + COL_GAP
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
	if rows.is_empty():
		out.append({"id": "", "kind": "note", "label": "NO COEFFICIENT LEDGER YET",
			"rect": Rect2(24.0, y, width, 20.0)})
		return out
	out.append({"id": "", "kind": "eu_group",
		"label": "RANK · ASSOCIATION · FIVE-SEASON · THIS SEASON · PLACES N+1 · N+2",
		"rect": Rect2(24.0, y, width, 18.0)})
	y += 22.0
	var row_h: float = ROW_TOUCH_H if touch else ROW_H
	for i in range(rows.size()):
		var row: Dictionary = rows[i]
		out.append({"id": "europe:rank:" + str(row.get("association", "")),
			"kind": "eu_rank", "row": row,
			"rect": Rect2(24.0, y + float(i) * row_h, width, row_h - 1.0)})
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
	var row_h: float = ROW_TOUCH_H if touch else ROW_H
	var round := ""
	for row in rows:
		var rid := str((row as Dictionary).get("round", ""))
		if rid != round:
			round = rid
			out.append({"id": "", "kind": "eu_group",
				"label": "%s · %d CLUBS" % [LeagueEurope.badge(rid), _in_round(rows, rid)],
				"rect": Rect2(24.0, y, width, 18.0)})
			y += 22.0
		out.append({"id": EntityLabel.club_door(str((row as Dictionary).get("club", ""))),
			"kind": "eu_entrant", "row": row, "rect": Rect2(24.0, y, width, row_h)})
		y += row_h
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
	var h: float = TIE_TOUCH_H if touch else TIE_H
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
			var bw: float = UiChrome.text_width(UiChrome.fonts()["bold"], badge, 8)
			out.append({"id": "europe:comp:" + target, "kind": "eu_badge",
				"rect": Rect2(x + w - 8.0 - bw, top + h - 16.0, bw, 12.0)})
		top += h + 6.0
	return out


func _names(rect: Rect2, tie: Dictionary, touch: bool) -> Array:
	var out: Array = []
	var line: float = rect.position.y + (18.0 if touch else 16.0)
	var step: float = 20.0 if touch else 16.0
	for side in ["home", "away"]:
		var club := str(tie.get(side, ""))
		if club == "":
			continue
		var name := str(tie.get(side + "_name", club))
		var room: float = rect.size.x - 80.0
		var sized: String = LeagueColumns.fit_name(name, UiChrome.fonts()["bold"], 11, room)
		var w: float = UiChrome.text_width(UiChrome.fonts()["bold"], sized, 11)
		out.append({"id": EntityLabel.club_door(club), "kind": "eu_name", "club": club,
			"rect": Rect2(rect.position.x + 8.0, line - 11.0, w + 20.0, 13.0)})
		line += step
	return out


# gd-tools: no cover start


func draw_chrome(c: CanvasItem, vp: Vector2, fonts: Dictionary, view: Dictionary,
		_hints_out: DateHints) -> void:
	var touch := bool(view.get("touch", false))
	var comp := str(view.get("short", ""))
	var caption := str(view.get("stage", ""))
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
