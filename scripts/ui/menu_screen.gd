class_name MenuScreen
extends Control

const STILL_PATHS := [
	"res://assets/menu/stadium.jpg",
	"res://assets/menu/duel.jpg",
	"res://assets/menu/keeper.jpg",
	"res://assets/menu/trophy.jpg",
	"res://assets/menu/celebrate.jpg",
]

const STILL_COUNT := 5

const SLOT := 11.0
const FADE := 1.8

const FOOT := UiChrome.C_SOFT

const TITLE_AIR := 9.0
const TITLE_GAP := 8.0

const DOOR_MIN := 44.0
const DOOR_MAX := 56.0
const DOOR_GAP_MAX := 12.0

const TAGLINE_DROP := 25.0
const TAGLINE_SIZE := 13
const RULE_DROP := 36.0
const RULE_W := 88.0
const TAGLINE := "PREMIER LEAGUE MATCH SIMULATOR"

const TAGLINE_FOOT := RULE_DROP + 3.0

const SIZES := [96, 72, 64, 56, 48, 40, 32]

var has_match := false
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


static func fade_alpha(t: float) -> float:
	var local: float = fmod(t, SLOT)
	var start: float = SLOT - FADE
	if local <= start:
		return 0.0
	var u: float = clampf((local - start) / FADE, 0.0, 1.0)
	return u * u * (3.0 - 2.0 * u)

static func current_still(t: float) -> int:
	return posmod(int(floor(t / SLOT)), STILL_COUNT)

static func next_still(t: float) -> int:
	return posmod(current_still(t) + 1, STILL_COUNT)


static func ken_rect(vp: Vector2, index: int, t: float) -> Rect2:
	var u: float = clampf(fmod(t, SLOT) / SLOT, 0.0, 1.0)
	var zoom: float = lerpf(1.06, 1.16, u)
	var dir: float = 1.0 if index % 2 == 0 else -1.0
	var drift := Vector2(dir * lerpf(-0.02, 0.02, u) * vp.x, lerpf(0.015, -0.015, u) * vp.y)
	var size: Vector2 = vp * zoom
	return Rect2(vp * 0.5 + drift - size * 0.5, size)


static func door_ids(has_match_now: bool) -> Array:
	var ids: Array = []
	if has_match_now:
		ids.append("resume")
	ids.append("start")
	ids.append("new_league")
	ids.append("load_league")
	ids.append("settings")
	ids.append("quit")
	return ids


static func primary_id(has_match_now: bool) -> String:
	if has_match_now:
		return "resume"
	return "start"


static func door_hints(has_match_now: bool) -> Dictionary:
	if has_match_now:
		return {"resume": "ENTER", "start": "T", "new_league": "N", "load_league": "L", "settings": "S", "quit": "ESC"}
	return {"start": "ENTER", "resume": "", "new_league": "N", "load_league": "L", "settings": "S", "quit": "ESC"}


static func footer_hint(has_match_now: bool, touch_now: bool) -> String:
	if touch_now:
		return "TAP A DOOR TO BEGIN"
	return "ENTER  %s     ESC  QUIT" % door_label(primary_id(has_match_now))


static func layout(vp: Vector2, has_match_now: bool, font: Font = null) -> Dictionary:
	var compact: bool = vp.y < 620.0
	var mx: float = clampf(vp.x * 0.07, 24.0, 96.0)
	var ids := door_ids(has_match_now)
	var n: float = float(ids.size())
	var w: float = minf(340.0, vp.x - 2.0 * mx)
	var bottom_pad: float = 18.0 if compact else 60.0


	var top: float = clampf(minf(vp.y * (0.40 if compact else 0.50),
		vp.y - bottom_pad - DOOR_MIN * n), 8.0, vp.y)
	var avail: float = maxf(vp.y - top - bottom_pad, 0.0)


	var gap: float = clampf((avail - DOOR_MIN * n) / maxf(n - 1.0, 1.0), 0.0, DOOR_GAP_MAX)
	var h: float = clampf((avail - gap * (n - 1.0)) / n, DOOR_MIN, DOOR_MAX)
	var doors: Array = []
	for i in range(ids.size()):
		doors.append({"id": ids[i], "rect": Rect2(mx, top + float(i) * (h + gap), w, h)})
	return {"doors": doors, "title": title_pose(vp, top, compact, font)}


static func title_pose(vp: Vector2, doors_top: float, compact: bool,
		font: Font = null) -> Dictionary:
	var short: bool = vp.y < 400.0
	var natural_y: float = vp.y * (0.22 if short else (0.28 if compact else 0.335))
	var ideal: int = 48 if short else (64 if compact else 96)


	var bold: Font = font if font != null else UiChrome.fonts()["bold"]
	var room: float = vp.x - 2.0 * clampf(vp.x * 0.07, 24.0, 96.0)
	for candidate in SIZES:
		var size := int(candidate)
		if size > ideal or UiChrome.wordmark_width(size, bold) > room:
			continue
		var wants: Array = [false] if short else [true, false]
		for tagline in wants:
			var foot: float = TAGLINE_FOOT if bool(tagline) else 0.0
			var y: float = minf(natural_y, doors_top - TITLE_GAP - foot)
			if y - float(size) >= TITLE_AIR:
				return {"size": size, "y": y, "tagline": bool(tagline)}
	return {"size": 0, "y": natural_y, "tagline": false}

static func door_rects(vp: Vector2, has_match_now: bool) -> Array:
	return layout(vp, has_match_now)["doors"]


static func door_label(id: String) -> String:
	if id == "resume":
		return "RESUME MATCH"
	if id == "new_league":
		return "NEW LEAGUE"
	if id == "load_league":
		return "LOAD LEAGUE"
	if id == "settings":
		return "SETTINGS"
	if id == "quit":
		return "QUIT"
	return "START SIM"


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

	_tagline = _label("Tagline", &"Body", TAGLINE_SIZE, TAGLINE, HORIZONTAL_ALIGNMENT_LEFT)
	_tagline.add_theme_color_override("font_color", UiTheme.color(&"soft"))
	add_child(_tagline)

	_rule = ColorRect.new()
	_rule.name = "Rule"
	_rule.color = UiTheme.color(&"gold")
	_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rule)

	for id in door_ids(true):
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


func show_menu(has_match_now: bool, volume_now: float, touch_now: bool, viewport: Vector2) -> void:
	has_match = has_match_now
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
	var sheet := layout(vp, has_match, UiTheme.bold())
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
		var tag_ascent: float = med.get_ascent(TAGLINE_SIZE)
		_tagline.position = Vector2(mx + 2.0, ty + TAGLINE_DROP - tag_ascent)
		_tagline.size = Vector2(maxf(vp.x - 2.0 * mx, 1.0), float(TAGLINE_SIZE) * 1.5)
		_rule.position = Vector2(mx + 2.0, ty + RULE_DROP)
		_rule.size = Vector2(RULE_W, 3.0)


func _lay_doors(doors: Array) -> void:
	var want := primary_id(has_match)
	var hints := {} if touch else door_hints(has_match)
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
		door.setup(door_label(id), str(hints.get(id, "")), id == want)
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
	var top: float = vp.y - 40.0 - med.get_ascent(12)
	var wide: float = maxf(vp.x - 2.0 * mx, 1.0)
	_foot_rule.position = Vector2(mx, vp.y - 62.0)
	_foot_rule.size = Vector2(wide, 1.0)
	_foot_hint.position = Vector2(mx, top)
	_foot_hint.size = Vector2(wide, 20.0)
	_foot_hint.text = footer_hint(has_match, touch)
	_foot_hint.add_theme_color_override("font_color", FOOT)
	_foot_music.position = Vector2(mx, vp.y - 40.0 - bold.get_ascent(12))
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
