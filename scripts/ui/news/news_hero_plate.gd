class_name NewsHeroPlate
extends Control


var size_bucket := "thumb"
var kind := "editorial"
var _article: Dictionary = {}
var _facts: Dictionary = {}
var _copy: Dictionary = {}
var _texts: Dictionary = {}
var _pal: Dictionary = {}
var _currency := ""
var _unread := false
var _built := false

var _frame: Panel = null
var _backdrop: TextureRect = null
var _wash: ColorRect = null
var _scrim: TextureRect = null
var _art: TextureRect = null
var _rule: ColorRect = null
var _cat_bg: Panel = null
var _category: Label = null
var _new_bg: Panel = null
var _new_label: Label = null
var _date: Label = null
var _left: Label = null
var _right: Label = null
var _center: Label = null
var _info: Label = null
var _stats: Label = null
var _status_bg: Panel = null
var _status: Label = null
var _crest: VectorLogo = null


func _init() -> void:
	_build()


func _ready() -> void:
	_layout()


func layout_now() -> void:
	_layout()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _built:
		_layout()


func _build() -> void:
	theme = UiTheme.theme()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	_frame = Panel.new()
	_frame.name = "Frame"
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.add_theme_stylebox_override("panel",
		BoardPool.plate(UiTheme.color(&"panel"), 10, UiTheme.color(&"border"), 1))
	add_child(_frame)
	_backdrop = _make_rect("Backdrop", TextureRect.STRETCH_KEEP_ASPECT_COVERED)
	_wash = ColorRect.new()
	_wash.name = "Wash"
	_wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wash.color = UiTheme.color(&"bg")
	add_child(_wash)
	_scrim = _make_rect("Scrim", TextureRect.STRETCH_SCALE)
	_art = _make_rect("Art", TextureRect.STRETCH_KEEP_ASPECT_COVERED)
	_rule = ColorRect.new()
	_rule.name = "BottomRule"
	_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rule)
	_cat_bg = _make_pill("CategoryPill")
	_new_bg = _make_pill("NewPill")
	_status_bg = _make_pill("StatusPill")
	_category = WikiText.label(self, "CategoryLabel", &"label", true, UiTheme.color(&"bg"))
	_new_label = WikiText.label(self, "NewLabel", &"label", true, UiTheme.color(&"bg"))
	_status = WikiText.label(self, "StatusLabel", &"label", true, UiTheme.color(&"bg"))
	_date = WikiText.label(self, "DateLabel", &"caption", false, UiTheme.color(&"soft"))
	_left = WikiText.label(self, "LeftLabel", &"lead", true, UiTheme.color(&"text"))
	_right = WikiText.label(self, "RightLabel", &"lead", true, UiTheme.color(&"text"))
	_center = WikiText.label(self, "CenterLabel", &"subhead", true, UiTheme.color(&"text"))
	_info = WikiText.label(self, "InfoLabel", &"meta", false, UiTheme.color(&"soft"))
	_stats = WikiText.label(self, "StatsLabel", &"caption", false, UiTheme.color(&"soft"))
	_crest = VectorLogo.new()
	_crest.name = "Crest"
	_crest.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crest.visible = false
	add_child(_crest)
	for label in [_category, _new_label, _status, _date, _left, _right, _center, _info, _stats]:
		(label as Label).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		(label as Label).autowrap_mode = TextServer.AUTOWRAP_OFF
		(label as Label).visible = false
	_built = true
	_build_scrim()


func _make_rect(node_name: String, stretch: TextureRect.StretchMode) -> TextureRect:
	var out := TextureRect.new()
	out.name = node_name
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	out.stretch_mode = stretch
	out.clip_contents = true
	add_child(out)
	return out


func _build_scrim() -> void:
	var bg := UiTheme.color(&"bg")
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	grad.colors = PackedColorArray([Color(bg.r, bg.g, bg.b, 0.18),
		Color(bg.r, bg.g, bg.b, 0.48), Color(bg.r, bg.g, bg.b, 0.90)])
	var grad_tex := GradientTexture2D.new()
	grad_tex.gradient = grad
	grad_tex.width = 4
	grad_tex.height = 64
	grad_tex.fill_from = Vector2(0.0, 0.0)
	grad_tex.fill_to = Vector2(0.0, 1.0)
	_scrim.texture = grad_tex


func _make_pill(node_name: String) -> Panel:
	var out := Panel.new()
	out.name = node_name
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.visible = false
	out.add_theme_stylebox_override("panel",
		BoardPool.plate(UiTheme.color(&"gold"), 4, UiTheme.color(&"gold"), 1))
	add_child(out)
	return out


func _layout() -> void:
	if not _built or size.x <= 0.0 or size.y <= 0.0 or _texts.is_empty():
		return
	var w := size.x
	var h := size.y
	_frame.position = Vector2.ZERO
	_frame.size = size
	for node in [_backdrop, _wash, _scrim, _art]:
		(node as Control).position = Vector2.ZERO
		(node as Control).size = size
	var pal: Dictionary = _pal["pal"]
	_rule.color = (pal["active"] as Color) if str(_pal["prefix"]) != "" else UiTheme.color(&"gold")
	_rule.position = Vector2(10.0, h - 2.0)
	_rule.size = Vector2(maxf(w - 20.0, 1.0), 2.0)
	_clear_flags()
	for node in [_cat_bg, _new_bg, _status_bg, _category, _new_label, _status, _date, _left,
			_right, _center, _info, _stats, _crest]:
		(node as CanvasItem).visible = false
	var pad_x := clampf(w * 0.028, 8.0, 18.0)
	var pad_y := clampf(h * 0.055, 6.0, 12.0)
	var pill_h := ChromeRhythm.box_h(UiTypography.font(&"label"), &"label") + 6.0
	var body_top := _layout_top(w, pad_x, pad_y, pill_h)
	_layout_body(w, h, pad_x, pad_y, pill_h, body_top, h - 6.0, w - pad_x * 2.0)


func _layout_body(_w: float, _h: float, _pad_x: float, _pad_y: float, _pill_h: float,
		_body_top: float, _body_bottom: float, _inner_w: float) -> void:
	pass


func _layout_top(w: float, pad_x: float, pad_y: float, pill_h: float) -> float:
	var label_font := UiTypography.font(&"label")
	var inner_w := w - pad_x * 2.0
	var cat_text := str(_texts.get("category", "NEWS"))
	var cat_w := minf(ChromeRhythm.width(label_font, cat_text, &"label") + 14.0,
		maxf(inner_w * 0.55, 1.0))
	cat_text = ChromeRhythm.fit(cat_text, label_font, &"label", maxf(cat_w - 14.0, 1.0))
	_place_pill(_cat_bg, _category, cat_text, pad_x, pad_y, cat_w)
	var new_w := 0.0
	if _unread:
		new_w = ChromeRhythm.width(label_font, "NEW", &"label") + 14.0
		_place_pill(_new_bg, _new_label, "NEW", w - pad_x - new_w, pad_y, new_w)
	var date_text := str(_texts.get("date", ""))
	var date_x := pad_x + cat_w + 8.0
	var date_room: float = w - pad_x - date_x - (new_w + 8.0 if _unread else 0.0)
	if date_text != "" and date_room > 12.0:
		var cap_font := UiTypography.font(&"caption")
		UiTypography.apply(_date, &"caption")
		var shown := ChromeRhythm.fit(date_text, cap_font, &"caption", date_room)
		var cap_h := ChromeRhythm.box_h(cap_font, &"caption")
		var y_date := pad_y + maxf((pill_h - cap_h) * 0.5, 0.0)
		_place(_date, Rect2(date_x, y_date, date_room, cap_h), shown, HORIZONTAL_ALIGNMENT_LEFT)
	return pad_y + pill_h + 8.0


func _place_group(label: Label, rect: Rect2, flag_index: int, flag_tex: Texture2D,
		text: String, font: Font, role: StringName, align: HorizontalAlignment,
		flag_h: float) -> void:
	var flag_box := EntityLabel.flag_box(clampf(flag_h, 8.0, 20.0))
	var room := rect.size.x
	var lx := rect.position.x
	if flag_tex != null and room >= flag_box.x + 14.0:
		var fy := rect.position.y + (rect.size.y - flag_box.y) * 0.5
		if align == HORIZONTAL_ALIGNMENT_RIGHT:
			_place_flag(flag_index, Vector2(rect.position.x + rect.size.x - flag_box.x, fy),
				flag_h, flag_tex)
		else:
			_place_flag(flag_index, Vector2(rect.position.x, fy), flag_h, flag_tex)
			lx += flag_box.x + 4.0
		room -= flag_box.x + 4.0
	var shown := ChromeRhythm.fit(text, font, role, maxf(room, 1.0))
	_place(label, Rect2(lx, rect.position.y, maxf(room, 1.0), rect.size.y), shown, align)


func _place(label: Label, rect: Rect2, text: String,
		align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> void:
	label.text = text
	label.position = rect.position
	label.size = rect.size
	label.horizontal_alignment = align
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.visible = text != ""


func _place_pill(bg: Panel, label: Label, text: String, x: float, y: float,
		width: float) -> void:
	var font := UiTypography.font(&"label")
	var pill_h := ChromeRhythm.box_h(font, &"label") + 6.0
	UiTypography.apply(label, &"label")
	bg.visible = text != ""
	bg.position = Vector2(x, y)
	bg.size = Vector2(width, pill_h)
	_place(label, Rect2(x + 6.0, y + 3.0, maxf(width - 12.0, 1.0), pill_h - 6.0), text,
		HORIZONTAL_ALIGNMENT_CENTER)


func _place_flag(index: int, at: Vector2, height: float, tex: Texture2D) -> void:
	EntityLabel.flag_at(self, index, at, height, tex)


func _clear_flags() -> void:
	for child in get_children():
		if child.has_meta(&"entity_flag"):
			(child as Control).visible = false
