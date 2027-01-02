class_name LeaguePanel
extends RefCounted


const ITEMS := [
	{"id": "nav:fixtures", "label": "TODAY'S FIXTURES", "icon": "fixtures", "pose": "hub"},
	{"id": "nav:news", "label": "NEWS", "icon": "news", "pose": "news_hub"},
	{"id": "nav:pulse", "label": "PULSE", "icon": "pulse", "pose": "pulse"},
	{"id": "nav:table", "label": "TABLES", "icon": "table", "pose": "table"},
	{"id": "nav:europe", "label": "EUROPE", "icon": "europe", "pose": "europe"},
	{"id": "nav:conmebol", "label": "CONMEBOL", "icon": "conmebol", "pose": "conmebol"},
	{"id": "nav:afc", "label": "AFC", "icon": "afc", "pose": "afc"},
	{"id": "nav:transfers", "label": "TRANSFERS", "icon": "transfers", "pose": "transfers"},
	{"id": "nav:jobs", "label": "JOBS", "icon": "jobs", "pose": "jobs"},
	{"id": "nav:calendar", "label": "CALENDAR", "icon": "calendar", "pose": "calendar"},
	{"id": "nav:interest", "label": "TEAMS OF INTEREST", "icon": "interest", "pose": "interest"},
	{"id": "nav:player_interest", "label": "PLAYERS OF INTEREST", "icon": "player_interest",
		"pose": "player_interest"},
	{"id": "nav:stats", "label": "STATS", "icon": "stats", "pose": "stats"},
	{"id": "nav:system", "label": "SYSTEM", "icon": "system", "pose": "system"},
	{"id": "nav:cups", "label": "CUPS", "icon": "cups", "pose": "cups"},
]

const CUPS_ID := "nav:cups"

const HEAD := 84.0
const ROW_H := 46.0
const ROW_GAP := 4.0


const TAB_W := 24.0
const TAB_H := 104.0


const TAP_DOOR := 48.0


const TAB_INSET := 16.0

const TAB_MARGIN := 8.0

const SLIDE := 0.22

const TAP_FLOOR := 44.0

const TIGHT_HEAD := 66.0

const TIGHT_TAP_HEAD := 48.0

const FOOT := 34.0


var slide := 0.0
var target := 0.0

var active := "nav:fixtures"


var touch := false
var europe_on := true
var conmebol_on := false
var afc_on := true

var cups := false

var news_unread := 0


static func rows(has_cups: bool) -> Array:
	if has_cups:
		return ITEMS
	var out: Array = []
	for item in ITEMS:
		if str(item["id"]) != CUPS_ID:
			out.append(item)
	return out

func open() -> void:
	target = 1.0

func close() -> void:
	target = 0.0

func toggle() -> void:
	target = 0.0 if target > 0.5 else 1.0

func is_open() -> bool:
	return slide > 0.02 or target > 0.5

func settled() -> bool:
	return is_equal_approx(slide, target)


func update(delta: float) -> bool:
	if settled():
		return false
	slide = move_toward(slide, target, delta / SLIDE)
	return true


func settle() -> void:
	slide = target

static func eased(u: float) -> float:
	return u * u * (3.0 - 2.0 * u)

static func metrics(vp: Vector2, count: int = ITEMS.size()) -> Dictionary:
	var n: int = count
	var head := HEAD
	var gap := ROW_GAP
	var row := ROW_H
	var cols := 1
	var floor_y: float = ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp))
	if n <= 0 or float(n) * (row + gap) - gap <= floor_y - head:
		return {"head": head, "row": row, "gap": gap, "cols": cols}
	gap = 2.0
	head = TIGHT_HEAD
	var room: float = floor_y - head
	if float(n) * (row + gap) - gap <= room:
		row = TAP_FLOOR
		return {"head": head, "row": row, "gap": gap, "cols": cols}
	for candidate in [2, 3, 4]:
		cols = candidate
		if cols >= 3:
			head = TIGHT_TAP_HEAD
			room = floor_y - head
		var lines: int = int(ceil(float(n) / float(cols)))
		var fit: float = (room + gap) / float(lines) - gap
		if fit >= TAP_FLOOR or candidate == 4:
			row = clampf(fit, TAP_FLOOR, ROW_H)
			return {"head": head, "row": row, "gap": gap, "cols": cols}
	return {"head": head, "row": row, "gap": gap, "cols": cols}

func width(vp: Vector2) -> float:
	var base: float = minf(300.0, vp.x * 0.84)
	if int(metrics(vp, items().size())["cols"]) >= 2:
		return minf(maxf(base, 560.0), vp.x * 0.94)
	return base

func panel_rect(vp: Vector2) -> Rect2:
	var w := width(vp)
	return Rect2(-w + w * eased(slide), 0.0, w, vp.y)


func tab_rect(vp: Vector2) -> Rect2:
	var door: Rect2 = LeagueExtra.nav_rect(vp, touch)
	if door.size.x > 0.0:
		return door
	if touch:
		return Rect2(TAB_INSET, vp.y * 0.5 - TAP_DOOR * 0.5, TAP_DOOR, TAP_DOOR)
	return Rect2(TAB_MARGIN, vp.y * 0.5 - TAB_H * 0.5, TAB_W, TAB_H)

func items() -> Array:
	var out: Array = []
	for item in rows(cups):
		if not europe_on and str(item["id"]) == "nav:europe":
			continue
		if not conmebol_on and str(item["id"]) == "nav:conmebol":
			continue
		if not afc_on and str(item["id"]) == "nav:afc":
			continue
		if str(item["id"]) == "nav:news" and news_unread > 0:
			var copy: Dictionary = item.duplicate()
			copy["badge"] = news_unread
			out.append(copy)
			continue
		out.append(item)
	return out


func item_rect(vp: Vector2, index: int) -> Rect2:
	var fit := metrics(vp, items().size())
	var cols := int(fit["cols"])
	var col := index % cols
	var line := int(index / cols)
	var with_gap := (float(cols) - 1.0) * 6.0
	var cell: float = (width(vp) - 24.0 - with_gap) / float(cols)
	return Rect2(panel_rect(vp).position.x + 12.0 + float(col) * (cell + 6.0),
		float(fit["head"]) + float(line) * (float(fit["row"]) + float(fit["gap"])),
		cell, float(fit["row"]))


static func row_h(vp: Vector2, count: int = ITEMS.size()) -> float:
	return float(metrics(vp, count)["row"])


func hit(p: Vector2, vp: Vector2) -> String:
	if active == "":
		return ""
	if slide <= 0.02:
		return "panel" if tab_rect(vp).has_point(p) and target <= 0.5 else ""
	var rect := panel_rect(vp)
	if not rect.has_point(p):
		return "panel:close"
	var list := items()
	for i in range(list.size()):
		if item_rect(vp, i).has_point(p):
			return str(list[i]["id"])


	return ""

