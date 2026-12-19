class_name PreMatchSubplots
extends Control

const ONE_ROW := 30.0
const TWO_ROWS := 54.0
const ROW_H := 22.0
const ROW_GAP := 2.0
const PAD_Y := 4.0
const EYEBROW_W := 118.0
const EYEBROW_W_NARROW := 76.0
const MAX_ROWS := 2

var zones: Array = []

var _panel: Panel = null
var _eyebrow: Label = null
var _cats: Array = []
var _entities: Array = []
var _facts: Array = []
var _bold: Font = null
var _med: Font = null
var _flags_used := 0


static func max_items(vp: Vector2, touch: bool) -> int:
	var compact := vp.y < 620.0 or vp.x < 860.0
	return 1 if (compact or touch) else 2


static func is_interactive(item: Dictionary) -> bool:
	var kind := str(item.get("kind", ""))
	if kind != "player" and kind != "club":
		return false
	return str(item.get("entity_id", "")) != ""


static func shown(vp: Vector2, touch: bool, items: Array) -> Array:
	if items.is_empty():
		return []
	return items.slice(0, max_items(vp, touch))


static func height(vp: Vector2, touch: bool, items: Array) -> float:
	var list := shown(vp, touch, items)
	if list.is_empty():
		return 0.0
	var compact := vp.y < 620.0 or vp.x < 860.0
	if not compact and not touch:
		return ONE_ROW if list.size() <= 1 else TWO_ROWS
	if touch:
		for raw in list:
			if is_interactive(raw as Dictionary):
				return UiTokens.TAP_H
	return ONE_ROW


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	_bold = UiTheme.bold()
	_med = UiTheme.medium()
	_build()


func _build() -> void:
	_panel = Panel.new()
	_panel.name = "SubplotsPanel"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := UiTheme.box(&"Panel", &"panel")
	if box != null:
		box.set_corner_radius_all(6)
		box.border_color = Color(0.96, 0.78, 0.30, 0.22)
	_panel.add_theme_stylebox_override("panel", box)
	add_child(_panel)
	_eyebrow = LeafText.label("SubEyebrow", 10, HORIZONTAL_ALIGNMENT_LEFT, true)
	_eyebrow.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	add_child(_eyebrow)
	for i in range(MAX_ROWS):
		var cat := LeafText.label("SubCat%d" % i, 10, HORIZONTAL_ALIGNMENT_LEFT, true)
		cat.add_theme_color_override("font_color", UiTheme.color(&"text"))
		add_child(cat)
		_cats.append(cat)
		var entity := LeafText.label("SubEntity%d" % i, 11, HORIZONTAL_ALIGNMENT_LEFT, true)
		entity.add_theme_color_override("font_color", UiTheme.color(&"gold"))
		add_child(entity)
		_entities.append(entity)
		var fact := LeafText.label("SubFact%d" % i, 11, HORIZONTAL_ALIGNMENT_LEFT, false)
		fact.add_theme_color_override("font_color", UiTheme.color(&"soft"))
		add_child(fact)
		_facts.append(fact)


func settle(rect: Rect2, items: Array, touch: bool, vp: Vector2) -> Array:
	zones.clear()
	_flags_used = 0
	var list := shown(vp, touch, items)
	var on := rect.size.y > 0.0 and not list.is_empty()
	_panel.visible = on
	_eyebrow.visible = on
	if not on:
		for i in range(MAX_ROWS):
			_hide(i)
		EntityLabel.settle_flags(self, 0)
		return zones
	_panel.position = rect.position
	_panel.size = rect.size
	var compact: bool = vp.y < 620.0 or vp.x < 860.0
	var narrow: bool = vp.x < 700.0
	var two_rows: bool = not compact and not touch and list.size() >= 2
	var lane_x: float = rect.position.x + (EYEBROW_W_NARROW if narrow else EYEBROW_W)
	var lane_end: float = rect.end.x - 12.0
	var lane: Vector2 = Vector2(lane_x, lane_end)
	var first_baseline: float = 0.0
	for i in range(MAX_ROWS):
		if i >= list.size():
			_hide(i)
			continue
		var item: Dictionary = list[i]
		var row_rect: Rect2 = Rect2()
		var center_y: float = 0.0
		if two_rows:
			var y: float = rect.position.y + PAD_Y + float(i) * (ROW_H + ROW_GAP)
			row_rect = Rect2(rect.position.x + 8.0, y, maxf(rect.size.x - 16.0, 0.0), ROW_H)
			center_y = y + ROW_H * 0.5
		else:
			row_rect = Rect2(rect.position.x + 8.0, rect.position.y,
				maxf(rect.size.x - 16.0, 0.0), rect.size.y)
			center_y = rect.position.y + rect.size.y * 0.5
		var baseline: float = center_y + 4.0
		if i == 0:
			first_baseline = baseline
		var zone: Dictionary = _place_row(i, item, lane, baseline, center_y, row_rect)
		if not zone.is_empty():
			zones.append(zone)
	_eyebrow.text = "WATCH" if narrow else "ONES TO WATCH"
	LeafText.place(_eyebrow, Vector2(rect.position.x + 12.0, first_baseline), 10,
		maxf(lane_x - (rect.position.x + 12.0) - 8.0, 0.0))
	EntityLabel.settle_flags(self, _flags_used)
	return zones


func _place_row(i: int, item: Dictionary, lane: Vector2, baseline: float,
		center_y: float, row_rect: Rect2) -> Dictionary:
	var lane_x: float = lane.x
	var lane_end: float = lane.y
	var lane_w: float = maxf(lane_end - lane_x, 0.0)
	var kind: String = str(item.get("kind", ""))
	var x: float = lane_x
	var cat_room: float = maxf(lane_w * 0.38, 24.0)
	var cat: String = LeagueColumns.fit_name(str(item.get("category", "")), _bold, 10,
		maxf(cat_room - 14.0, 20.0))
	var cat_full: String = cat + " ·"
	var cat_w: float = _bold.get_string_size(cat_full, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
	_cats[i].text = cat_full
	_cats[i].visible = true
	LeafText.place(_cats[i], Vector2(x, baseline), 10, minf(cat_w + 2.0, lane_w))
	x += cat_w + 6.0
	if kind == "club":
		var tex := EntityLabel.club_flag(str(item.get("club_id", "")))
		var icon := EntityLabel.icon_size(ROW_H)
		var flag_w: float = EntityLabel.flag_at(self, i,
			Vector2(x, center_y - icon.y * 0.5), icon.y, tex)
		if flag_w > 0.0:
			_flags_used = maxi(_flags_used, i + 1)
			x += flag_w + 5.0
	var remaining: float = maxf(lane_end - x, 0.0)
	var ent_name: String = str(item.get("name", ""))
	var fact_text: String = str(item.get("fact", ""))
	var entity_s: String = ""
	var entity_w: float = 0.0
	var entity_visible: bool = false
	var fact_s: String = ""
	var fact_x: float = x
	var fact_visible: bool = false
	if ent_name != "" and remaining > 12.0:
		var natural: float = _bold.get_string_size(ent_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		var entity_room: float = minf(natural, maxf(remaining * 0.46, 48.0))
		entity_s = LeagueColumns.fit_name(ent_name, _bold, 11, entity_room)
		entity_w = _bold.get_string_size(entity_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		entity_visible = entity_s != ""
		fact_x = x + entity_w
		var dash_w: float = _med.get_string_size("— ", HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		var fact_room: float = remaining - entity_w - dash_w
		if fact_text != "" and fact_room > 2.0:
			fact_s = "— " + LeagueColumns.fit_name(fact_text, _med, 11, fact_room)
			fact_visible = true
	elif fact_text != "" and remaining > 2.0:
		fact_s = LeagueColumns.fit_name(fact_text, _med, 11, remaining)
		fact_visible = fact_s != ""
	_entities[i].text = entity_s
	_entities[i].visible = entity_visible
	if entity_visible:
		var token: StringName = &"gold" if is_interactive(item) else &"text"
		(_entities[i] as Label).add_theme_color_override("font_color",
			UiTheme.color(token))
		LeafText.place(_entities[i], Vector2(x, baseline), 11, entity_w + 2.0)
	_facts[i].text = fact_s
	_facts[i].visible = fact_visible
	if fact_visible:
		LeafText.place(_facts[i], Vector2(fact_x, baseline), 11,
			maxf(lane_end - fact_x, 0.0))
	if is_interactive(item) and entity_visible:
		return {"kind": kind, "id": str(item.get("entity_id", "")),
			"club_id": str(item.get("club_id", "")), "rect": row_rect}
	return {}


func _hide(i: int) -> void:
	(_cats[i] as Label).visible = false
	(_entities[i] as Label).visible = false
	(_facts[i] as Label).visible = false
