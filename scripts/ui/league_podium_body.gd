class_name LeaguePodiumBody
extends Control


const EDGE := 24.0
const TOP_PAD := 6.0

const ROW_H := 16.0
const CUP_ROW_H := 18.0
const HERO_H := 52.0

var club_zones: Array = []

var player_zones: Array = []

var _tracked: Array = []

var _player_tracked: Array = []

var _width := 0.0

var _touch := false


func _init() -> void:
	name = "PodiumBody"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	set_anchors_preset(Control.PRESET_TOP_LEFT)


func build(summary: Dictionary, sections: Array, cups: Array, continental: Array,
		width: float, touch: bool = false) -> float:
	_clear()
	club_zones = []
	player_zones = []
	_tracked = []
	_player_tracked = []
	_width = width
	_touch = touch
	if summary.is_empty() and continental.is_empty():
		return 0.0
	var stack := VBoxContainer.new()
	stack.name = "Stack"
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_theme_constant_override("separation", 0)
	stack.position = Vector2(EDGE, LeagueChrome.HEADER + TOP_PAD)
	add_child(stack)
	var page := LeaguePodiumSection.new(self)
	for section in sections:
		page.build(stack, section, summary)
	_tie(stack, summary)
	LeaguePodiumHonours.new(self).build(stack, cups, continental, width, _touch)
	var height := 0.0
	for child in stack.get_children():
		height += (child as Control).custom_minimum_size.y
	stack.size = Vector2(width, height)
	size = Vector2(width + EDGE * 2.0, LeagueChrome.HEADER + height + TOP_PAD)
	_resolve(stack)
	return height


static func slot(height: float) -> Control:
	var out := Control.new()
	out.custom_minimum_size = Vector2(0.0, height)
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return out


static func text_need(px: Variant) -> float:
	if px is StringName or px is String:
		return ChromeRhythm.box_h(UiTypography.font(StringName(px)), StringName(px))
	return 0.0


static func fill(parent: Control, child: Control) -> Control:
	child.mouse_filter = Control.MOUSE_FILTER_IGNORE
	child.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(child)
	return child


static func gap() -> Control:
	var out := Control.new()
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return out


static func rule() -> ColorRect:
	var out := ColorRect.new()
	out.custom_minimum_size = Vector2(0.0, 1.0)
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	out.color = Color(1, 1, 1, 0.10)
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return out


static func right_text(text: String, px: Variant, ink: Color, bold: bool) -> Label:
	var out := _label(text, px, ink, bold, HORIZONTAL_ALIGNMENT_RIGHT, VERTICAL_ALIGNMENT_CENTER,
		false)
	out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return out


static func right_label(text: String, px: Variant, ink: Color, bold: bool) -> Label:
	var out := _label(text, px, ink, bold, HORIZONTAL_ALIGNMENT_RIGHT, VERTICAL_ALIGNMENT_CENTER,
		false)
	out.size_flags_horizontal = Control.SIZE_SHRINK_END
	return out


static func _label(text: String, px: Variant, ink: Color, bold: bool, align: int, valign: int,
		clip: bool = true) -> Label:
	var out := Label.new()
	out.text = text
	out.horizontal_alignment = align
	out.vertical_alignment = valign
	out.clip_text = clip
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	WikiText.style(out, px, bold, ink)
	return out


func track(node: Control, club_id: String, x: float, width: float) -> void:
	if club_id == "":
		return
	_tracked.append({"node": node, "club_id": club_id, "x": x, "width": width})


func track_player(node: Control, player_id: String, x: float, width: float) -> void:
	if player_id == "":
		return
	_player_tracked.append({"node": node, "player_id": player_id, "x": x, "width": width})


func _resolve(stack: VBoxContainer) -> void:
	var y := TOP_PAD
	for child in stack.get_children():
		for entry in _tracked:
			if entry["node"] != child:
				continue
			club_zones.append({"club_id": entry["club_id"],
				"rect": Rect2(EDGE + float(entry["x"]), y, float(entry["width"]),
					(child as Control).custom_minimum_size.y)})
		for entry in _player_tracked:
			if entry["node"] != child:
				continue
			player_zones.append({"player_id": entry["player_id"],
				"rect": Rect2(EDGE + float(entry["x"]), y, float(entry["width"]),
					(child as Control).custom_minimum_size.y)})
		y += (child as Control).custom_minimum_size.y


func club_flag(club_id: String, height: float = 11.0) -> TextureRect:
	var tex: Texture2D = EntityLabel.club_flag(club_id)
	if tex == null:
		return null
	var icon := TextureRect.new()
	icon.texture = tex
	icon.custom_minimum_size = EntityLabel.flag_box(height)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	return icon


func tap_h(height: float) -> float:
	return UiChrome.tap_h(height, _touch)


func row_h() -> float:
	return tap_h(ChromeRhythm.pitch(ROW_H, UiTypography.font(&"body"), &"body", 0.0))


func touch_slot(height: float) -> Control:
	return slot(tap_h(height))


func club_line(text: String, club_id: String, px: Variant, ink: Color, bold: bool,
		height: float, heading: bool = false) -> Control:
	var out := slot(maxf(tap_h(height), text_need(px)))
	var line := HBoxContainer.new()
	var px_num: float = float(UiTypography.size(px)) if px is StringName \
		else float(UiTypography.resolve(px))
	var gap: float = EntityLabel.heading_flag_gap(px_num) if heading else 7.0
	line.add_theme_constant_override("separation", int(round(gap)))
	fill(out, line)
	var icon_h: float = EntityLabel.heading_flag_size(px_num).y if heading else 11.0
	var icon := club_flag(club_id, icon_h)
	if icon != null:
		line.add_child(icon)
	var name := _label(text, px, ink, bold, HORIZONTAL_ALIGNMENT_LEFT,
		VERTICAL_ALIGNMENT_CENTER, false)
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(name)
	track(out, club_id, 0.0, _width * 0.6)
	return out


func _clear() -> void:
	for child in get_children():
		remove_child(child)
		child.free()


func text_slot(text: String, px: Variant, ink: Color, bold: bool, height: float) -> Control:
	var out := slot(maxf(height, text_need(px)))
	fill(out, _label(text, px, ink, bold, HORIZONTAL_ALIGNMENT_LEFT, VERTICAL_ALIGNMENT_CENTER))
	return out


func fit_line(text: String, px: Variant, bold: bool = false) -> String:
	var font: Font = UiTypography.font(px) if (px is StringName or px is String) else (UiTheme.bold() if bold else UiTheme.medium())
	return WikiChrome.fit(font, text, px, maxf(_width - 4.0, 80.0))


func zone_row(stack: VBoxContainer, row: Dictionary, band: String, ink: Color,
		position: int = 0) -> void:
	var row_out := slot(row_h())
	stack.add_child(row_out)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	fill(row_out, line)
	var bar := ColorRect.new()
	bar.custom_minimum_size = Vector2(3.0, 12.0)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.color = LeagueChrome.zone_color(band)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(bar)
	var number := _label("%d" % int(row.get("position", position)), &"caption", UiChrome.C_DIM, false,
		HORIZONTAL_ALIGNMENT_LEFT, VERTICAL_ALIGNMENT_CENTER, false)
	number.custom_minimum_size.x = 20.0
	line.add_child(number)
	var club_id := str(row.get("club_id", row.get("zone", "")))
	var icon := club_flag(club_id)
	if icon != null:
		line.add_child(icon)
	var club := _label(str(row.get("club_name", row.get("club", ""))), &"body", ink, false,
		HORIZONTAL_ALIGNMENT_LEFT, VERTICAL_ALIGNMENT_CENTER)
	club.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(club)
	var reason := str(row.get("reason", ""))
	if reason != "":
		line.add_child(right_label(reason, &"caption", UiChrome.C_DIM, true))
	line.add_child(right_label(str(row.get("points", "")), &"caption", UiChrome.C_SOFT, true))
	track(row_out, club_id, 26.0, _width - 120.0)


func right_line(stack: VBoxContainer, text: String, px: Variant, ink: Color, bold: bool,
		height: float) -> void:
	var line_out := slot(maxf(height, text_need(px)))
	stack.add_child(line_out)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 0)
	fill(line_out, line)
	line.add_child(gap())
	line.add_child(right_label(text, px, ink, bold))


func scorer_line(stack: VBoxContainer, player_id: String, text: String, px: Variant, ink: Color,
		bold: bool, height: float) -> void:
	right_line(stack, text, px, ink, bold, height)
	track_player(stack.get_child(stack.get_child_count() - 1), player_id, 0.0, _width)


func _tie(stack: VBoxContainer, summary: Dictionary) -> void:
	var tie: Dictionary = summary.get("relegation", {})
	if tie.is_empty():
		return
	stack.add_child(slot(8.0))
	stack.add_child(text_slot("RELEGATION  %s" % str(tie.get("text", "")), &"caption",
		UiChrome.C_GOLD, true, ROW_H))
