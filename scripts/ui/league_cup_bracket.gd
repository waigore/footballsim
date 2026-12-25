class_name LeagueCupBracket
extends RefCounted


const HEADER := LeagueChrome.HEADER

const COL_W := 260.0
const COL_GAP := 14.0
const COL_HEAD := 34.0
const TIE_H := 44.0
const TIE_GAP := 3.0
const ROUND_GAP := 14.0

const NARROW := 900.0

var cache := {}

var hints := DateHints.new()

var names := InterestNames.new()

var strip := CupTieList.new()


static func columns_at(vp: Vector2, touch: bool) -> bool:
	return vp.x >= NARROW and not touch


static func tie_height(touch: bool) -> float:
	return maxf(TIE_H, UiChrome.TAP_H) if touch else TIE_H


static func caption(view: Dictionary) -> String:
	if str(view.get("winner", "")) != "":
		return "WINNER  %s" % str(view["winner"])
	var count := (view.get("rounds", []) as Array).size()
	return "%d ROUNDS  ·  %d CLUBS IN" % [count, int(view.get("clubs", 0))]


func bracket_layout(vp: Vector2, view: Dictionary) -> Array:
	var touch := bool(view.get("touch", false))
	var interest := LeagueInterestMark.set_of(view.get("interests", []))
	var items: Array = []
	var rounds: Array = view.get("rounds", [])
	var row_h := tie_height(touch)
	if rounds.is_empty():
		items.append({"id": "", "kind": "note", "label": "No round has been drawn yet.",
			"rect": Rect2(24.0, HEADER + 20.0, vp.x - 48.0, 24.0)})
		items.append(LeagueExtra.back_item(touch))
		strip.settle(items)
		items.append_array(EntityLabel.club_doors(strip.name_zones()))
		return items
	if columns_at(vp, touch):
		_column_items(items, rounds, row_h, interest)
	else:
		_stack_items(items, rounds, row_h, vp, interest)
	items.append(LeagueExtra.back_item(touch))
	items.append({"id": "continue", "kind": "button", "label": "CONTINUE", "primary": true,
		"pinned": true, "rect": LeagueExtra.primary_rect(vp, 140.0, touch)})
	strip.settle(items)
	items.append_array(EntityLabel.club_doors(strip.name_zones()))
	return items


func _column_items(items: Array, rounds: Array, row_h: float, interest: Dictionary) -> void:
	var x := 24.0
	var tallest := 0.0
	var right := 0.0
	for row in rounds:
		var round_row: Dictionary = row
		items.append({"id": "", "kind": "col_head", "round": round_row,
			"rect": Rect2(x, HEADER + 14.0, COL_W, COL_HEAD)})
		var y := HEADER + 14.0 + COL_HEAD
		var ties: Array = round_row.get("ties", [])
		for tie in ties:
			items.append(_tie_item(tie, Rect2(x, y, COL_W, row_h), interest))
			y += row_h + TIE_GAP
		var bottom: float = y - (TIE_GAP if not ties.is_empty() else 0.0)
		tallest = maxf(tallest, bottom)
		right = maxf(right, x + COL_W)
		x += COL_W + COL_GAP
	items.append({"id": "", "kind": "extent",
		"rect": Rect2(24.0, tallest, maxf(right - 24.0, COL_W), 0.0)})


func _stack_items(items: Array, rounds: Array, row_h: float, vp: Vector2,
		interest: Dictionary) -> void:
	var y := HEADER + 16.0
	for row in rounds:
		var round_row: Dictionary = row
		items.append({"id": "", "kind": "round_head", "round": round_row,
			"rect": Rect2(24.0, y, vp.x - 48.0, 22.0)})
		y += 22.0 + 4.0
		for tie in round_row.get("ties", []):
			items.append(_tie_item(tie, Rect2(24.0, y, vp.x - 48.0, row_h), interest))
			y += row_h + TIE_GAP
		y += ROUND_GAP


func _tie_item(tie: Dictionary, rect: Rect2, interest: Dictionary) -> Dictionary:
	var data: Dictionary = tie
	var played := str(data.get("played_fixture", ""))
	var copy: Dictionary = data.duplicate(true)
	copy["followed"] = interest.has(str(data.get("home", ""))) \
		or interest.has(str(data.get("away", "")))
	return {"id": ("cupmatch:" + played) if played != "" else "", "kind": "tie",
		"tie": copy, "rect": rect}

# gd-tools: no cover start

func draw_chrome(c: CanvasItem, vp: Vector2, fonts: Dictionary, view: Dictionary,
		hints_out: DateHints) -> void:
	var right: float = LeagueExtra.primary_rect(vp, 140.0, bool(view.get("touch", false))).size.x + 12.0
	LeagueExtra.header(c, vp, fonts, str(view.get("name", "CUP")), caption(view), right, true,
		bool(view.get("touch", false)))
	var note := "TAP A PLAYED TIE FOR ITS REPORT"
	if columns_at(vp, bool(view.get("touch", false))):
		note = "SCROLL SIDEWAYS FOR LATER ROUNDS  ·  CLICK A PLAYED TIE FOR ITS REPORT"
	UiChrome.text(c, Vector2(24.0, HEADER + 10.0), note, 10, UiChrome.C_DIM, fonts["bold"])
	hints_out.add(Rect2(24.0, HEADER + 2.0, 300.0, 12.0), "bracket")


# gd-tools: no cover end
