class_name SettingsScreen
extends Control

const HUD_ROW_HINT := "ON SHOWS THE BARS · SCORE AND MATCH CARDS STAY"
const MUSIC_HINT := "PLAYS ON THE MENU AND SETTINGS ONLY"
const AUDIO_HINT := "0% MUTES THE MENU MUSIC  ·  CROWD IS UNAFFECTED"
const AUDIO_HINT_TOUCH := "DRAG THE BAR  ·  CROWD IS UNAFFECTED"
const CARD_MAX_W := 560.0
const CARD_H := 366.0
const EDGE := 24.0
const ROW_H := 44.0
const COMPACT_H := 620.0

var mouse := Vector2(-1000.0, -1000.0)
var dragging := false
var touch := false
var volume := 0.0
var hud_on := true
var match_mode := Prefs.DEFAULT_MODE

var _back: DoorButton = null
var _title: Label = null
var _rule: ColorRect = null
var _card: Panel = null
var _card_accent: ColorRect = null
var _music_caption: Label = null
var _music_value: Label = null
var _minus: DoorButton = null
var _plus: DoorButton = null
var _slider: VolumeSlider = null
var _scale_low: Label = null
var _scale_high: Label = null
var _audio_hint: Label = null
var _hud_title: Label = null
var _hud_hint: Label = null
var _switch: SwitchButton = null
var _mode_title: Label = null
var _segments: Array = []
var _hover := ""
var _closed := true
var _music_title: Label = null
var _music_head_row: Control = null
var _music_row: Control = null
var _ascale_row: Control = null
var _top_divider: ColorRect = null
var _mid_divider: ColorRect = null
var _hud_row_node: Control = null
var _mode_row_node: Control = null


func _init() -> void:
	name = "Settings"
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	_build()
	visible = false


func _build() -> void:
	_back = _door("‹  BACK", 13)
	add_child(_back)

	_rule = ColorRect.new()
	_rule.name = "Rule"
	_rule.color = UiTheme.color(&"gold")
	_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rule)

	_title = _label("Title", &"Band", 38)
	_title.text = "SETTINGS"
	add_child(_title)

	_card = Panel.new()
	_card.name = "Card"
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_card)
	var card_box := UiTheme.box(&"Panel", &"panel")
	if card_box != null:
		_card.add_theme_stylebox_override("panel", card_box)

	_card_accent = ColorRect.new()
	_card_accent.name = "CardAccent"
	_card_accent.color = UiTheme.color(&"gold")
	_card_accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_card_accent)

	_music_head_row = _row("MusicHead")
	_card.add_child(_music_head_row)
	_music_title = _label("MusicTitle", &"Band", 18, "MENU MUSIC", HORIZONTAL_ALIGNMENT_LEFT)
	_music_head_row.add_child(_music_title)
	_music_caption = _label("MusicCaption", &"Caption", 10, MUSIC_HINT, HORIZONTAL_ALIGNMENT_LEFT)
	_music_head_row.add_child(_music_caption)
	_music_value = _label("MusicValue", &"Gold", 26, "70%", HORIZONTAL_ALIGNMENT_RIGHT)
	_music_head_row.add_child(_music_value)

	_music_row = _row("MusicRow")
	_card.add_child(_music_row)
	_minus = _door("-", 24)
	_minus.custom_minimum_size = Vector2(ROW_H, ROW_H)
	_music_row.add_child(_minus)
	_slider = VolumeSlider.new()
	_music_row.add_child(_slider)
	_plus = _door("+", 24)
	_plus.custom_minimum_size = Vector2(ROW_H, ROW_H)
	_music_row.add_child(_plus)

	_ascale_row = _row("ScaleRow")
	_card.add_child(_ascale_row)
	_scale_low = _label("Zero", &"Caption", 10, "0", HORIZONTAL_ALIGNMENT_LEFT)
	_ascale_row.add_child(_scale_low)
	_scale_high = _label("Hundred", &"Caption", 10, "100", HORIZONTAL_ALIGNMENT_RIGHT)
	_ascale_row.add_child(_scale_high)

	_audio_hint = _label("AudioHint", &"Caption", 10)
	_audio_hint.text = AUDIO_HINT
	_card.add_child(_audio_hint)

	_top_divider = _divider()
	_card.add_child(_top_divider)
	_mid_divider = _divider()
	_card.add_child(_mid_divider)

	_hud_row_node = _row("HudRow")
	_card.add_child(_hud_row_node)
	_hud_title = _label("HudTitle", &"Band", 18, "MATCH HUD", HORIZONTAL_ALIGNMENT_LEFT)
	_hud_row_node.add_child(_hud_title)
	_hud_hint = _label("HudHint", &"Caption", 10, HUD_ROW_HINT, HORIZONTAL_ALIGNMENT_LEFT)
	_hud_row_node.add_child(_hud_hint)
	_switch = SwitchButton.new()
	_hud_row_node.add_child(_switch)

	_mode_row_node = _row("ModeRow")
	_card.add_child(_mode_row_node)
	_mode_title = _label("ModeTitle", &"Band", 18, "MATCH VIEW", HORIZONTAL_ALIGNMENT_LEFT)
	_mode_row_node.add_child(_mode_title)
	for i in range(Prefs.MODES.size()):
		var seg := SegmentButton.new()
		seg.name = "Segment%d" % i
		_mode_row_node.add_child(seg)
		_segments.append(seg)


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


func open(next_volume: float, next_hud: bool, next_mode: String, is_touch: bool,
		viewport: Vector2) -> void:
	volume = next_volume
	hud_on = next_hud
	match_mode = Prefs.normalize_mode(next_mode)
	touch = is_touch
	dragging = false
	_hover = ""
	_closed = false
	visible = true
	show_values()
	settle(viewport)


func close() -> void:
	_closed = true
	dragging = false
	visible = false


func is_open() -> bool:
	return not _closed


func show_values() -> void:
	_music_value.text = "%d%%" % int(round(volume * 100.0))
	_slider.set_value(volume)
	_switch.set_on(hud_on)
	var chosen := Prefs.normalize_mode(match_mode)
	for i in range(_segments.size()):
		var id: String = Prefs.MODES[i]
		var hint := "" if touch else str(i + 1)
		(_segments[i] as SegmentButton).setup(Prefs.mode_label(id), id == chosen, hint)
	_audio_hint.text = AUDIO_HINT_TOUCH if touch else AUDIO_HINT


func settle(viewport: Vector2 = Vector2.ZERO) -> void:
	var vp := viewport
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = get_viewport_rect().size
	size = vp
	position = Vector2.ZERO
	_back.position = Vector2(EDGE, 12.0)
	_back.size = Vector2(116.0, ROW_H)
	var compact := vp.y < COMPACT_H
	_music_caption.visible = not compact
	_hud_hint.visible = not compact
	_audio_hint.visible = not compact
	_scale_low.visible = not compact
	_scale_high.visible = not compact
	_title.add_theme_font_size_override("font_size", 30 if compact else 38)
	var rule_w := 48.0 if compact else 54.0
	_rule.size = Vector2(rule_w, 3.0)
	_rule.position = Vector2(vp.x * 0.5 - rule_w * 0.5, vp.y * (0.135 if compact else 0.185))
	_title.size = Vector2(minf(vp.x - 2.0 * EDGE, 640.0), 44.0)
	_title.position = Vector2(vp.x * 0.5 - _title.size.x * 0.5, vp.y * (0.195 if compact else 0.235) - 30.0)
	var wide: float = minf(CARD_MAX_W, maxf(vp.x - 2.0 * EDGE, 1.0))
	_card.custom_minimum_size = Vector2(wide, 0.0)
	_card.size = Vector2(wide, _body_height(wide))
	_lay_body(wide)
	_slider.settle()
	_card.position = Vector2(vp.x * 0.5 - wide * 0.5,
		clampf(vp.y * (0.33 if compact else 0.30), 12.0, maxf(12.0, vp.y - 12.0 - _card.size.y)))
	_card_accent.position = _card.position + Vector2(1.0, 12.0)
	_card_accent.size = Vector2(3.0, 34.0)
	_slider.settle()


func _body_height(wide: float) -> float:
	var compact := size.y < COMPACT_H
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


func _lay_body(wide: float) -> void:
	var compact := size.y < COMPACT_H
	var left := 24.0
	var inner: float = wide - 2.0 * EDGE
	var right := left + inner
	var y := 14.0
	var head_h := 52.0 if compact else 76.0
	_music_head_row.position = Vector2(left, y)
	_music_head_row.size = Vector2(inner, head_h)
	_music_title.position = Vector2(0.0, 0.0)
	_music_title.size = Vector2(inner - 110.0, 22.0)
	_music_caption.position = Vector2(0.0, 22.0)
	_music_caption.size = Vector2(inner - 110.0, 16.0)
	_music_value.position = Vector2(inner - 106.0, 0.0)
	_music_value.size = Vector2(106.0, 34.0)
	y += head_h + 8.0
	_music_row.position = Vector2(left, y)
	_music_row.size = Vector2(inner, ROW_H)
	_minus.position = Vector2.ZERO
	_minus.size = Vector2(ROW_H, ROW_H)
	_plus.position = Vector2(inner - ROW_H, 0.0)
	_plus.size = Vector2(ROW_H, ROW_H)
	_slider.position = Vector2(ROW_H + 18.0, 0.0)
	_slider.size = Vector2(maxf(inner - 2.0 * (ROW_H + 18.0), 40.0), ROW_H)
	y += ROW_H + 4.0
	_ascale_row.position = Vector2(left, y)
	_ascale_row.size = Vector2(inner, 18.0)
	_scale_low.position = Vector2.ZERO
	_scale_low.size = Vector2(inner * 0.5, 18.0)
	_scale_high.position = Vector2(inner * 0.5, 0.0)
	_scale_high.size = Vector2(inner * 0.5, 18.0)
	if not compact:
		y += 18.0
		_audio_hint.position = Vector2(left, y)
		_audio_hint.size = Vector2(inner, 18.0)
		y += 18.0
	y += 8.0
	_top_divider.position = Vector2(left - 10.0, y)
	_top_divider.size = Vector2(inner + 20.0, 1.0)
	y += 1.0 + 8.0
	_hud_row_node.position = Vector2(left, y)
	_hud_row_node.size = Vector2(inner, ROW_H + 8.0)
	_hud_title.position = Vector2.ZERO
	_hud_title.size = Vector2(inner - SwitchButton.WIDTH - 12.0, 22.0)
	_hud_hint.position = Vector2(0.0, 22.0)
	_hud_hint.size = Vector2(inner - SwitchButton.WIDTH - 12.0, 16.0)
	_switch.position = Vector2(inner - SwitchButton.WIDTH, 4.0)
	_switch.size = Vector2(SwitchButton.WIDTH, SwitchButton.HEIGHT)
	y += ROW_H + 8.0 + 8.0
	_mid_divider.position = Vector2(left - 10.0, y)
	_mid_divider.size = Vector2(inner + 20.0, 1.0)
	y += 1.0 + 8.0
	_mode_row_node.position = Vector2(left, y)
	_mode_row_node.size = Vector2(inner, ROW_H + 8.0)
	_mode_title.position = Vector2(0.0, 4.0)
	_mode_title.size = Vector2(120.0, ROW_H)
	var group_x: float = 132.0
	var group_w: float = inner - group_x
	var each: float = (group_w - SegmentButton.GAP * 2.0) / 3.0
	for i in range(_segments.size()):
		var seg: SegmentButton = _segments[i]
		seg.position = Vector2(group_x + float(i) * (each + SegmentButton.GAP), 4.0)
		seg.size = Vector2(each, ROW_H)


func button_at(p: Vector2) -> String:
	if _closed:
		return ""
	if _slider.grab_rect().has_point(p):
		return "track"
	if _minus.get_global_rect().has_point(p):
		return "minus"
	if _plus.get_global_rect().has_point(p):
		return "plus"
	if _switch.get_global_rect().has_point(p):
		return "hud"
	for i in range(_segments.size()):
		if (_segments[i] as SegmentButton).get_global_rect().has_point(p):
			return "mode:%s" % Prefs.MODES[i]
	if _back.get_global_rect().has_point(p):
		return "back"
	return ""


func click(p: Vector2) -> String:
	var id := button_at(p)
	if id == "track":
		dragging = true
	return id


func value_at(p: Vector2) -> float:
	return _slider.value_at(p)


func set_mouse(p: Vector2) -> void:
	mouse = p
	var next := button_at(p)
	if next == _hover:
		return
	_hover = next
	_switch.set_hover(next == "hud")
	for i in range(_segments.size()):
		(_segments[i] as SegmentButton).set_hover(next == "mode:%s" % Prefs.MODES[i])


func rect_for(id: String) -> Rect2:
	if id == "card":
		return _card.get_global_rect()
	if id == "back":
		return _back.get_global_rect()
	if id == "minus":
		return _minus.get_global_rect()
	if id == "plus":
		return _plus.get_global_rect()
	if id == "hud":
		return _switch.get_global_rect()
	if id == "track":
		return _slider.bar_rect()
	if id.begins_with("mode:"):
		for i in range(_segments.size()):
			if "mode:%s" % Prefs.MODES[i] == id:
				return (_segments[i] as SegmentButton).get_global_rect()
	return Rect2()
