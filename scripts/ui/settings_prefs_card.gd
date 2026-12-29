class_name SettingsPrefsCard
extends Panel


const HUD_ROW_HINT := "ON SHOWS THE BARS · SCORE AND MATCH CARDS STAY"
const MUSIC_HINT := "PLAYS ON THE MENU AND SETTINGS ONLY"
const AUDIO_HINT := "0% MUTES THE MENU MUSIC  ·  CROWD IS UNAFFECTED"
const ROW_H := SettingsPrefsLayout.ROW_H

var layout: SettingsPrefsLayout = null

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
var currency_title: Label = null
var currency_codes: Array = []
var currency_segments: Array = []
var currency := Prefs.DEFAULT_CURRENCY

var _music_head_row: Control = null
var _music_row: Control = null
var _ascale_row: Control = null
var _top_divider: ColorRect = null
var _mid_divider: ColorRect = null
var _hud_row: Control = null
var _mode_row: Control = null
var _currency_divider: ColorRect = null
var _currency_row: Control = null

var _audio_card: Panel = null
var _match_card: Panel = null
var _display_card: Panel = null
var _audio_head: Label = null
var _match_head: Label = null
var _display_head: Label = null
var _audio_accent: ColorRect = null
var _match_accent: ColorRect = null
var _display_accent: ColorRect = null


func _init() -> void:
	layout = SettingsPrefsLayout.new(self)


func build() -> void:
	_audio_card = _group_panel("AudioCard")
	_match_card = _group_panel("MatchCard")
	_display_card = _group_panel("DisplayCard")
	_audio_accent = _accent("AudioAccent")
	_match_accent = _accent("MatchAccent")
	_display_accent = _accent("DisplayAccent")
	_audio_head = _group_head("AudioHead", "AUDIO")
	_match_head = _group_head("MatchHead", "MATCH")
	_display_head = _group_head("DisplayHead", "DISPLAY")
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

	audio_hint = _label("AudioHint", &"Caption", 10, AUDIO_HINT, HORIZONTAL_ALIGNMENT_LEFT)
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

	_currency_divider = _divider()
	add_child(_currency_divider)
	_currency_row = _row("CurrencyRow")
	add_child(_currency_row)
	currency_title = _label("CurrencyTitle", &"Band", 18, "CURRENCY",
		HORIZONTAL_ALIGNMENT_LEFT)
	_currency_row.add_child(currency_title)
	currency_codes = MarketCurrency.ordered_codes()
	for i in range(currency_codes.size()):
		var seg := SegmentButton.new()
		seg.name = "Currency%d" % i
		_currency_row.add_child(seg)
		currency_segments.append(seg)


func show_values(volume: float, hud_on: bool, match_mode: String, next_currency: String,
		touch: bool) -> void:
	music_value.text = "%d%%" % int(round(volume * 100.0))
	slider.set_value(volume)
	switch.set_on(hud_on)
	var chosen := Prefs.normalize_mode(match_mode)
	for i in range(segments.size()):
		var id: String = Prefs.MODES[i]
		var hint := "" if touch else str(i + 1)
		(segments[i] as SegmentButton).setup(Prefs.mode_label(id), id == chosen, hint)
	currency = Prefs.normalize_currency(next_currency)
	for i in range(currency_segments.size()):
		var code := str(currency_codes[i])
		var label := "%s %s" % [str(MarketCurrency.symbol(code)), code]
		(currency_segments[i] as SegmentButton).setup(label, code == currency, "")
	audio_hint.text = AUDIO_HINT


func set_compact_captions(compact: bool) -> void:
	music_caption.visible = not compact
	hud_hint.visible = not compact
	audio_hint.visible = not compact
	scale_low.visible = not compact
	scale_high.visible = not compact


func set_grid_mode(on: bool) -> void:
	for node in [_audio_card, _match_card, _display_card] as Array:
		(node as Control).visible = on
	for node in [_audio_head, _match_head, _display_head] as Array:
		(node as Control).visible = on
	for node in [_audio_accent, _match_accent, _display_accent] as Array:
		(node as Control).visible = on
	if not on:
		_top_divider.visible = true
		_currency_divider.visible = true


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
	for i in range(currency_segments.size()):
		if (currency_segments[i] as SegmentButton).get_global_rect().has_point(p):
			return "currency:%s" % str(currency_codes[i])
	return ""


func value_at(p: Vector2) -> float:
	return slider.value_at(p)


func set_hover(id: String) -> void:
	switch.set_hover(id == "hud")
	for i in range(segments.size()):
		(segments[i] as SegmentButton).set_hover(id == "mode:%s" % Prefs.MODES[i])
	for i in range(currency_segments.size()):
		(currency_segments[i] as SegmentButton).set_hover(
			id == "currency:%s" % str(currency_codes[i]))


func rect_for(id: String) -> Rect2:
	if id.begins_with("card:"):
		var cards := {"audio": _audio_card, "match": _match_card, "display": _display_card}
		var node: Control = cards.get(id.substr(5), null)
		return node.get_global_rect() if node != null and node.visible else Rect2()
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
	if id.begins_with("currency:"):
		for i in range(currency_segments.size()):
			if "currency:%s" % str(currency_codes[i]) == id:
				return (currency_segments[i] as SegmentButton).get_global_rect()
	return Rect2()


func _row(node_name: String) -> Control:
	var node := Control.new()
	node.name = node_name
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


func _group_panel(node_name: String) -> Panel:
	var panel := Panel.new()
	panel.name = node_name
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := UiTheme.box(&"Panel", &"panel")
	if box != null:
		panel.add_theme_stylebox_override("panel", box)
	add_child(panel)
	panel.visible = false
	return panel


func _group_head(node_name: String, text: String) -> Label:
	var label := _label(node_name, &"Band", 18, text, HORIZONTAL_ALIGNMENT_LEFT)
	add_child(label)
	label.visible = false
	return label


func _accent(node_name: String) -> ColorRect:
	var bar := ColorRect.new()
	bar.name = node_name
	bar.color = UiTheme.color(&"gold")
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bar)
	bar.visible = false
	return bar


func _divider() -> ColorRect:
	var line := ColorRect.new()
	line.color = Color(1.0, 1.0, 1.0, 0.07)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line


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
