class_name DebugCapture
extends Control


signal cancelled
signal submitted(rect: Rect2, tag: String, comment: String)
signal closed

const MIN_SIDE := 8.0
const BORDER := 2
const BANNER := "CAPTURE MODE · Drag to select · Esc / Cancel to exit"
const SMALL_HINT := "Drag a larger area"
const INSET := 8
const CANCEL_W := 120.0

var stage := "select"
var dragging := false
var start := Vector2.ZERO
var rect := Rect2()
var describe: Callable = Callable()
var box: Panel = null
var readout: Label = null
var hint: Label = null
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
	add_child(_banner())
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
	readout = DebugChromeKit.label("", &"Caption", false)
	add_child(readout)
	hint = DebugChromeKit.label(SMALL_HINT, &"Gold", false)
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


func _banner() -> PanelContainer:
	var banner := PanelContainer.new()
	banner.name = "Banner"
	banner.add_theme_stylebox_override("panel", UiTheme.style(&"Panel", &"chip"))
	banner.set_anchors_preset(Control.PRESET_TOP_WIDE)
	for side in ["left", "top", "right"]:
		banner.set("offset_" + side, float(INSET) * (-1.0 if side == "right" else 1.0))
	var text := DebugChromeKit.label(BANNER, &"Gold", false)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var door := DebugChromeKit.door("Cancel", cancel)
	door.size_flags_horizontal = Control.SIZE_SHRINK_END
	door.custom_minimum_size.x = CANCEL_W
	banner.add_child(DebugChromeKit.row([text, door]))
	return banner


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
		return
	stage = "annotate"
	annotate.open(text_for(rect))


func redraw() -> void:
	stage = "select"
	annotate.close()
	box.visible = false
	readout.text = ""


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
