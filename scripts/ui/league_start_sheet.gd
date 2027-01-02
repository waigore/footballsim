class_name LeagueStartSheet
extends RefCounted


const HEADER := LeagueChrome.HEADER


const SAVE_NAME := "My League Sim"


static func save_name(typed: String) -> String:
	var name := typed.strip_edges()
	return name if name != "" else SAVE_NAME

const TOGGLE_H := 40.0
const CHOICE_GAP := 4.0
const CAP_AFTER := 9.0
const CAP_LIP := 4.0

const COMPACT_W := 560.0
const WIDE_AT := 1000.0
const SEC_GAP := 12.0

const CHOICE_SIZE := &"meta"
const CHOICE_PAD := 10.0
const NOTE_SIZE := &"caption"
const NOTE_H := 16.0
const NOTE_GAP := 6.0
const CREATE_W := 140.0
const PLACE_W := 190.0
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

static func form_width(vp: Vector2) -> float:
	return ResponsiveGrid.usable_width(vp)


static func head_h() -> float:
	return LeagueWizardNationsMetrics.head_h()


static func head_item(label: String, x: float, y: float, room: float, kind: String) -> Dictionary:
	return {"id": "", "kind": kind, "label": label,
		"rect": Rect2(x, y, room, head_h())}


static func nation_row_h(touch: bool) -> float:
	return LeagueWizardNationsMetrics.nation_row_h(touch)


static func banner_text(vp: Vector2) -> String:
	if vp.x >= COMPACT_W:
		return "Selected leagues run in Full detail. All other leagues, cups and " \
			+ "continental comps run in Fast Sim."
	return "Unselected leagues, cups and continental comps run in Fast Sim."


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

	items.append(head_item("FULL SIMULATION", 24.0, y, w, "caption"))
	y += head_h() + 2.0
	for line in LeagueTableChrome.notice_lines(banner_text(vp), UiTheme.bold(), w,
		UiTypography.size(NOTE_SIZE)):
		items.append({"id": "", "kind": "caption", "label": str(line),
			"rect": Rect2(24.0, y, w, NOTE_H)})
		y += NOTE_H + 2.0
	y += SEC_GAP - 2.0
	var laid := LeagueWizardNations.layout(view, 24.0, y, w, touch)
	items.append_array(laid["items"])
	y = float(laid["y"])
	var cap_h := head_h()
	var wide := vp.x >= WIDE_AT
	var start_cap_y: float = y
	var start_y: float = start_cap_y + cap_h + CAP_LIP
	var start_rects := _choice_rects(24.0, start_y, w, toggle_h, wide)
	var start_ids := ["start:europe", "start:south_america"]
	var start_vals := ["europe", "south_america"]
	var chosen_start := str(view.get("season_start", "europe"))
	for i in range(2):
		items.append({"id": str(start_ids[i]), "kind": "choice",
			"label": start_label(i, wide, (start_rects[i] as Rect2).size.x,
				UiTheme.bold()), "rect": start_rects[i],
			"selected": chosen_start == str(start_vals[i])})
	var start_bottom := maxf((start_rects[0] as Rect2).end.y, (start_rects[1] as Rect2).end.y)
	var note := str(view.get("kickoff_note", ""))
	if note != "":
		var fitted := LeagueColumns.fit_name(note, UiTheme.medium(), NOTE_SIZE, w)
		items.append({"id": "", "kind": "note", "label": fitted,
			"rect": Rect2(24.0, start_bottom + NOTE_GAP, w, NOTE_H)})
	var mode_cap_y: float = start_bottom + CAP_AFTER
	if note != "":
		mode_cap_y = start_bottom + NOTE_GAP + NOTE_H + CAP_AFTER
	var mode_y: float = mode_cap_y + cap_h + CAP_LIP
	var mode_rects := _choice_rects(24.0, mode_y, w, toggle_h, wide)
	var mode_ids := ["mode:real", "mode:generated"]
	var mode_vals := ["real", "generated"]
	var mode_labels := ["REAL FIXTURES", "GENERATED"]
	var chosen_mode := str(view.get("calendar_mode", ""))
	for i in range(2):
		items.append({"id": str(mode_ids[i]), "kind": "choice",
			"label": str(mode_labels[i]), "rect": mode_rects[i],
			"selected": chosen_mode == str(mode_vals[i])})
	var start_label := "SEASON START"
	if bool(view.get("season_start_override", false)):
		start_label = "SEASON START · CUSTOM OVERRIDE"
	var caps: Array = [
		head_item(start_label, 24.0, start_cap_y, w, "inline"),
		head_item("FIXTURES", 24.0, mode_cap_y, w, "inline"),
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


const FULL_LABELS := ["JUL 2026 · EUROPE / AUS / JPN", "JAN 2026 · SOUTH AMERICA / KOR / NORDICS"]
const COMPACT_LABELS := ["JUL 2026 · EU / AUS / JPN", "JAN 2026 · SA / KOR / NORDICS"]

static var _label_cache := {}


static func start_label(index: int, wide: bool, room: float, font: Font = null) -> String:
	var i := clampi(index, 0, 1)
	if not wide:
		return COMPACT_LABELS[i]
	var px: int = UiTypography.size(CHOICE_SIZE)
	if font == null and room >= 400.0 and px == UiTypography.base_size(CHOICE_SIZE):
		return FULL_LABELS[i]
	if font == null:
		font = UiTheme.bold()
	var inner := maxf(room - CHOICE_PAD * 2.0, 0.0)
	var key := "%d|%d|%.1f|%d" % [i, px, inner, font.get_instance_id()]
	if _label_cache.has(key):
		return str(_label_cache[key])
	var chosen: String = COMPACT_LABELS[i] \
		if font.get_string_size(FULL_LABELS[i], HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > inner \
		else FULL_LABELS[i]
	_label_cache[key] = chosen
	return chosen


static func _choice_rects(x: float, y: float, w: float, h: float, wide: bool) -> Array:
	if wide:
		var half := ResponsiveGrid.cell_width(w, 2)
		var second_x := ResponsiveGrid.cell_x(1, 2, half, ResponsiveGrid.GUTTER, x)
		return [Rect2(x, y, half, h), Rect2(second_x, y, half, h)]
	return [Rect2(x, y, w, h), Rect2(x, y + h + CHOICE_GAP, w, h)]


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
		value += " · Full leagues only."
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
	label += " · Custom clubs can only be placed in Full leagues."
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
			return "Pick at least one nation for Full Simulation."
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
	var line := wizard_status(view)
	if line != "":
		var danger := str(view.get("error", "")) != "" or empty_reason(create_list) != ""
		UiChrome.text_r(c, vp.x - 24.0, REASON_Y, line, &"meta",
			UiChrome.C_DANGER if danger else UiChrome.C_TEXT, fonts["med"])


func wizard_status(view: Dictionary) -> String:
	var line := str(view.get("error", ""))
	if line == "":
		line = empty_reason(create_list)
	if line == "" and str(view.get("busy", "")) != "":
		line = str(view.get("busy_step", ""))
	return line

var create_list: Array = []


# gd-tools: no cover end
