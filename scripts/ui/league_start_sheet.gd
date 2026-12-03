class_name LeagueStartSheet
extends RefCounted


const HEADER := LeagueChrome.HEADER


const SAVE_NAME := "My League Sim"


static func save_name(typed: String) -> String:
	var name := typed.strip_edges()
	return name if name != "" else SAVE_NAME

const TOGGLE_H := 40.0
const TOGGLE_PITCH := 46.0
const ADVANCE_AFTER := 10.0
const CAP_AFTER := 9.0
const CAP_LIP := 4.0

const FORM_W := 520.0
const FORM_WIDE := 1120.0
const LOAD_W := 620.0
const LOAD_WIDE := 1120.0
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

const CREATE_W := 240.0
const CREATE_H := 46.0
const CREATE_EDGE := 8.0

const TAIL_LIP := 4.0

var cache := {}

var hints := DateHints.new()

var wizard_board := StartBoard.new()

var load_board := StartBoard.new()

var board: StartBoard = wizard_board

var open_list := FloorList.new()

var error_line := ""

var reserved := 0.0

static func form_width(vp: Vector2) -> float:
	var cap: float = FORM_WIDE if vp.x >= WIDE_AT else FORM_W
	return minf(cap, vp.x - 48.0)


static func load_width(vp: Vector2) -> float:
	var cap: float = LOAD_WIDE if vp.x >= WIDE_AT else LOAD_W
	return minf(cap, vp.x - 48.0)


static func row_cols(room: float) -> int:
	return LeagueWizardNations.row_cols(room)


static func row_width(room: float, cols: int) -> float:
	return LeagueWizardNations.row_width(room, cols)


static func head_h() -> float:
	return LeagueWizardNations.head_h()


static func head_item(label: String, x: float, y: float, room: float, kind: String) -> Dictionary:
	return {"id": "", "kind": kind, "label": label,
		"rect": Rect2(x, y, room, head_h())}


static func nation_row_h(touch: bool) -> float:
	return LeagueWizardNations.nation_row_h(touch)


static func nation_groups(view: Dictionary) -> Array:
	return LeagueWizardNations.nation_groups(view)


static func name_column(groups: Array) -> float:
	return LeagueWizardNations.name_column(groups)


func wizard_layout(vp: Vector2, view: Dictionary) -> Array:
	var touch := bool(view.get("touch", false))
	var items: Array = []
	var w := form_width(vp)
	var toggle_h := LeagueWizardNations.nation_row_h(touch)
	var pitch := toggle_h + LeagueWizardNations.ROW_GAP
	var y := HEADER + 30.0
	items.append({"id": "name", "kind": "field", "label": "NAME",
		"rect": Rect2(24.0, y, w, 38.0), "value": str(view.get("name", ""))})
	y += 66.0

	items.append(head_item("COMPETITIONS", 24.0, y, w, "caption"))
	y += head_h() + SEC_GAP
	var laid := LeagueWizardNations.layout(view, 24.0, y, w, touch)
	items.append_array(laid["items"])
	y = float(laid["y"])
	var cap_h := head_h()
	var mode_cap_y: float = y + CAP_AFTER
	var mode_y: float = mode_cap_y + cap_h + CAP_LIP
	var adv_cap_y: float = mode_y + toggle_h + CAP_AFTER
	var advanced_y: float = adv_cap_y + cap_h + CAP_LIP
	var door_y: float = advanced_y + toggle_h + ADVANCE_AFTER
	var door_h: float = UiChrome.tap_h(CREATE_H, touch)
	var bar: float = 0.0
	if door_y + door_h > vp.y - CREATE_EDGE:
		door_y = vp.y - TAIL_LIP - door_h
		if mode_cap_y < vp.y - bar_h(touch):
			advanced_y = door_y - ADVANCE_AFTER - toggle_h
			adv_cap_y = advanced_y - CAP_LIP - cap_h
			mode_y = adv_cap_y - CAP_AFTER - toggle_h
			mode_cap_y = mode_y - CAP_LIP - cap_h
			bar = vp.y - mode_cap_y
	var pinned := bar > 0.0
	var inset := bar
	if bar > bar_h(touch):
		inset = vp.y - LeagueWizardNations.fold(items, vp.y - bar)
	reserved = bar
	var tail: Array = []
	var half := (w - GUTTER) * 0.5
	tail.append({"id": "mode:real", "kind": "choice", "label": "REAL FIXTURES",
		"rect": Rect2(24.0, mode_y, half, toggle_h),
		"selected": str(view.get("calendar_mode", "")) == "real", "pinned": pinned})
	tail.append({"id": "mode:generated", "kind": "choice", "label": "GENERATED",
		"rect": Rect2(24.0 + half + GUTTER, mode_y, half, toggle_h),
		"selected": str(view.get("calendar_mode", "")) == "generated", "pinned": pinned})
	tail.append({"id": "adv:fixture_days", "kind": "choice", "label": "FIXTURE DAYS",
		"rect": Rect2(24.0, advanced_y, half, toggle_h),
		"selected": str(view.get("advance_mode", "")) == "fixture_days", "pinned": pinned})
	tail.append({"id": "adv:every_day", "kind": "choice", "label": "EVERY DAY",
		"rect": Rect2(24.0 + half + GUTTER, advanced_y, half, toggle_h),
		"selected": str(view.get("advance_mode", "")) == "every_day", "pinned": pinned})
	var door := create_item(view, vp, door_y, w, touch, bar, inset)
	var caps: Array = [
		head_item("FIXTURES", 24.0, mode_cap_y, half, "inline"),
		head_item("ADVANCE", 24.0, adv_cap_y, half, "inline"),
	]
	for cap in caps:
		cap["pinned"] = pinned
	if pinned:
		items.append_array(caps)
		items.append(door)
	items.append_array(tail)
	if not pinned:
		items.append(door)
	items.append(LeagueExtra.back_item(touch))
	var list := LeagueWizardNations.open_list(items, view, touch, vp, inset, open_list)
	if not list.is_empty():
		items.append(list)
	board = wizard_board
	board.view = view
	board.hints = hints
	board.extras = [] if pinned else caps
	board.settle(LeagueWizardNations.scrolling(items), _field_live(view))
	return items


static func create_item(view: Dictionary, vp: Vector2, y: float, w: float, touch: bool,
		bar: float = 0.0, inset: float = -1.0) -> Dictionary:
	var door_h: float = UiChrome.tap_h(CREATE_H, touch)
	var door_w: float = minf(CREATE_W, w)
	var busy := str(view.get("busy", "")) == "create"
	var label := LeagueBusy.loading(LeagueBusy.CREATE, int(view.get("busy_count", 0))) if busy \
		else "CREATE SEASON"
	var empty: bool = (view.get("competitions", []) as Array).is_empty()
	if empty and not busy:
		label = "CREATE SEASON"
	var item := {"id": "create", "kind": "button", "label": label, "disabled": busy or empty,
		"emptied": empty, "primary": true}
	if bar <= 0.0 and y + door_h <= vp.y - CREATE_EDGE:
		item["rect"] = Rect2(24.0, y, door_w, door_h)
		return item
	var reserved: float = bar_h(touch) if bar <= 0.0 else bar
	var top: float = vp.y - TAIL_LIP - door_h
	if bar <= 0.0:
		top = vp.y - reserved + (reserved - door_h) * 0.5
	item["pinned"] = true
	item["bar"] = reserved
	item["inset"] = reserved if inset <= 0.0 else inset
	item["rect"] = Rect2(24.0, top, door_w, door_h)
	return item


static func bar_h(touch: bool) -> float:
	return UiChrome.tap_h(CREATE_H, touch) + 12.0


static func bar_of(items: Array) -> float:
	for item in items:
		if str(item.get("id", "")) == "create":
			return float(item.get("bar", 0.0))
	return 0.0


static func inset_of(items: Array) -> float:
	for item in items:
		if str(item.get("id", "")) == "create":
			return float(item.get("inset", item.get("bar", 0.0)))
	return 0.0


static func empty_reason(items: Array) -> String:
	for item in items:
		if str(item.get("id", "")) == "create" and bool(item.get("emptied", false)):
			return "Pick at least one nation to include."
	return ""


func load_layout(vp: Vector2, view: Dictionary) -> Array:
	var touch := bool(view.get("touch", false))
	var items: Array = []
	var saves: Array = view.get("saves", [])
	var w := load_width(vp)
	var y := HEADER + 26.0
	var row_h: float = UiChrome.tap_h(40.0, touch)
	var del_h: float = UiChrome.tap_h(32.0, touch)
	var del_w: float = UiChrome.tap_h(40.0, touch)
	var del_x: float = w - 16.0 - del_w if touch else w - 84.0

	for i in range(saves.size()):
		var save: Dictionary = saves[i]
		var row := Rect2(24.0, y, w, row_h)
		items.append({"id": "open:" + str(save["slug"]), "kind": "save_row",
			"rect": row, "save": save})
		items.append({"id": "delete:" + str(save["slug"]), "kind": "delete",
			"rect": Rect2(24.0 + del_x, row.position.y + (row_h - del_h) * 0.5, del_w, del_h),
			"slug": str(save["slug"])})
		y += row_h + 6.0
	items.append(LeagueExtra.back_item(touch))
	board = load_board
	board.view = view
	board.hints = hints
	board.extras = [] if not saves.is_empty() else [{"label":
		"No saves yet — start a New League from the menu.",
		"rect": Rect2(24.0, HEADER + 26.0, w, 18.0)}]
	board.settle(items, false)
	return items


static func _field_live(view: Dictionary) -> bool:
	return str(view.get("focus", "")) == LeagueFieldFocus.WIZARD


func start_layer() -> Control:
	return board


static func status_label(status: String) -> String:
	var token := status.strip_edges()
	if token == "in_progress":
		return "IN PROGRESS"
	if token == "complete":
		return "COMPLETE"
	return token.replace("_", " ").to_upper()

# gd-tools: no cover start

func draw_wizard_chrome(c: CanvasItem, vp: Vector2, fonts: Dictionary, view: Dictionary,
		_hints: DateHints) -> void:
	LeagueExtra.header(c, vp, fonts, "NEW LEAGUE", "GOD-MODE SEASON SETUP", 0.0, true,
		bool(view.get("touch", false)), false)
	var line := str(view.get("error", ""))
	if line == "":
		line = empty_reason(create_list)
	if line != "":
		var bar: float = reserved if reserved > 0.0 else bar_h(bool(view.get("touch", false)))
		UiChrome.text(c, Vector2(24.0, vp.y - bar - 8.0), line, 12,
			UiChrome.C_DANGER, fonts["med"])

var create_list: Array = []


var open_rows: Array = []


var open_nation := ""


func draw_load_chrome(c: CanvasItem, vp: Vector2, fonts: Dictionary, view: Dictionary,
		_hints: DateHints) -> void:
	if c is LeagueChromeView:
		for child in (c as LeagueChromeView).get_children():
			if child is ColorRect and (child as ColorRect).size.is_equal_approx(vp):
				(child as ColorRect).color = Color(0.008, 0.014, 0.018, 1.0)
				break
	LeagueExtra.header(c, vp, fonts, "LOAD LEAGUE", "NAMED SEASONS", 0.0, true,
		bool(view.get("touch", false)), false)

# gd-tools: no cover end
