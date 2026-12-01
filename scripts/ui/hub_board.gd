class_name HubBoard
extends Control

const HINT_SIZE := 11
const EMPTY_SIZE := 12
const SUGGEST_SIZE := 10
const HINT_DROP := 18.0
const EMPTY_DROP := 44.0

var strip := PlanRowStrip.new()

var _hint: Label = null
var _empty: Label = null
var _suggest: Panel = null


func _init() -> void:
	name = "HubBoard"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	add_child(strip)
	_hint = WikiText.label(self, "Hint", ChromeDensity.read_size(HINT_SIZE), true,
		UiTheme.color(&"dim"))
	_empty = WikiText.label(self, "Empty", ChromeDensity.read_size(EMPTY_SIZE), false,
		UiTheme.color(&"soft"))
	_hint.visible = false
	_empty.visible = false
	_suggest = Panel.new()
	_suggest.name = "Suggest"
	_suggest.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_suggest.visible = false
	add_child(_suggest)
	var label := WikiText.label(_suggest, "Text", ChromeDensity.read_size(SUGGEST_SIZE), true,
		UiTheme.color(&"gold"))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


func settle(items: Array, state: Dictionary, vp: Vector2) -> void:
	size = Vector2(maxf(vp.x, 1.0), maxf(vp.y, 1.0))
	strip.position = Vector2.ZERO
	strip.size = size
	var rows: Array = []
	var suggest: Dictionary = {}
	for item in items:
		if str(item.get("id", "")) == "suggest":
			suggest = item
			continue
		rows.append(item)
	strip.settle(rows)
	_settle_hint(state)
	_settle_suggest(suggest)


func name_zones() -> Array:
	return strip.name_zones()


func _settle_hint(state: Dictionary) -> void:
	var hint := LeagueSheet.body_hint(state)
	_hint.visible = hint != ""
	if _hint.visible:
		WikiText.place(_hint, Vector2(24.0, LeagueChrome.HEADER + HINT_DROP))
	var empty := (state.get("plan", []) as Array).is_empty()
	_empty.visible = empty
	if empty:
		WikiText.place(_empty, Vector2(24.0, LeagueChrome.HEADER + EMPTY_DROP))


func _settle_suggest(item: Dictionary) -> void:
	_suggest.visible = not item.is_empty()
	if not _suggest.visible:
		return
	var rect: Rect2 = item["rect"]
	_suggest.position = rect.position
	_suggest.size = rect.size
	WikiText.style_panel(_suggest, UiTheme.color(&"panel_light"), 6, UiTheme.color(&"gold"), 1)
	var label := _suggest.get_node("Text") as Label
	label.text = str(item.get("label", ""))
	label.position = Vector2.ZERO
	label.size = rect.size
