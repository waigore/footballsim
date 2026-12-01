class_name StartBoard
extends Control

const COUNTRY_SIZE := 10
const CAPTION_SIZE := 10
const FIELD_LABEL_SIZE := 10
const FIELD_SIZE := 15
const CHOICE_SIZE := 12
const SWITCH_SIZE := 11
const SAVE_NAME_SIZE := 14
const SAVE_LINE_SIZE := 10
const DELETE_SIZE := 13
const CAPTION_DROP := 8.0
const FIELD_LABEL_DROP := 8.0
const FIELD_INSET := 10.0
const FIELD_BASELINE := 25.0
const CHOICE_RISE := 5.0
const ROW_RISE := 5.0
const STRIPE_W := 3.0
const SWITCH_INSET := 14.0
const TRACK_W := 46.0
const TRACK_H := 20.0
const KNOB_R := 7.0
const CARET_W := 2.0
const CARET_TOP := 9.0
const ROW_INSET := 12.0

var hints: DateHints = null
var view := {}
var extras: Array = []

var _countries: Array = []
var _country_rules: Array = []
var _captions: Array = []
var _fields: Array = []
var _choices: Array = []
var _buttons: Array = []
var _switches: Array = []
var _save_rows: Array = []
var _deletes: Array = []
var _inline: Array = []


func _init() -> void:
	name = "StartBoard"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	set_anchors_preset(Control.PRESET_TOP_LEFT)


func settle(items: Array, live: bool) -> void:
	hints.clear()
	var used := {"country": 0, "caption": 0, "field": 0, "choice": 0, "button": 0,
		"switch": 0, "save_row": 0, "delete": 0, "inline": 0}
	for item in extras:
		_inline_at(used["inline"], item["rect"] as Rect2, item)
		used["inline"] += 1
	for item in items:
		var rect: Rect2 = item["rect"]
		match str(item.get("kind", "")):
			"country":
				_country_at(used["country"], rect, item)
				used["country"] += 1
			"caption":
				_caption_at(used["caption"], rect, item)
				used["caption"] += 1
			"field":
				_field_at(used["field"], rect, item, live)
				used["field"] += 1
			"choice":
				_choice_at(used["choice"], rect, item)
				used["choice"] += 1
			"button":
				_button_at(used["button"], rect, item)
				used["button"] += 1
			"switch":
				_switch_at(used["switch"], rect, item)
				used["switch"] += 1
			"save_row":
				_save_at(used["save_row"], rect, item)
				used["save_row"] += 1
			"delete":
				_delete_at(used["delete"], rect, item)
				used["delete"] += 1
			"inline":
				_inline_at(used["inline"], rect, item)
				used["inline"] += 1
	_hide_from(_countries, used["country"])
	_hide_from(_country_rules, used["country"])
	_hide_from(_captions, used["caption"])
	_hide_from(_fields, used["field"])
	_hide_from(_choices, used["choice"])
	_hide_from(_buttons, used["button"])
	_hide_from(_switches, used["switch"])
	_hide_from(_save_rows, used["save_row"])
	_hide_from(_deletes, used["delete"])
	_hide_from(_inline, used["inline"])


func _country_at(index: int, rect: Rect2, item: Dictionary) -> void:
	var label := _country(index)
	WikiText.fill_color(label, UiTheme.color(&"gold"))
	WikiText.fill(label, str(item.get("label", "")),
		Vector2(rect.position.x, rect.position.y + 10.0), maxf(rect.size.x, 0.0))
	label.visible = true
	var rule := _rule(index)
	rule.position = Vector2(rect.position.x, rect.position.y + 14.0)
	rule.size = Vector2(maxf(rect.size.x, 0.0), 1.0)
	rule.visible = true


func _caption_at(index: int, rect: Rect2, item: Dictionary) -> void:
	var label := _caption(index)
	WikiText.fill_color(label, UiTheme.color(&"dim"))
	WikiText.fill(label, str(item.get("label", "")),
		Vector2(rect.position.x, rect.position.y + CAPTION_DROP), maxf(rect.size.x, 0.0))
	label.visible = true


func _field_at(index: int, rect: Rect2, item: Dictionary, live: bool) -> void:
	var field := _field(index)
	field.position = rect.position
	field.size = rect.size
	WikiText.style_panel(field, UiTheme.color(&"panel"), 6, UiTheme.color(&"gold"), 1)
	var caption := field.get_node("Caption") as Label
	WikiText.fill_color(caption, UiTheme.color(&"dim"))
	WikiText.fill(caption, "SAVE NAME", Vector2(rect.position.x,
		rect.position.y - FIELD_LABEL_DROP), maxf(rect.size.x, 0.0))
	caption.visible = true
	var typed := str(item.get("value", ""))
	typed = typed if typed != "" else LeagueStartSheet.SAVE_NAME
	var value := field.get_node("Value") as Label
	WikiText.fill_color(value, UiTheme.color(&"text") if str(item.get("value", "")) != ""
		else UiTheme.color(&"dim"))
	WikiText.fill(value, typed, Vector2(FIELD_INSET, FIELD_BASELINE),
		maxf(rect.size.x - FIELD_INSET * 2.0, 0.0))
	var caret := field.get_node("Caret") as ColorRect
	caret.visible = live
	if live:
		var px: int = ChromeDensity.read_size(FIELD_SIZE)
		var typed_w: float = UiTheme.bold().get_string_size(typed, HORIZONTAL_ALIGNMENT_LEFT,
			-1, px).x
		caret.position = Vector2(minf(FIELD_INSET + typed_w, maxf(rect.size.x - 8.0, 0.0)),
			CARET_TOP)
		caret.size = Vector2(CARET_W, maxf(rect.size.y - CARET_TOP * 2.0, 0.0))
	field.visible = true


func _choice_at(index: int, rect: Rect2, item: Dictionary) -> void:
	var panel := _choice(index)
	var chosen := bool(item.get("selected", false))
	panel.position = rect.position
	panel.size = rect.size
	WikiText.style_panel(panel,
		UiTheme.color(&"gold").darkened(0.1) if chosen else UiTheme.color(&"panel"), 6,
		UiTheme.color(&"gold") if chosen else UiTheme.color(&"border"), 1)
	var label := panel.get_node("Text") as Label
	label.add_theme_color_override("font_color",
		UiTheme.color(&"ink") if chosen else UiTheme.color(&"text"))
	WikiText.center(label, str(item.get("label", "")), rect.size.x * 0.5,
		rect.size.y * 0.5 + CHOICE_RISE)
	label.visible = true
	panel.visible = true


func _button_at(index: int, rect: Rect2, item: Dictionary) -> void:
	var panel := _button(index)
	panel.position = rect.position
	panel.size = rect.size
	var primary := bool(item.get("primary", false))
	WikiText.style_panel(panel,
		UiTheme.color(&"gold") if primary else UiTheme.color(&"panel_light"), 7,
		UiTheme.color(&"gold") if primary else UiTheme.color(&"border"), 1)
	var label := panel.get_node("Text") as Label
	label.add_theme_color_override("font_color",
		UiTheme.color(&"ink") if primary else UiTheme.color(&"text"))
	WikiText.center(label, str(item.get("label", "")), rect.size.x * 0.5,
		rect.size.y * 0.5 + ROW_RISE)
	label.visible = true
	panel.visible = true


func _switch_at(index: int, rect: Rect2, item: Dictionary) -> void:
	var panel := _switch(index)
	panel.position = rect.position
	panel.size = rect.size
	WikiText.style_panel(panel, UiTheme.color(&"panel"), 6, UiTheme.color(&"border"), 1)
	var stripe := panel.get_node("Stripe") as ColorRect
	stripe.position = Vector2.ZERO
	stripe.size = Vector2(STRIPE_W, rect.size.y)
	stripe.color = UiTheme.color(&"gold")
	var label := panel.get_node("Text") as Label
	WikiText.fill_color(label, UiTheme.color(&"text"))
	WikiText.fill(label, str(item.get("label", "")),
		Vector2(SWITCH_INSET, rect.size.y * 0.5 + 4.0),
		maxf(rect.size.x - SWITCH_INSET - TRACK_W - 16.0, 0.0))
	label.visible = true
	var track := panel.get_node("Track") as Panel
	track.position = Vector2(rect.size.x - TRACK_W - 16.0, rect.size.y * 0.5 - TRACK_H * 0.5)
	track.size = Vector2(TRACK_W, TRACK_H)
	var on := bool(item.get("selected", false))
	WikiText.style_panel(track,
		UiTheme.color(&"gold").darkened(0.1) if on else UiTheme.color(&"panel_light"), 9,
		UiTheme.color(&"gold") if on else UiTheme.color(&"border"), 1)
	var dot := panel.get_node("Dot") as Panel
	dot.position = Vector2(32.0 if on else 13.0, TRACK_H * 0.5) - Vector2(KNOB_R, KNOB_R)
	dot.size = Vector2(KNOB_R * 2.0, KNOB_R * 2.0)
	WikiText.style_panel(dot, UiTheme.color(&"ink") if on else UiTheme.color(&"dim"), int(KNOB_R))
	panel.visible = true

func _save_at(index: int, rect: Rect2, item: Dictionary) -> void:
	var panel := _save_row(index)
	panel.position = rect.position
	panel.size = rect.size
	WikiText.style_panel(panel, UiTheme.color(&"panel"), 6, UiTheme.color(&"border"), 1)
	var save: Dictionary = item["save"]
	var name := panel.get_node("Name") as Label
	WikiText.fill_color(name, UiTheme.color(&"text"))
	WikiText.fill(name, str(save["name"]),
		Vector2(ROW_INSET, rect.size.y * 0.5 - 3.0), maxf(rect.size.x - ROW_INSET * 2.0, 0.0))
	var current := str(save.get("current_date", ""))
	var dated: String = FixtureCalendar.day_label(current)
	var leagues := LeagueStartSheet._league_badge(str(save.get("competitions", "PL")),
		str(save.get("uefa", "off")))
	var status := LeagueStartSheet.status_label(str(save.get("status", "")))
	var line: String = "%s · %s · %s" % [dated, status, leagues] if dated != "" \
		else "%s · %s" % [status, leagues]
	var sub := panel.get_node("Line") as Label
	WikiText.fill_color(sub, UiTheme.color(&"dim"))
	WikiText.fill(sub, line, Vector2(ROW_INSET, rect.size.y * 0.5 + 12.0),
		maxf(rect.size.x - ROW_INSET * 2.0, 0.0))
	if current != "" and hints != null:
		hints.add(DateHints.strip(UiTheme.medium(), dated,
			Vector2(rect.position.x + ROW_INSET, rect.position.y + rect.size.y * 0.5 + 12.0),
			SAVE_LINE_SIZE), current)
	panel.visible = true


func _delete_at(index: int, rect: Rect2, _item: Dictionary) -> void:
	var panel := _delete(index)
	panel.position = rect.position
	panel.size = rect.size
	WikiText.style_panel(panel, UiTheme.color(&"danger").darkened(0.35), 5,
		UiTheme.color(&"danger"), 1)
	var label := panel.get_node("Text") as Label
	WikiText.fill_color(label, UiTheme.color(&"text"))
	WikiText.center(label, "X", rect.size.x * 0.5, rect.size.y * 0.5 + ROW_RISE)
	label.visible = true
	panel.visible = true


func _country(index: int) -> Label:
	while _countries.size() <= index:
		_countries.append(WikiText.label(self, "Country%d" % _countries.size(),
			ChromeDensity.read_size(COUNTRY_SIZE), true, UiTheme.color(&"gold")))
	return _countries[index] as Label


func _inline_at(index: int, rect: Rect2, item: Dictionary) -> void:
	var label := _inline_label(index)
	WikiText.fill_color(label, UiTheme.color(&"dim"))
	WikiText.fill(label, str(item.get("label", "")),
		Vector2(rect.position.x, rect.position.y + CAPTION_DROP), maxf(rect.size.x, 0.0))
	label.visible = true


func _inline_label(index: int) -> Label:
	while _inline.size() <= index:
		_inline.append(WikiText.label(self, "Inline%d" % _inline.size(),
			ChromeDensity.read_size(CAPTION_SIZE), true, UiTheme.color(&"dim")))
	return _inline[index] as Label


func _rule(index: int) -> ColorRect:
	while _country_rules.size() <= index:
		var rule := ColorRect.new()
		rule.name = "CountryRule%d" % _country_rules.size()
		rule.color = Color(1, 1, 1, 0.10)
		rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(rule)
		_country_rules.append(rule)
	return _country_rules[index] as ColorRect


func _caption(index: int) -> Label:
	while _captions.size() <= index:
		_captions.append(WikiText.label(self, "Caption%d" % _captions.size(),
			ChromeDensity.read_size(CAPTION_SIZE), true, UiTheme.color(&"dim")))
	return _captions[index] as Label


func _field(index: int) -> Panel:
	while _fields.size() <= index:
		var panel := Panel.new()
		panel.name = "Field%d" % _fields.size()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		WikiText.label(panel, "Caption", ChromeDensity.read_size(FIELD_LABEL_SIZE), true,
			UiTheme.color(&"dim"))
		WikiText.label(panel, "Value", ChromeDensity.read_size(FIELD_SIZE), true,
			UiTheme.color(&"text"))
		WikiText.block(panel, "Caret", UiTheme.color(&"gold"), Vector2.ZERO,
			Vector2(CARET_W, 1.0)).visible = false
		add_child(panel)
		_fields.append(panel)
	return _fields[index] as Panel


func _choice(index: int) -> Panel:
	while _choices.size() <= index:
		var panel := Panel.new()
		panel.name = "Choice%d" % _choices.size()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var label := WikiText.label(panel, "Text", ChromeDensity.read_size(CHOICE_SIZE), true,
			UiTheme.color(&"text"))
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		add_child(panel)
		_choices.append(panel)
	return _choices[index] as Panel


func _button(index: int) -> Panel:
	while _buttons.size() <= index:
		var panel := Panel.new()
		panel.name = "Button%d" % _buttons.size()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var label := WikiText.label(panel, "Text", ChromeDensity.read_size(15), true,
			UiTheme.color(&"text"))
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		add_child(panel)
		_buttons.append(panel)
	return _buttons[index] as Panel


func _switch(index: int) -> Panel:
	while _switches.size() <= index:
		var panel := Panel.new()
		panel.name = "Switch%d" % _switches.size()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var stripe := ColorRect.new()
		stripe.name = "Stripe"
		stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(stripe)
		WikiText.label(panel, "Text", ChromeDensity.read_size(SWITCH_SIZE), true,
			UiTheme.color(&"text"))
		var track := Panel.new()
		track.name = "Track"
		track.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(track)
		var dot := Panel.new()
		dot.name = "Dot"
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(dot)
		add_child(panel)
		_switches.append(panel)
	return _switches[index] as Panel


func _save_row(index: int) -> Panel:
	while _save_rows.size() <= index:
		var panel := Panel.new()
		panel.name = "Save%d" % _save_rows.size()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		WikiText.label(panel, "Name", ChromeDensity.read_size(SAVE_NAME_SIZE), true,
			UiTheme.color(&"text"))
		WikiText.label(panel, "Line", ChromeDensity.read_size(SAVE_LINE_SIZE), false,
			UiTheme.color(&"dim"))
		add_child(panel)
		_save_rows.append(panel)
	return _save_rows[index] as Panel


func _delete(index: int) -> Panel:
	while _deletes.size() <= index:
		var panel := Panel.new()
		panel.name = "Delete%d" % _deletes.size()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var label := WikiText.label(panel, "Text", ChromeDensity.read_size(DELETE_SIZE), true,
			UiTheme.color(&"text"))
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		add_child(panel)
		_deletes.append(panel)
	return _deletes[index] as Panel


func _hide_from(pool: Array, used: int) -> void:
	for i in range(used, pool.size()):
		(pool[i] as Control).visible = false
