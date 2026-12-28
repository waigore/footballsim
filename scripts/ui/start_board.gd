class_name StartBoard
extends Control

const COUNTRY_SIZE := 10
const CAPTION_SIZE := 10
const FIELD_LABEL_SIZE := 10
const FIELD_SIZE := 15
const CHOICE_SIZE := 12
const CUE_VALUE_SIZE := 12
const CUE_INSET := 12.0
const CUE_CAPTION_BASELINE := 20.0
const FIELD_LABEL_DROP := 8.0
const COUNTRY_RULE_DROP := 4.0
const FIELD_INSET := 10.0
const CARET_W := 2.0
const CARET_TOP := 9.0

var hints: DateHints = null
var view := {}
var extras: Array = []

var _pools := {}

var _saves := StartSaveRows.new()
var _switch_rows := StartSwitches.new()

var _countries: Array = []
var _country_rules: Array = []
var _region_heads: Array = []
var _captions: Array = []
var _fields: Array = []
var _choices: Array = []
var _floors: Array = []
var _ticks: Array = []
var _continentals: Array = []
var _buttons: Array = []
var _cues: Array = []
var _switches: Array = []


func _init() -> void:
	name = "StartBoard"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	_switches = _switch_rows.controls()


func controls(kind: String) -> Array:
	if StartSaveRows.owns(kind):
		return _saves.controls(kind)
	if kind == "switch":
		return _switches
	return _pool(kind)


func _publish() -> void:
	_countries = _pool("country")
	_country_rules = _pool("country_rule")
	_region_heads = _pool("region_head")
	_captions = _pool("caption")
	_fields = _pool("field")
	_choices = _pool("choice")
	_floors = _pool("floor")
	_ticks = _pool("tick")
	_continentals = _pool("continental")
	_buttons = _pool("button")
	_cues = _pool("cue")


func settle(items: Array, live: bool) -> void:
	hints.clear()
	var used := {"country": 0, "caption": 0, "field": 0, "choice": 0, "button": 0,
		"switch": 0, "nation": 0, "floor": 0, "tick": 0, "region": 0, "region_head": 0,
		"continental": 0, "cue": 0}
	var rows: Array = []
	var switches: Array = []
	for item in items:
		var rect: Rect2 = item["rect"]
		var kind := str(item.get("kind", ""))
		if StartSaveRows.owns(kind):
			rows.append(item)
			continue
		if kind == "switch":
			switches.append(item)
			continue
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
			"region":
				_region_at(used["region"], rect, item)
			"region_head":
				_region_head_at(used["region_head"], rect, item)
			"continental":
				_continental_at(used["continental"], rect, item)
			"button":
				_button_at(used["button"], rect, item)
			"cue":
				_cue_at(used["cue"], rect, item)
			_:
				continue
		used[kind] += 1
	_saves.settle(rows, extras, self, hints)
	_switch_rows.settle(self, switches)
	for kind in used:
		BoardPool.hide_tail(_pool(kind), used[kind])
	_publish()


func _country_at(index: int, rect: Rect2, item: Dictionary) -> void:
	var label := BoardPool.leaf(_pool("country"), self, index, "Country",
		ChromeDensity.read_size(COUNTRY_SIZE), true, &"gold")
	label.add_theme_font_size_override("font_size", ChromeDensity.read_size(COUNTRY_SIZE))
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
	label.add_theme_font_size_override("font_size", ChromeDensity.read_size(CAPTION_SIZE))
	_label_at(label, rect, str(item.get("label", "")))


func _field_at(index: int, rect: Rect2, item: Dictionary, live: bool) -> void:
	var typed := str(item.get("value", ""))
	var field := BoardPool.at(BoardPool.pool(_pool("field"), self, index, "Field",
		_build_field), rect, UiTheme.color(&"panel"), 6, UiTheme.color(&"gold"))
	var caption := field.get_node("Caption") as Label
	caption.add_theme_font_size_override("font_size",
		ChromeDensity.read_size(FIELD_LABEL_SIZE))
	WikiText.fill_color(caption, UiTheme.color(&"dim"))
	WikiText.fill(caption, "SAVE NAME", Vector2(0.0, -FIELD_LABEL_DROP),
		maxf(rect.size.x, 0.0))
	caption.visible = true
	typed = typed if typed != "" else LeagueStartSheet.SAVE_NAME
	var value := field.get_node("Value") as Label
	var px: int = ChromeDensity.read_size(FIELD_SIZE)
	value.add_theme_font_size_override("font_size", px)
	WikiText.fill_color(value, UiTheme.color(&"text") if str(item.get("value", "")) != ""
		else UiTheme.color(&"dim"))
	var base: float = ChromeRhythm.row_baseline(rect.size.y, UiTheme.bold(), FIELD_SIZE)
	WikiText.fill(value, typed, Vector2(FIELD_INSET, base),
		maxf(rect.size.x - FIELD_INSET * 2.0, 0.0))
	var caret := field.get_node("Caret") as ColorRect
	caret.visible = live
	if live:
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
	var label := panel.get_node("Text") as Label
	label.add_theme_font_size_override("font_size", ChromeDensity.read_size(CHOICE_SIZE))
	BoardPool.centred(panel, "Text", str(item.get("label", "")),
		UiTheme.color(&"ink") if chosen else UiTheme.color(&"text"), CHOICE_SIZE)


func _button_at(index: int, rect: Rect2, item: Dictionary) -> void:
	var primary := bool(item.get("primary", false))
	var enabled := not bool(item.get("disabled", false))
	var fill: Color = UiTheme.color(&"panel_light")
	var edge: Color = UiTheme.color(&"border")
	var ink: Color = UiTheme.color(&"text")
	if not enabled:
		fill = UiTheme.color(&"panel")
		ink = Color(UiTheme.color(&"dim"), 0.55)
	elif primary:
		fill = UiTheme.color(&"gold")
		edge = UiTheme.color(&"gold")
		ink = UiTheme.color(&"ink")
	var panel := BoardPool.at(BoardPool.texted(_pool("button"), self, index, "Button",
		ChromeDensity.read_size(FIELD_SIZE), true, &"text"), rect, fill, 7, edge)
	var label := panel.get_node("Text") as Label
	label.add_theme_font_size_override("font_size", ChromeDensity.read_size(FIELD_SIZE))
	BoardPool.centred(panel, "Text", str(item.get("label", "")), ink, FIELD_SIZE)


func _cue_at(index: int, rect: Rect2, item: Dictionary) -> void:
	var panel := BoardPool.at(BoardPool.pool(_pool("cue"), self, index, "Cue", _build_cue),
		rect, UiTheme.color(&"panel"), 7, UiTheme.color(&"border"))
	var caption := panel.get_node("Caption") as Label
	var value := panel.get_node("Value") as Label
	caption.add_theme_font_size_override("font_size", ChromeDensity.read_size(CAPTION_SIZE))
	value.add_theme_font_size_override("font_size", ChromeDensity.read_size(CUE_VALUE_SIZE))
	var caption_text := str(item.get("caption", ""))
	caption.visible = caption_text != ""
	if caption.visible:
		WikiText.fill_color(caption, UiTheme.color(&"dim"))
		WikiText.fill(caption, caption_text,
			Vector2(CUE_INSET, CUE_CAPTION_BASELINE),
			maxf(rect.size.x - CUE_INSET * 2.0, 0.0))
	var baseline := ChromeRhythm.row_baseline(rect.size.y, UiTheme.bold(), CUE_VALUE_SIZE)
	if caption.visible:
		var row_top := float(item.get("value_top", 0.0))
		var row_h := float(item.get("row_h", rect.size.y))
		baseline = row_top + ChromeRhythm.row_baseline(row_h, UiTheme.bold(), CUE_VALUE_SIZE)
	WikiText.fill_color(value, UiTheme.color(&"text"))
	WikiText.fill(value, str(item.get("label", "")), Vector2(CUE_INSET, baseline),
		float(item.get("text_w", maxf(rect.size.x - CUE_INSET * 2.0, 0.0))))


func _build_cue(panel: Panel) -> void:
	WikiText.label(panel, "Caption", ChromeDensity.read_size(CAPTION_SIZE), true,
		UiTheme.color(&"dim"))
	WikiText.label(panel, "Value", ChromeDensity.read_size(CUE_VALUE_SIZE), true,
		UiTheme.color(&"text"))


func _head_leaf(pool: Array, index: int, rect: Rect2, item: Dictionary) -> void:
	var px: int = ChromeDensity.read_size(COUNTRY_SIZE)
	var label := BoardPool.leaf(pool, self, index, "Nation", px, true, &"text")
	label.add_theme_font_size_override("font_size", px)
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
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
	for leaf_name in ["Text", "Reason"]:
		var leaf := tick.get_node_or_null(leaf_name) as Label
		if leaf != null:
			leaf.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	tick.setup(str(item.get("label", "")), bool(item.get("selected", false)),
		bool(item.get("disabled", false)), str(item.get("reason", "")))
	tick.settle(rect)
	var hint := str(item.get("hint", ""))
	if hint != "" and hints != null:
		hints.add_text(rect, hint, true)


func _region_at(index: int, rect: Rect2, item: Dictionary) -> void:
	var tick := _region_control(index)
	tick.setup(str(item.get("label", "")), bool(item.get("selected", false)),
		bool(item.get("partial", false)))
	tick.settle(rect)


func _region_control(index: int) -> LeagueRegionTick:
	var seats: Array = _pool("region")
	while seats.size() <= index:
		var tick := LeagueRegionTick.new()
		tick.name = "RegionTick%d" % seats.size()
		add_child(tick)
		seats.append(tick)
	var out: LeagueRegionTick = seats[index]
	out.visible = true
	return out


func _region_head_at(index: int, rect: Rect2, item: Dictionary) -> void:
	var head := _region_head_control(index)
	head.setup(str(item.get("label", "")), str(item.get("summary", "")),
		bool(item.get("expanded", true)))
	head.settle(rect, float(item.get("rule_w", rect.size.x)))


func _region_head_control(index: int) -> LeagueRegionHead:
	var seats: Array = _pool("region_head")
	while seats.size() <= index:
		var head := LeagueRegionHead.new()
		head.name = "RegionHead%d" % seats.size()
		add_child(head)
		seats.append(head)
	var out: LeagueRegionHead = seats[index]
	out.visible = true
	return out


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
