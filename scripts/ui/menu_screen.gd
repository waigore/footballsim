class_name MenuScreen
extends Control

var has_match := false
var has_season := false
var volume := 0.7
var touch := false

var _brand: Label = null
var _brand_tail: Label = null
var _tagline: Label = null
var _rule: ColorRect = null
var _by_id: Dictionary = {}
var _foot_rule: ColorRect = null
var _foot_hint: Label = null
var _foot_music: Label = null
var _settled := Vector2.ZERO


func _init() -> void:
	name = "Menu"
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	_build()
	visible = false


func _build() -> void:
	_brand = _label("Brand", &"Band", 96, UiChrome.PRODUCT, HORIZONTAL_ALIGNMENT_LEFT)
	_brand.add_theme_color_override("font_color", UiTheme.color(&"text"))
	add_child(_brand)

	_brand_tail = _label("BrandTail", &"Band", 96, UiChrome.PRODUCT_TAIL, HORIZONTAL_ALIGNMENT_LEFT)
	_brand_tail.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	add_child(_brand_tail)

	_tagline = _label("Tagline", &"Body", MenuLayout.TAGLINE_SIZE, MenuLayout.TAGLINE,
		HORIZONTAL_ALIGNMENT_LEFT)
	_tagline.add_theme_color_override("font_color", UiTheme.color(&"soft"))
	add_child(_tagline)

	_rule = ColorRect.new()
	_rule.name = "Rule"
	_rule.color = UiTheme.color(&"gold")
	_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rule)

	for id in MenuLayout.door_ids(true, true):
		var door := MenuDoor.new()
		door.name = "Door_" + str(id)
		add_child(door)
		_by_id[str(id)] = door

	_foot_rule = ColorRect.new()
	_foot_rule.name = "FootRule"
	_foot_rule.color = Color(1.0, 1.0, 1.0, 0.07)
	_foot_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_foot_rule)

	_foot_hint = _label("FootHint", &"Body", 12, "", HORIZONTAL_ALIGNMENT_LEFT)
	add_child(_foot_hint)

	_foot_music = _label("FootMusic", &"Band", 12, "", HORIZONTAL_ALIGNMENT_RIGHT)
	add_child(_foot_music)


func show_menu(has_match_now: bool, volume_now: float, touch_now: bool, viewport: Vector2,
		season_now: bool = false) -> void:
	has_match = has_match_now
	has_season = season_now
	volume = volume_now
	touch = touch_now
	visible = true
	_settled = Vector2.ZERO
	settle(viewport)


func hide_menu() -> void:
	visible = false
	for id in _by_id:
		(_by_id[id] as MenuDoor).set_hover(false)


func settle(viewport: Vector2 = Vector2.ZERO) -> void:
	var vp := viewport
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = get_viewport_rect().size
	size = vp
	position = Vector2.ZERO
	_settled = vp
	var compact := vp.y < 620.0
	var mx := clampf(vp.x * 0.07, 24.0, 96.0)
	var sheet := MenuLayout.layout(vp, has_match, has_season, UiTheme.bold())
	_lay_title(vp, mx, sheet["title"])
	_lay_doors(sheet["doors"])
	_lay_foot(vp, mx, compact)


func button_at(p: Vector2, vp: Vector2) -> String:
	if not visible:
		return ""
	if vp != _settled:
		settle(vp)
	for id in _by_id:
		var door: MenuDoor = _by_id[id]
		if door.visible and Rect2(door.position, door.size).has_point(p):
			return str(id)
	return ""


func rect_for(id: String) -> Rect2:
	var door: MenuDoor = _by_id.get(id, null)
	if door == null or not door.visible:
		return Rect2()
	return Rect2(door.position, door.size)


func set_mouse(p: Vector2) -> void:
	for id in _by_id:
		var door: MenuDoor = _by_id[id]
		door.set_hover(door.visible and Rect2(door.position, door.size).has_point(p))


func _lay_title(vp: Vector2, mx: float, title: Dictionary) -> void:
	var px := int(title.get("size", 0))
	var show := px > 0
	_brand.visible = show
	_brand_tail.visible = show
	_tagline.visible = show and bool(title.get("tagline", false))
	_rule.visible = _tagline.visible
	if not show:
		return
	var bold := UiTheme.bold()
	var ty := float(title["y"])
	var ascent: float = bold.get_ascent(px)
	var top := ty - ascent
	var height := float(px) * 1.28
	_brand.add_theme_font_size_override("font_size", px)
	_brand_tail.add_theme_font_size_override("font_size", px)
	var head_w: float = bold.get_string_size(UiChrome.PRODUCT, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var tail_w: float = bold.get_string_size(
		UiChrome.PRODUCT_TAIL, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var gap: float = float(px) * 0.22
	_brand.position = Vector2(mx, top)
	_brand.size = Vector2(head_w + 8.0, height)
	_brand_tail.position = Vector2(mx + head_w + gap, top)
	_brand_tail.size = Vector2(tail_w + 8.0, height)
	if _tagline.visible:
		var med := UiTheme.medium()
		var tag_ascent: float = med.get_ascent(MenuLayout.TAGLINE_SIZE)
		_tagline.position = Vector2(mx + 2.0, ty + float(title["drop"]) - tag_ascent)
		_tagline.size = Vector2(maxf(vp.x - 2.0 * mx, 1.0), float(MenuLayout.TAGLINE_SIZE) * 1.5)
		_rule.position = Vector2(mx + 2.0, ty + float(title["rule"]))
		_rule.size = Vector2(MenuLayout.RULE_W, 3.0)


func _lay_doors(doors: Array) -> void:
	var want := MenuLayout.primary_id(has_match, has_season)
	var hints := {} if touch else MenuLayout.door_hints(has_match, has_season)
	var seen := {}
	for b in doors:
		var id := str(b["id"])
		seen[id] = true
		var door: MenuDoor = _by_id.get(id, null)
		if door == null:
			continue
		var r: Rect2 = b["rect"]
		door.position = r.position
		door.size = r.size
		door.visible = true
		door.setup(MenuLayout.door_label(id), str(hints.get(id, "")), id == want)
		door.settle()
	for id in _by_id:
		if not seen.has(id):
			(_by_id[id] as MenuDoor).visible = false


func _lay_foot(vp: Vector2, mx: float, compact: bool) -> void:
	var show := not compact
	_foot_rule.visible = show
	_foot_hint.visible = show
	_foot_music.visible = show
	if not show:
		return
	var med := UiTheme.medium()
	var bold := UiTheme.bold()
	var floor_y: float = ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp))
	var top: float = floor_y - 40.0 - med.get_ascent(12)
	var wide: float = maxf(vp.x - 2.0 * mx, 1.0)
	_foot_rule.position = Vector2(mx, floor_y - 62.0)
	_foot_rule.size = Vector2(wide, 1.0)
	_foot_hint.position = Vector2(mx, top)
	_foot_hint.size = Vector2(wide, 20.0)
	_foot_hint.text = MenuLayout.footer_hint(has_match, touch, has_season)
	_foot_hint.add_theme_color_override("font_color", MenuLayout.FOOT)
	_foot_music.position = Vector2(mx, floor_y - 40.0 - bold.get_ascent(12))
	_foot_music.size = Vector2(wide, 20.0)
	_foot_music.text = "MENU MUSIC  %d%%" % int(round(volume * 100.0))


func _label(node_name: String, role: StringName, px: int, text: String, align: int) -> Label:
	var label := Label.new()
	label.name = node_name
	label.theme_type_variation = role
	label.text = text
	label.horizontal_alignment = align
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", px)
	return label

