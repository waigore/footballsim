class_name DebugAnnotate
extends CenterContainer


signal submitted(tag: String, comment: String)
signal redraw
signal cancelled

const MAX_CHARS := 500
const COMMENT_H := 96.0
const MIN_COMMENT_H := 44.0
const KEY_MARGIN := 8.0
const TIGHT_EDGE := 10
const TIGHT_GAP := 6
const TAGS := ["bug", "enhancement"]

var tag := "bug"
var comment: TextEdit = null
var context: Label = null
var bug_door: DoorButton = null
var idea_door: DoorButton = null
var submit_door: DoorButton = null
var panel: PanelContainer = null
var pad: MarginContainer = null
var rows: VBoxContainer = null
var last_inset := -1.0


func _init() -> void:
	name = "Annotate"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var parts := DebugChromeKit.sheet("AnnotateSheet")
	panel = parts[0]
	add_child(panel)
	pad = panel.get_child(0) as MarginContainer
	rows = parts[1]
	rows.add_child(DebugChromeKit.label("Annotate incident", &"section"))
	bug_door = DebugChromeKit.door("Bug", set_tag.bind("bug"))
	idea_door = DebugChromeKit.door("Enhancement", set_tag.bind("enhancement"))
	rows.add_child(DebugChromeKit.row([DebugChromeKit.label("Tag", &"meta", false), bug_door, idea_door]))
	rows.add_child(DebugChromeKit.label("Comment (required):", &"meta"))
	comment = TextEdit.new()
	comment.name = "Comment"
	comment.custom_minimum_size = Vector2(0.0, COMMENT_H)
	comment.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	comment.text_changed.connect(_sync)
	comment.focus_entered.connect(_show_keyboard)
	rows.add_child(comment)
	context = DebugChromeKit.label("", &"caption")
	rows.add_child(context)
	submit_door = DebugChromeKit.door("Submit", submit, DoorButton.DANGER)
	rows.add_child(DebugChromeKit.row([DebugChromeKit.door("Redraw", redraw.emit),
		DebugChromeKit.door("Cancel", cancelled.emit), submit_door]))
	visible = false


func _process(_delta: float) -> void:
	if not visible:
		return
	var kb := _keyboard_inset()
	if is_equal_approx(kb, last_inset):
		return
	last_inset = kb
	layout(get_viewport_rect().size, kb)


static func keyboard_inset(px: float, vp: Vector2, window: Vector2) -> float:
	if px <= 0.0 or vp.y <= 0.0 or window.y <= 0.0:
		return 0.0
	return clampf(px * vp.y / window.y, 0.0, vp.y)


static func fit_area(vp: Vector2, keyboard: float) -> Rect2:
	if keyboard <= 0.0:
		return Rect2(Vector2.ZERO, vp)
	var top := KEY_MARGIN
	var bottom := maxf(vp.y - keyboard - KEY_MARGIN, top)
	return Rect2(0.0, top, vp.x, bottom - top)


func _keyboard_inset() -> float:
	var vp := get_viewport_rect().size
	var window := DisplayCaps.window_size()
	var missing: int = int(window.y <= 0.0) + int(not DisplayCaps.window_metrics_ready())
	window = window.lerp(vp, clampf(float(missing), 0.0, 1.0))
	return keyboard_inset(SoftKeyboard.height(), vp, window)


func layout(vp: Vector2, keyboard: float) -> void:
	var area := fit_area(vp, keyboard)
	offset_top = area.position.y
	offset_bottom = area.end.y - vp.y
	_apply_tight(false)
	var fixed := _fixed_height()
	if keyboard > 0.0 and fixed + MIN_COMMENT_H > area.size.y:
		_apply_tight(true)
		fixed = _fixed_height()
	var want := COMMENT_H
	if keyboard > 0.0:
		want = clampf(area.size.y - fixed, MIN_COMMENT_H, COMMENT_H)
	if not is_equal_approx(comment.custom_minimum_size.y, want):
		comment.custom_minimum_size = Vector2(0.0, want)


func _apply_tight(tight: bool) -> void:
	var edge := TIGHT_EDGE if tight else DebugChromeKit.EDGE
	for side in ["left", "top", "right", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, edge)
	rows.add_theme_constant_override("separation", TIGHT_GAP if tight else DebugChromeKit.GAP)
	context.visible = not tight


func _fixed_height() -> float:
	return panel.get_combined_minimum_size().y - comment.custom_minimum_size.y


func open(context_text: String) -> void:
	context.text = "Context: %s" % context_text
	comment.text = ""
	set_tag("bug")
	visible = true
	_sync()
	last_inset = _keyboard_inset()
	layout(get_viewport_rect().size, last_inset)
	if comment.is_inside_tree():
		comment.grab_focus()


func close() -> void:
	visible = false
	last_inset = -1.0
	SoftKeyboard.hide()


func set_tag(next: String) -> void:
	if not TAGS.has(next):
		return
	tag = next
	bug_door.set_focused(tag == "bug")
	idea_door.set_focused(tag == "enhancement")


func text() -> String:
	return comment.text.strip_edges().left(MAX_CHARS)


func can_submit() -> bool:
	return text() != ""


func submit() -> void:
	if not can_submit():
		return
	SoftKeyboard.hide()
	submitted.emit(tag, text())


func _sync() -> void:
	submit_door.disabled = not can_submit()


func _show_keyboard() -> void:
	if DisplayCaps.touch():
		SoftKeyboard.show_field(comment.text, comment.get_global_rect(), MAX_CHARS)
