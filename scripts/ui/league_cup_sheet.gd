class_name LeagueCupSheet
extends RefCounted


const HEADER := LeagueChrome.HEADER

const ROUND_H := 22.0
const TIE_H := 44.0
const TIE_GAP := 6.0
const SECTION_GAP := 12.0
const BAND_NOTE := 6.0

const SCORE_W := 96.0

var cache := {}

var detail_filter := "all"

var hints := DateHints.new()

var names := InterestNames.new()

var strip := CupTieList.new()


static func row_height(touch: bool) -> float:
	return UiChrome.tap_h(CupTieCard.tie_height(TIE_H), touch)


static func caption(view: Dictionary) -> String:
	if bool(view.get("inactive", false)):
		return "NOT IN THIS SAVE"
	var parts: Array = []
	if str(view.get("detail", "full")) == "fast":
		parts.append("FAST SIM")
	if str(view.get("stage_name", "")) != "":
		parts.append("STAGE  %s" % str(view["stage_name"]))
	if str(view.get("next_date", "")) != "":
		parts.append("NEXT  %s" % FixtureCalendar.day_label(str(view["next_date"])))
	if str(view.get("winner", "")) != "":
		parts = ["WINNER  %s" % str(view["winner"])]
	return "  ·  ".join(PackedStringArray(parts))


static func round_caption(row: Dictionary) -> String:
	var count := int(row.get("count", 0))
	var head := "%s  ·  %s" % [str(row.get("name", "")), FixtureCalendar.day_label(str(row.get("date", "")))]
	if count == 1:
		head += "  ·  1 TIE"
	else:
		head += "  ·  %d TIES" % count
	if bool(row.get("complete", false)):
		head += "  ·  SETTLED"
	var venue := str(row.get("venue", ""))
	if venue != "":
		head += "  ·  " + venue.to_upper()
	return head


static func _fast_note(vp: Vector2, view: Dictionary, y: float) -> Dictionary:
	if str(view.get("detail", "full")) != "fast":
		return {}
	var w := vp.x - 48.0
	return {"id": "", "kind": "note",
		"label": LeagueColumns.fit_name(LeagueTableChrome.fast_notice(vp),
			UiTheme.medium(), 10, w),
		"rect": Rect2(24.0, y, w, 18.0)}


static func fixture_door(tie: Dictionary) -> String:
	var played := str(tie.get("played_fixture", ""))
	return "cupmatch:" + played if played != "" else ""


func cup_layout(vp: Vector2, view: Dictionary) -> Array:
	var touch := bool(view.get("touch", false))
	var items: Array = []
	var y := HEADER + 20.0
	var w := vp.x - 48.0
	var row_h := row_height(touch)
	var fast_note := _fast_note(vp, view, y)
	if not fast_note.is_empty():
		items.append(fast_note)
		y += 24.0
	if bool(view.get("inactive", false)):
		items.append({"id": "", "kind": "note", "label": "This save does not run this cup.",
			"rect": Rect2(24.0, y, w, 24.0)})
		items.append(LeagueExtra.back_item(touch))
		strip.settle(items)
		items.append_array(EntityLabel.club_doors(strip.name_zones()))
		return items
	var rounds: Array = view.get("rounds", [])
	if rounds.is_empty():
		items.append({"id": "", "kind": "note", "label": "No round has been drawn yet.",
			"rect": Rect2(24.0, y, w, 24.0)})
	if str(view.get("field", "")) != "":
		items.append({"id": "", "kind": "field", "label": str(view["field"]),
			"rect": Rect2(24.0, y, w, 24.0)})
		y += 26.0
	for note in view.get("notes", []):
		items.append({"id": "", "kind": "note", "label": str(note),
			"rect": Rect2(24.0, y, w, 20.0)})
		y += 22.0
	if str(view.get("qualification", "")) != "":
		items.append({"id": "", "kind": "note", "label": str(view["qualification"]),
			"rect": Rect2(24.0, y, w, 20.0)})
		y += 22.0
	for row in rounds:
		var round_row: Dictionary = row
		items.append({"id": "cupround:%s:%s" % [str(view["id"]), str(round_row["id"])],
			"kind": "round", "round": round_row, "rect": Rect2(24.0, y, w, ROUND_H)})
		if bool(round_row.get("drawn", false)):
			var door: Dictionary = {"id": "cupdraw:%s:%s" % [str(view["id"]), str(round_row["id"])],
				"kind": "chip",
				"label": "DRAW" if not bool(round_row.get("selected", false)) else "REVEAL DRAW",
				"rect": Rect2(24.0 + w - 108.0, y - 4.0, 108.0, 24.0)}
			items.append(door)
		y += ROUND_H + BAND_NOTE
		if not bool(round_row.get("selected", false)):
			continue
		var ties: Array = view.get("ties", [])
		if ties.is_empty():
			items.append({"id": "", "kind": "note", "label": "Awaiting the draw.",
				"rect": Rect2(24.0, y, w, 20.0)})
			y += 24.0
		var grid := ResponsiveGrid.layout(vp)
		var cols := int(grid["cols"])
		var xs: Array = grid["xs"]
		var cell_w := float(grid["cell_w"])
		for start in range(0, ties.size(), cols):
			var top := y
			for offset in range(cols):
				var index := start + offset
				if index >= ties.size():
					break
				var tie_data: Dictionary = ties[index]
				var rect := Rect2(float(xs[offset]), top, cell_w, row_h)
				items.append({"id": fixture_door(tie_data), "kind": "tie", "tie": tie_data,
					"rect": rect})
			y = top + row_h + TIE_GAP
		items.append({"id": "", "kind": "extent", "rect": Rect2(24.0, y, w, SECTION_GAP)})
		y += SECTION_GAP
	items.append(LeagueExtra.back_item(touch))
	if not bool(view.get("inactive", false)):
		var cont: Rect2 = LeagueExtra.primary_rect(vp, 140.0, touch)
		items.append({"id": "cupbracket:%s:%s" % [str(view["id"]), str(view.get("chosen", ""))],
			"kind": "button", "label": "BRACKET", "primary": false, "pinned": true,
			"rect": Rect2(cont.position.x - 150.0, cont.position.y,
				minf(140.0, maxf(cont.position.x - 32.0, 90.0)), cont.size.y)})
	items.append({"id": "continue", "kind": "button", "label": "CONTINUE", "primary": true,
		"pinned": true, "rect": LeagueExtra.primary_rect(vp, 140.0, touch)})
	strip.settle(items)
	items.append_array(EntityLabel.club_doors(strip.name_zones()))
	return items

# gd-tools: no cover start

func draw_cup_chrome(c: CanvasItem, vp: Vector2, fonts: Dictionary, view: Dictionary,
		hints_out: DateHints) -> void:
	var bold: Font = fonts["bold"]
	var right: float = LeagueExtra.primary_rect(vp, 140.0, bool(view.get("touch", false))).size.x + 12.0
	var band := LeagueExtra.header(c, vp, fonts, str(view.get("name", "CUP")), caption(view), right,
		true, bool(view.get("touch", false)))
	if str(view.get("next_date", "")) != "" and str(band.get("caption", "")) != "":
		var rect: Rect2 = band["caption_rect"]
		hints_out.add(Rect2(rect.position.x, 24.0, 120.0, 14.0), str(view["next_date"]))
	if not bool(view.get("inactive", false)):
		var cont: Rect2 = LeagueExtra.primary_rect(vp, 140.0, bool(view.get("touch", false)))
		var door := Rect2(cont.position.x - 150.0, cont.position.y,
			minf(140.0, maxf(cont.position.x - 32.0, 90.0)), cont.size.y)
		UiChrome.panel(c, cache, door, UiChrome.C_PANEL_LIGHT, 7, UiChrome.C_BORDER, 1)
		UiChrome.text_c(c, door.get_center().x, door.position.y + door.size.y * 0.5 + 5.0,
			"BRACKET", &"meta", UiChrome.C_TEXT, bold)


# gd-tools: no cover end
