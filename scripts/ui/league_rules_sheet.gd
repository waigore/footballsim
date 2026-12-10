class_name LeagueRulesSheet
extends RefCounted


const HEADER := LeagueChrome.HEADER
const CAPTION_H := 22.0
const ROW_H := 46.0
const ROW_TOUCH_H := 62.0
const HEAD_H := 20.0
const CHIP_H := 28.0
const STEP_W := 44.0

var hints := DateHints.new()
var board := RulesBoard.new()


func view(screen) -> Dictionary:
	var state: Dictionary = screen.state.rules
	var target := str(state.get("target", ""))
	if target == "" and screen.season != null and screen.season.save != null:
		target = str(screen.season.save.actives[0]) if not screen.season.save.actives.is_empty() \
			else "PL"
	var described: Dictionary = CompetitionProjectionRules.describe(screen.season, target)
	var overrides := _overrides(state)
	var projected: Dictionary = CompetitionProjection.project(screen.season, target, overrides)
	return {
		"described": described,
		"projected": projected,
		"target": target,
		"focus": str(state.get("club_id", "")),
		"rank": int(state.get("rank", 0)),
		"cups": (state.get("cups", {}) as Dictionary).duplicate(),
		"playoff": str(state.get("playoff", "")),
		"what_if": not overrides.is_empty(),
		"touch": bool(screen.touch),
	}


func _overrides(state: Dictionary) -> Dictionary:
	var out := {}
	if str(state.get("club_id", "")) != "" and int(state.get("rank", 0)) > 0:
		out["club_id"] = str(state["club_id"])
		out["rank"] = int(state["rank"])
	if not (state.get("cups", {}) as Dictionary).is_empty():
		out["cups"] = (state["cups"] as Dictionary).duplicate()
	if str(state.get("playoff", "")) != "":
		out["europe_playoff"] = str(state["playoff"])
	return out


func layout(vp: Vector2, view_data: Dictionary) -> Array:
	var touch := bool(view_data.get("touch", false))
	var described: Dictionary = view_data.get("described", {})
	var projected: Dictionary = view_data.get("projected", {})
	var width := vp.x - 48.0
	var items: Array = []
	items.append(LeagueExtra.back_item(touch))
	var y := HEADER + 10.0
	items.append(_caption("RULES & BERTHS", width, y))
	y += CAPTION_H
	y = _rules_lines(items, described, width, y)
	y += 6.0
	y = _berths(items, described, width, y, view_data)
	y += 6.0
	y = _what_if(items, view_data, width, y, touch)
	y = _outcomes(items, projected, width, y, view_data, touch)
	if bool(projected.get("ok", false)) == false:
		items.append({"id": "", "kind": "empty",
			"label": "NO TABLE TO PROJECT FOR THIS COMPETITION",
			"rect": Rect2(24.0, y, width, 20.0)})
	return items


func _caption(label: String, width: float, y: float) -> Dictionary:
	return {"id": "", "kind": "caption", "label": label, "rect": Rect2(24.0, y, width, 16.0)}


func _note(items: Array, label: String, width: float, y: float) -> float:
	items.append({"id": "", "kind": "note", "label": label, "rect": Rect2(24.0, y, width, 16.0)})
	return y + 15.0


func _rules_lines(items: Array, described: Dictionary, width: float, y: float) -> float:
	var points: Dictionary = described.get("points", {})
	y = _note(items, "WIN %d · DRAW %d" % [int(points.get("win", 3)), int(points.get("draw", 1))],
		width, y)
	var chain: Array = described.get("tiebreakers", [])
	y = _note(items, "TIEBREAK · " + " › ".join(PackedStringArray(chain)), width, y)
	var structure: Dictionary = described.get("structure", {})
	var shape := "%d CLUBS · %d MATCHDAYS" % [int(structure.get("clubs", 0)),
		int(structure.get("matchdays", 0))]
	if int(structure.get("groups", 1)) > 1:
		shape += " · %d GROUPS" % int(structure.get("groups", 1))
	y = _note(items, shape, width, y)
	for line in described.get("special", []):
		y = _note(items, str(line), width, y)
	for banner in described.get("banners", []):
		y = _note(items, "BANNER · " + str(banner), width, y)
	return y


func _berths(items: Array, described: Dictionary, width: float, y: float,
		view_data: Dictionary) -> float:
	var continental: Dictionary = described.get("continental", {})
	var conmebol: Dictionary = described.get("conmebol", {})
	var slots: Array = continental.get("slots", [])
	if not slots.is_empty():
		items.append(_caption("CONTINENTAL SLOTS · SEASON +%d" % int(continental.get("effective", 1)),
			width, y))
		y += CAPTION_H
		for slot in slots:
			y = _note(items, str(slot), width, y)
		for note in continental.get("notes", []):
			y = _note(items, str(note), width, y)
	if not conmebol.is_empty():
		items.append(_caption("CONMEBOL", width, y))
		y += CAPTION_H
		for note in conmebol.get("notes", []):
			y = _note(items, str(note), width, y)
	var entrants: Array = described.get("entrants", [])
	if not entrants.is_empty():
		items.append(_caption("CURRENT ENTRANTS", width, y))
		y += CAPTION_H
		for row in entrants:
			var entry: Dictionary = row
			y = _note(items, "%s · %s · %s" % [str(entry.get("name", "")),
				str(entry.get("competition", "")), str(entry.get("round_label", ""))], width, y)
	return y


func _what_if(items: Array, view_data: Dictionary, width: float, y: float,
		touch: bool) -> float:
	var focus := str(view_data.get("focus", ""))
	var rank := int(view_data.get("rank", 0))
	var label := "AS IT STANDS"
	if focus != "":
		label = "WHAT-IF · %s AT %d" % [LeagueUefa.club_name(focus), rank]
	items.append(_caption(label, width, y))
	y += CAPTION_H
	var chip_h: float = UiChrome.tap_h(CHIP_H, touch)
	var x := 24.0
	items.append({"id": "rules:rank:down", "kind": "chip", "label": "−",
		"rect": Rect2(x, y, STEP_W, chip_h)})
	x += STEP_W + 4.0
	items.append({"id": "", "kind": "chip", "label": "FINISH %d" % maxi(rank, 1),
		"selected": true, "rect": Rect2(x, y, 108.0, chip_h)})
	x += 108.0 + 4.0
	items.append({"id": "rules:rank:up", "kind": "chip", "label": "+",
		"rect": Rect2(x, y, STEP_W, chip_h)})
	x += STEP_W + 10.0
	items.append({"id": "rules:reset", "kind": "chip", "label": "RESET",
		"selected": bool(view_data.get("what_if", false)),
		"rect": Rect2(x, y, minf(90.0, maxf(width - (x - 24.0), 50.0)), chip_h)})
	y += chip_h + 6.0
	y = _cup_chips(items, view_data, width, y, touch)
	if focus == "":
		y = _note(items, "TAP A CLUB ROW TO FOCUS IT", width, y)
	else:
		y = _note(items, "TAP A CLUB ROW TO FOCUS · THE RANK STEPS INSIDE ITS GROUP", width, y)
	return y + 2.0


func _cup_chips(items: Array, view_data: Dictionary, width: float, y: float,
		touch: bool) -> float:
	var target := str(view_data.get("target", ""))
	var iso := CompetitionProjection.iso_of(target)
	if iso == "":
		return y
	var cups: Dictionary = view_data.get("cups", {})
	var chip_h: float = UiChrome.tap_h(CHIP_H, touch)
	var per_iso: Dictionary = LeagueEuropePicks.CUP_BY_ASSOCIATION.get(iso, {})
	var x := 24.0
	for key in per_iso.keys():
		var cup := str(per_iso[key])
		var mode := str(cups.get(cup, ""))
		var suffix := "TOP SPOTS"
		if mode == "focus":
			suffix = "FOCUS WINS"
		elif mode == "outside":
			suffix = "OUTSIDE WINS"
		var label := "%s · %s" % [str(LeagueEuropePicks.CUP_NAMES.get(cup, cup)), suffix]
		var w: float = minf(232.0, width * 0.62)
		if x + w > 24.0 + width:
			x = 24.0
			y += chip_h + 6.0
		items.append({"id": "rules:cup:" + cup, "kind": "chip", "label": label,
			"selected": mode != "", "rect": Rect2(x, y, w, chip_h)})
		x += w + 6.0
	if target == "ER":
		var playoff := str(view_data.get("playoff", ""))
		var label := "ECL PLAY-OFF · %s" % ("FOCUS WINS" if playoff == "focus" else "OTHER CLUB")
		var w := minf(232.0, width * 0.62)
		if x + w > 24.0 + width:
			x = 24.0
			y += chip_h + 6.0
		items.append({"id": "rules:playoff", "kind": "chip", "label": label,
			"selected": playoff != "", "rect": Rect2(x, y, w, chip_h)})
		x += w + 6.0
	if x > 24.0:
		y += chip_h + 6.0
	return y


func _outcomes(items: Array, projected: Dictionary, width: float, y: float,
		view_data: Dictionary, touch: bool) -> float:
	var rows: Array = projected.get("rows", [])
	items.append(_caption("PROJECTED OUTCOMES", width, y))
	y += CAPTION_H - 2.0
	items.append({"id": "", "kind": "rules_head", "sticky": true,
		"rect": Rect2(24.0, y, width, HEAD_H)})
	y += HEAD_H + 2.0
	var row_h: float = ROW_TOUCH_H if touch else ROW_H
	var focus := str(view_data.get("focus", ""))
	for row in rows:
		var entry: Dictionary = row
		entry["club_name"] = str(entry.get("name", ""))
		items.append({"id": "rules:focus:" + str(entry.get("club_id", "")),
			"kind": "rules_row", "row": entry,
			"flag": EntityLabel.club_flag(str(entry.get("club_id", ""))),
			"focused": str(entry.get("club_id", "")) == focus,
			"rect": Rect2(24.0, y, width, row_h - 2.0)})
		y += row_h
	var notes: Array = projected.get("notes", [])
	for note in notes:
		y = _note(items, str(note), width, y + 2.0)
	for banner in projected.get("banners", []):
		y = _note(items, "BANNER · " + str(banner), width, y)
	return y


func rules_layer() -> Control:
	return board


func settle(items: Array, vp: Vector2) -> void:
	board.size = Vector2(vp.x, maxf(vp.y, 1.0))
	board.settle(items)

# gd-tools: no cover start


func draw_chrome(c: CanvasItem, vp: Vector2, fonts: Dictionary, view_data: Dictionary,
		hints_out: DateHints) -> void:
	var described: Dictionary = view_data.get("described", {})
	var title := str(described.get("title", "COMPETITION RULES"))
	var subtitle := str(described.get("subtitle", ""))
	LeagueExtra.header(c, vp, fonts, title, subtitle + " · RULES", 0.0, true,
		bool(view_data.get("touch", false)))

# gd-tools: no cover end
