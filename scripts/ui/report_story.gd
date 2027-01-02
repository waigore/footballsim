class_name ReportStory
extends Panel

var _pill: StoryPill = null
var _text: Label = null


func _init() -> void:
	name = "Story"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_pill = StoryPill.new()
	_pill.name = "StoryTag"
	_pill.visible = false
	add_child(_pill)
	_text = Label.new()
	_text.name = "StoryText"
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.clip_text = false
	_text.add_theme_font_override("font", UiTheme.medium())
	_text.add_theme_font_size_override("font_size",
		UiTypography.size(MatchStoryBlock.TEXT_SIZE))
	_text.add_theme_color_override("font_color", UiTheme.color(&"text"))
	_text.add_theme_constant_override("line_spacing", 2)
	add_child(_text)


func show_item(rect: Rect2, story: Dictionary) -> void:
	position = rect.position
	size = rect.size
	visible = true
	add_theme_stylebox_override("panel", BoardPool.plate(UiTheme.color(&"panel_light"), 6,
		Color(UiTheme.color(&"gold"), 0.35), 1))
	var pad := MatchStoryBlock.PAD
	var tag := str(story.get("tag", ""))
	_pill.visible = tag != ""
	var text_top := pad
	if _pill.visible:
		_pill.show_tag(tag)
		_pill.position = Vector2(pad, pad)
		text_top += _pill.size.y + MatchStoryBlock.TAG_GAP
	UiTypography.apply(_text, MatchStoryBlock.TEXT_SIZE)
	_text.text = str(story.get("text", ""))
	_text.position = Vector2(pad, text_top)
	_text.size = Vector2(maxf(rect.size.x - pad * 2.0, 0.0),
		maxf(rect.size.y - text_top - pad, 0.0))


func dismiss() -> void:
	visible = false
	_pill.visible = false
