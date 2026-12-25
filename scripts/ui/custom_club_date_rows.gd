class_name CustomClubDateRows
extends RefCounted

const PATH := "manager/date_of_birth"
const ROW_H := 44.0
const GAP := 8.0
const CAPTION_H := 22.0
const LABEL_SHARE := 0.34
const NARROW := 440.0
const PAD := 8.0
const COL_GAP := 6.0
const CELL_GAP := 6.0
const WEEKDAY_H := 18.0
const WEEKDAYS := ["Su", "Mo", "Tu", "We", "Th", "Fr", "Sa"]

static func trigger(draft: CustomClubDraft) -> Dictionary:
	var raw := draft.text_of(PATH)
	var trimmed := raw.strip_edges()
	return {"kind": "date", "path": PATH, "label": "Date of birth",
		"value": trigger_text(raw), "open": draft.date_open, "empty": trimmed == "",
		"invalid": trimmed != "" and not GregorianDate.valid(raw)}

static func panel(draft: CustomClubDraft) -> Dictionary:
	return {"kind": "date_panel", "path": PATH, "view": draft.date_view,
		"typing": draft.date_typing, "year_text": draft.date_year_text}

static func trigger_text(raw: String) -> String:
	var trimmed := raw.strip_edges()
	if trimmed == "":
		return "Not set"
	var parsed := GregorianDate.parse(raw)
	if bool(parsed.get("ok", false)):
		var age := JobPeople.age_on(raw, CustomClubSquad.REFERENCE_DATE)
		return "%d %s %d  ·  Age %d" % [int(parsed["day"]),
			GregorianDate.MONTHS_SHORT[int(parsed["month"]) - 1], int(parsed["year"]), age]
	return trimmed

static func height(row: Dictionary, wide: float) -> float:
	var kind := str(row.get("kind", ""))
	if kind == "date":
		return ROW_H if wide >= NARROW else CAPTION_H + ROW_H
	if kind == "date_panel":
		var view := GregorianDate.parse(str(row.get("view", GregorianDate.DEFAULT_VIEW)))
		if not bool(view.get("ok", false)):
			view = GregorianDate.parse(GregorianDate.DEFAULT_VIEW)
		var year := int(view["year"])
		var month := int(view["month"])
		var offset := GregorianDate.weekday(year, month, 1)
		var weeks := ceili(float(offset + GregorianDate.days_in_month(year, month)) / 7.0)
		return 194.0 + float(weeks) * ROW_H + float(maxi(weeks - 1, 0)) * CELL_GAP
	return -1.0


static func fill_special(holder: Control, form: Control, row: Dictionary) -> bool:
	var kind := str(row.get("kind", ""))
	if kind == "date":
		_fill_trigger(holder, form, row)
		return true
	if kind == "date_panel":
		_fill_panel(holder, form, row)
		return true
	return false


static func lay(holder: Control, row: Dictionary, wide: float) -> void:
	var kind := str(row.get("kind", ""))
	var narrow := wide < NARROW
	var x0: float = 0.0 if narrow else wide * LABEL_SHARE
	if kind == "date":
		var label := holder.get_node("Label") as Control
		var y0: float = CAPTION_H if narrow else 0.0
		label.position = Vector2.ZERO
		label.size = Vector2(wide if narrow else x0 - GAP, CAPTION_H if narrow else ROW_H)
		var field := holder.get_node("Field") as Control
		field.position = Vector2(x0, y0)
		field.size = Vector2(maxf(wide - x0, 1.0), ROW_H)
		var arrow := field.get_node("Arrow") as Label
		arrow.position = Vector2(field.size.x - 26.0, 0.0)
		arrow.size = Vector2(18.0, ROW_H)
		var value := field.get_node("Value") as Label
		value.position = Vector2(10.0, 0.0)
		value.size = Vector2(maxf(field.size.x - 42.0, 1.0), ROW_H)
		return
	var card := holder.get_node("Card") as Control
	card.position = Vector2(x0, 0.0)
	card.size = Vector2(maxf(wide - x0, 1.0), holder.size.y)
	_lay_panel(card, row)


static func _fill_trigger(holder: Control, form: Control, row: Dictionary) -> void:
	CustomClubFormParts.caption(holder, "Label", str(row.get("label", "")), &"soft", 13)
	var field := _panel("Field")
	holder.add_child(field)
	var danger := bool(row.get("invalid", false))
	var edge: Color = UiTheme.color(&"danger") if danger else UiTheme.color(&"border")
	_box(field, edge, 1)
	var value := CustomClubFormParts.caption(field, "Value", str(row.get("value", "")),
		&"dim" if bool(row.get("empty", false)) else &"text", 14)
	var arrow_label: String = "▾"
	if bool(row.get("open", false)):
		arrow_label = "▴"
	var arrow := CustomClubFormParts.caption(field, "Arrow", arrow_label, &"soft", 13)
	arrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	form.doors["date:toggle"] = field


static func _fill_panel(holder: Control, form: Control, row: Dictionary) -> void:
	var card := _panel("Card")
	holder.add_child(card)
	_box(card, UiTheme.color(&"border"), 1)
	var view := GregorianDate.parse(str(row.get("view", GregorianDate.DEFAULT_VIEW)))
	if not bool(view.get("ok", false)):
		view = GregorianDate.parse(GregorianDate.DEFAULT_VIEW)
	var year := int(view["year"])
	var month := int(view["month"])
	var day := int(view["day"])
	var typing := bool(row.get("typing", false))
	_door(card, form, "date:yminus10", "−10", year <= GregorianDate.MIN_YEAR)
	_door(card, form, "date:yprev", "‹", year <= GregorianDate.MIN_YEAR)
	var year_box := _panel("YearBox")
	card.add_child(year_box)
	_box(year_box, UiTheme.color(&"gold") if typing else UiTheme.color(&"border"),
		2 if typing else 1)
	var year_shown: String = str(row.get("year_text")) + "▏" if typing else str(year)
	var year_label := CustomClubFormParts.caption(year_box, "YearValue", year_shown, &"text", 14)
	year_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	form.doors["date:year"] = year_box
	_door(card, form, "date:ynext", "›", year >= GregorianDate.PICKER_MAX_YEAR)
	_door(card, form, "date:yplus10", "+10", year >= GregorianDate.PICKER_MAX_YEAR)
	_door(card, form, "date:mprev", "‹", false)
	var month_label := CustomClubFormParts.caption(card, "Month",
		GregorianDate.MONTHS[month - 1], &"text", 14)
	month_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_door(card, form, "date:mnext", "›", false)
	for i in range(WEEKDAYS.size()):
		var wd := CustomClubFormParts.caption(card, "Wd%d" % i, str(WEEKDAYS[i]), &"dim", 11)
		wd.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var offset := GregorianDate.weekday(year, month, 1)
	var days := GregorianDate.days_in_month(year, month)
	for d in range(1, days + 1):
		var cell := SegmentButton.new()
		cell.name = "Day%d" % d
		cell.setup(str(d), d == day)
		card.add_child(cell)
		cell.set_meta("grid_row", (offset + d - 1) / 7)
		cell.set_meta("grid_col", (offset + d - 1) % 7)
		form.doors["date:day:%d" % d] = cell
	var done := DoorButton.new()
	done.name = "Done"
	done.setup("DONE", DoorButton.PLAIN)
	done.add_theme_font_size_override("font_size", 13)
	card.add_child(done)
	form.doors["date:done"] = done


static func _lay_panel(card: Control, row: Dictionary) -> void:
	var pad_x: float = PAD if card.size.x >= NARROW else 0.0
	var inner := maxf(card.size.x - 2.0 * pad_x, 1.0)
	var decade := clampf(inner * 0.14, 52.0, 64.0)
	var center := maxf(inner - 2.0 * (decade + ROW_H) - 4.0 * COL_GAP, 1.0)
	var year_y := PAD
	_lay_row_control(card, "date:yminus10", Vector2(pad_x, year_y), Vector2(decade, ROW_H))
	var x: float = pad_x + decade + COL_GAP
	_lay_row_control(card, "date:yprev", Vector2(x, year_y), Vector2(ROW_H, ROW_H))
	x += ROW_H + COL_GAP
	var year_box := card.get_node("YearBox") as Control
	year_box.position = Vector2(x, year_y)
	year_box.size = Vector2(center, ROW_H)
	x += center + COL_GAP
	_lay_row_control(card, "date:ynext", Vector2(x, year_y), Vector2(ROW_H, ROW_H))
	x += ROW_H + COL_GAP
	_lay_row_control(card, "date:yplus10", Vector2(x, year_y), Vector2(decade, ROW_H))
	var month_y := year_y + ROW_H + GAP
	_lay_row_control(card, "date:mprev", Vector2(pad_x, month_y), Vector2(ROW_H, ROW_H))
	var month := card.get_node("Month") as Control
	month.position = Vector2(pad_x + ROW_H + COL_GAP, month_y)
	month.size = Vector2(maxf(inner - 2.0 * (ROW_H + COL_GAP), 1.0), ROW_H)
	_lay_row_control(card, "date:mnext", Vector2(pad_x + inner - ROW_H, month_y),
		Vector2(ROW_H, ROW_H))
	var wd_y := month_y + ROW_H + GAP
	var cell_w := (inner - COL_GAP * 6.0) / 7.0
	for i in range(WEEKDAYS.size()):
		var wd := card.get_node("Wd%d" % i) as Control
		wd.position = Vector2(pad_x + float(i) * (cell_w + COL_GAP), wd_y)
		wd.size = Vector2(cell_w, WEEKDAY_H)
	var grid_y := wd_y + WEEKDAY_H + 4.0
	var weeks := 1
	for child in card.get_children():
		if child.name.begins_with("Day"):
			var row_i := int(child.get_meta("grid_row", 0))
			var col_i := int(child.get_meta("grid_col", 0))
			weeks = maxi(weeks, row_i + 1)
			(child as Control).position = Vector2(pad_x + float(col_i) * (cell_w + COL_GAP),
				grid_y + float(row_i) * (ROW_H + CELL_GAP))
			(child as Control).size = Vector2(cell_w, ROW_H)
	var done_y := grid_y + float(weeks) * ROW_H + float(maxi(weeks - 1, 0)) * CELL_GAP + GAP
	var done := card.get_node("Done") as Control
	var done_w: float = inner if card.size.x < NARROW else minf(200.0, inner)
	done.position = Vector2(pad_x + inner - done_w, done_y)
	done.size = Vector2(done_w, ROW_H)


static func _lay_row_control(card: Control, id: String, at: Vector2, extent: Vector2) -> void:
	for child in card.get_children():
		if str(child.get_meta("door_id", "")) == id:
			_place(child as Control, at, extent)
			return


static func _door(card: Control, form: Control, id: String, text: String, off: bool) -> void:
	var door := CompactDoorButton.new()
	door.name = id.replace(":", "_")
	door.set_meta("door_id", id)
	door.setup(text)
	door.set_compact(true)
	door.add_theme_font_size_override("font_size", 12)
	door.disabled = off
	door.modulate.a = 0.45 if off else 1.0
	card.add_child(door)
	form.doors[id] = door


static func _panel(node_name: String) -> Panel:
	var panel := Panel.new()
	panel.name = node_name
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return panel


static func _box(panel: Panel, edge: Color, width: int) -> void:
	var base := UiTheme.box(&"Panel", &"panel")
	var box: StyleBoxFlat = base.duplicate() if base != null else StyleBoxFlat.new()
	box.set_border_width_all(width)
	box.border_color = edge
	panel.add_theme_stylebox_override("panel", box)


static func apply(draft: CustomClubDraft, arg: String) -> bool:
	if arg == "toggle":
		if draft.date_open:
			close(draft)
		else:
			open(draft)
		return true
	if not draft.date_open:
		return false
	if arg == "year":
		_toggle_year(draft)
		return true
	if draft.date_typing:
		blur_year(draft, true)
	if arg == "done":
		close(draft)
		return true
	return _step(draft, arg)


static func _toggle_year(draft: CustomClubDraft) -> void:
	if draft.date_typing:
		blur_year(draft, true)
		return
	draft.date_typing = true
	draft.date_year_fresh = true
	draft.date_year_text = str(int(view_of(draft)["year"]))
	draft.focus = ""


static func _step(draft: CustomClubDraft, arg: String) -> bool:
	var view := view_of(draft)
	var year := int(view["year"])
	var month := int(view["month"])
	var day := int(view["day"])
	if arg.begins_with("day:"):
		var picked := int(arg.substr(4))
		if picked < 1 or picked > GregorianDate.days_in_month(year, month):
			return true
		write(draft, year, month, picked)
	elif arg == "mprev" or arg == "mnext":
		var next_month: int = month + (-1 if arg == "mprev" else 1)
		if next_month < 1:
			next_month = 12
		elif next_month > 12:
			next_month = 1
		write(draft, year, next_month, day)
	elif arg == "yprev" or arg == "ynext" or arg == "yminus10" or arg == "yplus10":
		return _step_year(draft, arg, year, month, day)
	else:
		return false
	return true


static func _step_year(draft: CustomClubDraft, arg: String, year: int, month: int,
		day: int) -> bool:
	var deltas := {"yprev": -1, "ynext": 1, "yminus10": -10, "yplus10": 10}
	if not deltas.has(arg):
		return false
	var delta := int(deltas[arg])
	var low := delta < 0 and year <= GregorianDate.MIN_YEAR
	var high := delta > 0 and year >= GregorianDate.PICKER_MAX_YEAR
	if low or high:
		return true
	write(draft, clampi(year + delta, GregorianDate.MIN_YEAR,
		GregorianDate.PICKER_MAX_YEAR), month, day)
	return true


static func key(draft: CustomClubDraft, event: InputEventKey) -> bool:
	var code := event.keycode
	if event.unicode >= 48 and event.unicode <= 57:
		var digit := char(event.unicode)
		if draft.date_year_fresh:
			draft.date_year_text = digit
			draft.date_year_fresh = false
		elif draft.date_year_text.length() < 4:
			draft.date_year_text += digit
		return true
	if code >= KEY_0 and code <= KEY_9 and event.unicode == 0:
		var key_digit := char(48 + code - KEY_0)
		if draft.date_year_fresh:
			draft.date_year_text = key_digit
			draft.date_year_fresh = false
		elif draft.date_year_text.length() < 4:
			draft.date_year_text += key_digit
		return true
	if code == KEY_ESCAPE:
		blur_year(draft, false)
	elif code == KEY_ENTER or code == KEY_KP_ENTER or code == KEY_TAB:
		blur_year(draft, true)
	elif code == KEY_BACKSPACE:
		var text := draft.date_year_text
		draft.date_year_text = text.substr(0, maxi(text.length() - 1, 0))
		draft.date_year_fresh = false
	return true


static func open_key(draft: CustomClubDraft, code: int) -> bool:
	if code == KEY_ESCAPE or code == KEY_ENTER or code == KEY_KP_ENTER:
		close(draft)
		return true
	if code == KEY_LEFT or code == KEY_RIGHT:
		var view := view_of(draft)
		var moved := GregorianDate.shift_day(int(view["year"]), int(view["month"]),
			int(view["day"]), -1 if code == KEY_LEFT else 1)
		var text := GregorianDate.clamp_picker(GregorianDate.format(int(moved["year"]),
			int(moved["month"]), int(moved["day"])))
		var parsed := GregorianDate.parse(text)
		write(draft, int(parsed["year"]), int(parsed["month"]), int(parsed["day"]))
		return true
	return false


static func open(draft: CustomClubDraft) -> void:
	var raw := draft.text_of(PATH)
	draft.date_view = raw if GregorianDate.valid(raw) else GregorianDate.DEFAULT_VIEW
	draft.date_open = true
	draft.date_typing = false
	draft.date_year_text = ""
	draft.date_year_fresh = false
	draft.focus = ""


static func close(draft: CustomClubDraft) -> void:
	blur_year(draft, true)
	draft.date_open = false
	draft.date_typing = false
	draft.date_year_text = ""
	draft.date_year_fresh = false


static func blur_year(draft: CustomClubDraft, commit: bool) -> void:
	if not draft.date_typing:
		return
	var text := draft.date_year_text.strip_edges()
	if commit and text.length() == 4 and text.is_valid_int():
		var view := view_of(draft)
		write(draft, clampi(int(text), GregorianDate.MIN_YEAR,
			GregorianDate.PICKER_MAX_YEAR), int(view["month"]), int(view["day"]))
	draft.date_typing = false
	draft.date_year_text = ""
	draft.date_year_fresh = false


static func view_of(draft: CustomClubDraft) -> Dictionary:
	var view := GregorianDate.parse(draft.date_view)
	if bool(view.get("ok", false)):
		return view
	return GregorianDate.parse(GregorianDate.DEFAULT_VIEW)


static func write(draft: CustomClubDraft, year: int, month: int, day: int) -> void:
	var clamped := mini(day, GregorianDate.days_in_month(year, month))
	var text := GregorianDate.format(year, month, clamped)
	draft.write(PATH, text)
	draft.date_view = text


static func _place(node: Control, at: Vector2, extent: Vector2) -> void:
	node.position = at
	node.size = extent
