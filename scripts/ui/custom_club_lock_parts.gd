class_name CustomClubLockParts
extends RefCounted

const SIZE := 44.0
const GAP := 8.0
const STACKED_ROW := 296.0
const NUDGE_W := 44.0
const TAG_PAD := 2.0


static func attach(holder: Control, form: Control, row: Dictionary) -> void:
	var spec: Dictionary = row["lock"]
	var toggle := CustomClubLockToggle.new()
	toggle.name = "Lock"
	toggle.setup(bool(spec.get("locked", false)))
	holder.add_child(toggle)
	form.doors[str(spec.get("id", ""))] = toggle


static func lock_size() -> float:
	return maxf(SIZE, CustomClubFormLayout.row_h())


static func label_x(wide: float, x0: float, has_lock: bool) -> float:
	if not has_lock:
		return x0
	return minf(x0, maxf(wide - STACKED_ROW, 0.0))


static func right_edge(wide: float, has_lock: bool) -> float:
	if not has_lock:
		return wide
	return wide - (lock_size() + GAP)


static func place_lock(node: Control, y0: float, wide: float) -> void:
	var size := lock_size()
	CustomClubFormLayout.place(node, Vector2(wide - size, y0), Vector2(size, size))


static func nudge_width(holder: Control, node_name: String) -> float:
	var node := holder.get_node_or_null(node_name) as Control
	if node == null:
		return NUDGE_W
	return maxf(NUDGE_W, node.get_combined_minimum_size().x)


static func tag_width(holder: Control) -> float:
	var floor_w: float = CustomClubForm.TAG_W
	var node := holder.get_node_or_null("Value") as Label
	if node == null or node.text == "":
		return floor_w
	var font := UiTypography.font(&"body")
	if font == null:
		return floor_w
	return maxf(floor_w, ChromeRhythm.width(font, node.text, &"body") + TAG_PAD)


static func lay_controls(holder: Control, kind: String, wide: float, tall: float,
		x0: float, y0: float, has_lock: bool, narrow: bool,
		options: Array = []) -> void:
	var base_h := CustomClubFormLayout.row_h()
	var band_h := CustomClubFormLayout.caption_h()
	var foot_h := CustomClubFormLayout.end_h()
	var cw := wide - x0
	var less_w := nudge_width(holder, "Less")
	var more_w := nudge_width(holder, "More")
	var edge := CustomClubLockParts.right_edge(wide, has_lock)
	var tag_w: float = tag_width(holder) if kind == "slider" else CustomClubForm.TAG_W
	for child in holder.get_children():
		var node := child as Control
		if node.name == "Label":
			node.position = Vector2.ZERO
			var lw: float = wide - tag_w - GAP if kind == "slider" and narrow \
				else (x0 - GAP if x0 > 0.0 else wide)
			var stacked: bool = y0 > 0.0 or kind == "segments" or kind == "info"
			node.size = Vector2(lw, band_h if stacked else base_h)
			if y0 > 0.0 or kind == "segments":
				(node as Label).vertical_alignment = VERTICAL_ALIGNMENT_TOP
		elif node.name in ["Head", "Note", "Pick", "Action"]:
			node.position = Vector2.ZERO
			node.size = Vector2(minf(wide, 360.0) if node.name == "Action" else wide, tall)
			if node.name == "Note":
				(node as Label).text = str(node.get_meta("wrap_text", ""))
		elif node.name == "Less":
			CustomClubFormLayout.place(node, Vector2(x0, y0), Vector2(less_w, base_h))
		elif node.name == "More":
			CustomClubFormLayout.place(node, Vector2(edge - more_w, y0), Vector2(more_w, base_h))
		elif node.name == "Lock":
			place_lock(node, y0, wide)
		elif node.name == "Field":
			var nudged: bool = kind == "cycle" or kind == "stepper"
			var fx: float = x0 + (less_w + GAP if nudged else 0.0)
			CustomClubFormLayout.place(node, Vector2(fx, y0),
				Vector2(maxf(edge - fx - (more_w + GAP if nudged else 0.0), 1.0), base_h))
			CustomClubFormLayout.lay_field(node)
		elif node.name == "Bar":
			var bw: float = wide if narrow else maxf(edge - x0 - tag_w - GAP, 1.0)
			CustomClubFormLayout.place(node, Vector2(x0, y0), Vector2(bw, base_h))
			(node as VolumeSlider).settle()
		elif node.name == "Value":
			var slider := kind == "slider"
			var vx: float = wide - tag_w if slider else x0
			var vy: float = 0.0 if slider and narrow else y0
			var vh: float = (band_h if narrow else base_h) if slider else \
				(maxf(tall - y0, base_h) if kind == "info" else base_h)
			CustomClubFormLayout.place(node, Vector2(vx, vy),
				Vector2(tag_w if slider else cw, vh))
			if kind == "info":
				(node as Label).text = str(node.get_meta("wrap_text", ""))
		elif node.name == "LowEnd" or node.name == "HighEnd":
			var bar := holder.get_node_or_null("Bar") as Control
			var fallback: float = wide if kind == "slider" and narrow else \
				maxf(cw - tag_w - GAP, 1.0)
			CustomClubFormLayout.place(node, Vector2(x0, y0 + base_h),
				Vector2(bar.size.x if bar != null else fallback, foot_h))
		elif node.name == "Switch":
			CustomClubFormLayout.place(node, Vector2(x0, y0), Vector2(SwitchButton.WIDTH, base_h))
		elif node.name.begins_with("Seg"):
			var per := CustomClubFormLayout.per_line_segments(wide, options)
			var at := int(node.name.trim_prefix("Seg"))
			var each := (wide - GAP * float(per - 1)) / float(per)
			var line := floorf(float(at) / float(per))
			CustomClubFormLayout.place(node, Vector2(float(at % per) * (each + GAP),
				band_h + line * (base_h + GAP)), Vector2(each, base_h))
