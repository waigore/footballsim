class_name ResultEventList
extends Control

const NOTE_SIZE := &"caption"
const COMMENT_SIZE := &"caption"
const COMMENT_INSET := 14.0


static func line_top(rect: Rect2, stacked: bool) -> float:
	var font: Font = UiTheme.bold()
	if stacked:
		var bases := ChromeRhythm.stack_baselines(rect.size.y, ChromeRhythm.ROW_PAD, font,
			ResultEventLine.NAME_SIZE, COMMENT_SIZE)
		return float(bases[0]) - ChromeRhythm.ascent(font, ResultEventLine.NAME_SIZE)
	return ChromeRhythm.row_baseline(rect.size.y, font, ResultEventLine.NAME_SIZE) \
		- ChromeRhythm.ascent(font, ResultEventLine.NAME_SIZE)


static func comment_baseline(rect: Rect2) -> float:
	var bases := ChromeRhythm.stack_baselines(rect.size.y, ChromeRhythm.ROW_PAD,
		UiTheme.bold(), ResultEventLine.NAME_SIZE, COMMENT_SIZE)
	return float(bases[1])


var _cards: Array = []
var _lines: Array = []
var _comments: Array = []
var _note: Label = null


func _init() -> void:
	name = "Results"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	_note = Label.new()
	_note.name = "Note"
	_note.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_note.clip_text = true
	_note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_note.add_theme_font_override("font", UiTheme.medium())
	_note.add_theme_font_size_override("font_size", UiTypography.size(NOTE_SIZE))
	_note.add_theme_color_override("font_color", UiTheme.color(&"soft"))
	add_child(_note)
	_note.visible = false


func settle(items: Array, fixture: Dictionary = {}, rooms: Array = []) -> void:
	var cards := 0
	var lines := 0
	var comments := 0
	var noted := false
	var lead := LeaguePlanRows.list_lead(_list_fixtures(items))
	var trail := LeaguePlanRows.chip_trail()
	for item in items:
		var rect: Rect2 = item["rect"]
		match str(item.get("kind", "")):
			"event":
				var clip: Dictionary = item.get("clip", {})
				var stacked := not clip.is_empty()
				var room: float = float(item.get("room", rect.size.x - ResultEventLine.EDGE * 2.0))
				var line := _line(lines)
				lines += 1
				line.position = Vector2(rect.position.x, rect.position.y + line_top(rect, stacked))
				line.visible = true
				var event: Dictionary = item.get("event", {})
				line.show_event(event, maxf(room, 0.0))
				line.set_ink(item.get("ink", UiTheme.color(&"text")))
				if stacked:
					_comment_at(comments, str(clip.get("commentary", "")), rect, room)
					comments += 1
			"fixture":
				var card := _card(cards)
				cards += 1
				card.position = rect.position
				card.size = rect.size
				card.visible = true
				card.set_lead(lead)
				card.set_trail(trail)
				var fx: Dictionary = item["fixture"]
				if bool(item.get("played", false)):
					card.show_result(fx, fx.get("events", []), rooms)
				else:
					card.show_fixture(fx)
			"note":
				noted = true
				UiTypography.apply(_note, NOTE_SIZE)
				_note.text = str(item.get("label", ""))
				_note.position = Vector2(rect.position.x, rect.position.y + 14.0 - WikiText.ascent(_note, NOTE_SIZE))
				_note.size = Vector2(maxf(rect.size.x, 0.0), float(UiTypography.size(NOTE_SIZE)) * 1.4)
	_note.visible = noted
	BoardPool.hide_tail(_cards, cards)
	BoardPool.hide_tail(_lines, lines)
	BoardPool.hide_tail(_comments, comments)


func name_zones() -> Array:
	var out: Array = []
	for card in _cards:
		var node := card as ResultCard
		if not node.visible:
			continue
		for zone in node.name_zones():
			var rect: Rect2 = zone["rect"]
			out.append({"club_id": zone["club_id"],
				"rect": Rect2(rect.position + node.position, rect.size)})
	return out


func _list_fixtures(items: Array) -> Array:
	var rows: Array = []
	for item in items:
		if str(item.get("kind", "")) != "fixture":
			continue
		var fx = item.get("fixture", {})
		if fx is Dictionary:
			rows.append(fx)
	return rows


func _comment_at(index: int, text: String, rect: Rect2, room: float) -> void:
	var label := _comment(index)
	label.text = text
	label.visible = text != ""
	ResultLabels.place(label, Vector2(rect.position.x + COMMENT_INSET,
		rect.position.y + comment_baseline(rect)),
		COMMENT_SIZE, maxf(room - COMMENT_INSET - ResultEventLine.EDGE, 0.0))


func _card(index: int) -> ResultCard:
	return WikiNodePool.borrow(_cards, self, "Card", index,
		func() -> Control: return ResultCard.new()) as ResultCard


func _line(index: int) -> ResultEventLine:
	return WikiNodePool.borrow(_lines, self, "Line", index,
		func() -> Control: return ResultEventLine.new()) as ResultEventLine


func _comment(index: int) -> Label:
	return WikiNodePool.borrow(_comments, self, "Comment", index, func() -> Control:
		return ResultLabels.label("Comment", COMMENT_SIZE, false,
			UiTheme.color(&"soft"))) as Label
