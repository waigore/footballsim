class_name TableRow
extends Control

const POS_SIZE := 10
const NUM_SIZE := 9
const POINTS_SIZE := 10
const CLUB_COMPACT := 12
const CLUB_WIDE := 11
const EMPTY_SIZE := 9
const BAND_W := 4.0

var _band: ColorRect
var _pos: Label
var _club: Label
var _empty: Label
var _nums: Array = []
var _pips: Array = []
var _club_id := ""
var _zone := Rect2()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	_band = ColorRect.new()
	_band.name = "Band"
	_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_band.visible = false
	add_child(_band)
	_pos = _label("Pos", POS_SIZE, false)
	add_child(_pos)
	_club = _label("Club", CLUB_WIDE, true)
	add_child(_club)
	_empty = _label("Empty", EMPTY_SIZE, false)
	_empty.add_theme_color_override("font_color", UiTheme.color(&"dim"))
	_empty.visible = false
	add_child(_empty)


func show_row(item: Dictionary, reading: String) -> void:
	var rect: Rect2 = item["rect"]
	var origin := rect.position
	var row: Dictionary = item["row"]
	_club_id = str(row.get("club_id", ""))
	var band := str(item.get("zone", ""))
	_band.visible = band != ""
	if _band.visible:
		_band.color = LeagueChrome.zone_color(band)
		_band.position = Vector2(0.0, 2.0)
		_band.size = Vector2(BAND_W, maxf(size.y - 4.0, 0.0))
	var places: Dictionary = item["places"]
	var base := size.y * 0.5 + 4.0
	WikiText.fill(_pos, "%d" % int(row.get("position", 0)),
		Vector2(float(places["pos_x"]) - origin.x, base), 40.0)
	var club_px: int = CLUB_COMPACT if reading == LeagueTableLayout.COMPACT else CLUB_WIDE
	var bold := UiTheme.bold()
	var name: String = LeagueColumns.fit_name(LeagueColumns.club_label(row), bold, club_px,
		float(places["club_w"]))
	_club.add_theme_font_size_override("font_size", ChromeDensity.read_size(club_px))
	WikiText.fill_color(_club, UiTheme.color(&"gold") if bool(item.get("interested", false))
		else UiTheme.color(&"text"))
	WikiText.fill(_club, name, Vector2(float(places["club_x"]) - origin.x, base),
		float(places["club_w"]))
	var px := ChromeDensity.read_size(club_px)
	_zone = Rect2(float(places["club_x"]) - origin.x, base - float(px),
		maxf(InterestNames.width(bold, name, club_px), 12.0), float(px) + 4.0)
	_place_nums(row, places, base, origin)
	_place_form(item, places, base, origin)


func name_zone() -> Dictionary:
	if _club_id == "" or _zone.size.x <= 0.0:
		return {}
	return {"club_id": _club_id, "rect": Rect2(position + _zone.position, _zone.size)}


func _place_nums(row: Dictionary, places: Dictionary, base: float, origin: Vector2) -> void:
	var used := 0
	for col in places["cols"]:
		if bool(col.get("form", false)):
			continue
		var key := str(col["key"])
		var points := key == "points"
		var node := _num(used)
		used += 1
		var size_px := POINTS_SIZE if points else NUM_SIZE
		node.add_theme_font_override("font", UiTheme.bold() if points else UiTheme.medium())
		node.add_theme_font_size_override("font_size", ChromeDensity.read_size(size_px))
		WikiText.fill_color(node, UiTheme.color(&"text") if points else UiTheme.color(&"soft"))
		node.visible = true
		WikiText.right(node, LeagueColumns.text(row, key), float(col["right"]) - origin.x, base)
	for i in range(used, _nums.size()):
		(_nums[i] as Label).visible = false


func _place_form(item: Dictionary, places: Dictionary, base: float, origin: Vector2) -> void:
	var col := {}
	for spec in places["cols"]:
		if bool(spec.get("form", false)):
			col = spec
	if col.is_empty():
		_empty.visible = false
		_hide_pips(0)
		return
	var right := float(col["right"]) - origin.x
	var marks: Array = item.get("form", [])
	if marks.is_empty():
		_empty.visible = true
		WikiText.right(_empty, LeagueFormColumns.EMPTY, right, base)
		_hide_pips(0)
		return
	_empty.visible = false
	var box: float = minf(size.y - 12.0, 16.0)
	var top := size.y * 0.5 - box * 0.5
	var pitch: float = LeagueFormColumns.PIP + LeagueFormColumns.GAP
	for i in range(marks.size()):
		var pip := _pip(i)
		var panel: Panel = pip["panel"]
		var label: Label = pip["label"]
		var mark := str(marks[i])
		var colour := LeagueFormColumns.mark_color(mark)
		panel.visible = true
		panel.position = Vector2(right - float(marks.size() - i) * pitch + LeagueFormColumns.GAP,
			top)
		panel.size = Vector2(LeagueFormColumns.PIP, box)
		panel.add_theme_stylebox_override("panel", _box(colour, 3, colour, 0))
		label.visible = true
		label.text = mark
		label.position = Vector2.ZERO
		label.size = panel.size
	_hide_pips(marks.size())


func _hide_pips(used: int) -> void:
	for i in range(used, _pips.size()):
		((_pips[i] as Dictionary)["panel"] as Panel).visible = false


func _num(index: int) -> Label:
	while _nums.size() <= index:
		var label := _label("Num%d" % _nums.size(), NUM_SIZE, false)
		add_child(label)
		_nums.append(label)
	return _nums[index] as Label


func _pip(index: int) -> Dictionary:
	while _pips.size() <= index:
		var panel := Panel.new()
		panel.name = "Pip%d" % _pips.size()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var label := Label.new()
		label.name = "Mark"
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.clip_text = true
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_theme_font_override("font", UiTheme.bold())
		label.add_theme_font_size_override("font_size", ChromeDensity.read_size(8))
		label.add_theme_color_override("font_color", LeagueFormColumns.MARK_INK)
		panel.add_child(label)
		add_child(panel)
		_pips.append({"panel": panel, "label": label})
	return _pips[index] as Dictionary


func _label(node_name: String, px: int, bold: bool) -> Label:
	var label := Label.new()
	label.name = node_name
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	label.clip_text = true
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", UiTheme.bold() if bold else UiTheme.medium())
	label.add_theme_font_size_override("font_size", ChromeDensity.read_size(px))
	return label


static func _box(fill: Color, radius: int, edge: Color, width: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.set_corner_radius_all(radius)
	if width > 0:
		box.border_color = edge
		box.set_border_width_all(width)
	return box
