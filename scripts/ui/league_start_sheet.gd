class_name LeagueStartSheet
extends RefCounted


const HEADER := LeagueChrome.HEADER


const SAVE_NAME := "My League Sim"


static func save_name(typed: String) -> String:
	var name := typed.strip_edges()
	return name if name != "" else SAVE_NAME

const TOGGLE_H := 40.0
const TOGGLE_PITCH := 46.0
const CAP_AFTER := 9.0
const CAP_LIP := 4.0

const FORM_W := 520.0
const FORM_WIDE := 1120.0
const WIDE_AT := 1000.0

const HEAD_SIZE := 10
const ROW_MIN := 320.0
const ROW_MAX_COLS := 3
const GUTTER := 12.0
const NAME_MIN := 88.0
const NAME_GAP := 12.0
const CUPS_MIN := 128.0

const HEAD_GAP := 6.0
const SEC_GAP := 12.0
const ROW_GAP := 4.0
const SECTION_TAIL := 4.0
const BLOCK_GAP := 10.0

const CREATE_W := 140.0
const PLACE_W := 190.0
const COMPACT_W := 560.0
const REASON_Y := 64.0
const CUE_PAD := 8.0
const CUE_INSET := 12.0
const CUE_BTN_W := 132.0
const CUE_BTN_H := 36.0
const CUE_H := 52.0
const CUE_TOP := 10.0
const CUE_CAPTION_H := 14.0
const CUE_LINE_GAP := 6.0
const CUE_BOTTOM := 8.0
const CUE_GAP := 12.0
const CUE_AFTER := 18.0

const TAIL_LIP := 4.0

var hints := DateHints.new()

var wizard_board := StartBoard.new()

var board: StartBoard = wizard_board

static func capped_width(vp: Vector2, narrow: float, wide: float) -> float:
	var cap: float = wide if vp.x >= WIDE_AT else narrow
	return minf(cap, vp.x - 48.0)

static func form_width(vp: Vector2) -> float:
	return capped_width(vp, FORM_W, FORM_WIDE)


static func row_cols(room: float) -> int:
	return LeagueWizardNationsMetrics.row_cols(room)


static func row_width(room: float, cols: int) -> float:
	return LeagueWizardNationsMetrics.row_width(room, cols)


static func head_h() -> float:
	return LeagueWizardNationsMetrics.head_h()


static func head_item(label: String, x: float, y: float, room: float, kind: String) -> Dictionary:
	return {"id": "", "kind": kind, "label": label,
		"rect": Rect2(x, y, room, head_h())}


static func nation_row_h(touch: bool) -> float:
	return LeagueWizardNationsMetrics.nation_row_h(touch)


static func nation_groups(view: Dictionary) -> Array:
	return LeagueWizardNations.nation_groups(view)


static func name_column(groups: Array) -> float:
	return LeagueWizardNationsMetrics.name_column(groups)


func wizard_layout(vp: Vector2, view: Dictionary) -> Array:
	var touch := bool(view.get("touch", false))
	var items: Array = []
	var w := form_width(vp)
	var toggle_h: float = nation_row_h(touch)
	var y := HEADER + 30.0
	var field_h: float = UiChrome.tap_h(LeagueExtra.FIELD_H, touch)
	items.append({"id": "name", "kind": "field", "label": "NAME",
		"rect": Rect2(24.0, y, w, field_h), "value": str(view.get("name", ""))})
	y += field_h
	if int(view.get("custom_club_count", 0)) > 0:
		y += CUE_GAP
		var cue := cue_items(view, vp, y, w, touch)
		items.append_array(cue["items"])
		y = float(cue["y"]) + CUE_AFTER
	else:
		y += 28.0

	items.append(head_item("COMPETITIONS", 24.0, y, w, "caption"))
	y += head_h() + SEC_GAP
	var laid := LeagueWizardNations.layout(view, 24.0, y, w, touch)
	items.append_array(laid["items"])
	y = float(laid["y"])
	var cap_h := head_h()
	var start_cap_y: float = y + CAP_AFTER
	var start_y: float = start_cap_y + cap_h + CAP_LIP
	var mode_cap_y: float = start_y + toggle_h + CAP_AFTER
	var mode_y: float = mode_cap_y + cap_h + CAP_LIP
	var half := (w - GUTTER) * 0.5
	var start_choice := str(view.get("season_start", "europe"))
	items.append({"id": "start:europe", "kind": "choice", "label": "EUROPE · JUL 2026",
		"rect": Rect2(24.0, start_y, half, toggle_h),
		"selected": start_choice == "europe"})
	items.append({"id": "start:south_america", "kind": "choice", "label": "SOUTH AMERICA · JAN 2026",
		"rect": Rect2(24.0 + half + GUTTER, start_y, half, toggle_h),
		"selected": start_choice == "south_america"})
	items.append({"id": "mode:real", "kind": "choice", "label": "REAL FIXTURES",
		"rect": Rect2(24.0, mode_y, half, toggle_h),
		"selected": str(view.get("calendar_mode", "")) == "real"})
	items.append({"id": "mode:generated", "kind": "choice", "label": "GENERATED",
		"rect": Rect2(24.0 + half + GUTTER, mode_y, half, toggle_h),
		"selected": str(view.get("calendar_mode", "")) == "generated"})
	var start_label := "SEASON START"
	if bool(view.get("season_start_override", false)):
		start_label = "SEASON START · CUSTOM OVERRIDE"
	var caps: Array = [
		head_item(start_label, 24.0, start_cap_y, half, "inline"),
		head_item("FIXTURES", 24.0, mode_cap_y, half, "inline"),
	]
	items.append(create_item(view, vp, touch))
	items.append(LeagueExtra.back_item(touch))
	var list := LeagueWizardNations.open_list(items, view, touch, vp)
	if not list.is_empty():
		items.append(list)
	wizard_board.view = view
	wizard_board.hints = hints
	wizard_board.extras = caps
	wizard_board.settle(LeagueWizardNations.scrolling(items), _field_live(view))
	return items


static func create_width(view: Dictionary, vp: Vector2) -> float:
	if int(view.get("custom_club_count", 0)) > 0 and vp.x >= COMPACT_W:
		return PLACE_W
	return CREATE_W


static func cue_items(view: Dictionary, vp: Vector2, y: float, w: float, touch: bool) -> Dictionary:
	var saved := int(view.get("custom_club_count", 0))
	if saved <= 0:
		return {"items": [], "y": y}
	var placed := int(view.get("placement_count", 0))
	var empty: bool = (view.get("competitions", []) as Array).is_empty()
	var action := "EDIT SWAPS" if placed > 0 else "PLACE CLUBS"
	var btn_h: float = UiChrome.tap_h(CUE_BTN_H, touch)
	var btn_w: float = minf(CUE_BTN_W, maxf(w * 0.45, 96.0))
	var items: Array = []
	if vp.x < COMPACT_W:
		var h: float = CUE_TOP + CUE_CAPTION_H + CUE_LINE_GAP + btn_h + CUE_BOTTOM
		var panel := Rect2(24.0, y, w, h)
		var top: float = panel.position.y + CUE_TOP + CUE_CAPTION_H + CUE_LINE_GAP
		var btn := Rect2(panel.end.x - CUE_PAD - btn_w, top, btn_w, btn_h)
		var value := "%d SAVED" % saved
		if placed > 0:
			value += " · %d PLACED" % placed
		items.append({"id": "", "kind": "cue", "label": value, "caption": "CUSTOM CLUBS",
			"value_top": CUE_TOP + CUE_CAPTION_H + CUE_LINE_GAP, "row_h": btn_h,
			"text_w": maxf(btn.position.x - panel.position.x - CUE_INSET - 8.0, 0.0),
			"rect": panel})
		items.append({"id": "wplace", "kind": "button", "label": action, "disabled": empty,
			"rect": btn})
		return {"items": items, "y": panel.end.y}
	var panel_h: float = maxf(CUE_H, btn_h + 12.0)
	var wide := Rect2(24.0, y, w, panel_h)
	var wide_btn := Rect2(wide.end.x - CUE_PAD - btn_w, wide.position.y + (panel_h - btn_h) * 0.5,
		btn_w, btn_h)
	var label := "CUSTOM CLUBS · %d SAVED" % saved
	if placed > 0:
		label += " · %d PLACED" % placed
	items.append({"id": "", "kind": "cue", "label": label,
		"text_w": maxf(wide_btn.position.x - wide.position.x - CUE_INSET - 8.0, 0.0),
		"rect": wide})
	items.append({"id": "wplace", "kind": "button", "label": action, "disabled": empty,
		"rect": wide_btn})
	return {"items": items, "y": wide.end.y}


static func create_item(view: Dictionary, vp: Vector2, touch: bool) -> Dictionary:
	var busy := str(view.get("busy", "")) == "create"
	var label := "CREATE SEASON"
	if busy:
		label = LeagueBusy.loading(LeagueBusy.CREATE, int(view.get("busy_count", 0)))
	elif int(view.get("custom_club_count", 0)) > 0:
		label = "NEXT" if vp.x < COMPACT_W else "NEXT: PLACE CLUBS"
	var empty: bool = (view.get("competitions", []) as Array).is_empty()
	return {"id": "create", "kind": "button", "label": label, "disabled": busy or empty,
		"emptied": empty, "primary": true, "pinned": true,
		"rect": LeagueExtra.primary_rect(vp, create_width(view, vp), touch)}


static func empty_reason(items: Array) -> String:
	for item in items:
		if str(item.get("id", "")) == "create" and bool(item.get("emptied", false)):
			return "Pick at least one nation to include."
	return ""


static func _field_live(view: Dictionary) -> bool:
	return str(view.get("focus", "")) == LeagueFieldFocus.WIZARD


func start_layer() -> Control:
	return wizard_board

# gd-tools: no cover start

func draw_wizard_chrome(c: CanvasItem, vp: Vector2, fonts: Dictionary, view: Dictionary,
		_hints: DateHints) -> void:
	var touch := bool(view.get("touch", false))
	var right: float = LeagueExtra.primary_right(vp, create_width(view, vp), touch)
	LeagueExtra.header(c, vp, fonts, "NEW LEAGUE", "GOD-MODE SEASON SETUP", right, true,
		touch, false)
	var line := str(view.get("error", ""))
	if line == "":
		line = empty_reason(create_list)
	if line != "":
		UiChrome.text_r(c, vp.x - 24.0, REASON_Y, line, 12,
			UiChrome.C_DANGER, fonts["med"])

var create_list: Array = []


# gd-tools: no cover end
