class_name CustomClubDatePicker
extends Control

const ROW_H := 44.0
const GAP := 8.0
const PAD := 4.0
const CELL_GAP := 5.0
const HEADER_H := 18.0
const GRID_ROWS := 6
const CARD_H := 466.0
const CAPTION_H := 22.0
const LABEL_SHARE := 0.34
const MIN_YEAR := 1900
const MAX_YEAR := 2008
const DEFAULT_DATE := [1978, 1, 1]
const PATH := "manager/date_of_birth"

var form: Control = null
var raw := ""
var expanded := false
var view_year := 1978
var view_month := 1
var view_day := 1
var min_year := MIN_YEAR
var max_year := MAX_YEAR
var show_age := true
var ref_date := CustomClubSquad.REFERENCE_DATE
var year_focused := false
var year_text := ""
var _trigger: Panel = null
var _trigger_text: Label = null
var _trigger_arrow: Label = null
var _card: Panel = null
var _year_buttons: Dictionary = {}
var _year_panel: Panel = null
var _year_label: Label = null
var _month_buttons: Dictionary = {}
var _month_panel: Panel = null
var _month_label: Label = null
var _week_labels: Array = []
var _days: Array = []
var _done: CompactDoorButton = null


func _init() -> void:
	name = "DatePicker"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()


static func row_height(row: Dictionary, _wide: float, narrow_form: bool = false) -> float:
	var base: float = ROW_H + (CAPTION_H if narrow_form else 0.0)
	return base + GAP + CARD_H if bool(row.get("expanded", false)) else base


static func trigger_text(value: String, with_age: bool,
		reference: String = CustomClubSquad.REFERENCE_DATE) -> String:
	var shown := value.strip_edges()
	if shown == "":
		return "Not set"
	if GregorianDate.parse(shown).is_empty():
		return shown
	var out := GregorianDate.pretty(shown)
	if with_age:
		out += "  ·  Age %d" % JobPeople.age_on(shown, reference)
	return out


static func view_of(draft: CustomClubDraft) -> Array:
	var parsed := GregorianDate.parse(draft.text_of(PATH))
	if parsed.is_empty():
		return DEFAULT_DATE.duplicate()
	return [int(parsed["year"]), int(parsed["month"]), int(parsed["day"])]


static func write_date(draft: CustomClubDraft, year: int, month: int, day: int) -> void:
	draft.write(PATH, GregorianDate.iso(year, month,
		GregorianDate.clamp_day(year, month, day)))


static func commit_year(draft: CustomClubDraft) -> bool:
	if not draft.date_year_focus:
		return false
	var text := draft.date_year_text
	draft.date_year_focus = false
	draft.date_year_fresh = false
	draft.date_year_text = ""
	if text.length() == 4 and text.is_valid_int():
		var year := clampi(int(text), MIN_YEAR, MAX_YEAR)
		var view := view_of(draft)
		write_date(draft, year, int(view[1]), int(view[2]))
		return true
	return false


static func cancel_year(draft: CustomClubDraft) -> void:
	draft.date_year_focus = false
	draft.date_year_fresh = false
	draft.date_year_text = ""


static func close(draft: CustomClubDraft) -> void:
	cancel_year(draft)
	draft.date_open = false


static func action(draft: CustomClubDraft, arg: String) -> bool:
	if arg == "toggle":
		if draft.date_open:
			commit_year(draft)
			close(draft)
		else:
			draft.date_open = true
			cancel_year(draft)
			draft.focus = ""
		return true
	if not draft.date_open:
		return false
	if arg == "done":
		commit_year(draft)
		close(draft)
		return true
	if arg == "year_focus":
		if draft.date_year_focus:
			commit_year(draft)
		else:
			var current := view_of(draft)
			draft.date_year_focus = true
			draft.date_year_text = str(int(current[0]))
			draft.date_year_fresh = true
			draft.focus = ""
		return true
	commit_year(draft)
	var view := view_of(draft)
	var year := int(view[0])
	var month := int(view[1])
	var day := int(view[2])
	match arg:
		"yminus10":
			year = clampi(year - 10, MIN_YEAR, MAX_YEAR)
		"yplus10":
			year = clampi(year + 10, MIN_YEAR, MAX_YEAR)
		"yprev":
			year = clampi(year - 1, MIN_YEAR, MAX_YEAR)
		"ynext":
			year = clampi(year + 1, MIN_YEAR, MAX_YEAR)
		"mprev":
			month = 12 if month <= 1 else month - 1
		"mnext":
			month = 1 if month >= 12 else month + 1
		_:
			if arg.begins_with("day="):
				var chosen := arg.substr(4)
				if not chosen.is_valid_int():
					return false
				day = int(chosen)
			else:
				return false
	write_date(draft, year, month, day)
	return true


static func step_day(draft: CustomClubDraft, delta: int) -> bool:
	if not draft.date_open:
		return false
	commit_year(draft)
	var view := view_of(draft)
	var next := GregorianDate.add_days(int(view[0]), int(view[1]), int(view[2]), delta,
		MIN_YEAR, MAX_YEAR)
	write_date(draft, int(next[0]), int(next[1]), int(next[2]))
	return true


static func year_key(draft: CustomClubDraft, event: InputEventKey) -> void:
	var code := event.keycode
	if code == KEY_ESCAPE:
		cancel_year(draft)
	elif code == KEY_ENTER or code == KEY_KP_ENTER or code == KEY_TAB:
		commit_year(draft)
	elif code == KEY_BACKSPACE:
		draft.date_year_fresh = false
		draft.date_year_text = draft.date_year_text.substr(0,
			maxi(draft.date_year_text.length() - 1, 0))
	elif event.unicode >= 48 and event.unicode <= 57:
		_year_digit(draft, char(event.unicode))
	elif code >= KEY_0 and code <= KEY_9:
		_year_digit(draft, str(code - KEY_0))


static func _year_digit(draft: CustomClubDraft, ch: String) -> void:
	if draft.date_year_fresh:
		draft.date_year_text = ""
		draft.date_year_fresh = false
	if draft.date_year_text.length() < 4:
		draft.date_year_text += ch


func configure(form_in: Control, row: Dictionary) -> void:
	form = form_in
	raw = str(row.get("raw", row.get("value", "")))
	expanded = bool(row.get("expanded", false))
	min_year = int(row.get("min_year", MIN_YEAR))
	max_year = int(row.get("max_year", MAX_YEAR))
	show_age = bool(row.get("show_age", true))
	ref_date = str(row.get("ref_date", CustomClubSquad.REFERENCE_DATE))
	year_focused = bool(row.get("year_focused", false))
	year_text = str(row.get("year_text", ""))
	var parsed := GregorianDate.parse(raw)
	var base: Array = DEFAULT_DATE.duplicate() if parsed.is_empty() else [
		int(parsed["year"]), int(parsed["month"]), int(parsed["day"])]
	view_year = int(base[0])
	view_month = int(base[1])
	view_day = int(base[2])
	_build()


func _box(fill: Color, border: Color, radius: int = 8) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(1)
	box.set_corner_radius_all(radius)
	return box


func _label(parent: Node, node_name: String, px: int, tone: StringName,
		align: int = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var label := Label.new()
	label.name = node_name
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.horizontal_alignment = align
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", UiTheme.color(tone))
	parent.add_child(label)
	return label


func _button(parent: Node, node_name: String, id: String, text: String, disabled: bool = false) -> CompactDoorButton:
	var door := CompactDoorButton.new()
	door.name = node_name
	door.setup(text)
	door.set_compact(true)
	door.add_theme_font_size_override("font_size", 12)
	door.disabled = disabled
	door.modulate.a = 0.45 if disabled else 1.0
	parent.add_child(door)
	form.doors[id] = door
	return door


func _build() -> void:
	var invalid := raw.strip_edges() != "" and GregorianDate.parse(raw).is_empty()
	_trigger = Panel.new()
	_trigger.name = "Trigger"
	_trigger.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_trigger.add_theme_stylebox_override("panel", _box(UiTheme.color(&"panel"),
		UiTheme.color(&"danger") if invalid else UiTheme.color(&"border")))
	add_child(_trigger)
	form.doors["date:toggle"] = _trigger
	var tone: StringName = &"text"
	if raw.strip_edges() == "":
		tone = &"dim"
	elif invalid:
		tone = &"danger"
	_trigger_text = _label(_trigger, "TriggerText", 14, tone)
	_trigger_text.text = trigger_text(raw, show_age, ref_date)
	_trigger_arrow = _label(_trigger, "Arrow", 13, &"dim", HORIZONTAL_ALIGNMENT_RIGHT)
	_trigger_arrow.text = "▴" if expanded else "▾"
	if not expanded:
		return
	_card = Panel.new()
	_card.name = "Picker"
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_theme_stylebox_override("panel", _box(UiTheme.color(&"panel_light"),
		UiTheme.color(&"border")))
	add_child(_card)
	var min_off := view_year <= min_year
	var max_off := view_year >= max_year
	_year_buttons["yminus10"] = _button(_card, "YearMinus10", "date:yminus10", "−10", min_off)
	_year_buttons["yprev"] = _button(_card, "YearPrev", "date:yprev", "‹", min_off)
	_year_buttons["ynext"] = _button(_card, "YearNext", "date:ynext", "›", max_off)
	_year_buttons["yplus10"] = _button(_card, "YearPlus10", "date:yplus10", "+10", max_off)
	_year_panel = Panel.new()
	_year_panel.name = "YearField"
	_year_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_year_panel.add_theme_stylebox_override("panel", _box(UiTheme.color(&"panel"),
		UiTheme.color(&"gold") if year_focused else UiTheme.color(&"border")))
	_card.add_child(_year_panel)
	form.doors["date:year_focus"] = _year_panel
	_year_label = _label(_year_panel, "YearValue", 14, &"text", HORIZONTAL_ALIGNMENT_CENTER)
	_year_label.text = (year_text + "▏") if year_focused else str(view_year)
	_month_buttons["mprev"] = _button(_card, "MonthPrev", "date:mprev", "‹")
	_month_buttons["mnext"] = _button(_card, "MonthNext", "date:mnext", "›")
	_month_panel = Panel.new()
	_month_panel.name = "MonthField"
	_month_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_month_panel.add_theme_stylebox_override("panel", _box(UiTheme.color(&"panel"),
		UiTheme.color(&"border")))
	_card.add_child(_month_panel)
	_month_label = _label(_month_panel, "MonthValue", 14, &"text",
		HORIZONTAL_ALIGNMENT_CENTER)
	_month_label.text = GregorianDate.month_label(view_month)
	for index in range(7):
		var weekday := _label(_card, "Week%d" % index, 11, &"dim",
			HORIZONTAL_ALIGNMENT_CENTER)
		weekday.text = GregorianDate.weekday_for(index)
		_week_labels.append(weekday)
	var first := GregorianDate.weekday(view_year, view_month, 1)
	for day in range(1, GregorianDate.days_in_month(view_year, view_month) + 1):
		var slot := first + day - 1
		var cell := SegmentButton.new()
		cell.name = "Day%d" % day
		cell.setup(str(day), day == view_day)
		_card.add_child(cell)
		form.doors["date:day=%d" % day] = cell
		_days.append({"day": day, "node": cell, "row": int(slot / 7), "col": slot % 7})
	_done = _button(_card, "Done", "date:done", "DONE")


func settle(holder: Control, wide: float, tall: float, narrow_form: bool) -> void:
	var x0 := 0.0
	var y0 := 0.0
	var control_w := wide
	if narrow_form:
		if holder != null and holder.has_node("Label"):
			var caption := holder.get_node("Label") as Control
			caption.position = Vector2.ZERO
			caption.size = Vector2(wide, CAPTION_H)
		y0 = CAPTION_H
	else:
		x0 = wide * LABEL_SHARE
		if holder != null and holder.has_node("Label"):
			var caption := holder.get_node("Label") as Control
			caption.position = Vector2.ZERO
			caption.size = Vector2(maxf(x0 - GAP, 1.0), ROW_H)
		control_w = maxf(wide - x0, 1.0)
	position = Vector2(x0, y0)
	size = Vector2(control_w, maxf(tall - y0, 1.0))
	if _trigger != null:
		_trigger.position = Vector2.ZERO
		_trigger.size = Vector2(control_w, ROW_H)
		_trigger_text.position = Vector2(12.0, 0.0)
		_trigger_text.size = Vector2(maxf(control_w - 46.0, 1.0), ROW_H)
		_trigger_arrow.position = Vector2(maxf(control_w - 32.0, 0.0), 0.0)
		_trigger_arrow.size = Vector2(20.0, ROW_H)
	if _card == null:
		return
	var card_y := ROW_H + GAP
	_card.position = Vector2(0.0, card_y)
	_card.size = Vector2(control_w, CARD_H)
	var inner_x := PAD
	var inner_w := maxf(control_w - 2.0 * PAD, 1.0)
	var y := PAD
	var y10_w := 48.0
	var arrow_w := 44.0
	var x := inner_x
	_put(_year_buttons["yminus10"], Vector2(x, y), Vector2(y10_w, ROW_H))
	x += y10_w + CELL_GAP
	_put(_year_buttons["yprev"], Vector2(x, y), Vector2(arrow_w, ROW_H))
	x += arrow_w + CELL_GAP
	var plus_w := y10_w
	var next_x := inner_x + inner_w - plus_w - CELL_GAP - arrow_w
	_put(_year_buttons["ynext"], Vector2(next_x, y), Vector2(arrow_w, ROW_H))
	_put(_year_buttons["yplus10"], Vector2(inner_x + inner_w - plus_w, y),
		Vector2(plus_w, ROW_H))
	var field_w := maxf(next_x - CELL_GAP - x, 1.0)
	_put(_year_panel, Vector2(x, y), Vector2(field_w, ROW_H))
	_put(_year_label, Vector2.ZERO, Vector2(field_w, ROW_H))
	y += ROW_H + CELL_GAP
	_put(_month_buttons["mprev"], Vector2(inner_x, y), Vector2(arrow_w, ROW_H))
	_put(_month_buttons["mnext"], Vector2(inner_x + inner_w - arrow_w, y),
		Vector2(arrow_w, ROW_H))
	var month_x := inner_x + arrow_w + CELL_GAP
	var month_w := maxf(inner_w - 2.0 * (arrow_w + CELL_GAP), 1.0)
	_put(_month_panel, Vector2(month_x, y), Vector2(month_w, ROW_H))
	_put(_month_label, Vector2.ZERO, Vector2(month_w, ROW_H))
	y += ROW_H + CELL_GAP
	var cell_w := maxf((inner_w - CELL_GAP * 6.0) / 7.0, 1.0)
	for index in range(_week_labels.size()):
		var weekday := _week_labels[index] as Label
		_put(weekday, Vector2(inner_x + float(index) * (cell_w + CELL_GAP), y),
			Vector2(cell_w, HEADER_H))
	y += HEADER_H + 4.0
	for raw_day in _days:
		var row_data: Dictionary = raw_day
		var at := Vector2(inner_x + float(int(row_data["col"])) * (cell_w + CELL_GAP),
			y + float(int(row_data["row"])) * (ROW_H + CELL_GAP))
		_put(row_data["node"] as Control, at, Vector2(cell_w, ROW_H))
	y += float(GRID_ROWS) * ROW_H + float(GRID_ROWS - 1) * CELL_GAP + CELL_GAP
	var done_w := inner_w if control_w < 440.0 else 140.0
	var done_x := inner_x if wide < 440.0 else inner_x + inner_w - done_w
	_put(_done, Vector2(done_x, y), Vector2(done_w, ROW_H))


static func _put(node: Control, at: Vector2, extent: Vector2) -> void:
	if node == null:
		return
	node.position = at
	node.size = extent
