class_name DebugAnnotate
extends CenterContainer


signal submitted(tag: String, comment: String)
signal redraw
signal cancelled

const MAX_CHARS := 500
const COMMENT_H := 96.0
const TAGS := ["bug", "enhancement"]

var tag := "bug"
var comment: TextEdit = null
var context: Label = null
var bug_door: DoorButton = null
var idea_door: DoorButton = null
var submit_door: DoorButton = null


func _init() -> void:
	name = "Annotate"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var parts := DebugChromeKit.sheet("AnnotateSheet")
	add_child(parts[0])
	var rows: VBoxContainer = parts[1]
	rows.add_child(DebugChromeKit.label("Annotate incident", &"Band"))
	bug_door = DebugChromeKit.door("Bug", set_tag.bind("bug"))
	idea_door = DebugChromeKit.door("Enhancement", set_tag.bind("enhancement"))
	rows.add_child(DebugChromeKit.row([DebugChromeKit.label("Tag", &"Dim", false), bug_door, idea_door]))
	rows.add_child(DebugChromeKit.label("Comment (required):", &"Dim"))
	comment = TextEdit.new()
	comment.name = "Comment"
	comment.custom_minimum_size = Vector2(0.0, COMMENT_H)
	comment.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	comment.text_changed.connect(_sync)
	comment.focus_entered.connect(_show_keyboard)
	rows.add_child(comment)
	context = DebugChromeKit.label("", &"Caption")
	rows.add_child(context)
	submit_door = DebugChromeKit.door("Submit", submit, DoorButton.DANGER)
	rows.add_child(DebugChromeKit.row([DebugChromeKit.door("Redraw", redraw.emit),
		DebugChromeKit.door("Cancel", cancelled.emit), submit_door]))
	visible = false


func open(context_text: String) -> void:
	context.text = "Context: %s" % context_text
	comment.text = ""
	set_tag("bug")
	visible = true
	_sync()
	if comment.is_inside_tree():
		comment.grab_focus()


func close() -> void:
	visible = false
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
