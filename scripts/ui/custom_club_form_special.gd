class_name CustomClubFormSpecial
extends RefCounted

const FIXED_KINDS := ["summary", "actions_row", "filter_row", "column_header",
	"player_row", "inspector_bar"]


static func fixed_height(kind: String) -> bool:
	return FIXED_KINDS.has(kind)


static func fill(holder: Control, form: Control, row: Dictionary) -> bool:
	var kind := str(row.get("kind", ""))
	if kind == "date":
		CustomClubFormParts.caption(holder, "Label", str(row.get("label", "")), &"soft", 13)
		var picker := CustomClubDatePicker.new()
		holder.add_child(picker)
		picker.configure(form, row)
		return true
	if kind == "colour":
		CustomClubFormParts.caption(holder, "Label", str(row.get("label", "")), &"soft", 13)
		var colour_picker := ColourPickerPanel.new()
		holder.add_child(colour_picker)
		colour_picker.configure(form, row)
		return true
	if kind == "away_kit":
		_kit_row(holder, form, row)
		return true
	if kind == "summary":
		CustomClubFormParts.caption(holder, "Value", str(row.get("value", "")), &"text", 13)
		return true
	if kind == "actions_row":
		var options: Array = row.get("options", [])
		for i in range(options.size()):
			var spec: Dictionary = options[i]
			var door := DoorButton.new()
			door.name = "Act%d" % i
			door.setup(str(spec["label"]), DoorButton.DANGER if bool(spec.get("danger", false)) \
				else DoorButton.PLAIN)
			door.add_theme_font_size_override("font_size", 13)
			holder.add_child(door)
			form.doors[str(spec["id"])] = door
		return true
	if kind == "filter_row":
		var options: Array = row.get("options", [])
		for i in range(options.size()):
			var spec: Dictionary = options[i]
			var seg := SegmentButton.new()
			seg.name = "Chip%d" % i
			seg.setup(str(spec["label"]), bool(spec["chosen"]))
			holder.add_child(seg)
			form.doors[str(spec["id"])] = seg
		return true
	if kind == "column_header":
		var columns: Array = row.get("columns", [])
		for i in range(columns.size()):
			var col: Dictionary = columns[i]
			var door := _column_door(col, i)
			holder.add_child(door)
			form.doors[str(col["id"])] = door
		return true
	if kind == "player_row":
		var pick := CustomClubSquadRow.new()
		pick.name = "Pick"
		pick.setup(row.get("cells", []) as Array, bool(row.get("chosen", false)))
		holder.add_child(pick)
		form.doors[str(row["id"])] = pick
		return true
	if kind == "inspector_bar":
		holder.set_meta("mobile", bool(row.get("mobile", false)))
		var title := CustomClubFormParts.caption(holder, "Title", str(row.get("title", "")),
			&"gold", 14)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		var close := DoorButton.new()
		close.name = "Close"
		close.setup(str(row.get("label", "CLOSE")), DoorButton.PLAIN)
		close.add_theme_font_size_override("font_size", 12)
		close.clip_text = true
		holder.add_child(close)
		form.doors[str(row["id"])] = close
		return true
	return false


static func lay(holder: Control, kind: String, wide: float, y0: float) -> bool:
	if kind == "away_kit":
		var panel := holder.get_node("KitRow") as Control
		_place(panel, Vector2(0.0, y0), Vector2(wide, 44.0))
		_place(panel.get_node("ShirtSwatch") as Control, Vector2(10.0, 10.0),
			Vector2(24.0, 24.0))
		_place(panel.get_node("ShortsSwatch") as Control, Vector2(38.0, 10.0),
			Vector2(24.0, 24.0))
		_place(panel.get_node("KitLabel") as Control, Vector2(72.0, 0.0),
			Vector2(maxf(wide - 104.0, 1.0), 44.0))
		_place(panel.get_node("Arrow") as Control, Vector2(maxf(wide - 28.0, 0.0), 0.0),
			Vector2(20.0, 44.0))
		return true
	if kind == "summary":
		_place(holder.get_node("Value") as Control, Vector2(0.0, y0), Vector2(wide, 44.0))
		return true
	if kind == "actions_row":
		var count := holder.get_child_count()
		if count <= 0:
			return true
		var each := (wide - 8.0 * float(count - 1)) / float(count)
		for i in range(count):
			_place(holder.get_child(i) as Control, Vector2(float(i) * (each + 8.0), y0),
				Vector2(each, 44.0))
		return true
	if kind == "filter_row":
		var count := holder.get_child_count()
		if count <= 0:
			return true
		var each := (wide - 8.0 * float(count - 1)) / float(count)
		for i in range(count):
			_place(holder.get_child(i) as Control, Vector2(float(i) * (each + 8.0), y0),
				Vector2(each, 44.0))
		return true
	if kind == "column_header":
		var columns := CustomClubSquadTable.columns(wide)
		for i in range(holder.get_child_count()):
			if i >= columns.size():
				break
			var col: Dictionary = columns[i]
			_place(holder.get_child(i) as Control, Vector2(float(col["x"]), y0),
				Vector2(float(col["w"]), 44.0))
		return true
	if kind == "player_row":
		var pick := holder.get_node("Pick") as CustomClubSquadRow
		_place(pick, Vector2(0.0, y0), Vector2(wide, 44.0))
		pick.lay(wide)
		return true
	if kind == "inspector_bar":
		var close := holder.get_node("Close") as Control
		var title := holder.get_node("Title") as Control
		var mobile := bool(holder.get_meta("mobile", false))
		var want := close.get_combined_minimum_size().x
		var close_w: float = clampf(maxf(want, 152.0 if mobile else 96.0),
			44.0, maxf(wide * (0.58 if mobile else 0.4), 44.0))
		if mobile:
			_place(close, Vector2(0.0, y0), Vector2(close_w, 44.0))
			_place(title, Vector2(close_w + 8.0, y0),
				Vector2(maxf(wide - close_w - 8.0, 1.0), 44.0))
		else:
			_place(title, Vector2(0.0, y0), Vector2(maxf(wide - close_w - 8.0, 1.0), 44.0))
			_place(close, Vector2(wide - close_w, y0), Vector2(close_w, 44.0))
		return true
	return false


static func _column_door(col: Dictionary, i: int) -> DoorButton:
	var door := DoorButton.new()
	door.name = "Col%d" % i
	door.setup(str(col["label"]), DoorButton.PLAIN)
	door.add_theme_font_size_override("font_size", 12)
	door.clip_text = true
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var box := door.get_theme_stylebox(state)
		if box == null:
			continue
		var snug := box.duplicate() as StyleBoxFlat
		if snug == null:
			continue
		snug.content_margin_left = 4.0
		snug.content_margin_right = 4.0
		door.add_theme_stylebox_override(state, snug)
	if bool(col.get("active", false)):
		door.add_theme_color_override("font_color", UiTheme.color(&"gold"))
		door.add_theme_font_override("font", UiTheme.bold())
	return door


static func _kit_row(holder: Control, form: Control, row: Dictionary) -> void:
	var panel := Panel.new()
	panel.name = "KitRow"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var base := UiTheme.box(&"Panel", &"panel")
	if base != null:
		var box := base.duplicate() as StyleBoxFlat
		box.border_color = UiTheme.color(&"border")
		panel.add_theme_stylebox_override("panel", box)
	holder.add_child(panel)
	var expanded := bool(row.get("expanded", false))
	for pair in [["ShirtSwatch", str(row.get("shirt", "#c8102e"))],
			["ShortsSwatch", str(row.get("shorts", "#ffffff"))]]:
		var chip := ColorRect.new()
		chip.name = str(pair[0])
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.color = Color.from_string(str(pair[1]), UiTheme.color(&"dim"))
		panel.add_child(chip)
	var label := CustomClubFormParts.caption(panel, "KitLabel", str(row.get("label", "")),
		&"text", 13)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var arrow := CustomClubFormParts.caption(panel, "Arrow", "▾" if expanded else "▸",
		&"dim", 13)
	arrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	form.doors["away:toggle:%d" % int(row.get("index", 0))] = panel


static func _place(node: Control, at: Vector2, extent: Vector2) -> void:
	node.position = at
	node.size = extent
