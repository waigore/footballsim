class_name MarketBoard
extends Control

const PAD_X := 14.0
const PAD_Y := 8.0
const NAME_SIZE := 13
const VALUE_SIZE := 15
const NOTE_SIZE := 9

var note_size := 10

var _rows: Array = []
var _labels: Array = []
var _doors: Array = []
var _fields: Array = []
var _cards: Array = []


func _init() -> void:
	name = "MarketBoard"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	set_anchors_preset(Control.PRESET_TOP_LEFT)


func settle(items: Array, vp: Vector2) -> void:
	size = Vector2(maxf(vp.x, 1.0), maxf(vp.y, 1.0))
	var used := {"row": 0, "label": 0, "door": 0, "field": 0, "card": 0}
	for item in items:
		var rect: Rect2 = item["rect"]
		var kind := str(item.get("kind", ""))
		match kind:
			"caption", "note", "title":
				_text_at(_label(used["label"]), rect, kind, item)
				used["label"] += 1
			"button":
				_door_at(_door(used["door"]), rect, item)
				used["door"] += 1
			"field":
				_field_at(_field(used["field"]), rect, item)
				used["field"] += 1
			"seller", "bubble":
				_card_at(_card(used["card"]), rect, item)
				used["card"] += 1
			"window", "market_row", "war", "war_closed", "free_agent", "loan", "mover", \
					"bid", "term", "check", "step":
				_row_at(_row(used["row"]), rect, kind, item)
				used["row"] += 1
	BoardPool.hide_tail(_labels, used["label"])
	BoardPool.hide_tail(_rows, used["row"])
	BoardPool.hide_tail(_doors, used["door"])
	BoardPool.hide_tail(_fields, used["field"])
	BoardPool.hide_tail(_cards, used["card"])


func _row_at(row: SheetRow, rect: Rect2, kind: String, item: Dictionary) -> void:
	var left := ""
	var right := ""
	var style := {"body": true}
	var icon: Texture2D = item.get("flag", null) as Texture2D
	match kind:
		"window":
			var window: Dictionary = item.get("window", {})
			var open := bool(window.get("open", false))
			left = str(window.get("name", MarketWindows.name(str(window.get("country", ""))))).to_upper()
			right = "OPEN · CLOSES %s" % str(window.get("closes_on", "")) if open \
				else "CLOSED · OPENS %s" % str(window.get("opens_on", ""))
			style = {"body": true, "left_size": 12, "left_bold": true,
				"edge": UiTheme.color(&"gold") if open else UiTheme.color(&"border"),
				"right_ink": UiTheme.color(&"gold") if open else UiTheme.color(&"dim"),
				"right_bold": true}
		"market_row":
			var news: Dictionary = item.get("row", {})
			left = str(news.get("headline", ""))
			right = str(item.get("right", ""))
			style = {"body": true, "right_ink": UiTheme.color(&"gold"), "right_bold": true}
			if item.has("right_inset"):
				style["right_inset"] = float(item.get("right_inset", 0.0))
		"war", "war_closed":
			var war: Dictionary = item.get("row", {})
			left = "%s → %s" % [str(war.get("player_name", "")), str(war.get("seller_name", ""))]
			if kind == "war":
				right = "%d BIDDERS · %s" % [int(war.get("bidders", 0)),
					MarketCurrency.format(int(war.get("lead", 0)))]
			else:
				right = str(war.get("state", "")).to_upper()
			style = {"body": true, "right_ink": UiTheme.color(&"gold") if kind == "war" \
				else UiTheme.color(&"dim"), "right_bold": true}
		"free_agent":
			var agent: Dictionary = item.get("row", {})
			left = str(agent.get("name", ""))
			right = "%s · %s · %s" % [str(agent.get("pos", "")), str(agent.get("ovr", "")),
				str(agent.get("last_club", ""))]
			style = {"body": true, "left_size": 12}
		"loan":
			var loan: Dictionary = item.get("row", {})
			left = "%s → %s" % [str(loan.get("player_name", "")), str(loan.get("loanee_name", ""))]
			right = "ENDS %s" % str(loan.get("end_date", ""))
			style = {"body": true, "right_inset": 132.0}
		"mover":
			var mover: Dictionary = item.get("row", {})
			left = "%s → %s" % [str(mover.get("from_name", "")), str(mover.get("to_name", ""))]
			right = "%s · %s" % [str(mover.get("player_name", "")),
				MarketCurrency.format(int(mover.get("fee", 0)))]
			style = {"body": true, "right_ink": UiTheme.color(&"gold"), "right_bold": true}
		"bid":
			var bid: Dictionary = item.get("row", {})
			var live := str(bid.get("state", "")) == MarketWars.ACTIVE
			var lead := bool(item.get("lead", false))
			left = str(bid.get("buyer_name", ""))
			right = MarketCurrency.format(int(bid.get("fee", 0)))
			if lead:
				right = "%s · HIGHEST" % right
			style = {"body": true, "right_ink": UiTheme.color(&"gold") if live \
				else UiTheme.color(&"dim"), "right_bold": true}
			if bool(item.get("selected", false)):
				style["edge"] = UiTheme.color(&"gold")
				style["edge_width"] = 1
		"term":
			left = str(item.get("label", ""))
			right = str(item.get("value", ""))
			style = {"body": false, "left_size": 10, "left_bold": false,
				"left_ink": UiTheme.color(&"dim"), "right_size": 11, "right_bold": true,
				"right_ink": UiTheme.color(&"text")}
		"check":
			var check: Dictionary = item.get("row", {})
			var ok := bool(check.get("ok", false))
			var ink: Color = UiTheme.color(&"gold") if ok else UiTheme.color(&"danger")
			left = str(check.get("name", "")).to_upper()
			right = "OK"
			if not ok:
				right = str(check.get("code", ""))
			elif str(check.get("name", "")) == "permit":
				right = str(check.get("detail", ""))
			style = {"body": false, "left_size": 10, "left_ink": ink, "right_size": 10,
				"right_ink": ink}
		"step":
			var step: Dictionary = item.get("row", {})
			var tail := str(step.get("kind", "")).to_upper() \
				if step.has("kind") else MarketDealCopy.state(str(step.get("state", "")))
			left = "%s  %s" % [str(step.get("date", "")), tail]
			right = str(step.get("reason", step.get("detail", "")))
			style = {"body": false, "left_size": 10, "left_bold": false,
				"left_ink": UiTheme.color(&"soft")}
	if icon != null:
		style["icon"] = icon
	row.show_row(rect, left, right, style)


func _text_at(label: Label, rect: Rect2, kind: String, item: Dictionary) -> void:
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
	WikiText.fill(label, str(item.get("label", "")),
		Vector2(rect.position.x, rect.position.y + base), rect.size.x)


func _door_at(door: Panel, rect: Rect2, item: Dictionary) -> void:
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


func _card_at(card: Dictionary, rect: Rect2, item: Dictionary) -> void:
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


func _card(index: int) -> Dictionary:
	while _cards.size() <= index:
		var panel := Panel.new()
		panel.name = "Card%d" % _cards.size()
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
		add_child(panel)
		_cards.append({"panel": panel, "icon": icon, "name": name, "value": value,
			"note": note})
	return _cards[index] as Dictionary


func _label(index: int) -> Label:
	while _labels.size() <= index:
		var label := WikiText.label(self, "Text%d" % _labels.size(), note_size, false,
			UiTheme.color(&"soft"))
		label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		_labels.append(label)
	return _labels[index] as Label


func _row(index: int) -> SheetRow:
	while _rows.size() <= index:
		var row := SheetRow.new()
		row.name = "Row%d" % _rows.size()
		add_child(row)
		_rows.append(row)
	return _rows[index] as SheetRow


func _field(index: int) -> Dictionary:
	while _fields.size() <= index:
		var panel := Panel.new()
		panel.name = "Field%d" % _fields.size()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var value := WikiText.label(panel, "Value", 12, true, UiTheme.color(&"text"))
		value.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		add_child(panel)
		_fields.append({"panel": panel, "value": value})
	return _fields[index] as Dictionary


func _field_at(field: Dictionary, rect: Rect2, item: Dictionary) -> void:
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


func _door(index: int) -> Panel:
	while _doors.size() <= index:
		var door := Panel.new()
		door.name = "Door%d" % _doors.size()
		door.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var label := WikiText.label(door, "Text", 12, true, UiTheme.color(&"text"))
		label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		add_child(door)
		_doors.append(door)
	return _doors[index] as Panel
