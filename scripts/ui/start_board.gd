class_name StartBoard
extends Control

const PLATE_FIELD := StartPlate.FIELD_SIZE
const PLATE_CARET_TOP := StartPlate.CARET_TOP
const PLATE_CARET_W := StartPlate.CARET_W
const PLATE_FIELD_LABEL_DROP := StartPlate.FIELD_LABEL_DROP
const PLATE_FIELD_INSET := StartPlate.FIELD_INSET
const PLATE_FIELD_BASELINE := StartPlate.FIELD_BASELINE
const PLATE_CAPTION_DROP := StartPlate.CAPTION_DROP
const PLATE_CHOICE_RISE := StartPlate.CHOICE_RISE
const PLATE_ROW_RISE := StartPlate.ROW_RISE
const PLATE_STRIPE_W := StartPlate.STRIPE_W
const PLATE_SWITCH_INSET := StartPlate.SWITCH_INSET
const PLATE_TRACK_W := StartPlate.TRACK_W
const PLATE_TRACK_H := StartPlate.TRACK_H
const PLATE_KNOB_R := StartPlate.KNOB_R
const PLATE_ROW_INSET := StartPlate.ROW_INSET
const PLATE_SAVE_LINE_SIZE := StartPlate.SAVE_LINE_SIZE
const KINDS := ["country", "caption", "field", "choice", "button", "switch", "save_row",
	"delete", "inline"]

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
	var used := {}
	for kind in KINDS:
		used[kind] = 0
	for item in extras:
		_paint("inline", used, item["rect"] as Rect2, item, live)
	for item in items:
		var kind := str(item.get("kind", ""))
		if not used.has(kind):
			continue
		_paint(kind, used, item["rect"] as Rect2, item, live)
	for kind in KINDS:
		BoardPool.hide_tail(_pool(kind), used[kind])


func _paint(kind: String, used: Dictionary, rect: Rect2, item: Dictionary, live: bool) -> void:
	var index: int = used[kind]
	used[kind] = index + 1
	var root := StartPlate.build(_pool(kind), self, index, kind)
	match kind:
		"country":
			_paint_country(root as Label, index, rect, item)
		"caption", "inline":
			_paint_caption(root as Label, rect, item)
		"field":
			_paint_field(root as Panel, rect, item, live)
		"choice":
			_paint_choice(root as Panel, rect, item)
		"button":
			_paint_button(root as Panel, rect, item)
		"switch":
			_paint_switch(root as Panel, rect, item)
		"save_row":
			_paint_save(root as Panel, rect, item)
		"delete":
			_paint_delete(root as Panel, rect)
	root.visible = true


func _pool(kind: String) -> Array:
	match kind:
		"country":
			return _countries
		"country_rule":
			return _country_rules
		"caption":
			return _captions
		"field":
			return _fields
		"choice":
			return _choices
		"button":
			return _buttons
		"switch":
			return _switches
		"save_row":
			return _save_rows
		"delete":
			return _deletes
	return _inline


func _paint_country(label: Label, index: int, rect: Rect2, item: Dictionary) -> void:
	WikiText.fill_color(label, UiTheme.color(&"gold"))
	WikiText.fill(label, str(item.get("label", "")),
		Vector2(rect.position.x, rect.position.y + 10.0), maxf(rect.size.x, 0.0))
	var rule := StartPlate.build(_country_rules, self, index, "country_rule") as ColorRect
	rule.position = Vector2(rect.position.x, rect.position.y + 14.0)
	rule.size = Vector2(maxf(rect.size.x, 0.0), 1.0)
	rule.visible = true


func _paint_caption(label: Label, rect: Rect2, item: Dictionary) -> void:
	WikiText.fill_color(label, UiTheme.color(&"dim"))
	WikiText.fill(label, str(item.get("label", "")),
		Vector2(rect.position.x, rect.position.y + PLATE_CAPTION_DROP), maxf(rect.size.x, 0.0))


func _paint_field(field: Panel, rect: Rect2, item: Dictionary, live: bool) -> void:
	field.position = rect.position
	field.size = rect.size
	WikiText.style_panel(field, UiTheme.color(&"panel"), 6, UiTheme.color(&"gold"), 1)
	var caption := field.get_node("Caption") as Label
	WikiText.fill_color(caption, UiTheme.color(&"dim"))
	WikiText.fill(caption, "SAVE NAME", Vector2(0.0, -PLATE_FIELD_LABEL_DROP),
		maxf(rect.size.x, 0.0))
	var typed := str(item.get("value", ""))
	typed = typed if typed != "" else LeagueStartSheet.SAVE_NAME
	var value := field.get_node("Value") as Label
	WikiText.fill_color(value, UiTheme.color(&"text") if str(item.get("value", "")) != ""
		else UiTheme.color(&"dim"))
	WikiText.fill(value, typed, Vector2(PLATE_FIELD_INSET, PLATE_FIELD_BASELINE),
		maxf(rect.size.x - PLATE_FIELD_INSET * 2.0, 0.0))
	var caret := field.get_node("Caret") as ColorRect
	caret.visible = live
	if not live:
		return
	var px: int = ChromeDensity.read_size(PLATE_FIELD)
	var typed_w: float = UiTheme.bold().get_string_size(typed, HORIZONTAL_ALIGNMENT_LEFT,
		-1, px).x
	caret.position = Vector2(
		minf(PLATE_FIELD_INSET + typed_w, maxf(rect.size.x - 8.0, 0.0)), PLATE_CARET_TOP)
	caret.size = Vector2(PLATE_CARET_W, maxf(rect.size.y - PLATE_CARET_TOP * 2.0, 0.0))


func _paint_choice(panel: Panel, rect: Rect2, item: Dictionary) -> void:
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
		rect.size.y * 0.5 + PLATE_CHOICE_RISE)


func _paint_button(panel: Panel, rect: Rect2, item: Dictionary) -> void:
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
		rect.size.y * 0.5 + PLATE_ROW_RISE)


func _paint_switch(panel: Panel, rect: Rect2, item: Dictionary) -> void:
	panel.position = rect.position
	panel.size = rect.size
	WikiText.style_panel(panel, UiTheme.color(&"panel"), 6, UiTheme.color(&"border"), 1)
	var stripe := panel.get_node("Stripe") as ColorRect
	stripe.position = Vector2.ZERO
	stripe.size = Vector2(PLATE_STRIPE_W, rect.size.y)
	stripe.color = UiTheme.color(&"gold")
	var label := panel.get_node("Text") as Label
	WikiText.fill_color(label, UiTheme.color(&"text"))
	WikiText.fill(label, str(item.get("label", "")),
		Vector2(PLATE_SWITCH_INSET, rect.size.y * 0.5 + 4.0),
		maxf(rect.size.x - PLATE_SWITCH_INSET - PLATE_TRACK_W - 16.0, 0.0))
	var track := panel.get_node("Track") as Panel
	track.position = Vector2(rect.size.x - PLATE_TRACK_W - 16.0,
		rect.size.y * 0.5 - PLATE_TRACK_H * 0.5)
	track.size = Vector2(PLATE_TRACK_W, PLATE_TRACK_H)
	var on := bool(item.get("selected", false))
	WikiText.style_panel(track,
		UiTheme.color(&"gold").darkened(0.1) if on else UiTheme.color(&"panel_light"), 9,
		UiTheme.color(&"gold") if on else UiTheme.color(&"border"), 1)
	var dot := panel.get_node("Dot") as Panel
	dot.position = Vector2(32.0 if on else 13.0, PLATE_TRACK_H * 0.5) \
		- Vector2(PLATE_KNOB_R, PLATE_KNOB_R)
	dot.size = Vector2(PLATE_KNOB_R * 2.0, PLATE_KNOB_R * 2.0)
	WikiText.style_panel(dot, UiTheme.color(&"ink") if on else UiTheme.color(&"dim"),
		int(PLATE_KNOB_R))


func _paint_save(panel: Panel, rect: Rect2, item: Dictionary) -> void:
	panel.position = rect.position
	panel.size = rect.size
	WikiText.style_panel(panel, UiTheme.color(&"panel"), 6, UiTheme.color(&"border"), 1)
	var save: Dictionary = item["save"]
	var name := panel.get_node("Name") as Label
	WikiText.fill_color(name, UiTheme.color(&"text"))
	WikiText.fill(name, str(save["name"]),
		Vector2(PLATE_ROW_INSET, rect.size.y * 0.5 - 3.0),
		maxf(rect.size.x - PLATE_ROW_INSET * 2.0, 0.0))
	var current := str(save.get("current_date", ""))
	var dated: String = FixtureCalendar.day_label(current)
	var leagues := BoardPool.league_badges(str(save.get("competitions", "PL")),
		str(save.get("uefa", "off")))
	var status := LeagueStartSheet.status_label(str(save.get("status", "")))
	var line: String = "%s · %s · %s" % [dated, status, leagues] if dated != "" \
		else "%s · %s" % [status, leagues]
	var sub := panel.get_node("Line") as Label
	WikiText.fill_color(sub, UiTheme.color(&"dim"))
	WikiText.fill(sub, line, Vector2(PLATE_ROW_INSET, rect.size.y * 0.5 + 12.0),
		maxf(rect.size.x - PLATE_ROW_INSET * 2.0, 0.0))
	if current == "" or hints == null:
		return
	hints.add(DateHints.strip(UiTheme.medium(), dated,
		Vector2(rect.position.x + PLATE_ROW_INSET, rect.position.y + rect.size.y * 0.5 + 12.0),
		PLATE_SAVE_LINE_SIZE), current)


func _paint_delete(panel: Panel, rect: Rect2) -> void:
	panel.position = rect.position
	panel.size = rect.size
	WikiText.style_panel(panel, UiTheme.color(&"danger").darkened(0.35), 5,
		UiTheme.color(&"danger"), 1)
	var label := panel.get_node("Text") as Label
	WikiText.fill_color(label, UiTheme.color(&"text"))
	WikiText.center(label, "X", rect.size.x * 0.5, rect.size.y * 0.5 + PLATE_ROW_RISE)
