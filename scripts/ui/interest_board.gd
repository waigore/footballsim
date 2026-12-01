class_name InterestBoard
extends Control

const SEARCH_SIZE := 14
const CAPTION_SIZE := 10
const NOTE_SIZE := 11
const RESULT_NAME_SIZE := 13
const RESULT_DOOR_SIZE := 10
const CLUB_NAME_SIZE := 13
const CLUB_ABBR_SIZE := 8
const REMOVE_SIZE := 9
const FIELD_RADIUS := 6
const RESULT_RADIUS := 6
const CLUB_RADIUS := 6
const REMOVE_RADIUS := 5
const SWATCH_W := 3.0
const RESULT_EDGE := 0.35
const NAME_INSET := 18.0
const RESULT_DOOR_W := 60.0


var _field: Panel = null
var _search: Label = null
var _caret: ColorRect = null
var _captions: Array = []
var _notes: Array = []
var _results: Array = []
var _clubs: Array = []
var _removes: Array = []


func _init() -> void:
	name = "InterestBoard"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	_field = Panel.new()
	_field.name = "Field"
	_field.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_field.visible = false
	add_child(_field)
	_search = WikiText.label(_field, "Query", SEARCH_SIZE, true, UiTheme.color(&"dim"))
	_search.position = Vector2(12.0, 0.0)
	_caret = WikiText.block(_field, "Caret", UiTheme.color(&"gold"), Vector2.ZERO, Vector2(2.0, 1.0))
	_caret.visible = false


func settle(items: Array, live: bool) -> void:
	var captions := 0
	var notes := 0
	var results := 0
	var clubs := 0
	var removes := 0
	var fielded := false
	for item in items:
		var rect: Rect2 = item["rect"]
		match str(item.get("kind", "")):
			"field":
				fielded = true
				_field_at(rect, str(item.get("value", "")), live)
			"caption":
				var caption := _text(_captions, captions, "Caption", CAPTION_SIZE, true, &"dim")
				captions += 1
				WikiText.fill(caption, str(item.get("label", "")),
					Vector2(rect.position.x, rect.position.y + 14.0), rect.size.x)
			"note":
				var note := _text(_notes, notes, "Note", NOTE_SIZE, false, &"soft")
				notes += 1
				WikiText.fill(note, str(item.get("label", "")),
					Vector2(rect.position.x, rect.position.y + 15.0), rect.size.x)
			"result":
				_result_at(_result(results), rect, item["club"] as Dictionary)
				results += 1
			"club":
				_club_at(_club(clubs), rect, item["club"] as Dictionary)
				clubs += 1
			"remove":
				_remove_at(_remove(removes), rect)
				removes += 1
	_field.visible = fielded
	_hide_from(_captions, captions)
	_hide_from(_notes, notes)
	_hide_from(_results, results)
	_hide_from(_clubs, clubs)
	_hide_from(_removes, removes)


func _hide_from(pool: Array, used: int) -> void:
	for i in range(used, pool.size()):
		(pool[i] as Control).visible = false


func _text(pool: Array, index: int, node_name: String, px: int, bold: bool,
		ink: StringName) -> Label:
	while pool.size() <= index:
		var label := WikiText.label(self, "%s%d" % [node_name, pool.size()], px, bold,
			UiTheme.color(ink))
		pool.append(label)
	var out: Label = pool[index]
	out.visible = true
	return out


func _result(index: int) -> Panel:
	while _results.size() <= index:
		var panel := Panel.new()
		panel.name = "Result%d" % _results.size()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_theme_stylebox_override("panel",
			_box(UiTheme.color(&"panel"), RESULT_RADIUS, _gold_edge()))
		add_child(panel)
		WikiText.block(panel, "Swatch", UiTheme.color(&"gold"), Vector2.ZERO, Vector2(SWATCH_W, 1.0))
		WikiText.label(panel, "Name", RESULT_NAME_SIZE, true, UiTheme.color(&"text"))
		WikiText.label(panel, "Door", RESULT_DOOR_SIZE, true, UiTheme.color(&"gold"))
		_results.append(panel)
	return _results[index] as Panel


func _club(index: int) -> Panel:
	while _clubs.size() <= index:
		var panel := Panel.new()
		panel.name = "Club%d" % _clubs.size()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_theme_stylebox_override("panel",
			_box(UiTheme.color(&"panel"), CLUB_RADIUS, UiTheme.color(&"border")))
		add_child(panel)
		WikiText.block(panel, "Swatch", UiTheme.color(&"gold"), Vector2.ZERO, Vector2(SWATCH_W, 1.0))
		WikiText.label(panel, "Name", CLUB_NAME_SIZE, true, UiTheme.color(&"gold"))
		WikiText.label(panel, "Abbr", CLUB_ABBR_SIZE, false, UiTheme.color(&"dim"))
		_clubs.append(panel)
	return _clubs[index] as Panel


func _remove(index: int) -> Panel:
	while _removes.size() <= index:
		var panel := Panel.new()
		panel.name = "Remove%d" % _removes.size()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_theme_stylebox_override("panel",
			_box(UiTheme.color(&"panel_light"), REMOVE_RADIUS, UiTheme.color(&"border")))
		add_child(panel)
		var label := WikiText.label(panel, "Text", REMOVE_SIZE, true, UiTheme.color(&"soft"))
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_removes.append(panel)
	return _removes[index] as Panel


func _field_at(rect: Rect2, value: String, live: bool) -> void:
	_field.position = rect.position
	_field.size = rect.size
	_field.add_theme_stylebox_override("panel",
		_box(UiTheme.color(&"panel"), FIELD_RADIUS, UiTheme.color(&"gold")))
	_search.text = value if value != "" else "SEARCH CLUBS"
	_search.position = Vector2(12.0, 0.0)
	_search.size = Vector2(maxf(rect.size.x - 24.0, 0.0), rect.size.y)
	_search.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_search.add_theme_font_size_override("font_size", ChromeDensity.read_size(SEARCH_SIZE))
	WikiText.fill_color(_search,
		UiTheme.color(&"text") if value != "" else UiTheme.color(&"dim"))
	_caret.visible = live
	if live:
		var px: int = ChromeDensity.read_size(SEARCH_SIZE)
		var typed_w: float = UiTheme.bold().get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT,
			-1, px).x
		_caret.position = Vector2(minf(12.0 + typed_w, maxf(rect.size.x - 8.0, 0.0)), 9.0)
		_caret.size = Vector2(2.0, maxf(rect.size.y - 18.0, 0.0))


func _result_at(panel: Panel, rect: Rect2, club: Dictionary) -> void:
	panel.visible = true
	panel.position = rect.position
	panel.size = rect.size
	_swatch(panel, rect, club)
	var name := panel.get_node("Name") as Label
	WikiText.fill(name, str(club["name"]), Vector2(NAME_INSET, rect.size.y * 0.5 + 5.0),
		maxf(rect.size.x - NAME_INSET - RESULT_DOOR_W, 0.0))
	var door := panel.get_node("Door") as Label
	WikiText.right(door, "ADD  +", rect.size.x - 12.0, rect.size.y * 0.5 + 4.0)


func _club_at(panel: Panel, rect: Rect2, club: Dictionary) -> void:
	panel.visible = true
	panel.position = rect.position
	panel.size = rect.size
	_swatch(panel, rect, club)
	var name := panel.get_node("Name") as Label
	WikiText.fill(name, str(club["name"]), Vector2(NAME_INSET, rect.size.y * 0.5 + 5.0),
		maxf(rect.size.x - NAME_INSET - RESULT_DOOR_W, 0.0))
	var abbr := panel.get_node("Abbr") as Label
	WikiText.fill(abbr, str(club["abbr"]), Vector2(NAME_INSET, rect.size.y * 0.5 + 16.0),
		maxf(rect.size.x - NAME_INSET - RESULT_DOOR_W, 0.0))


func _remove_at(panel: Panel, rect: Rect2) -> void:
	panel.visible = true
	panel.position = rect.position
	panel.size = rect.size
	var label := panel.get_node("Text") as Label
	label.text = "REMOVE"
	label.position = Vector2.ZERO
	label.size = rect.size
	label.add_theme_font_size_override("font_size", ChromeDensity.read_size(REMOVE_SIZE))


func _swatch(panel: Panel, rect: Rect2, club: Dictionary) -> void:
	var stripe := panel.get_node("Swatch") as ColorRect
	stripe.color = club.get("color", UiTheme.color(&"gold"))
	stripe.position = Vector2(0.0, 4.0)
	stripe.size = Vector2(SWATCH_W, maxf(rect.size.y - 8.0, 0.0))


func _box(fill: Color, radius: int, edge: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = edge
	box.set_border_width_all(1)
	box.set_corner_radius_all(radius)
	return box


func _gold_edge() -> Color:
	var gold := UiTheme.color(&"gold")
	return Color(gold.r, gold.g, gold.b, RESULT_EDGE)
