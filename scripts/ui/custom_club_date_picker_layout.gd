class_name CustomClubDatePickerLayout
extends RefCounted

const ROW_H := 44.0
const GAP := 8.0
const PAD := 4.0
const CELL_GAP := 3.0
const ROW_GAP := 5.0
const HEADER_H := 18.0
const GRID_ROWS := 6
const CARD_H := 466.0
const CAPTION_H := 22.0
const LABEL_SHARE := 0.34

var view = null


func _init(host: Control) -> void:
	view = host


static func row_h() -> float:
	return ChromeRhythm.pitch(ROW_H, UiTypography.font(&"body"), &"body")


static func caption_h() -> float:
	return ChromeRhythm.pitch(CAPTION_H, UiTypography.font(&"body"), &"body",
		ChromeRhythm.CLEAR)


func build(trigger: String) -> void:
	var invalid: bool = view.raw.strip_edges() != "" and GregorianDate.parse(view.raw).is_empty()
	view._trigger = Panel.new()
	view._trigger.name = "Trigger"
	view._trigger.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view._trigger.add_theme_stylebox_override("panel", _box(UiTheme.color(&"panel"),
		UiTheme.color(&"danger") if invalid else UiTheme.color(&"border")))
	view.add_child(view._trigger)
	view.form.doors["date:toggle"] = view._trigger
	var tone: StringName = &"text"
	if view.raw.strip_edges() == "":
		tone = &"dim"
	elif invalid:
		tone = &"danger"
	view._trigger_text = _label(view._trigger, "TriggerText", &"lead", tone)
	view._trigger_text.text = trigger
	view._trigger_arrow = _label(view._trigger, "Arrow", &"body", &"dim", HORIZONTAL_ALIGNMENT_RIGHT)
	view._trigger_arrow.text = "▴" if view.expanded else "▾"
	if not view.expanded:
		return
	view._card = Panel.new()
	view._card.name = "Picker"
	view._card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view._card.add_theme_stylebox_override("panel", _box(UiTheme.color(&"panel_light"),
		UiTheme.color(&"border")))
	view.add_child(view._card)
	var min_off: bool = view.view_year <= view.min_year
	var max_off: bool = view.view_year >= view.max_year
	view._year_buttons["yminus10"] = _button(view._card, "YearMinus10", "date:yminus10", "−10", min_off)
	view._year_buttons["yprev"] = _button(view._card, "YearPrev", "date:yprev", "‹", min_off)
	view._year_buttons["ynext"] = _button(view._card, "YearNext", "date:ynext", "›", max_off)
	view._year_buttons["yplus10"] = _button(view._card, "YearPlus10", "date:yplus10", "+10", max_off)
	view._year_panel = Panel.new()
	view._year_panel.name = "YearField"
	view._year_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view._year_panel.add_theme_stylebox_override("panel", _box(UiTheme.color(&"panel"),
		UiTheme.color(&"gold") if view.year_focused else UiTheme.color(&"border")))
	view._card.add_child(view._year_panel)
	view.form.doors["date:year_focus"] = view._year_panel
	view._year_label = _label(view._year_panel, "YearValue", &"lead", &"text", HORIZONTAL_ALIGNMENT_CENTER)
	view._year_label.text = (view.year_text + "▏") if view.year_focused else str(view.view_year)
	view._month_buttons["mprev"] = _button(view._card, "MonthPrev", "date:mprev", "‹")
	view._month_buttons["mnext"] = _button(view._card, "MonthNext", "date:mnext", "›")
	view._month_panel = Panel.new()
	view._month_panel.name = "MonthField"
	view._month_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view._month_panel.add_theme_stylebox_override("panel", _box(UiTheme.color(&"panel"),
		UiTheme.color(&"border")))
	view._card.add_child(view._month_panel)
	view._month_label = _label(view._month_panel, "MonthValue", &"lead", &"text",
		HORIZONTAL_ALIGNMENT_CENTER)
	view._month_label.text = GregorianDate.month_label(view.view_month)
	for index in range(7):
		var weekday := _label(view._card, "Week%d" % index, &"label", &"dim",
			HORIZONTAL_ALIGNMENT_CENTER)
		weekday.text = GregorianDate.weekday_for(index)
		view._week_labels.append(weekday)
	var first := GregorianDate.weekday(view.view_year, view.view_month, 1)
	for day in range(1, GregorianDate.days_in_month(view.view_year, view.view_month) + 1):
		var slot := first + day - 1
		var cell := SegmentButton.new()
		cell.name = "Day%d" % day
		cell.setup(str(day), day == view.view_day)
		view._card.add_child(cell)
		view.form.doors["date:day=%d" % day] = cell
		view._days.append({"day": day, "node": cell, "row": int(slot / 7), "col": slot % 7})
	view._done = _button(view._card, "Done", "date:done", "DONE")


func settle(holder: Control, wide: float, tall: float, narrow_form: bool) -> void:
	var x0 := 0.0
	var y0 := 0.0
	var control_w := wide
	var band := caption_h()
	if narrow_form:
		if holder != null and holder.has_node("Label"):
			var caption := holder.get_node("Label") as Label
			caption.vertical_alignment = VERTICAL_ALIGNMENT_TOP
			caption.position = Vector2.ZERO
			caption.size = Vector2(wide, band)
		y0 = band
	else:
		x0 = wide * LABEL_SHARE
		if holder != null and holder.has_node("Label"):
			var caption := holder.get_node("Label") as Label
			caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			caption.position = Vector2.ZERO
			caption.size = Vector2(maxf(x0 - GAP, 1.0), ROW_H)
		control_w = maxf(wide - x0, 1.0)
	view.position = Vector2(x0, y0)
	view.size = Vector2(control_w, maxf(tall - y0, 1.0))
	if view._trigger != null:
		view._trigger.position = Vector2.ZERO
		view._trigger.size = Vector2(control_w, ROW_H)
		view._trigger_text.position = Vector2(12.0, 0.0)
		view._trigger_text.size = Vector2(maxf(control_w - 46.0, 1.0), ROW_H)
		view._trigger_arrow.position = Vector2(maxf(control_w - 32.0, 0.0), 0.0)
		view._trigger_arrow.size = Vector2(20.0, ROW_H)
	if view._card == null:
		return
	var card_y := ROW_H + GAP
	view._card.position = Vector2(0.0, card_y)
	view._card.size = Vector2(control_w, CARD_H)
	var inner_x := PAD
	var inner_w := maxf(control_w - 2.0 * PAD, 1.0)
	var y := PAD
	var y10_w := 48.0
	var arrow_w := 44.0
	var x := inner_x
	_put(view._year_buttons["yminus10"], Vector2(x, y), Vector2(y10_w, ROW_H))
	x += y10_w + CELL_GAP
	_put(view._year_buttons["yprev"], Vector2(x, y), Vector2(arrow_w, ROW_H))
	x += arrow_w + CELL_GAP
	var plus_w := y10_w
	var next_x := inner_x + inner_w - plus_w - CELL_GAP - arrow_w
	_put(view._year_buttons["ynext"], Vector2(next_x, y), Vector2(arrow_w, ROW_H))
	_put(view._year_buttons["yplus10"], Vector2(inner_x + inner_w - plus_w, y),
		Vector2(plus_w, ROW_H))
	var field_w := maxf(next_x - CELL_GAP - x, 1.0)
	_put(view._year_panel, Vector2(x, y), Vector2(field_w, ROW_H))
	_put(view._year_label, Vector2.ZERO, Vector2(field_w, ROW_H))
	y += ROW_H + ROW_GAP
	_put(view._month_buttons["mprev"], Vector2(inner_x, y), Vector2(arrow_w, ROW_H))
	_put(view._month_buttons["mnext"], Vector2(inner_x + inner_w - arrow_w, y),
		Vector2(arrow_w, ROW_H))
	var month_x := inner_x + arrow_w + CELL_GAP
	var month_w := maxf(inner_w - 2.0 * (arrow_w + CELL_GAP), 1.0)
	_put(view._month_panel, Vector2(month_x, y), Vector2(month_w, ROW_H))
	_put(view._month_label, Vector2.ZERO, Vector2(month_w, ROW_H))
	y += ROW_H + ROW_GAP
	var cell_w := maxf((inner_w - CELL_GAP * 6.0) / 7.0, 1.0)
	for index in range(view._week_labels.size()):
		var weekday := view._week_labels[index] as Label
		_put(weekday, Vector2(inner_x + float(index) * (cell_w + CELL_GAP), y),
			Vector2(cell_w, HEADER_H))
	y += HEADER_H + 4.0
	for raw_day in view._days:
		var row_data: Dictionary = raw_day
		var at := Vector2(inner_x + float(int(row_data["col"])) * (cell_w + CELL_GAP),
			y + float(int(row_data["row"])) * (ROW_H + ROW_GAP))
		_put(row_data["node"] as Control, at, Vector2(cell_w, ROW_H))
	y += float(GRID_ROWS) * ROW_H + float(GRID_ROWS) * ROW_GAP
	var done_w: float = inner_w if control_w < 440.0 else 140.0
	var done_x: float = inner_x if wide < 440.0 else inner_x + inner_w - done_w
	_put(view._done, Vector2(done_x, y), Vector2(done_w, ROW_H))


func _box(fill: Color, border: Color, radius: int = 8) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(1)
	box.set_corner_radius_all(radius)
	return box


func _label(parent: Node, node_name: String, role: StringName, tone: StringName,
		align: int = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var label := Label.new()
	label.name = node_name
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.horizontal_alignment = align
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	UiTypography.apply(label, role)
	label.add_theme_color_override("font_color", UiTheme.color(tone))
	parent.add_child(label)
	return label


func _button(parent: Node, node_name: String, id: String, text: String, disabled: bool = false) -> CompactDoorButton:
	var door := CompactDoorButton.new()
	door.name = node_name
	door.setup(text)
	door.set_compact(true)
	UiTypography.apply(door, &"meta")
	door.disabled = disabled
	door.modulate.a = 0.45 if disabled else 1.0
	parent.add_child(door)
	view.form.doors[id] = door
	return door


static func _put(node: Control, at: Vector2, extent: Vector2) -> void:
	if node == null:
		return
	node.position = at
	node.size = extent
