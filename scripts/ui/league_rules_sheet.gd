class_name LeagueRulesSheet
extends RefCounted


const HEADER := LeagueChrome.HEADER
const CAPTION_H := 22.0
const ROW_H := 42.0
const ROW_TOUCH_H := 58.0
const HEAD_H := 24.0
const CHIP_H := 28.0
const STEP_W := 44.0


static func chip_h(touch: bool) -> float:
	return UiChrome.tap_h(maxf(CHIP_H,
		ceilf(ChromeRhythm.box_h(UiTheme.bold(), RulesBoard.CHIP_SIZE)) + 8.0), touch)

var hints := DateHints.new()
var board := RulesBoard.new()
var names := InterestNames.new()
var _items: Array = []


func view(screen: Object) -> Dictionary:
	var state: Dictionary = screen.state.rules
	var target := str(state.get("target", ""))
	if target == "" and screen.season != null and screen.season.save != null:
		target = str(screen.season.save.actives[0]) if not screen.season.save.actives.is_empty() \
			else "PL"
	var described: Dictionary = CompetitionProjectionRules.describe(screen.season, target)
	var overrides := _overrides(state)
	var projected := CompetitionProjection.project(screen.season, target, overrides)
	_apply_u23_notes(projected)
	return {
		"described": described,
		"projected": projected,
		"target": target,
		"focus": str(state.get("club_id", "")),
		"rank": int(state.get("rank", 0)),
		"active": not overrides.is_empty(),
		"cups": (state.get("cups", {}) as Dictionary).duplicate(),
		"playoff": str(state.get("playoff", "")),
		"touch": bool(screen.touch),
	}


func _apply_u23_notes(projected: Dictionary) -> void:
	var notes: Array = (projected.get("notes", []) as Array).duplicate()
	for raw in projected.get("rows", []):
		var row: Dictionary = raw
		if str(row.get("label", "")) != "U23 · NO PROMOTION":
			continue
		var reason := str(row.get("reason", ""))
		if reason != "" and not notes.has(reason):
			notes.append(reason)
	projected["notes"] = notes


func _overrides(state: Dictionary) -> Dictionary:
	var out := {}
	if bool(state.get("active", false)) and str(state.get("club_id", "")) != "" \
			and int(state.get("rank", 0)) > 0:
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
	var grid := ResponsiveGrid.layout(vp)
	var cols := int(grid["cols"])
	var xs: Array = grid["xs"]
	var cell_w := float(grid["cell_w"])
	var gutter := float(grid["gutter"])
	var y := HEADER + 10.0
	var blocks: Array = ["rules"]
	var continental: Dictionary = described.get("continental", {})
	if not (continental.get("slots", []) as Array).is_empty():
		blocks.append("continental")
	if not (described.get("conmebol", {}) as Dictionary).is_empty():
		blocks.append("conmebol")
	if not (described.get("entrants", []) as Array).is_empty():
		blocks.append("entrants")
	var count := blocks.size()
	for start in range(0, count, cols):
		var top := y
		var bottom := y
		for offset in range(cols):
			var index := start + offset
			if index >= count:
				break
			var box_x: float = float(xs[offset])
			var used := top
			match str(blocks[index]):
				"rules":
					used = _rules_block(items, described, box_x, cell_w, top)
				"continental":
					used = _continental_block(items, described, box_x, cell_w, top)
				"conmebol":
					used = _conmebol_block(items, described, box_x, cell_w, top)
				"entrants":
					used = _entrants_block(items, described, box_x, cell_w, top)
			bottom = maxf(bottom, used)
		y = bottom + gutter
	y += 6.0
	y = _what_if(items, view_data, width, y, touch)
	y = _outcomes(items, projected, width, y, view_data, touch)
	if bool(projected.get("ok", false)) == false:
		items.append({"id": "", "kind": "empty",
			"label": "NO TABLE TO PROJECT FOR THIS COMPETITION",
			"rect": Rect2(24.0, y, width, 20.0)})
	_items = items
	board.size = Vector2(vp.x, maxf(vp.y, 1.0))
	names.clear()
	board.settle(items)
	for zone in board.name_zones():
		names.add(zone["rect"] as Rect2, str(zone["club_id"]))
	return items


func rules_layer() -> Control:
	return board


func settle(_items: Array, _vp: Vector2) -> void:
	_reboard.call_deferred()


func _reboard() -> void:
	names.clear()
	board.settle(_items)
	for zone in board.name_zones():
		names.add(zone["rect"] as Rect2, str(zone["club_id"]))


func _caption(label: String, x: float, width: float, y: float) -> Dictionary:
	return {"id": "", "kind": "caption", "label": label,
		"rect": Rect2(x, y, width, RulesBoard.caption_height())}


func _note(items: Array, label: String, x: float, width: float, y: float) -> float:
	items.append({"id": "", "kind": "note", "label": label,
		"rect": Rect2(x, y, width, RulesBoard.note_height())})
	return y + RulesBoard.note_height()


func _wrap_notes(items: Array, label: String, x: float, width: float, y: float) -> float:
	for line in LeagueTableChrome.notice_lines(label, UiTheme.medium(), width - 4.0,
			RulesBoard.NOTE_SIZE):
		y = _note(items, str(line), x, width, y)
	return y


func _rules_block(items: Array, described: Dictionary, x: float, width: float,
		y: float) -> float:
	items.append(_caption("RULES & BERTHS", x, width, y))
	y += RulesBoard.caption_pitch(CAPTION_H)
	var points: Dictionary = described.get("points", {})
	y = _wrap_notes(items, "WIN %d · DRAW %d · %s" % [int(points.get("win", 3)),
		int(points.get("draw", 1)), _structure(described)], x, width, y)
	for line in chain_lines(described.get("tiebreakers", []), width):
		y = _note(items, str(line), x, width, y)
	for line in described.get("special", []):
		y = _wrap_notes(items, str(line), x, width, y)
	for banner in described.get("banners", []):
		y = _wrap_notes(items, "BANNER · " + str(banner), x, width, y)
	return y


static func chain_lines(chain: Array, width: float) -> Array:
	var font: Font = UiTheme.medium()
	var out: Array = []
	var line := "TIEBREAK · "
	for index in range(chain.size()):
		var step := str(chain[index])
		if index == 0:
			line += step
			continue
		var joined := line + " › " + step
		if font != null and font.get_string_size(joined + " ›", HORIZONTAL_ALIGNMENT_LEFT, -1,
				UiTypography.size(RulesBoard.NOTE_SIZE)).x > width - 4.0:
			out.append(line + " ›")
			line = step
		else:
			line = joined
	out.append(line)
	return out


func _structure(described: Dictionary) -> String:
	var structure: Dictionary = described.get("structure", {})
	var shape := "%d CLUBS · %d MATCHDAYS" % [int(structure.get("clubs", 0)),
		int(structure.get("matchdays", 0))]
	if int(structure.get("groups", 1)) > 1:
		shape += " · %d GROUPS" % int(structure.get("groups", 1))
	return shape


func _continental_block(items: Array, described: Dictionary, x: float, width: float,
		y: float) -> float:
	var continental: Dictionary = described.get("continental", {})
	items.append(_caption("CONTINENTAL SLOTS · SEASON +%d"
		% int(continental.get("effective", 1)), x, width, y))
	y += RulesBoard.caption_pitch(CAPTION_H)
	for slot in continental.get("slots", []):
		y = _wrap_notes(items, str(slot), x, width, y)
	for note in continental.get("notes", []):
		y = _wrap_notes(items, str(note), x, width, y)
	return y


func _conmebol_block(items: Array, described: Dictionary, x: float, width: float,
		y: float) -> float:
	var conmebol: Dictionary = described.get("conmebol", {})
	items.append(_caption("CONMEBOL", x, width, y))
	y += RulesBoard.caption_pitch(CAPTION_H)
	for note in conmebol.get("notes", []):
		y = _wrap_notes(items, str(note), x, width, y)
	return y


func _entrants_block(items: Array, described: Dictionary, x: float, width: float,
		y: float) -> float:
	items.append(_caption("CARRIED OVER ENTRANTS", x, width, y))
	y += RulesBoard.caption_pitch(CAPTION_H)
	for row in described.get("entrants", []):
		var entry: Dictionary = row
		y = _wrap_notes(items, "%s · %s · %s" % [str(entry.get("name", "")),
			str(entry.get("competition", "")), str(entry.get("round_label", ""))],
			x, width, y)
	return y


func _what_if(items: Array, view_data: Dictionary, width: float, y: float,
		touch: bool) -> float:
	var focus := str(view_data.get("focus", ""))
	var rank := int(view_data.get("rank", 0))
	var active := bool(view_data.get("active", false))
	var label := "AS IT STANDS"
	if active and focus != "":
		label = "WHAT-IF · %s AT %d" % [LeagueUefa.club_name(focus), maxi(rank, 1)]
	elif focus != "":
		label = "AS IT STANDS · FOCUS %s" % LeagueUefa.club_name(focus)
	items.append(_caption(label, 24.0, width, y))
	y += RulesBoard.caption_pitch(CAPTION_H)
	var chip_h: float = chip_h(touch)
	var rows: Array = (view_data.get("projected", {}) as Dictionary).get("rows", [])
	var span := rank_limits(rows, focus)
	var at_down: bool = rank <= span.x
	var at_up: bool = rank >= span.y
	var x := 24.0
	items.append({"id": "rules:rank:down", "kind": "chip", "label": "−",
		"disabled": at_down, "rect": Rect2(x, y, STEP_W, chip_h)})
	x += STEP_W + 4.0
	items.append({"id": "", "kind": "chip", "label": "FINISH %d" % maxi(rank, 1),
		"selected": active, "rect": Rect2(x, y, 108.0, chip_h)})
	x += 108.0 + 4.0
	items.append({"id": "rules:rank:up", "kind": "chip", "label": "+",
		"disabled": at_up, "rect": Rect2(x, y, STEP_W, chip_h)})
	x += STEP_W + 10.0
	items.append({"id": "rules:reset", "kind": "chip", "label": "RESET", "selected": active,
		"rect": Rect2(x, y, minf(90.0, maxf(width - (x - 24.0), 50.0)), chip_h)})
	y += chip_h + 6.0
	y = _cup_chips(items, view_data, width, y, touch)
	return y + 2.0


static func rank_limits(rows: Array, focus: String) -> Vector2i:
	if rows.is_empty():
		return Vector2i(1, 0)
	var group := ""
	for row in rows:
		if str((row as Dictionary).get("club_id", "")) == focus:
			group = str((row as Dictionary).get("group", ""))
			break
	if group == "":
		return Vector2i(1, rows.size())
	var lo := 1 << 30
	var hi := 0
	for row in rows:
		if str((row as Dictionary).get("group", "")) != group:
			continue
		var at := int((row as Dictionary).get("position", 0))
		lo = mini(lo, at)
		hi = maxi(hi, at)
	if hi <= 0:
		return Vector2i(1, rows.size())
	return Vector2i(lo, hi)


func _cup_chips(items: Array, view_data: Dictionary, width: float, y: float,
		touch: bool) -> float:
	var target := str(view_data.get("target", ""))
	var iso := CompetitionProjectionTables.iso_of(target)
	if iso == "":
		return y
	var cups: Dictionary = view_data.get("cups", {})
	var chip_h: float = chip_h(touch)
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
	var places: Dictionary = (view_data.get("described", {}) as Dictionary).get("places", {})
	if int(places.get("europe_playoff_places", 0)) > 0 \
			or str(view_data.get("target", "")) == "DSL":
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
	items.append(_caption("PROJECTED OUTCOMES", 24.0, width, y))
	y += RulesBoard.caption_pitch(CAPTION_H) - 2.0
	var head_h: float = RulesBoard.head_pitch(HEAD_H)
	items.append({"id": "", "kind": "rules_head", "sticky": true,
		"rect": Rect2(24.0, y, width, head_h)})
	y += head_h + 2.0
	var row_h: float = RulesBoard.row_pitch(ROW_TOUCH_H if touch else ROW_H)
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
	var note_y := y
	for note in projected.get("notes", []):
		var lines: Array = LeagueTableChrome.notice_lines(str(note), UiTheme.medium(),
			width - 4.0, RulesBoard.NOTE_SIZE)
		for i in range(lines.size()):
			var top: float = note_y + (2.0 if i == 0 else 0.0)
			note_y = _note(items, str(lines[i]), 24.0, width, top)
	for banner in projected.get("banners", []):
		note_y = _note(items, "BANNER · " + str(banner), 24.0, width, note_y)
	return note_y

# gd-tools: no cover start


func draw_chrome(c: CanvasItem, vp: Vector2, fonts: Dictionary, view_data: Dictionary,
		hints_out: DateHints) -> void:
	var described: Dictionary = view_data.get("described", {})
	var title := str(described.get("title", "COMPETITION RULES"))
	var subtitle := str(described.get("subtitle", ""))
	var touch := bool(view_data.get("touch", false))
	var narrow := touch or vp.x < 980.0
	var caption := subtitle if narrow else subtitle + " · RULES"
	var right := UiChrome.text_width(fonts["bold"], caption, RulesBoard.NOTE_SIZE) + 24.0
	LeagueExtra.header(c, vp, fonts, "RULES" if narrow else title, caption, right, true, touch,
		false)

# gd-tools: no cover end
