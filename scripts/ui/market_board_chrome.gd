class_name MarketBoardChrome
extends RefCounted


const PAD_X := 14.0
const PAD_Y := 8.0
const NAME_SIZE := 13
const VALUE_SIZE := 15
const NOTE_SIZE := 9


static func text_at(label: Label, rect: Rect2, kind: String, item: Dictionary,
		note_size: int) -> void:
	var px := note_size
	var ink: Color = UiTheme.color(&"soft")
	var bold := false
	if kind == "caption":
		px = 10
		ink = UiTheme.color(&"dim")
		bold = true
	elif kind == "title":
		px = 16
		ink = UiTheme.color(&"gold")
		bold = true
	label.add_theme_font_override("font", UiTheme.bold() if bold else UiTheme.medium())
	label.add_theme_font_size_override("font_size", ChromeDensity.read_size(px))
	label.add_theme_color_override("font_color", ink)
	label.visible = true
	var base: float = 16.0 if kind == "title" else 14.0
	var flag: Texture2D = item.get("flag", null) as Texture2D
	var lead: float = EntityLabel.flag_at(label.get_parent(), 0,
		Vector2(rect.position.x, rect.position.y + base - float(px) * 1.15), float(px), flag)
	EntityLabel.settle_flags(label.get_parent(), 1 if flag != null else 0)
	WikiText.fill(label, str(item.get("label", "")),
		Vector2(rect.position.x + lead, rect.position.y + base), maxf(rect.size.x - lead, 0.0))


static func door_at(door: Panel, rect: Rect2, item: Dictionary) -> void:
	door.position = rect.position
	door.size = rect.size
	door.visible = true
	var primary := bool(item.get("primary", false)) and not bool(item.get("disabled", false))
	var enabled := not bool(item.get("disabled", false))
	var fill: Color = UiTheme.color(&"panel_light")
	var edge: Color = Color(0, 0, 0, 0)
	var width := 0
	var ink: Color = UiTheme.color(&"text")
	if not enabled:
		fill = UiTheme.color(&"panel")
		edge = UiTheme.color(&"border")
		width = 1
		ink = Color(UiTheme.color(&"dim"), 0.55)
	elif primary:
		fill = UiTheme.color(&"gold")
		edge = Color(UiTheme.color(&"gold"), 0.85)
		width = 1
		ink = UiTheme.color(&"ink")
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.set_corner_radius_all(7)
	if width > 0:
		box.border_color = edge
		box.set_border_width_all(width)
	door.add_theme_stylebox_override("panel", box)
	var label := door.get_node("Text") as Label
	label.visible = true
	label.add_theme_font_size_override("font_size", ChromeDensity.read_size(15 if primary else 12))
	label.add_theme_color_override("font_color", ink)
	WikiText.center(label, ChromeRhythm.chip(str(item.get("label", "")), UiTheme.bold(),
		15 if primary else 12, rect), rect.size.x * 0.5,
		ChromeRhythm.row_baseline(rect.size.y, UiTheme.bold(), 15 if primary else 12))


static func field_at(field: Dictionary, rect: Rect2, item: Dictionary) -> void:
	var panel: Panel = field["panel"]
	panel.position = rect.position
	panel.size = rect.size
	panel.visible = true
	panel.add_theme_stylebox_override("panel",
		BoardPool.plate(UiTheme.color(&"panel"), 6, UiTheme.color(&"gold")))
	var value := str(item.get("value", ""))
	var label: Label = field["value"]
	var ink: Color = UiTheme.color(&"text") if value != "" else UiTheme.color(&"dim")
	WikiText.style(label, 12, true, ink)
	WikiText.fill(label, value if value != "" else str(item.get("hint", "")),
		Vector2(12.0, rect.size.y * 0.5 + 6.0), maxf(rect.size.x - 24.0, 0.0))


static func card_at(card: Dictionary, rect: Rect2, item: Dictionary) -> void:
	var panel: Panel = card["panel"]
	panel.position = rect.position
	panel.size = rect.size
	panel.visible = true
	var lead := bool(item.get("lead", false))
	var picked := bool(item.get("selected", false))
	var live := bool(item.get("live", true))
	var fill: Color = UiTheme.color(&"panel_light")
	var edge: Color = UiTheme.color(&"border")
	var width := 0
	if lead:
		fill = UiTheme.color(&"gold").darkened(0.74)
	if lead or picked:
		edge = UiTheme.color(&"gold")
		width = 1
	if not live:
		fill = UiTheme.color(&"panel")
	panel.add_theme_stylebox_override("panel", BoardPool.plate(fill, 9, edge, width))
	var icon: TextureRect = card["icon"]
	var tex: Texture2D = item.get("flag", null) as Texture2D
	var h: float = clampf(rect.size.y * 0.3, 10.0, 18.0)
	var box := EntityLabel.flag_box(h)
	icon.texture = tex
	icon.position = Vector2(PAD_X, 13.0)
	icon.size = box
	icon.visible = tex != null
	var ink: Color = UiTheme.color(&"text") if live else UiTheme.color(&"dim")
	var value_ink: Color = UiTheme.color(&"gold") if live else UiTheme.color(&"dim")
	var bold := UiTheme.bold()
	var lines: Array = ChromeRhythm.stack_baselines(rect.size.y, PAD_Y, bold, NAME_SIZE, NOTE_SIZE)
	var gap := 0.0
	if tex != null:
		gap = box.x + 8.0
	var name_x := PAD_X + gap
	var value := str(item.get("value", ""))
	var value_w: float = UiChrome.text_width(bold, value, VALUE_SIZE)
	var name: Label = card["name"]
	WikiText.style(name, NAME_SIZE, true, ink)
	WikiText.fill(name, str(item.get("name", "")), Vector2(name_x, float(lines[0])),
		maxf(rect.size.x - name_x - value_w - PAD_X - 12.0, 0.0))
	var value_label: Label = card["value"]
	WikiText.style(value_label, VALUE_SIZE, true, value_ink)
	WikiText.right(value_label, value, rect.size.x - PAD_X, float(lines[0]))
	var note: Label = card["note"]
	var note_ink: Color = UiTheme.color(&"gold") if lead else UiTheme.color(&"dim")
	WikiText.style(note, NOTE_SIZE, true, note_ink)
	WikiText.fill(note, str(item.get("note", "")), Vector2(name_x, float(lines[1])),
		maxf(rect.size.x - name_x - PAD_X, 0.0))
	value_label.visible = value != ""
	note.visible = str(item.get("note", "")) != ""


static func make_card(parent: Control, index: int) -> Dictionary:
	var panel := Panel.new()
	panel.name = "Card%d" % index
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var icon := TextureRect.new()
	icon.name = "Flag"
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	panel.add_child(icon)
	var name := WikiText.label(panel, "Name", NAME_SIZE, true, UiTheme.color(&"text"))
	var value := WikiText.label(panel, "Value", VALUE_SIZE, true, UiTheme.color(&"gold"))
	var note := WikiText.label(panel, "Note", NOTE_SIZE, true, UiTheme.color(&"dim"))
	parent.add_child(panel)
	return {"panel": panel, "icon": icon, "name": name, "value": value, "note": note}


static func make_field(parent: Control, index: int) -> Dictionary:
	var panel := Panel.new()
	panel.name = "Field%d" % index
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var value := WikiText.label(panel, "Value", 12, true, UiTheme.color(&"text"))
	value.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	parent.add_child(panel)
	return {"panel": panel, "value": value}


static func make_door(parent: Control, index: int) -> Panel:
	var door := Panel.new()
	door.name = "Door%d" % index
	door.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var label := WikiText.label(door, "Text", 12, true, UiTheme.color(&"text"))
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	parent.add_child(door)
	return door
