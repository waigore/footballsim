class_name CustomClubLockParts
extends RefCounted

const SIZE := 44.0
const GAP := 8.0
const RESERVE := 52.0
const STACKED_ROW := 296.0
const NUDGE_W := 44.0


static func attach(holder: Control, form: Control, row: Dictionary) -> void:
	var spec: Dictionary = row["lock"]
	var toggle := CustomClubLockToggle.new()
	toggle.name = "Lock"
	toggle.setup(bool(spec.get("locked", false)))
	holder.add_child(toggle)
	form.doors[str(spec.get("id", ""))] = toggle


static func label_x(wide: float, x0: float, has_lock: bool) -> float:
	if not has_lock:
		return x0
	return minf(x0, maxf(wide - STACKED_ROW, 0.0))


static func right_edge(wide: float, has_lock: bool) -> float:
	return wide - (RESERVE if has_lock else 0.0)


static func place_lock(node: Control, y0: float, wide: float) -> void:
	CustomClubFormLayout.place(node, Vector2(wide - SIZE, y0), Vector2(SIZE, SIZE))


static func nudge_width(holder: Control, node_name: String) -> float:
	var node := holder.get_node_or_null(node_name) as Control
	if node == null:
		return NUDGE_W
	return maxf(NUDGE_W, node.get_combined_minimum_size().x)


static func lay_controls(holder: Control, kind: String, wide: float, tall: float,
		x0: float, y0: float, has_lock: bool, narrow: bool, options: Array = []) -> void:
	var cw := wide - x0
	var less_w := nudge_width(holder, "Less")
	var more_w := nudge_width(holder, "More")
	var edge := CustomClubLockParts.right_edge(wide, has_lock)
	var rh := CustomClubFormLayout.row_h()
	var ch := CustomClubFormLayout.caption_h()
	var eh := CustomClubFormLayout.end_h()
	var tag_w := CustomClubFormLayout.tag_w("")
	if kind == "slider":
		var value_node := holder.get_node_or_null("Value") as Label
		if value_node != null:
			tag_w = CustomClubFormLayout.tag_w(value_node.text)
	for child in holder.get_children():
		var node := child as Control
		if node.name == "Label":
			var stacked: bool = y0 > 0.0 or kind == "segments" or kind == "info"
			var label := node as Label
			label.vertical_alignment = VERTICAL_ALIGNMENT_TOP if stacked \
				else VERTICAL_ALIGNMENT_CENTER
			label.position = Vector2.ZERO
			var lw: float = wide - tag_w - GAP if kind == "slider" and narrow \
				else (x0 - GAP if x0 > 0.0 else wide)
			label.size = Vector2(lw, ch if stacked else rh)
		elif node.name in ["Head", "Note", "Pick", "Action"]:
			node.position = Vector2.ZERO
			node.size = Vector2(minf(wide, 360.0) if node.name == "Action" else wide, tall)
			if node.name == "Note":
				(node as Label).text = str(node.get_meta("wrap_text", ""))
		elif node.name == "Less":
			CustomClubFormLayout.place(node, Vector2(x0, y0), Vector2(less_w, rh))
		elif node.name == "More":
			CustomClubFormLayout.place(node, Vector2(edge - more_w, y0), Vector2(more_w, rh))
		elif node.name == "Lock":
			place_lock(node, y0, wide)
		elif node.name == "Field":
			var nudged: bool = kind == "cycle" or kind == "stepper"
			var fx: float = x0 + (less_w + GAP if nudged else 0.0)
			CustomClubFormLayout.place(node, Vector2(fx, y0),
				Vector2(maxf(edge - fx - (more_w + GAP if nudged else 0.0), 1.0), rh))
			CustomClubFormLayout.lay_field(node)
		elif node.name == "Bar":
			var bw: float = wide if narrow else maxf(edge - x0 - tag_w - GAP, 1.0)
			CustomClubFormLayout.place(node, Vector2(x0, y0), Vector2(bw, rh))
			(node as VolumeSlider).settle()
		elif node.name == "Value":
			var slider := kind == "slider"
			var vx: float = wide - tag_w if slider else x0
			var vy: float = 0.0 if slider and narrow else y0
			var vh: float = (ch if narrow else rh) if slider else \
				(maxf(tall - y0, rh) if kind == "info" else rh)
			CustomClubFormLayout.place(node, Vector2(vx, vy),
				Vector2(tag_w if slider else cw, vh))
			if kind == "info":
				(node as Label).text = str(node.get_meta("wrap_text", ""))
		elif node.name == "LowEnd" or node.name == "HighEnd":
			var bar := holder.get_node_or_null("Bar") as Control
			var fallback: float = wide if kind == "slider" and narrow else \
				maxf(cw - tag_w - GAP, 1.0)
			CustomClubFormLayout.place(node, Vector2(x0, y0 + rh),
				Vector2(bar.size.x if bar != null else fallback, eh))
		elif node.name == "Switch":
			CustomClubFormLayout.place(node, Vector2(x0, y0), Vector2(SwitchButton.WIDTH, rh))
		elif node.name.begins_with("Seg"):
			var per := CustomClubFormLayout.per_line_segments(wide, options)
			var at := int(node.name.trim_prefix("Seg"))
			var each := (wide - GAP * float(per - 1)) / float(per)
			var line := floorf(float(at) / float(per))
			CustomClubFormLayout.place(node, Vector2(float(at % per) * (each + GAP),
				ch + line * (rh + GAP)), Vector2(each, rh))
