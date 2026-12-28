class_name ColourPickerPanel
extends Control

var form: Control = null
var path := ""
var expanded := false
var hex_focused := false
var hex_text := ""
var hue := 0.0
var sat := 1.0
var val := 1.0
var current_hex := ColourPickerActions.DEFAULT_HEX
var layout: ColourPickerLayout = null
var _trigger: Panel = null
var _trigger_swatch: ColorRect = null
var _trigger_hex: Label = null
var _trigger_pick: Label = null
var _card: Panel = null
var _sv: TextureRect = null
var _sv_tex: ImageTexture = null
var _sv_marker: Panel = null
var _hue_tex: TextureRect = null
var _hue_marker: Panel = null
var _hue_tex_rect: Rect2 = Rect2()
var _swatch_nodes: Array = []
var _hex_panel: Panel = null
var _hex_label: Label = null
var _live: ColorRect = null
var _done: CompactDoorButton = null
var _cols := 8
var _rows := 2


func _init() -> void:
	name = "ColourPicker"
	layout = ColourPickerLayout.new(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()


func configure(form_in: Control, row: Dictionary) -> void:
	form = form_in
	path = str(row.get("path", ""))
	expanded = bool(row.get("expanded", false))
	hex_focused = bool(row.get("hex_focused", false))
	hex_text = str(row.get("hex_text", ""))
	current_hex = ColourPickerActions.normal_hex(str(row.get("value", "")))
	if current_hex == "":
		current_hex = ColourPickerActions.DEFAULT_HEX
	var parsed := Color.from_string(current_hex, Color(ColourPickerActions.DEFAULT_HEX))
	hue = parsed.h
	if expanded and (parsed.s < 0.001 or parsed.v < 0.001):
		hue = float(row.get("hue", parsed.h))
	sat = parsed.s
	val = parsed.v
	_build()


func _box(fill: Color, border: Color, radius: int = 8) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(1)
	box.set_corner_radius_all(radius)
	return box


func _label(parent: Node, node_name: String, px: int, tone: StringName,
		align: int = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var label := Label.new()
	label.name = node_name
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.horizontal_alignment = align
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", UiTheme.color(tone))
	parent.add_child(label)
	return label


func _chip(parent: Node, node_name: String, colour: String) -> ColorRect:
	var chip := ColorRect.new()
	chip.name = node_name
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.color = Color.from_string(colour, UiTheme.color(&"dim"))
	parent.add_child(chip)
	return chip


func _marker(parent: Node, node_name: String) -> Panel:
	var marker := Panel.new()
	marker.name = node_name
	marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := _box(Color(0, 0, 0, 0), UiTheme.color(&"text"), 6)
	box.set_border_width_all(2)
	marker.add_theme_stylebox_override("panel", box)
	parent.add_child(marker)
	return marker


func _build() -> void:
	_trigger = Panel.new()
	_trigger.name = "Trigger"
	_trigger.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_trigger.add_theme_stylebox_override("panel", _box(UiTheme.color(&"panel"),
		UiTheme.color(&"gold") if expanded else UiTheme.color(&"border")))
	add_child(_trigger)
	form.doors["colour:toggle:" + path] = _trigger
	_trigger_swatch = _chip(_trigger, "Swatch", current_hex)
	_trigger_hex = _label(_trigger, "Hex", 13, &"text")
	_trigger_hex.text = current_hex
	_trigger_pick = _label(_trigger, "Pick", 11, &"dim", HORIZONTAL_ALIGNMENT_RIGHT)
	_trigger_pick.text = "PICK ▴" if expanded else "PICK ▾"
	if not expanded:
		return
	_card = Panel.new()
	_card.name = "Picker"
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_theme_stylebox_override("panel", _box(UiTheme.color(&"panel_light"),
		UiTheme.color(&"border")))
	add_child(_card)
	_sv = TextureRect.new()
	_sv.name = "SV"
	_sv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sv.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_sv.stretch_mode = TextureRect.STRETCH_SCALE
	_card.add_child(_sv)
	_sv_tex = _sv_texture()
	_sv.texture = _sv_tex
	_sv_marker = _marker(_card, "SVMarker")
	_hue_tex = TextureRect.new()
	_hue_tex.name = "Hue"
	_hue_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hue_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_hue_tex.stretch_mode = TextureRect.STRETCH_SCALE
	_hue_tex.texture = _hue_texture()
	_card.add_child(_hue_tex)
	_hue_marker = _marker(_card, "HueMarker")
	_cols = ColourPickerLayout.cols(bool(form.call("narrow")))
	_rows = ColourPickerLayout.rows(_cols)
	for i in range(ColourPickerActions.SWATCHES.size()):
		var swatch := Panel.new()
		swatch.name = "Swatch%d" % i
		swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		swatch.add_theme_stylebox_override("panel", _box(Color.from_string(
			str(ColourPickerActions.SWATCHES[i]), UiTheme.color(&"dim")),
			UiTheme.color(&"border"), 6))
		_card.add_child(swatch)
		form.doors["colour:swatch:%s:%d" % [path, i]] = swatch
		_swatch_nodes.append(swatch)
	_hex_panel = Panel.new()
	_hex_panel.name = "HexField"
	_hex_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hex_panel.add_theme_stylebox_override("panel", _box(UiTheme.color(&"panel"),
		UiTheme.color(&"gold") if hex_focused else UiTheme.color(&"border")))
	_card.add_child(_hex_panel)
	form.doors["colour:hex:" + path] = _hex_panel
	_hex_label = _label(_hex_panel, "HexValue", 13, &"text", HORIZONTAL_ALIGNMENT_CENTER)
	_hex_label.text = (hex_text + "▏") if hex_focused else current_hex
	_hex_label.add_theme_font_override("font", UiTheme.bold())
	_live = _chip(_card, "LiveSwatch", current_hex)
	_done = CompactDoorButton.new()
	_done.name = "Done"
	_done.setup("DONE")
	_done.set_compact(true)
	_done.add_theme_font_size_override("font_size", 12)
	_card.add_child(_done)
	form.doors["colour:done:" + path] = _done


func _sv_texture() -> ImageTexture:
	var img := Image.create(ColourPickerLayout.SV_W, ColourPickerLayout.SV_TEX_H, false,
		Image.FORMAT_RGBA8)
	for x in range(ColourPickerLayout.SV_W):
		for y in range(ColourPickerLayout.SV_TEX_H):
			img.set_pixel(x, y, Color.from_hsv(hue,
				float(x) / float(maxi(ColourPickerLayout.SV_W - 1, 1)),
				1.0 - float(y) / float(maxi(ColourPickerLayout.SV_TEX_H - 1, 1)), 1.0))
	return ImageTexture.create_from_image(img)


func _hue_texture() -> ImageTexture:
	var img := Image.create(64, 1, false, Image.FORMAT_RGBA8)
	for x in range(64):
		img.set_pixel(x, 0, Color.from_hsv(float(x) / 63.0, 1.0, 1.0, 1.0))
	return ImageTexture.create_from_image(img)


func settle(wide: float) -> void:
	layout.settle(wide)


func pad_at(p: Vector2) -> Dictionary:
	if not expanded or _sv == null:
		return {}
	var sv := _sv.get_global_rect()
	if sv.has_point(p):
		return {"picker": self, "path": path, "pad": "sv", "rect": sv}
	var hue_rect := Rect2(_card.get_global_rect().position + _hue_tex_rect.position,
		_hue_tex_rect.size)
	if hue_rect.has_point(p):
		return {"picker": self, "path": path, "pad": "hue", "rect": hue_rect}
	return {}


func sample(pad: String, p: Vector2) -> String:
	if pad == "sv":
		var sv := _sv.get_global_rect()
		sat = clampf((p.x - sv.position.x) / maxf(sv.size.x, 1.0), 0.0, 1.0)
		val = clampf(1.0 - (p.y - sv.position.y) / maxf(sv.size.y, 1.0), 0.0, 1.0)
	else:
		var hue_rect := Rect2(_card.get_global_rect().position + _hue_tex_rect.position,
			_hue_tex_rect.size)
		var next_hue := clampf((p.x - hue_rect.position.x) / maxf(hue_rect.size.x, 1.0),
			0.0, 1.0)
		if absf(next_hue - hue) > 0.0001:
			hue = next_hue
			_sv_tex = _sv_texture()
			_sv.texture = _sv_tex
	var hex := Color.from_hsv(hue, sat, val, 1.0).to_html(false)
	layout.sync_markers()
	return "#" + hex


func preview_hex(hex: String) -> void:
	current_hex = hex
	_trigger_swatch.color = Color.from_string(hex, UiTheme.color(&"dim"))
	_trigger_hex.text = hex
	_live.color = Color.from_string(hex, UiTheme.color(&"dim"))
	if not hex_focused:
		_hex_label.text = hex
	layout.sync_markers()
