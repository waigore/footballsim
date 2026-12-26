class_name CustomClubFormLayout
extends RefCounted

const ROW_H := 44.0
const GAP := 8.0
const LABEL_SHARE := 0.34
const NARROW := 420.0
const CAPTION_H := 22.0
const SEG_MIN := 116.0
const NUDGE_W := 44.0
const VALUE_W := 56.0
const END_H := 18.0
const PIN_MIN_H := 360.0
const LABELLED := ["text", "cycle", "stepper", "slider", "toggle", "info", "colour"]

var view = null


func _init(host: Control) -> void:
	view = host


func row_height(row: Dictionary, wide: float) -> float:
	var kind := str(row.get("kind", ""))
	if kind == "head":
		return 30.0
	if kind == "note":
		return CustomClubFormParts.note_height(str(row["label"]), wide, view.theme)
	if kind == "segments":
		var count: int = row["options"].size()
		var lines := ceili(float(count) / float(per_line_segments(wide)))
		return CAPTION_H + float(lines) * (ROW_H + GAP) - GAP
	if kind in ["summary", "actions_row", "filter_row", "column_header", "player_row", "inspector_bar"]:
		return ROW_H
	if kind == "info":
		return CustomClubFormParts.info_height(str(row["value"]), wide, view.narrow(), LABEL_SHARE, ROW_H, CAPTION_H)
	if kind == "colour": return (CAPTION_H if view.narrow() else 0.0) + ColourPickerPanel.row_height(row, view.narrow())
	if kind == "date": return CustomClubDatePicker.row_height(row, wide, view.narrow())
	var extra: float = END_H if kind == "slider" and (str(row.get("low_text", "")) != ""
		or str(row.get("high_text", "")) != "") else 0.0
	if LABELLED.has(kind) and view.narrow():
		return CAPTION_H + ROW_H + extra
	return ROW_H + extra


static func per_line_segments(wide: float) -> int:
	return maxi(int(floorf((wide + GAP) / (SEG_MIN + GAP))), 1)


func settle() -> void:
	var wide: float = view.size.x
	var pin_mode: bool = view.size.y >= PIN_MIN_H \
		and view.rows.any(func(row): return bool((row as Dictionary).get("pin", false)))
	var pin_y := 0.0
	var scroll_y := 0.0
	var scroll_bottom := 0.0
	for i in range(view.rows.size()):
		var row: Dictionary = view.rows[i]
		var holder := view._holders[i] as Control
		var tall := row_height(row, wide)
		var pin := pin_mode and bool(row.get("pin", false))
		var target: Node = (view as Node) if pin else view._scroll_clip
		if holder.get_parent() != target:
			holder.get_parent().remove_child(holder)
			target.add_child(holder)
		holder.z_index = 10 if pin else 0
		var rest := pin_y if pin else scroll_y
		if pin:
			pin_y += tall + GAP
		else:
			scroll_y += tall + GAP
			scroll_bottom = maxf(scroll_bottom, rest + tall)
		holder.set_meta("rest_y", rest)
		holder.set_meta("pinned", pin)
		holder.position = Vector2(0.0, rest)
		holder.size = Vector2(wide, tall)
		_lay_row(holder, row, wide, tall)
	view._pin_h = pin_y if pin_mode else 0.0
	view._scroll_clip.position = Vector2(0.0, view._pin_h)
	view._scroll_clip.size = Vector2(wide, maxf(view.size.y - view._pin_h, 1.0))
	view._content_h = view._pin_h + scroll_bottom
	view.scroll = clampf(view.scroll, 0.0, view.max_scroll())
	view._shift()


func _nudge_width(holder: Control, node_name: String) -> float:
	var node := holder.get_node_or_null(node_name) as Control
	if node == null:
		return NUDGE_W
	return maxf(NUDGE_W, node.get_combined_minimum_size().x)


func _lay_row(holder: Control, row: Dictionary, wide: float, tall: float) -> void:
	var kind := str(row.get("kind", ""))
	if kind == "summary":
		var value := holder.get_node("Value") as Label
		value.text = str(row.get("compact", row.get("value", ""))) if view.narrow() \
			else str(row.get("value", ""))
	if kind == "date":
		var picker := holder.get_node("DatePicker") as CustomClubDatePicker
		if picker != null:
			picker.settle(holder, wide, tall, view.narrow())
		return
	if CustomClubFormParts.lay_special(holder, kind, wide, 0.0):
		return
	var x0: float = 0.0 if view.narrow() or not (LABELLED.has(kind) or kind == "segments") \
		else wide * LABEL_SHARE
	var y0: float = CAPTION_H if view.narrow() and LABELLED.has(kind) else 0.0
	if kind == "colour":
		var picker := holder.get_node("ColourPicker") as ColourPickerPanel
		_place(picker, Vector2(x0, y0), Vector2(maxf(wide - x0, 1.0), tall - y0))
		picker.settle(maxf(wide - x0, 1.0))
	var cw := wide - x0
	var less_w := _nudge_width(holder, "Less")
	var more_w := _nudge_width(holder, "More")
	for child in holder.get_children():
		var node := child as Control
		if node.name == "Label":
			node.position = Vector2.ZERO
			node.size = Vector2(x0 - GAP if x0 > 0.0 else wide,
				CAPTION_H if y0 > 0.0 or kind == "segments" or kind == "info" else ROW_H)
		elif node.name in ["Head", "Note", "Pick", "Action"]:
			node.position = Vector2.ZERO
			node.size = Vector2(minf(wide, 360.0) if node.name == "Action" else wide, tall)
			if node.name == "Note":
				(node as Label).text = str(node.get_meta("wrap_text", ""))
		elif node.name == "Less":
			_place(node, Vector2(x0, y0), Vector2(less_w, ROW_H))
		elif node.name == "More":
			_place(node, Vector2(wide - more_w, y0), Vector2(more_w, ROW_H))
		elif node.name == "Field":
			var nudged: bool = kind == "cycle" or kind == "stepper"
			var fx: float = x0 + (less_w + GAP if nudged else 0.0)
			_place(node, Vector2(fx, y0), Vector2(maxf(wide - fx - (more_w + GAP if nudged
				else 0.0), 1.0), ROW_H))
			CustomClubFormParts.lay_field(node)
		elif node.name == "Bar":
			_place(node, Vector2(x0, y0), Vector2(maxf(cw - VALUE_W - GAP, 1.0), ROW_H))
			(node as VolumeSlider).settle()
		elif node.name == "Value":
			var vx: float = wide - VALUE_W if kind == "slider" else x0
			var vh: float = maxf(tall - y0, ROW_H) if kind == "info" else ROW_H
			_place(node, Vector2(vx, y0), Vector2(VALUE_W if kind == "slider" else cw, vh))
			if kind == "info":
				(node as Label).text = str(node.get_meta("wrap_text", ""))
		elif node.name == "LowEnd" or node.name == "HighEnd":
			var bar := holder.get_node_or_null("Bar") as Control
			_place(node, Vector2(x0, y0 + ROW_H),
				Vector2(bar.size.x if bar != null else maxf(cw - VALUE_W - GAP, 1.0), END_H))
		elif node.name == "Switch":
			_place(node, Vector2(x0, y0), Vector2(SwitchButton.WIDTH, ROW_H))
		elif node.name.begins_with("Seg"):
			var per := per_line_segments(wide)
			var at := int(node.name.trim_prefix("Seg"))
			var each := (wide - GAP * float(per - 1)) / float(per)
			var line := floorf(float(at) / float(per))
			_place(node, Vector2(float(at % per) * (each + GAP), CAPTION_H + line
				* (ROW_H + GAP)), Vector2(each, ROW_H))


static func _place(node: Control, at: Vector2, extent: Vector2) -> void:
	node.position = at
	node.size = extent
