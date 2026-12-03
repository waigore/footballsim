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
const FIELD_LABEL_DROP := 8.0
const COUNTRY_RULE_DROP := 4.0
const FIELD_INSET := 10.0
const FIELD_BASELINE := 25.0
const ROW_RISE := 5.0
const STRIPE_W := 3.0
const STRIPE_PAD := 6.0
const SWITCH_INSET := 14.0
const TRACK_W := 46.0
const TRACK_H := 20.0
const KNOB_R := 7.0
const KNOB_LEFT := 13.0
const KNOB_RIGHT := 32.0
const CARET_W := 2.0
const CARET_TOP := 9.0
const ROW_INSET := 12.0

var hints: DateHints = null
var view := {}
var extras: Array = []

var _pools := {}

var _countries: Array = []
var _country_rules: Array = []
var _captions: Array = []
var _fields: Array = []
var _choices: Array = []
var _floors: Array = []
var _ticks: Array = []
var _continentals: Array = []
var _buttons: Array = []
var _switches: Array = []
var _save_rows: Array = []
var _deletes: Array = []


func _init() -> void:
	name = "StartBoard"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	set_anchors_preset(Control.PRESET_TOP_LEFT)


func controls(kind: String) -> Array:
	return _pool(kind)


func _publish() -> void:
	_countries = _pool("country")
	_country_rules = _pool("country_rule")
	_captions = _pool("caption")
	_fields = _pool("field")
	_choices = _pool("choice")
	_floors = _pool("floor")
	_ticks = _pool("tick")
	_continentals = _pool("continental")
	_buttons = _pool("button")
	_switches = _pool("switch")
	_save_rows = _pool("save_row")
	_deletes = _pool("delete")


func settle(items: Array, live: bool) -> void:
	hints.clear()
	var used := {"country": 0, "caption": 0, "field": 0, "choice": 0, "button": 0,
		"switch": 0, "save_row": 0, "delete": 0, "inline": 0, "nation": 0, "floor": 0,
		"tick": 0, "continental": 0}
	for item in extras:
		var rect: Rect2 = item["rect"]
		_inline_at(used["inline"], rect, item)
		used["inline"] += 1
	for item in items:
		var rect: Rect2 = item["rect"]
		var kind := str(item.get("kind", ""))
		match kind:
			"country":
				_country_at(used["country"], rect, item)
			"caption":
				_caption_at(used["caption"], rect, item)
			"field":
				_field_at(used["field"], rect, item, live)
			"choice":
				_choice_at(used["choice"], rect, item)
			"nation":
				_head_leaf(_pool("nation"), used["nation"], rect, item)
			"floor":
				_floor_at(used["floor"], rect, item)
			"tick":
				_tick_at(used["tick"], rect, item)
			"continental":
				_continental_at(used["continental"], rect, item)
			"button":
				_button_at(used["button"], rect, item)
			"switch":
				_switch_at(used["switch"], rect, item)
			"save_row":
				_save_at(used["save_row"], rect, item)
			"delete":
				_delete_at(used["delete"], rect, item)
			"inline":
				_inline_at(used["inline"], rect, item)
			_:
				continue
		used[kind] += 1
	for kind in used:
		BoardPool.hide_tail(_pool(kind), used[kind])
	_publish()


func _country_at(index: int, rect: Rect2, item: Dictionary) -> void:
	var label := BoardPool.leaf(_pool("country"), self, index, "Country",
		ChromeDensity.read_size(COUNTRY_SIZE), true, &"gold")
	_label_at(label, rect, str(item.get("label", "")))
	var rule := BoardPool.rule(_pool("country_rule"), self, index, "CountryRule")
	rule.position = Vector2(rect.position.x, rect.end.y + COUNTRY_RULE_DROP)
	rule.size = Vector2(maxf(rect.size.x, 0.0), 1.0)
	rule.visible = true


func _label_at(label: Label, rect: Rect2, text: String) -> void:
	label.text = text
	label.position = rect.position
	label.size = Vector2(maxf(rect.size.x, 0.0), float(label.get_theme_font_size("font_size")) * 1.4)


func _caption_at(index: int, rect: Rect2, item: Dictionary) -> void:
	var label := BoardPool.leaf(_pool("caption"), self, index, "Caption",
		ChromeDensity.read_size(CAPTION_SIZE), true, &"dim")
	_label_at(label, rect, str(item.get("label", "")))


func _field_at(index: int, rect: Rect2, item: Dictionary, live: bool) -> void:
	var typed := str(item.get("value", ""))
	var field := BoardPool.at(BoardPool.pool(_pool("field"), self, index, "Field",
		_build_field), rect, UiTheme.color(&"panel"), 6, UiTheme.color(&"gold"))
	var caption := field.get_node("Caption") as Label
	WikiText.fill_color(caption, UiTheme.color(&"dim"))
	WikiText.fill(caption, "SAVE NAME", Vector2(0.0, -FIELD_LABEL_DROP),
		maxf(rect.size.x, 0.0))
	caption.visible = true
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


func _choice_at(index: int, rect: Rect2, item: Dictionary) -> void:
	var chosen := bool(item.get("selected", false))
	var panel := BoardPool.at(BoardPool.texted(_pool("choice"), self, index, "Choice",
		ChromeDensity.read_size(CHOICE_SIZE), true, &"text"), rect,
		UiTheme.color(&"gold").darkened(0.1) if chosen else UiTheme.color(&"panel"), 6,
		UiTheme.color(&"gold") if chosen else UiTheme.color(&"border"))
	BoardPool.centred(panel, "Text", str(item.get("label", "")),
		UiTheme.color(&"ink") if chosen else UiTheme.color(&"text"), CHOICE_SIZE)


func _button_at(index: int, rect: Rect2, item: Dictionary) -> void:
	var primary := bool(item.get("primary", false))
	var panel := BoardPool.at(BoardPool.texted(_pool("button"), self, index, "Button",
		ChromeDensity.read_size(FIELD_SIZE), true, &"text"), rect,
		UiTheme.color(&"gold") if primary else UiTheme.color(&"panel_light"), 7,
		UiTheme.color(&"gold") if primary else UiTheme.color(&"border"))
	BoardPool.centred(panel, "Text", str(item.get("label", "")),
		UiTheme.color(&"ink") if primary else UiTheme.color(&"text"), FIELD_SIZE)


func _head_leaf(pool: Array, index: int, rect: Rect2, item: Dictionary) -> void:
	var label := BoardPool.leaf(pool, self, index, "Nation",
		ChromeDensity.read_size(COUNTRY_SIZE), true, &"text")
	label.clip_text = true
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label_at(label, rect, str(item.get("label", "")))


func _floor_at(index: int, rect: Rect2, item: Dictionary) -> void:
	var select := _floor_control(index)
	select.set_options(LeagueWizardNations.labels_of(item.get("options", [])), 0)
	select.index = _floor_choice(item)
	select.set_open(bool(item.get("open", false)))
	select.set_disabled(bool(item.get("disabled", false)))
	select.settle(rect)


func _tick_at(index: int, rect: Rect2, item: Dictionary) -> void:
	var tick := _tick_control(index, "tick")
	tick.setup(str(item.get("label", "")), bool(item.get("selected", false)),
		bool(item.get("disabled", false)), str(item.get("reason", "")))
	tick.settle(rect)


func _continental_at(index: int, rect: Rect2, item: Dictionary) -> void:
	var tick := _tick_control(index, "continental")
	tick.label = str(item.get("label", ""))
	tick.reason = str(item.get("sub", ""))
	tick.setup(str(item.get("label", "")), bool(item.get("selected", false)),
		bool(item.get("disabled", false)), str(item.get("reason", "")))
	tick.set_sub(str(item.get("sub", "")))
	tick.settle(rect)


func _floor_control(index: int) -> FloorSelect:
	var seats: Array = _pool("floor")
	while seats.size() <= index:
		var select := FloorSelect.new()
		select.name = "Floor%d" % seats.size()
		add_child(select)
		seats.append(select)
	var out: FloorSelect = seats[index]
	out.visible = true
	return out


func _tick_control(index: int, kind: String = "tick") -> TickButton:
	var seats: Array = _pool(kind)
	while seats.size() <= index:
		var tick := TickButton.new()
		tick.name = "%sTick%d" % [kind.capitalize(), seats.size()]
		add_child(tick)
		seats.append(tick)
	var out: TickButton = seats[index]
	out.visible = true
	return out


static func _floor_choice(item: Dictionary) -> int:
	var chosen := str(item.get("chosen", ""))
	var options: Array = item.get("options", [])
	for i in range(options.size()):
		if str((options[i] as Dictionary).get("id", "")) == chosen:
			return i
	return 0


func _switch_at(index: int, rect: Rect2, item: Dictionary) -> void:
	var on := bool(item.get("selected", false))
	var panel := BoardPool.at(BoardPool.pool(_pool("switch"), self, index, "Switch",
		_build_switch), rect, UiTheme.color(&"panel"), 6, UiTheme.color(&"border"))
	var stripe := panel.get_node("Stripe") as ColorRect
	stripe.position = Vector2(0.0, STRIPE_PAD)
	stripe.size = Vector2(STRIPE_W, maxf(rect.size.y - STRIPE_PAD * 2.0, 0.0))
	stripe.color = UiTheme.color(&"gold")
	var label := panel.get_node("Text") as Label
	WikiText.fill_color(label, UiTheme.color(&"text"))
	WikiText.fill(label, str(item.get("label", "")),
		Vector2(SWITCH_INSET, ChromeRhythm.row_baseline(rect.size.y, UiTheme.bold(), SWITCH_SIZE)),
		maxf(rect.size.x - SWITCH_INSET - TRACK_W - 16.0, 0.0))
	label.visible = true
	var track := panel.get_node("Track") as Panel
	track.position = Vector2(rect.size.x - TRACK_W - 16.0, rect.size.y * 0.5 - TRACK_H * 0.5)
	track.size = Vector2(TRACK_W, TRACK_H)
	WikiText.style_panel(track,
		UiTheme.color(&"gold").darkened(0.1) if on else UiTheme.color(&"panel_light"), 9,
		UiTheme.color(&"gold") if on else UiTheme.color(&"border"), 1)
	var dot := panel.get_node("Dot") as Panel
	dot.position = Vector2(KNOB_RIGHT if on else KNOB_LEFT, TRACK_H * 0.5) - Vector2(
		KNOB_R, KNOB_R)
	dot.size = Vector2(KNOB_R * 2.0, KNOB_R * 2.0)
	WikiText.style_panel(dot, UiTheme.color(&"ink") if on else UiTheme.color(&"dim"), int(KNOB_R))


func _save_at(index: int, rect: Rect2, item: Dictionary) -> void:
	var panel := BoardPool.at(BoardPool.pool(_pool("save_row"), self, index, "Save",
		_build_save), rect, UiTheme.color(&"panel"), 6, UiTheme.color(&"border"))
	var save: Dictionary = item["save"]
	var name := panel.get_node("Name") as Label
	WikiText.fill_color(name, UiTheme.color(&"text"))
	WikiText.fill(name, str(save["name"]),
		Vector2(ROW_INSET, rect.size.y * 0.5 - 3.0), maxf(rect.size.x - ROW_INSET * 2.0, 0.0))
	var current := str(save.get("current_date", ""))
	var dated: String = FixtureCalendar.day_label(current)
	var leagues := BoardPool.league_badges(str(save.get("competitions", "PL")),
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


func _delete_at(index: int, rect: Rect2, _item: Dictionary) -> void:
	var panel := BoardPool.at(BoardPool.texted(_pool("delete"), self, index, "Delete",
		ChromeDensity.read_size(FIELD_SIZE), true, &"text"), rect,
		UiTheme.color(&"danger").darkened(0.35), 5, UiTheme.color(&"danger"))
	var x := panel.get_node("Text") as Label
	WikiText.fill_color(x, UiTheme.color(&"text"))
	WikiText.center(x, "X", rect.size.x * 0.5, rect.size.y * 0.5 + ROW_RISE)
	x.visible = true


func _inline_at(index: int, rect: Rect2, item: Dictionary) -> void:
	var label := BoardPool.leaf(_pool("inline"), self, index, "Inline",
		ChromeDensity.read_size(CAPTION_SIZE), true, &"dim")
	_label_at(label, rect, str(item.get("label", "")))


func _pool(kind: String) -> Array:
	if not _pools.has(kind):
		_pools[kind] = []
	return _pools[kind] as Array


func _build_field(panel: Panel) -> void:
	WikiText.label(panel, "Caption", ChromeDensity.read_size(FIELD_LABEL_SIZE), true,
		UiTheme.color(&"dim"))
	WikiText.label(panel, "Value", ChromeDensity.read_size(FIELD_SIZE), true,
		UiTheme.color(&"text"))
	WikiText.block(panel, "Caret", UiTheme.color(&"gold"), Vector2.ZERO,
		Vector2(CARET_W, 1.0)).visible = false


func _build_switch(panel: Panel) -> void:
	var stripe := ColorRect.new()
	stripe.name = "Stripe"
	stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(stripe)
	WikiText.label(panel, "Text", ChromeDensity.read_size(SWITCH_SIZE), true,
		UiTheme.color(&"text"))
	for part in ["Track", "Dot"]:
		var node := Panel.new()
		node.name = part
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(node)


func _build_save(panel: Panel) -> void:
	WikiText.label(panel, "Name", ChromeDensity.read_size(SAVE_NAME_SIZE), true,
		UiTheme.color(&"text"))
	WikiText.label(panel, "Line", ChromeDensity.read_size(SAVE_LINE_SIZE), false,
		UiTheme.color(&"dim"))