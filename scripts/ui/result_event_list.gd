class_name ResultEventList
extends Control

const NOTE_SIZE := 11
const LINE_TOP := 3.0
const COMMENT_SIZE := 10
const COMMENT_TOP := 32.0
const COMMENT_INSET := 14.0


var _cards: Array = []
var _lines: Array = []
var _comments: Array = []
var _event_zones: Array = []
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
	_note.add_theme_font_size_override("font_size", NOTE_SIZE)
	_note.add_theme_color_override("font_color", UiTheme.color(&"soft"))
	add_child(_note)
	_note.visible = false


func settle(items: Array, fixture: Dictionary = {}, rooms: Array = []) -> void:
	var cards := 0
	var lines := 0
	var comments := 0
	_event_zones = []
	var noted := false
	var lead := LeaguePlanRows.list_lead(_list_fixtures(items))
	var trail := LeaguePlanRows.chip_trail()
	for item in items:
		var rect: Rect2 = item["rect"]
		match str(item.get("kind", "")):
			"event":
				var clip: Dictionary = item.get("clip", {})
				var room: float = float(item.get("room", rect.size.x - ResultEventLine.EDGE * 2.0))
				var line := _line(lines)
				lines += 1
				line.position = Vector2(rect.position.x, rect.position.y + LINE_TOP)
				line.visible = true
				var event: Dictionary = item.get("event", {})
				line.show_event(event, maxf(room, 0.0))
				line.set_ink(item.get("ink", UiTheme.color(&"text")))
				var zone := line.name_zone(str(event.get("player_id", "")), event)
				if not zone.is_empty():
					var local: Rect2 = zone["rect"]
					_event_zones.append({"player_id": str(zone["player_id"]),
						"rect": Rect2(line.position + local.position, local.size)})
				if not clip.is_empty():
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
				_note.text = str(item.get("label", ""))
				_note.position = Vector2(rect.position.x, rect.position.y + 14.0 - WikiText.ascent(_note, NOTE_SIZE))
				_note.size = Vector2(maxf(rect.size.x, 0.0), float(NOTE_SIZE) * 1.4)
	_note.visible = noted
	BoardPool.hide_tail(_cards, cards)
	BoardPool.hide_tail(_lines, lines)
	BoardPool.hide_tail(_comments, comments)


func player_zones() -> Array:
	return _event_zones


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
	ResultLabels.place(label, Vector2(rect.position.x + COMMENT_INSET, rect.position.y + COMMENT_TOP),
		COMMENT_SIZE, maxf(room - COMMENT_INSET - ResultEventLine.EDGE, 0.0))


func _card(index: int) -> ResultCard:
	while _cards.size() <= index:
		var card := ResultCard.new()
		card.name = "Card%d" % _cards.size()
		add_child(card)
		_cards.append(card)
	return _cards[index] as ResultCard


func _line(index: int) -> ResultEventLine:
	while _lines.size() <= index:
		var line := ResultEventLine.new()
		line.name = "Line%d" % _lines.size()
		add_child(line)
		_lines.append(line)
	return _lines[index] as ResultEventLine


func _comment(index: int) -> Label:
	while _comments.size() <= index:
		var label := ResultLabels.label("Comment%d" % _comments.size(), COMMENT_SIZE, false,
			UiTheme.color(&"soft"))
		add_child(label)
		_comments.append(label)
	return _comments[index] as Label
