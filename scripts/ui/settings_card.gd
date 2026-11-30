class_name SettingsCard
extends Panel

const HUD_ROW_HINT := "ON SHOWS THE BARS · SCORE AND MATCH CARDS STAY"
const MUSIC_HINT := "PLAYS ON THE MENU AND SETTINGS ONLY"
const AUDIO_HINT := "0% MUTES THE MENU MUSIC  ·  CROWD IS UNAFFECTED"
const AUDIO_HINT_TOUCH := "DRAG THE BAR  ·  CROWD IS UNAFFECTED"
const EDGE := 24.0
const ROW_H := 44.0
const COMPACT_H := 620.0

var music_title: Label = null
var music_caption: Label = null
var music_value: Label = null
var minus: DoorButton = null
var plus: DoorButton = null
var slider: VolumeSlider = null
var scale_low: Label = null
var scale_high: Label = null
var audio_hint: Label = null
var hud_title: Label = null
var hud_hint: Label = null
var switch: SwitchButton = null
var mode_title: Label = null
var segments: Array = []

var _music_head_row: Control = null
var _music_row: Control = null
var _ascale_row: Control = null
var _top_divider: ColorRect = null
var _mid_divider: ColorRect = null
var _hud_row: Control = null
var _mode_row: Control = null


func _init() -> void:
	name = "Card"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	var card_box := UiTheme.box(&"Panel", &"panel")
	if card_box != null:
		add_theme_stylebox_override("panel", card_box)
	_build()


func _build() -> void:
	_music_head_row = _row("MusicHead")
	add_child(_music_head_row)
	music_title = _label("MusicTitle", &"Band", 18, "MENU MUSIC", HORIZONTAL_ALIGNMENT_LEFT)
	_music_head_row.add_child(music_title)
	music_caption = _label("MusicCaption", &"Caption", 10, MUSIC_HINT, HORIZONTAL_ALIGNMENT_LEFT)
	_music_head_row.add_child(music_caption)
	music_value = _label("MusicValue", &"Gold", 26, "70%", HORIZONTAL_ALIGNMENT_RIGHT)
	_music_head_row.add_child(music_value)

	_music_row = _row("MusicRow")
	add_child(_music_row)
	minus = _door("-", 24)
	minus.custom_minimum_size = Vector2(ROW_H, ROW_H)
	_music_row.add_child(minus)
	slider = VolumeSlider.new()
	_music_row.add_child(slider)
	plus = _door("+", 24)
	plus.custom_minimum_size = Vector2(ROW_H, ROW_H)
	_music_row.add_child(plus)

	_ascale_row = _row("ScaleRow")
	add_child(_ascale_row)
	scale_low = _label("Zero", &"Caption", 10, "0", HORIZONTAL_ALIGNMENT_LEFT)
	_ascale_row.add_child(scale_low)
	scale_high = _label("Hundred", &"Caption", 10, "100", HORIZONTAL_ALIGNMENT_RIGHT)
	_ascale_row.add_child(scale_high)

	audio_hint = _label("AudioHint", &"Caption", 10)
	audio_hint.text = AUDIO_HINT
	add_child(audio_hint)

	_top_divider = _divider()
	add_child(_top_divider)
	_mid_divider = _divider()
	add_child(_mid_divider)

	_hud_row = _row("HudRow")
	add_child(_hud_row)
	hud_title = _label("HudTitle", &"Band", 18, "MATCH HUD", HORIZONTAL_ALIGNMENT_LEFT)
	_hud_row.add_child(hud_title)
	hud_hint = _label("HudHint", &"Caption", 10, HUD_ROW_HINT, HORIZONTAL_ALIGNMENT_LEFT)
	_hud_row.add_child(hud_hint)
	switch = SwitchButton.new()
	_hud_row.add_child(switch)

	_mode_row = _row("ModeRow")
	add_child(_mode_row)
	mode_title = _label("ModeTitle", &"Band", 18, "MATCH VIEW", HORIZONTAL_ALIGNMENT_LEFT)
	_mode_row.add_child(mode_title)
	for i in range(Prefs.MODES.size()):
		var seg := SegmentButton.new()
		seg.name = "Segment%d" % i
		_mode_row.add_child(seg)
		segments.append(seg)


func show_values(volume: float, hud_on: bool, match_mode: String, touch: bool) -> void:
	music_value.text = "%d%%" % int(round(volume * 100.0))
	slider.set_value(volume)
	switch.set_on(hud_on)
	var chosen := Prefs.normalize_mode(match_mode)
	for i in range(segments.size()):
		var id: String = Prefs.MODES[i]
		var hint := "" if touch else str(i + 1)
		(segments[i] as SegmentButton).setup(Prefs.mode_label(id), id == chosen, hint)
	audio_hint.text = AUDIO_HINT_TOUCH if touch else AUDIO_HINT


func settle(viewport_h: float, wide: float) -> void:
	custom_minimum_size = Vector2(wide, 0.0)
	size = Vector2(wide, body_height(viewport_h))
	_lay_body(viewport_h, wide)
	slider.settle()


func body_height(viewport_h: float) -> float:
	var compact := viewport_h < COMPACT_H
	var total := 14.0
	total += (52.0 if compact else 76.0) + 8.0
	total += ROW_H + 4.0
	total += 18.0
	if not compact:
		total += 18.0 + 18.0
	total += 8.0 + 1.0 + 8.0
	total += ROW_H + 8.0 + 8.0
	total += 1.0 + 8.0
	total += ROW_H + 8.0
	total += 14.0
	return total


func set_compact_captions(compact: bool) -> void:
	music_caption.visible = not compact
	hud_hint.visible = not compact
	audio_hint.visible = not compact
	scale_low.visible = not compact
	scale_high.visible = not compact


func button_at(p: Vector2) -> String:
	if slider.grab_rect().has_point(p):
		return "track"
	if minus.get_global_rect().has_point(p):
		return "minus"
	if plus.get_global_rect().has_point(p):
		return "plus"
	if switch.get_global_rect().has_point(p):
		return "hud"
	for i in range(segments.size()):
		if (segments[i] as SegmentButton).get_global_rect().has_point(p):
			return "mode:%s" % Prefs.MODES[i]
	return ""


func value_at(p: Vector2) -> float:
	return slider.value_at(p)


func set_hover(id: String) -> void:
	switch.set_hover(id == "hud")
	for i in range(segments.size()):
		(segments[i] as SegmentButton).set_hover(id == "mode:%s" % Prefs.MODES[i])


func rect_for(id: String) -> Rect2:
	if id == "card":
		return get_global_rect()
	if id == "minus":
		return minus.get_global_rect()
	if id == "plus":
		return plus.get_global_rect()
	if id == "hud":
		return switch.get_global_rect()
	if id == "track":
		return slider.bar_rect()
	if id.begins_with("mode:"):
		for i in range(segments.size()):
			if "mode:%s" % Prefs.MODES[i] == id:
				return (segments[i] as SegmentButton).get_global_rect()
	return Rect2()


func _lay_body(viewport_h: float, wide: float) -> void:
	var compact := viewport_h < COMPACT_H
	var left := 24.0
	var inner: float = wide - 2.0 * EDGE
	var y := 14.0
	var head_h := 52.0 if compact else 76.0
	_music_head_row.position = Vector2(left, y)
	_music_head_row.size = Vector2(inner, head_h)
	music_title.position = Vector2(0.0, 0.0)
	music_title.size = Vector2(inner - 110.0, 22.0)
	music_caption.position = Vector2(0.0, 22.0)
	music_caption.size = Vector2(inner - 110.0, 16.0)
	music_value.position = Vector2(inner - 106.0, 0.0)
	music_value.size = Vector2(106.0, 34.0)
	y += head_h + 8.0
	_music_row.position = Vector2(left, y)
	_music_row.size = Vector2(inner, ROW_H)
	minus.position = Vector2.ZERO
	minus.size = Vector2(ROW_H, ROW_H)
	plus.position = Vector2(inner - ROW_H, 0.0)
	plus.size = Vector2(ROW_H, ROW_H)
	slider.position = Vector2(ROW_H + 18.0, 0.0)
	slider.size = Vector2(maxf(inner - 2.0 * (ROW_H + 18.0), 40.0), ROW_H)
	y += ROW_H + 4.0
	_ascale_row.position = Vector2(left, y)
	_ascale_row.size = Vector2(inner, 18.0)
	scale_low.position = Vector2.ZERO
	scale_low.size = Vector2(inner * 0.5, 18.0)
	scale_high.position = Vector2(inner * 0.5, 0.0)
	scale_high.size = Vector2(inner * 0.5, 18.0)
	if not compact:
		y += 18.0
		audio_hint.position = Vector2(left, y)
		audio_hint.size = Vector2(inner, 18.0)
		y += 18.0
	y += 8.0
	_top_divider.position = Vector2(left - 10.0, y)
	_top_divider.size = Vector2(inner + 20.0, 1.0)
	y += 1.0 + 8.0
	_hud_row.position = Vector2(left, y)
	_hud_row.size = Vector2(inner, ROW_H + 8.0)
	hud_title.position = Vector2.ZERO
	hud_title.size = Vector2(inner - SwitchButton.WIDTH - 12.0, 22.0)
	hud_hint.position = Vector2(0.0, 22.0)
	hud_hint.size = Vector2(inner - SwitchButton.WIDTH - 12.0, 16.0)
	switch.position = Vector2(inner - SwitchButton.WIDTH, 4.0)
	switch.size = Vector2(SwitchButton.WIDTH, SwitchButton.HEIGHT)
	y += ROW_H + 8.0 + 8.0
	_mid_divider.position = Vector2(left - 10.0, y)
	_mid_divider.size = Vector2(inner + 20.0, 1.0)
	y += 1.0 + 8.0
	_mode_row.position = Vector2(left, y)
	_mode_row.size = Vector2(inner, ROW_H + 8.0)
	mode_title.position = Vector2(0.0, 4.0)
	mode_title.size = Vector2(120.0, ROW_H)
	var group_x: float = 132.0
	var group_w: float = inner - group_x
	var each: float = (group_w - SegmentButton.GAP * 2.0) / 3.0
	for i in range(segments.size()):
		var seg: SegmentButton = segments[i]
		seg.position = Vector2(group_x + float(i) * (each + SegmentButton.GAP), 4.0)
		seg.size = Vector2(each, ROW_H)


func _divider() -> ColorRect:
	var line := ColorRect.new()
	line.color = Color(1.0, 1.0, 1.0, 0.07)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line


func _row(node_name: String) -> Control:
	var node := Control.new()
	node.name = node_name
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


func _label(node_name: String, role: StringName, px: int, text: String = "",
		align: int = HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var label := Label.new()
	label.name = node_name
	label.theme_type_variation = role
	label.text = text
	label.horizontal_alignment = align
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.clip_text = true
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", px)
	return label


func _door(label: String, px: int) -> DoorButton:
	var door := DoorButton.new()
	door.text = label
	door.add_theme_font_size_override("font_size", px)
	return door
