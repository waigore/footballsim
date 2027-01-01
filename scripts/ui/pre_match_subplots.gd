class_name PreMatchSubplots
extends Control

const ONE_ROW := 30.0
const TWO_ROWS := 54.0
const ROW_H := 22.0
const ROW_GAP := 2.0
const PAD_Y := 4.0
const EYEBROW_X := 12.0
const EYEBROW_PAD := 20.0
const EYEBROW_W := 118.0
const EYEBROW_W_NARROW := 76.0
const EYEBROW_SHARE := 0.35
const NARROW_W := 700.0
const MAX_ROWS := 2
const CAT_SHARE := 0.34
const CAT_MIN := 48.0
const CAT_GAP := 6.0
const FLAG_GAP := 5.0
const END_PAD := 12.0
const EDGE_PAD := 8.0
const SEP_GAP := 6.0
const ENTITY_SHARE := 0.50
const ENTITY_FLOOR := 72.0
const DASH := "— "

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


static func row_height() -> float:
	var px := UiTypography.size(&"label")
	var font := UiTheme.bold()
	var line_h: float = font.get_height(px) if font != null else float(px) * 1.4
	return maxf(ROW_H, ceilf(line_h) + PAD_Y)


static func _two_rows(compact: bool, touch: bool, list: Array) -> bool:
	return not compact and not touch and list.size() >= 2


static func _eyebrow_text(rect: Rect2, narrow: bool, cap_px: int) -> String:
	var full := "ONES TO WATCH"
	if narrow:
		return "WATCH"
	var bold := UiTheme.bold()
	var full_w: float = bold.get_string_size(full, HORIZONTAL_ALIGNMENT_LEFT, -1, cap_px).x \
		if bold != null else 0.0
	if full_w > rect.size.x * EYEBROW_SHARE:
		return "WATCH"
	return full


static func height(vp: Vector2, touch: bool, items: Array) -> float:
	var list := shown(vp, touch, items)
	if list.is_empty():
		return 0.0
	var compact := vp.y < 620.0 or vp.x < 860.0
	var two := _two_rows(compact, touch, list)
	var row_h := row_height()
	var out: float = maxf(TWO_ROWS, 2.0 * row_h + ROW_GAP + 2.0 * PAD_Y) if two \
		else maxf(ONE_ROW, row_h + 2.0 * PAD_Y)
	if touch:
		for raw in list:
			if is_interactive(raw as Dictionary):
				return maxf(out, UiTokens.TAP_H)
	return out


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
	var cap_px: int = UiTypography.size(&"caption")
	var lab_px: int = UiTypography.size(&"label")
	_eyebrow = LeafText.label("SubEyebrow", cap_px, HORIZONTAL_ALIGNMENT_LEFT, true)
	_eyebrow.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	add_child(_eyebrow)
	for i in range(MAX_ROWS):
		var cat := LeafText.label("SubCat%d" % i, cap_px, HORIZONTAL_ALIGNMENT_LEFT, true)
		cat.add_theme_color_override("font_color", UiTheme.color(&"text"))
		add_child(cat)
		_cats.append(cat)
		var entity := LeafText.label("SubEntity%d" % i, lab_px, HORIZONTAL_ALIGNMENT_LEFT, true)
		entity.add_theme_color_override("font_color", UiTheme.color(&"gold"))
		add_child(entity)
		_entities.append(entity)
		var fact := LeafText.label("SubFact%d" % i, lab_px, HORIZONTAL_ALIGNMENT_LEFT, false)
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
	var cap_px: int = UiTypography.size(&"caption")
	var lab_px: int = UiTypography.size(&"label")
	var row_h := row_height()
	var compact: bool = vp.y < 620.0 or vp.x < 860.0
	var narrow: bool = vp.x < NARROW_W
	var two_rows: bool = _two_rows(compact, touch, list)
	var eyebrow_text := _eyebrow_text(rect, narrow, cap_px)
	var eyebrow_w: float = _bold.get_string_size(eyebrow_text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, cap_px).x
	var eyebrow_floor: float = EYEBROW_W_NARROW if eyebrow_text == "WATCH" else EYEBROW_W
	var eyebrow_span: float = maxf(eyebrow_floor, eyebrow_w + EYEBROW_PAD)
	var lane_x: float = rect.position.x + eyebrow_span
	var lane_end: float = rect.end.x - END_PAD
	var lane: Vector2 = Vector2(lane_x, lane_end)
	var first_baseline: float = 0.0
	for i in range(MAX_ROWS):
		if i >= list.size():
			_hide(i)
			continue
		var item: Dictionary = list[i]
		var row_rect: Rect2 = Rect2()
		if two_rows:
			var y: float = rect.position.y + PAD_Y + float(i) * (row_h + ROW_GAP)
			row_rect = Rect2(rect.position.x + EDGE_PAD, y,
				maxf(rect.size.x - 2.0 * EDGE_PAD, 0.0), row_h)
		else:
			row_rect = Rect2(rect.position.x + EDGE_PAD, rect.position.y,
				maxf(rect.size.x - 2.0 * EDGE_PAD, 0.0), rect.size.y)
		var center_y: float = row_rect.position.y + row_rect.size.y * 0.5
		var baseline: float = row_rect.position.y \
			+ ChromeRhythm.row_baseline(row_rect.size.y, _bold, lab_px)
		if i == 0:
			first_baseline = baseline
		var zone: Dictionary = _place_row(i, item, lane, baseline, center_y, row_rect,
			cap_px, lab_px, row_h)
		if not zone.is_empty():
			zones.append(zone)
	_eyebrow.text = eyebrow_text
	LeafText.place(_eyebrow, Vector2(rect.position.x + EYEBROW_X, first_baseline), cap_px,
		maxf(lane_x - (rect.position.x + EYEBROW_X) - 8.0, 0.0))
	EntityLabel.settle_flags(self, _flags_used)
	return zones


func _place_category(i: int, item: Dictionary, x: float, baseline: float,
		lane_w: float, cap_px: int) -> float:
	var cat_text: String = str(item.get("category", ""))
	var natural: float = _bold.get_string_size(cat_text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, cap_px).x
	var room: float = minf(natural, maxf(lane_w * CAT_SHARE, CAT_MIN))
	var cat_full: String = LeagueColumns.fit_name(cat_text, _bold, cap_px, room) + " ·"
	var cat_w: float = _bold.get_string_size(cat_full,
		HORIZONTAL_ALIGNMENT_LEFT, -1, cap_px).x
	_cats[i].text = cat_full
	_cats[i].visible = true
	LeafText.place(_cats[i], Vector2(x, baseline), cap_px, minf(cat_w + 2.0, lane_w))
	return x + cat_w + CAT_GAP


func _place_flag(i: int, kind: String, item: Dictionary, x: float,
		center_y: float, row_h: float) -> float:
	if kind != "club":
		return x
	var tex := EntityLabel.club_flag(str(item.get("club_id", "")))
	var icon := EntityLabel.icon_size(row_h)
	var flag_w: float = EntityLabel.flag_at(self, i,
		Vector2(x, center_y - icon.y * 0.5), icon.y, tex)
	if flag_w <= 0.0:
		return x
	_flags_used = maxi(_flags_used, i + 1)
	return x + flag_w + FLAG_GAP


func _fit_text(x: float, lane_end: float, item: Dictionary, lab_px: int) -> Dictionary:
	var remaining: float = maxf(lane_end - x, 0.0)
	var ent_name: String = str(item.get("name", ""))
	var fact_text: String = str(item.get("fact", ""))
	var dash_w: float = _med.get_string_size(DASH, HORIZONTAL_ALIGNMENT_LEFT, -1, lab_px).x
	var sep_w: float = SEP_GAP + dash_w
	var entity_s: String = ""
	var entity_w: float = 0.0
	var fact_s: String = ""
	var fact_x: float = x
	if ent_name != "" and remaining > 12.0:
		entity_s = ent_name
		entity_w = _bold.get_string_size(ent_name,
			HORIZONTAL_ALIGNMENT_LEFT, -1, lab_px).x
		var fact_natural: float = _med.get_string_size(fact_text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, lab_px).x
		var fits_both: bool = entity_w <= remaining
		if fact_text != "":
			fits_both = entity_w + sep_w + fact_natural <= remaining
		if not fits_both:
			var entity_room: float = remaining
			if fact_text != "":
				entity_room = minf(remaining, maxf(remaining * ENTITY_SHARE, ENTITY_FLOOR))
			entity_s = LeagueColumns.fit_name(ent_name, _bold, lab_px,
				minf(entity_w, entity_room))
			entity_w = _bold.get_string_size(entity_s,
				HORIZONTAL_ALIGNMENT_LEFT, -1, lab_px).x
		fact_x = x + entity_w + SEP_GAP
		var fact_room: float = remaining - entity_w - sep_w
		if fact_text != "":
			if fits_both:
				fact_s = DASH + fact_text
			elif fact_room > 2.0:
				fact_s = DASH + LeagueColumns.fit_name(fact_text, _med, lab_px, fact_room)
	elif fact_text != "" and remaining > 2.0:
		fact_s = LeagueColumns.fit_name(fact_text, _med, lab_px, remaining)
	return {"entity": entity_s, "entity_w": entity_w, "fact": fact_s, "fact_x": fact_x}


func _place_row(i: int, item: Dictionary, lane: Vector2, baseline: float,
		center_y: float, row_rect: Rect2, cap_px: int, lab_px: int,
		row_h: float) -> Dictionary:
	var lane_w: float = maxf(lane.y - lane.x, 0.0)
	var kind: String = str(item.get("kind", ""))
	var x: float = _place_category(i, item, lane.x, baseline, lane_w, cap_px)
	x = _place_flag(i, kind, item, x, center_y, row_h)
	var fit: Dictionary = _fit_text(x, lane.y, item, lab_px)
	var entity_s: String = str(fit["entity"])
	var entity_w: float = float(fit["entity_w"])
	var fact_s: String = str(fit["fact"])
	var fact_x: float = float(fit["fact_x"])
	var entity_on: bool = entity_s != ""
	var fact_on: bool = fact_s != ""
	_entities[i].text = entity_s
	_entities[i].visible = entity_on
	if entity_on:
		var token: StringName = &"gold" if is_interactive(item) else &"text"
		(_entities[i] as Label).add_theme_color_override("font_color",
			UiTheme.color(token))
		LeafText.place(_entities[i], Vector2(x, baseline), lab_px, entity_w + 2.0)
	_facts[i].text = fact_s
	_facts[i].visible = fact_on
	if fact_on:
		LeafText.place(_facts[i], Vector2(fact_x, baseline), lab_px,
			maxf(lane.y - fact_x, 0.0))
	if is_interactive(item) and entity_on:
		return {"kind": kind, "id": str(item.get("entity_id", "")),
			"club_id": str(item.get("club_id", "")), "rect": row_rect}
	return {}


func _hide(i: int) -> void:
	(_cats[i] as Label).visible = false
	(_entities[i] as Label).visible = false
	(_facts[i] as Label).visible = false
