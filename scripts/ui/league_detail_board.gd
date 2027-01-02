class_name LeagueDetailBoard
extends Control

const PANEL_RADIUS := 7
const TITLE_SIZE := &"body"
const NOTE_SIZE := &"caption"
const CAPTION_SIZE := &"caption"
const CHIP_SIZE := &"caption"
const CHIP_RADIUS := 5

var _panels: Array = []
var _heads: Array = []
var _floors: Array = []
var _chips: Array = []
var _nations: Array = []
var _notes: Array = []
var _captions: Array = []


func _init() -> void:
	name = "DetailBoard"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	set_anchors_preset(Control.PRESET_TOP_LEFT)


func settle(items: Array) -> void:
	var used := {"panel": 0, "head": 0, "floor": 0, "chip": 0, "nation": 0,
		"note": 0, "caption": 0}
	for raw in items:
		var item: Dictionary = raw
		if bool(item.get("pinned", false)) or bool(item.get("overlay", false)):
			continue
		var rect: Rect2 = item["rect"]
		match str(item.get("kind", "")):
			"panel":
				_panel_at(_panel(int(used["panel"])), rect, item)
				used["panel"] = int(used["panel"]) + 1
			"region_head":
				var head := _head(int(used["head"]))
				used["head"] = int(used["head"]) + 1
				head.setup(str(item.get("label", "")), str(item.get("summary", "")),
					bool(item.get("expanded", true)))
				head.settle(rect, float(item.get("rule_w", rect.size.x)))
			"floor":
				var select := _floor(int(used["floor"]))
				used["floor"] = int(used["floor"]) + 1
				select.set_options(item.get("options", []), int(item.get("chosen", 0)))
				select.set_open(bool(item.get("open", false)))
				select.settle(rect)
			"chip":
				var chip := BoardPool.chip(_chips, self, int(used["chip"]), CHIP_SIZE, &"soft")
				UiTypography.apply(chip.get_node("Text") as Label, CHIP_SIZE)
				BoardPool.chip_at(chip, rect, str(item.get("label", "")),
					bool(item.get("selected", false)), CHIP_RADIUS,
					bool(item.get("disabled", false)))
				used["chip"] = int(used["chip"]) + 1
			"nation":
				_nation(int(used["nation"])).settle(rect, str(item.get("country", "")),
					bool(item.get("compact", false)),
					UiTypography.resolve(TITLE_SIZE))
				used["nation"] = int(used["nation"]) + 1
			"note":
				var ink: Color = UiTheme.color(&"danger") \
					if str(item.get("tone", "")) == "danger" else UiTheme.color(&"soft")
				_leaf(_notes, int(used["note"]), "Note", NOTE_SIZE, ink, rect,
					str(item.get("label", "")))
				used["note"] = int(used["note"]) + 1
			"caption":
				_leaf(_captions, int(used["caption"]), "Caption", CAPTION_SIZE,
					UiTheme.color(&"dim"), rect, str(item.get("label", "")))
				used["caption"] = int(used["caption"]) + 1
	BoardPool.hide_tail(_panels, int(used["panel"]))
	BoardPool.hide_tail(_heads, int(used["head"]))
	BoardPool.hide_tail(_floors, int(used["floor"]))
	BoardPool.hide_tail(_chips, int(used["chip"]))
	BoardPool.hide_tail(_nations, int(used["nation"]))
	BoardPool.hide_tail(_notes, int(used["note"]))
	BoardPool.hide_tail(_captions, int(used["caption"]))


func _leaf(pool: Array, index: int, node_name: String, role: StringName,
		ink: Color, rect: Rect2, text: String) -> void:
	var label := BoardPool.leaf(pool, self, index, node_name, role, false, &"text")
	UiTypography.apply(label, role)
	label.add_theme_color_override("font_color", ink)
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.position = rect.position
	label.size = rect.size
	label.text = text
	label.visible = true


func _panel_at(panel: Panel, rect: Rect2, item: Dictionary) -> void:
	panel.visible = true
	panel.position = rect.position
	panel.size = rect.size
	var edge: Color = UiTheme.color(&"danger") if bool(item.get("locked", false)) \
		else UiTheme.color(&"border")
	panel.add_theme_stylebox_override("panel",
		BoardPool.plate(UiTheme.color(&"panel"), PANEL_RADIUS, edge))


func _panel(index: int) -> Panel:
	return WikiNodePool.borrow(_panels, self, "Panel", index, func() -> Control:
		var panel := Panel.new()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.visible = false
		return panel) as Panel


func _head(index: int) -> LeagueRegionHead:
	return WikiNodePool.borrow(_heads, self, "RegionHead", index,
		func() -> Control: return LeagueRegionHead.new()) as LeagueRegionHead


func _floor(index: int) -> FloorSelect:
	return WikiNodePool.borrow(_floors, self, "Floor", index,
		func() -> Control: return FloorSelect.new()) as FloorSelect


func _nation(index: int) -> NationLabel:
	return WikiNodePool.borrow(_nations, self, "Nation", index,
		func() -> Control: return NationLabel.new()) as NationLabel
