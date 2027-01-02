class_name LeagueSystemSheet
extends RefCounted


const HEADER := 58.0
const ROW_H := 46.0
const ROW_GAP := 8.0


const ACTIONS := [
	{"id": "sys:detail", "label": "SIMULATION DETAIL",
		"hint": "switch leagues between Full and Fast at next season boundary"},
	{"id": "sys:quick", "label": "QUICK SAVE", "hint": "overwrite this save"},
	{"id": "sys:save", "label": "SAVE AS", "hint": "write a copy under a name"},
	{"id": "sys:load", "label": "LOAD", "hint": "open another save — this one unloads"},
	{"id": "sys:menu", "label": "MAIN MENU", "hint": "leave the season"},
	{"id": "sys:quit", "label": "QUIT", "hint": "close the game"},
]

var hints := DateHints.new()

var board := SystemBoard.new()
var _items: Array = []
var _focus: bool = false

static func row_h() -> float:
	return ChromeRhythm.stack_pitch(ROW_H, ChromeRhythm.INSET_Y, UiTheme.bold(),
		SystemBoard.ROW_LABEL_SIZE, SystemBoard.ROW_HINT_SIZE)


func layout(vp: Vector2, view: Dictionary) -> Array:
	var items: Array = []
	var touch := bool(view.get("touch", false))
	var w := ResponsiveGrid.usable_width(vp)
	var x := ResponsiveGrid.MARGIN
	var y := HEADER + 26.0
	var bold := UiTheme.bold()
	var action_h := row_h()
	if bool(view.get("naming", false)):
		var caption_room: float = maxf(12.0,
			ChromeRhythm.box_h(bold, SystemBoard.FIELD_CAPTION_SIZE) + SystemBoard.FIELD_CAPTION_DROP)
		var field_h: float = UiChrome.tap_h(ChromeRhythm.pitch(40.0, bold,
			SystemBoard.FIELD_SIZE, ChromeRhythm.INSET_Y * 2.0), touch)
		var btn_h: float = ChromeRhythm.pitch(ROW_H, bold, SystemBoard.DOOR_SIZE,
			ChromeRhythm.INSET_Y * 2.0)
		var half := ResponsiveGrid.cell_width(w, 2)
		var second_x := ResponsiveGrid.cell_x(1, 2, half, ResponsiveGrid.GUTTER, x)
		items.append({"id": "sys:name", "kind": "field", "label": "SAVE NAME",
			"rect": Rect2(x, y + caption_room, w, field_h), "value": str(view.get("save_name", ""))})
		y += caption_room + field_h + 24.0
		items.append({"id": "sys:commit", "kind": "button", "label": "SAVE", "primary": true,
			"rect": Rect2(x, y, half, btn_h)})
		items.append({"id": "sys:cancel", "kind": "button", "label": "CANCEL",
			"rect": Rect2(second_x, y, half, btn_h)})
		y += btn_h + 18.0
	var grid := ResponsiveGrid.layout(vp)
	var cols: int = int(grid["cols"])
	var cell_w: float = float(grid["cell_w"])
	var gutter: float = float(grid["gutter"])
	var action_y := y
	for i in range(ACTIONS.size()):
		var action: Dictionary = ACTIONS[i]
		var ax: float = ResponsiveGrid.cell_x(i, cols, cell_w, gutter, x)
		var ay: float = action_y + float(int(i / float(cols))) * (action_h + ROW_GAP)
		var hint := str(action["hint"])
		if str(action["id"]) == "sys:detail" and int(view.get("pending_detail", 0)) > 0:
			hint += " · %d queued" % int(view.get("pending_detail", 0))
		items.append({"id": str(action["id"]), "kind": "row", "label": str(action["label"]),
			"hint": hint, "rect": Rect2(ax, ay, cell_w, action_h)})

	items.append({"id": "back", "kind": "button", "label": "BACK", "pinned": true,
		"rect": LeagueExtra.back_rect(touch)})
	_items = items
	_focus = str(view.get("focus", "")) == LeagueFieldFocus.SYSTEM
	board.settle(items, _focus)
	return items


func settle(_content: Array, _vp: Vector2) -> void:
	_reboard.call_deferred()


func _reboard() -> void:
	board.settle(_items, _focus)


func system_layer() -> Control:
	return board


# gd-tools: no cover start

func draw_chrome(c: CanvasItem, vp: Vector2, fonts: Dictionary, view: Dictionary,
		hints: DateHints) -> void:
	var bold: Font = fonts["bold"]
	var date := str(view.get("date", ""))
	var label := FixtureCalendar.day_label(date)
	var parts: Array = []
	if str(view.get("name", "")) != "":
		parts.append(str(view.get("name", "")))
	if label != "":
		parts.append(label)
	LeagueExtra.header(c, vp, fonts, "SYSTEM", " · ".join(PackedStringArray(parts)), 0.0, true,
		bool(view.get("touch", false)))
	if date != "":
		hints.add(DateHints.strip_right(bold, label, vp.x - 24.0, 34.0,
			UiTypography.size(&"caption")), date)


	var status := str(view.get("status", ""))
	var error := str(view.get("error", ""))
	if error != "":
		UiChrome.text(c, Vector2(24.0, HEADER + 14.0), error, &"label", UiChrome.C_DANGER,
			fonts["med"])
	elif status != "":
		UiChrome.text(c, Vector2(24.0, HEADER + 14.0), status, &"label", UiChrome.C_LIVE, bold)

# gd-tools: no cover end
