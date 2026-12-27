class_name ColourPickerPanel
extends Control

const ROW_H := 44.0
const GAP := 8.0
const PAD := 8.0
const SV_H := 120.0
const HUE_H := 44.0
const SWATCH_H := 44.0
const SW_GAP := 4.0
const VAL_H := 44.0
const SV_W := 32
const SV_TEX_H := 32
const SWATCHES := ["#c8102e", "#e03a3e", "#f47a20", "#fdb913", "#f2d24b", "#00a650",
	"#1f7a4c", "#6cabdd", "#1d428a", "#003399", "#5a2d82", "#7a263a", "#ffffff",
	"#d9d9d6", "#141a1f", "#8b4513"]

var form: Control = null
var path := ""
var expanded := false
var hex_focused := false
var hex_text := ""
var hue := 0.0
var sat := 1.0
var val := 1.0
var current_hex := "#c8102e"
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
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()


static func panel_height(narrow_form: bool) -> float:
	var rows := 4 if narrow_form else 2
	var grid := float(rows) * SWATCH_H + SW_GAP * float(rows - 1)
	return PAD + SV_H + 6.0 + HUE_H + 6.0 + grid + 6.0 + VAL_H + PAD


static func row_height(row: Dictionary, narrow_form: bool) -> float:
	if not bool(row.get("expanded", false)):
		return ROW_H
	return ROW_H + GAP + panel_height(narrow_form)


static func normal_hex(text: String) -> String:
	var raw := text.strip_edges().to_lower()
	if raw.begins_with("#"):
		raw = raw.substr(1)
	if raw.length() != 6:
		return ""
	for ch in raw:
		if not "0123456789abcdef".contains(ch):
			return ""
	return "#" + raw


static func value_hex(draft: CustomClubDraft, target: String) -> String:
	var value := normal_hex(draft.text_of(target))
	return value if value != "" else "#c8102e"


static func action(draft: CustomClubDraft, arg: String) -> bool:
	var parts := arg.split(":")
	if parts.is_empty():
		return false
	var verb := str(parts[0])
	if verb == "toggle" and parts.size() >= 2:
		var target := ":".join(parts.slice(1))
		if draft.colour_open == target:
			close(draft)
		else:
			draft.colour_open = target
			draft.colour_hex_path = ""
			draft.colour_hex_text = ""
			draft.colour_hex_fresh = false
			draft.colour_hue = Color.from_string(value_hex(draft, target),
				Color("#c8102e")).h
			draft.focus = ""
		return true
	if verb == "done" and parts.size() >= 2:
		close(draft)
		return true
	if verb == "swatch" and parts.size() >= 3:
		var target := ":".join(parts.slice(1, parts.size() - 1))
		var index := str(parts[parts.size() - 1])
		if not index.is_valid_int() or int(index) < 0 or int(index) >= SWATCHES.size():
			return false
		var chip := str(SWATCHES[int(index)])
		draft.write(target, chip)
		draft.colour_hue = Color.from_string(chip, Color("#c8102e")).h
		draft.colour_hex_path = ""
		draft.colour_hex_text = ""
		return true
	if verb == "hex" and parts.size() >= 2:
		var target := ":".join(parts.slice(1))
		if draft.colour_hex_path == target:
			draft.colour_hex_path = ""
			draft.colour_hex_text = ""
		else:
			draft.colour_hex_path = target
			draft.colour_hex_text = value_hex(draft, target)
			draft.colour_hex_fresh = true
			draft.focus = ""
		return true
	return false


static func close(draft: CustomClubDraft) -> void:
	draft.colour_open = ""
	draft.colour_hex_path = ""
	draft.colour_hex_text = ""
	draft.colour_hex_fresh = false


static func apply_hex(draft: CustomClubDraft, text: String) -> bool:
	var target := draft.colour_hex_path
	if target == "":
		return false
	var chip := normal_hex(text)
	if chip == "":
		return false
	draft.write(target, chip)
	var parsed := Color.from_string(chip, Color("#c8102e"))
	if parsed.s > 0.0 and parsed.v > 0.0:
		draft.colour_hue = parsed.h
	return true


func configure(form_in: Control, row: Dictionary) -> void:
	form = form_in
	path = str(row.get("path", ""))
	expanded = bool(row.get("expanded", false))
	hex_focused = bool(row.get("hex_focused", false))
	hex_text = str(row.get("hex_text", ""))
	current_hex = normal_hex(str(row.get("value", "")))
	if current_hex == "":
		current_hex = "#c8102e"
	var parsed := Color.from_string(current_hex, Color("#c8102e"))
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
	_cols = 4 if bool(form.call("narrow")) else 8
	_rows = 4 if _cols == 4 else 2
	for i in range(SWATCHES.size()):
		var swatch := Panel.new()
		swatch.name = "Swatch%d" % i
		swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		swatch.add_theme_stylebox_override("panel", _box(Color.from_string(
			str(SWATCHES[i]), UiTheme.color(&"dim")), UiTheme.color(&"border"), 6))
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
	var img := Image.create(SV_W, SV_TEX_H, false, Image.FORMAT_RGBA8)
	for x in range(SV_W):
		for y in range(SV_TEX_H):
			img.set_pixel(x, y, Color.from_hsv(hue, float(x) / float(maxi(SV_W - 1, 1)),
				1.0 - float(y) / float(maxi(SV_TEX_H - 1, 1)), 1.0))
	return ImageTexture.create_from_image(img)


func _hue_texture() -> ImageTexture:
	var img := Image.create(64, 1, false, Image.FORMAT_RGBA8)
	for x in range(64):
		img.set_pixel(x, 0, Color.from_hsv(float(x) / 63.0, 1.0, 1.0, 1.0))
	return ImageTexture.create_from_image(img)


func settle(wide: float) -> void:
	if _trigger == null:
		return
	_trigger.position = Vector2.ZERO
	_trigger.size = Vector2(wide, ROW_H)
	_trigger_swatch.position = Vector2(10.0, 8.0)
	_trigger_swatch.size = Vector2(28.0, 28.0)
	_trigger_hex.position = Vector2(46.0, 0.0)
	_trigger_hex.size = Vector2(maxf(wide - 118.0, 1.0), ROW_H)
	_trigger_pick.position = Vector2(maxf(wide - 70.0, 0.0), 0.0)
	_trigger_pick.size = Vector2(62.0, ROW_H)
	if _card == null:
		return
	var card_y := ROW_H + GAP
	var narrow_form := bool(form.call("narrow"))
	_cols = 4 if narrow_form else 8
	_rows = 4 if _cols == 4 else 2
	var inner_x := PAD
	var inner_w := maxf(wide - 2.0 * PAD, 1.0)
	var y := PAD
	_card.position = Vector2(0.0, card_y)
	_card.size = Vector2(wide, panel_height(narrow_form))
	_put(_sv, Vector2(inner_x, y), Vector2(inner_w, SV_H))
	y += SV_H + 6.0
	_hue_tex_rect = Rect2(inner_x, y, inner_w, HUE_H)
	_put(_hue_tex, Vector2(inner_x, y + 14.0), Vector2(inner_w, 16.0))
	y += HUE_H + 6.0
	var swatch_w := maxf((inner_w - SW_GAP * float(_cols - 1)) / float(_cols), 1.0)
	for i in range(_swatch_nodes.size()):
		_put(_swatch_nodes[i] as Control, Vector2(inner_x + float(i % _cols)
			* (swatch_w + SW_GAP), y + float(int(i / _cols)) * (SWATCH_H + SW_GAP)),
			Vector2(swatch_w, SWATCH_H))
	y += float(_rows) * SWATCH_H + float(_rows - 1) * SW_GAP + 6.0
	var done_w := 96.0
	_put(_done, Vector2(inner_x + inner_w - done_w, y), Vector2(done_w, VAL_H))
	_put(_live, Vector2(inner_x, y + 6.0), Vector2(32.0, 32.0))
	_put(_hex_panel, Vector2(inner_x + 40.0, y), Vector2(maxf(inner_w - 144.0, 1.0),
		VAL_H))
	_put(_hex_label, Vector2.ZERO, Vector2(_hex_panel.size.x, VAL_H))
	_sync_markers()


func _put(node: Control, at: Vector2, extent: Vector2) -> void:
	if node == null:
		return
	node.position = at
	node.size = extent


func _sync_markers() -> void:
	if _sv == null:
		return
	if _sv.size.x > 0.0 and _sv.size.y > 0.0:
		_sv_marker.position = _sv.position + Vector2(sat * _sv.size.x - 6.0,
			(1.0 - val) * _sv.size.y - 6.0)
		_sv_marker.size = Vector2(12.0, 12.0)
	_hue_marker.position = Vector2(_hue_tex_rect.position.x + hue
		* maxf(_hue_tex_rect.size.x - 8.0, 0.0), _hue_tex_rect.position.y + 10.0)
	_hue_marker.size = Vector2(8.0, 24.0)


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
	_sync_markers()
	return "#" + hex


func preview_hex(hex: String) -> void:
	current_hex = hex
	_trigger_swatch.color = Color.from_string(hex, UiTheme.color(&"dim"))
	_trigger_hex.text = hex
	_live.color = Color.from_string(hex, UiTheme.color(&"dim"))
	if not hex_focused:
		_hex_label.text = hex
	_sync_markers()
