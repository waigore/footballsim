class_name WikiWrap
extends RefCounted


static func lines(font: Font, text: String, size: Variant, width: float) -> int:
	if text == "":
		return 1
	if width <= 0.0:
		return text.length()
	var px := UiTypography.size(StringName(size)) \
		if (size is StringName or size is String) else int(size)
	var total := 0
	for paragraph in text.split("\n"):
		total += _paragraph_lines(font, str(paragraph), px, width)
	return maxi(total, 1)


static func _paragraph_lines(font: Font, text: String, size: int, width: float) -> int:
	var words := text.split(" ", false)
	if words.is_empty():
		return 1
	var line := ""
	var count := 1
	for raw in words:
		var word := str(raw)
		var candidate := word if line == "" else line + " " + word
		if _measure(font, candidate, size) <= width:
			line = candidate
			continue
		if line != "":
			count += 1
			line = ""
		while word.length() > 1 and _measure(font, word, size) > width:
			var cut := word.length() - 1
			while cut > 1 and _measure(font, word.substr(0, cut), size) > width:
				cut -= 1
			word = word.substr(cut)
			count += 1
		line = word
	return count


static func _measure(font: Font, text: String, size: int) -> float:
	if font != null:
		return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	return float(text.length()) * float(size) * 0.56
