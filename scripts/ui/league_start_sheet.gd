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
const CHIP_MIN := 240.0
const CHIP_MAX := 340.0
const COLS_MAX := 4
const GUTTER := 12.0

const HEAD_GAP := 6.0
const SEC_GAP := 12.0
const GRID_GAP := 4.0
const SECTION_TAIL := 4.0

const CREATE_W := 240.0
const CREATE_H := 46.0
const CREATE_EDGE := 8.0

const TAIL_LIP := 4.0

var cache := {}

var hints := DateHints.new()

var wizard_board := StartBoard.new()

var load_board := StartBoard.new()

var board: StartBoard = wizard_board

var error_line := ""

var reserved := 0.0


static func _league_groups(comps: Array) -> Array:
	var by_country := {}
	var seen: Array = []
	for c in comps:
		var row: Dictionary = c
		var country := LeagueTiers.country_of(str(row["id"]))
		if country == "":
			country = str(row.get("country", ""))
		if country == "":
			country = "OTHER"
		if not by_country.has(country):
			by_country[country] = []
			seen.append(country)
		(by_country[country] as Array).append(row)
	var countries: Array = []
	for country in LeagueTiers.countries():
		if by_country.has(country):
			countries.append(country)
	for country in seen:
		if not countries.has(country):
			countries.append(country)
	var out: Array = []
	for country in countries:
		var rows: Array = by_country[country]
		var sorted: Array = []
		for cid in LeagueTiers.chain(str(country)):
			for row in rows:
				if str((row as Dictionary)["id"]) == str(cid):
					sorted.append(row)
		for row in rows:
			if not sorted.has(row):
				sorted.append(row)
		out.append({"id": str(country), "label": str(country).to_upper(), "leagues": sorted})
	return out

static func form_width(vp: Vector2) -> float:
	var cap: float = FORM_WIDE if vp.x >= WIDE_AT else FORM_W
	return minf(cap, vp.x - 48.0)


static func load_width(vp: Vector2) -> float:
	var cap: float = LOAD_WIDE if vp.x >= WIDE_AT else LOAD_W
	return minf(cap, vp.x - 48.0)


static func chip_cols(room: float) -> int:
	return clampi(int(floor((room + GUTTER) / (CHIP_MIN + GUTTER))), 1, COLS_MAX)


static func chip_width(room: float, cols: int) -> float:
	var span := (room - GUTTER * float(cols - 1)) / float(cols)
	return clampf(span, CHIP_MIN, CHIP_MAX)


static func head_h() -> float:
	return float(ChromeDensity.read_size(HEAD_SIZE)) * 1.4


static func head_item(label: String, x: float, y: float, room: float, kind: String) -> Dictionary:
	return {"id": "", "kind": kind, "label": label,
		"rect": Rect2(x, y, room, head_h())}


func wizard_layout(vp: Vector2, view: Dictionary) -> Array:
	var touch := bool(view.get("touch", false))
	var items: Array = []
	var w := form_width(vp)
	var toggle_h: float = UiChrome.tap_h(TOGGLE_H, touch)
	var pitch: float = toggle_h + (TOGGLE_PITCH - TOGGLE_H)
	var y := HEADER + 30.0
	items.append({"id": "name", "kind": "field", "label": "NAME",
		"rect": Rect2(24.0, y, w, 38.0), "value": str(view.get("name", ""))})
	y += 66.0

	items.append(head_item("LEAGUES", 24.0, y, w, "caption"))
	y += head_h() + SEC_GAP
	var cols := chip_cols(w)
	var chip_w := chip_width(w, cols)
	var chosen: Array = view.get("competitions", ["PL"])
	var groups := _league_groups(PLRepository.shared().leagues())
	for group in groups:
		items.append(head_item(str(group["label"]), 24.0, y, w, "country"))
		y += head_h() + HEAD_GAP
		var leagues: Array = group["leagues"]
		for i in range(leagues.size()):
			var row: Dictionary = leagues[i]
			var cid := str(row["id"])
			var col := i % cols
			var line := i / cols
			items.append({"id": "wleague:" + cid, "kind": "choice",
				"label": str(row.get("short_name", row.get("name", cid))),
				"rect": Rect2(24.0 + float(col) * (chip_w + GUTTER),
					y + float(line) * pitch, chip_w, toggle_h),
				"selected": chosen.has(cid)})
		y += pitch * float(ceili(float(leagues.size()) / float(cols))) + GRID_GAP
		if cup_ready(view, str(group["id"])):
			items.append({"id": "wcups:" + str(group["id"]), "kind": "switch",
				"label": "DOMESTIC CUPS — %s" % str(group["label"]),
				"rect": Rect2(24.0, y, w, toggle_h),
				"selected": not (view.get("cups_off", []) as Array).has(str(group["id"]))})
			y += pitch + 2.0
		y += SECTION_TAIL
	items.append(head_item("EUROPE", 24.0, y, w, "country"))
	y += head_h() + HEAD_GAP
	if LeagueEurope.available():
		items.append({"id": "wuefa", "kind": "choice",
			"label": "UEFA CLUB COMPETITIONS (2026/27)",
			"rect": Rect2(24.0, y, w, toggle_h), "selected": bool(view.get("uefa", false))})
	else:
		items.append({"id": "", "kind": "caption",
			"label": "NOT IN THIS SEED", "rect": Rect2(24.0, y, w, toggle_h)})
	y += toggle_h
	var cap_h := head_h()
	var mode_cap_y: float = y + CAP_AFTER
	var mode_y: float = mode_cap_y + cap_h + CAP_LIP
	var adv_cap_y: float = mode_y + toggle_h + CAP_AFTER
	var advanced_y: float = adv_cap_y + cap_h + CAP_LIP
	var door_y: float = advanced_y + toggle_h + ADVANCE_AFTER
	var door_h: float = UiChrome.tap_h(CREATE_H, touch)
	var bar: float = 0.0
	if door_y + door_h > vp.y - CREATE_EDGE:
		var band_top: float = vp.y - bar_h(touch)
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
		inset = vp.y - _fold(items, vp.y - bar)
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
	board = wizard_board
	board.view = view
	board.hints = hints
	board.extras = [] if pinned else caps
	board.settle(_scrolling(items), _field_live(view))
	return items


static func _scrolling(items: Array) -> Array:
	var out: Array = []
	for item in items:
		if not bool(item.get("pinned", false)):
			out.append(item)
	return out


static func _fold(items: Array, top: float) -> float:
	var fold := 0.0
	for item in items:
		if bool(item.get("pinned", false)) or str(item.get("kind", "")) in ["caption", "country"]:
			continue
		var rect: Rect2 = item["rect"]
		if rect.end.y <= top + 0.01:
			fold = maxf(fold, rect.end.y)
	return fold if fold > 0.0 else top


static func cup_ready(view: Dictionary, country: String) -> bool:
	for cid in view.get("competitions", ["PL"]):
		if LeagueTiers.country_of(str(cid)) == country:
			return true
	return false


static func create_item(view: Dictionary, vp: Vector2, y: float, w: float, touch: bool,
		bar: float = 0.0, inset: float = -1.0) -> Dictionary:
	var door_h: float = UiChrome.tap_h(CREATE_H, touch)
	var door_w: float = minf(CREATE_W, w)
	var busy := str(view.get("busy", "")) == "create"
	var label := LeagueBusy.loading(LeagueBusy.CREATE, int(view.get("busy_count", 0))) if busy \
		else "CREATE SEASON"
	if bar <= 0.0 and y + door_h <= vp.y - CREATE_EDGE:
		return {"id": "create", "kind": "button", "label": label, "disabled": busy,
			"rect": Rect2(24.0, y, door_w, door_h), "primary": true}
	var reserved: float = bar_h(touch) if bar <= 0.0 else bar
	var top: float = vp.y - TAIL_LIP - door_h
	if bar <= 0.0:
		top = vp.y - reserved + (reserved - door_h) * 0.5
	return {"id": "create", "kind": "button", "label": label, "disabled": busy, "primary": true,
		"pinned": true, "bar": reserved, "inset": reserved if inset <= 0.0 else inset,
		"rect": Rect2(24.0, top, door_w, door_h)}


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
	if str(view.get("error", "")) != "":
		var bar: float = reserved if reserved > 0.0 else bar_h(bool(view.get("touch", false)))
		UiChrome.text(c, Vector2(24.0, vp.y - bar - 8.0), str(view["error"]), 12,
			UiChrome.C_DANGER, fonts["med"])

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
