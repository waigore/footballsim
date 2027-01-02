class_name MatchStoryBlock
extends RefCounted


const GAP := 10.0
const PAD := 10.0
const TEXT_SIZE := &"caption"
const TAG_GAP := 6.0


static func present(story: Dictionary) -> bool:
	if story.is_empty():
		return false
	return str(story.get("tag", "")) != "" or str(story.get("text", "")) != ""


static func line_height() -> float:
	return ChromeRhythm.box_h(UiTheme.medium(), TEXT_SIZE) + 2.0


static func content_height(vp: Vector2, story: Dictionary) -> float:
	if not present(story):
		return 0.0
	var inner_w: float = maxf(vp.x - 48.0 - PAD * 2.0, 80.0)
	var total := PAD * 2.0
	if str(story.get("tag", "")) != "":
		total += StoryPill.height_for() + TAG_GAP
	var lines := wrap_lines(str(story.get("text", "")), inner_w)
	total += float(maxi(lines.size(), 1)) * line_height()
	return total


static func wrap_lines(text: String, width: float) -> Array:
	var font := UiTheme.medium()
	var px: int = UiTypography.size(TEXT_SIZE)
	var out: Array = []
	for paragraph in text.split("\n"):
		var line := ""
		for word in paragraph.split(" ", false):
			var probe := str(word) if line == "" else line + " " + str(word)
			if line == "" or font.get_string_size(probe, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x \
					<= width:
				line = probe
			else:
				out.append(line)
				line = str(word)
		if line != "":
			out.append(line)
	return out


static func layout(vp: Vector2, story: Dictionary, top: float) -> Dictionary:
	var height := content_height(vp, story)
	if height <= 0.0:
		return {"item": {}, "height": 0.0, "next_y": top}
	var rect := Rect2(24.0, top, maxf(vp.x - 48.0, 1.0), height)
	var lines := wrap_lines(str(story.get("text", "")),
		maxf(vp.x - 48.0 - PAD * 2.0, 80.0))
	return {"item": {"id": "", "kind": "story", "story": story, "rect": rect,
		"lines": lines}, "height": height, "next_y": top + height}


static func top_y(shift := 0.0, head_role: StringName = ReportChrome.HEAD_SIZE) -> float:
	return ReportChrome.date_y(head_role) + shift \
		+ ChromeRhythm.descent(UiTheme.bold(), ReportChrome.DATE_SIZE) + GAP


static func caption_shift(story_h: float) -> float:
	if story_h <= 0.0:
		return 0.0
	return story_h + GAP * 2.0 - ChromeRhythm.CLEAR
