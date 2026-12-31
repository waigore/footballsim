class_name DebugCapture
extends Control


signal cancelled
signal submitted(rect: Rect2, tag: String, comment: String)
signal closed

const MIN_SIDE := 8.0
const BORDER := 2
const BANNER := "CAPTURE MODE · Drag to select · Esc / Cancel to exit"
const COMPACT_BANNER := "CAPTURE · Drag to select · Esc to exit"
const COMPACT_MAX_W := 844.0
const SMALL_HINT := "Drag a larger area"
const INSET := 8
const CANCEL_W := 120.0
const BANNER_PAD_V := 2.0
const BANNER_H := 48.0
const BANNER_MARGIN := 14.0

var stage := "select"
var dragging := false
var start := Vector2.ZERO
var rect := Rect2()
var describe: Callable = Callable()
var box: Panel = null
var readout: Label = null
var hint: Label = null
var banner: PanelContainer = null
var banner_text: Label = null
var banner_cancel: DoorButton = null
var annotate: DebugAnnotate = null
var key_dialog: DebugKeyDialog = null


func _init() -> void:
	name = "Capture"
	theme = UiTheme.theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var scrim := ColorRect.new()
	scrim.color = Color(UiTheme.color(&"scrim"), 0.25)
	scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(scrim)
	banner = _banner()
	add_child(banner)
	box = Panel.new()
	box.name = "Selection"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frame := StyleBoxFlat.new()
	frame.draw_center = false
	frame.border_color = UiTheme.color(&"gold")
	frame.set_border_width_all(BORDER)
	box.add_theme_stylebox_override("panel", frame)
	box.visible = false
	add_child(box)
	readout = DebugChromeKit.label("", &"caption", false)
	add_child(readout)
	hint = DebugChromeKit.label(SMALL_HINT, &"lead", false)
	hint.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	hint.set_anchors_preset(Control.PRESET_CENTER)
	hint.visible = false
	add_child(hint)
	annotate = DebugAnnotate.new()
	annotate.submitted.connect(_on_submitted)
	annotate.redraw.connect(redraw)
	annotate.cancelled.connect(cancel)
	add_child(annotate)
	key_dialog = DebugKeyDialog.new()
	key_dialog.closed.connect(closed.emit)
	add_child(key_dialog)
	_sync_banner()


func _banner() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = "Banner"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var chip := UiTheme.style(&"Panel", &"chip") as StyleBoxFlat
	if chip != null:
		chip.content_margin_top = BANNER_PAD_V
		chip.content_margin_bottom = BANNER_PAD_V
		panel.add_theme_stylebox_override("panel", chip)
	else:
		panel.add_theme_stylebox_override("panel", UiTheme.style(&"Panel", &"chip"))
	banner_text = DebugChromeKit.label(BANNER, &"lead", false)
	banner_text.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	banner_text.name = "Text"
	banner_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	banner_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	banner_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_cancel = DebugChromeKit.door("Cancel", cancel)
	banner_cancel.name = "Cancel"
	banner_cancel.size_flags_horizontal = Control.SIZE_SHRINK_END
	banner_cancel.custom_minimum_size.x = CANCEL_W
	banner_cancel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_child(DebugChromeKit.row([banner_text, banner_cancel]))
	return panel


static func banner_text_for(vp: Vector2) -> String:
	if vp.x <= COMPACT_MAX_W:
		return COMPACT_BANNER
	var font: Font = UiTypography.font(&"lead")
	var px: int = UiTypography.size(&"lead")
	var text_w: float = font.get_string_size(BANNER, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x \
		if font != null else 0.0
	var needed: float = ceilf(text_w) + 2.0 + float(DebugChromeKit.GAP) + CANCEL_W \
		+ BANNER_MARGIN * 2.0 + float(INSET) * 2.0
	return BANNER if needed <= vp.x else COMPACT_BANNER


func layout_banner(vp: Vector2) -> void:
	if banner == null or vp.x <= 0.0 or vp.y <= 0.0:
		return
	var text := banner_text_for(vp)
	if banner_text != null:
		banner_text.text = text
	var font: Font = UiTypography.font(&"lead")
	var px: int = UiTypography.size(&"lead")
	var text_w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x \
		if font != null else 0.0
	var width: float = ceilf(text_w) + 2.0 + float(DebugChromeKit.GAP) + CANCEL_W \
		+ BANNER_MARGIN * 2.0
	width = minf(width, maxf(vp.x - float(INSET) * 2.0, 0.0))
	var height: float = BANNER_H
	var safe: float = DisplayCaps.safe_bottom(vp)
	var band := ChromeRhythm.bottom_band_rect(vp, safe)
	var y: float = clampf(band.end.y - float(INSET) - height, band.position.y,
		maxf(band.end.y - height, band.position.y))
	banner.position = Vector2((vp.x - width) * 0.5, y)
	banner.size = Vector2(width, height)
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE


func banner_rect(vp: Vector2) -> Rect2:
	layout_banner(vp)
	return Rect2(banner.position, banner.size)


func _sync_banner() -> void:
	if banner != null:
		banner.visible = stage == "select" and not dragging


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and is_inside_tree() and size.x > 0.0 and size.y > 0.0:
		layout_banner(size)


static func span(a: Vector2, b: Vector2) -> Rect2:
	return Rect2(Vector2(minf(a.x, b.x), minf(a.y, b.y)), (b - a).abs())


func text_for(r: Rect2) -> String:
	var out := "%d×%d px" % [int(r.size.x), int(r.size.y)]
	var extra: String = str(describe.call(r)) if describe.is_valid() else ""
	return out if extra == "" else "%s · %s" % [out, extra]


func _gui_input(event: InputEvent) -> void:
	if stage != "select":
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			begin(event.position)
		elif dragging:
			finish(event.position)
		accept_event()
	elif event is InputEventMouseMotion and dragging:
		drag(event.position)
		accept_event()


func begin(p: Vector2) -> void:
	dragging = true
	start = p
	hint.visible = false
	_sync_banner()
	drag(p)


func drag(p: Vector2) -> void:
	rect = span(start, p)
	box.position = rect.position
	box.size = rect.size
	box.visible = true
	readout.text = text_for(rect)
	readout.position = rect.position + Vector2(0.0, rect.size.y + 4.0)


func finish(p: Vector2) -> void:
	drag(p)
	dragging = false
	if rect.size.x < MIN_SIDE or rect.size.y < MIN_SIDE:
		box.visible = false
		readout.text = ""
		hint.visible = true
		_sync_banner()
		return
	stage = "annotate"
	_sync_banner()
	annotate.open(text_for(rect))


func redraw() -> void:
	stage = "select"
	annotate.close()
	box.visible = false
	readout.text = ""
	_sync_banner()


func cancel() -> void:
	annotate.close()
	cancelled.emit()


func back() -> void:
	if stage == "key":
		closed.emit()
	else:
		cancel()


func show_key(key: String, saved: String) -> void:
	stage = "key"
	annotate.close()
	box.visible = false
	readout.text = ""
	_sync_banner()
	key_dialog.open(key, saved)


func _on_submitted(tag: String, comment: String) -> void:
	submitted.emit(rect, tag, comment)


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.keycode == KEY_ESCAPE or event.is_action(DebugMode.CAPTURE_ACTION):
		back()
		get_viewport().set_input_as_handled()
