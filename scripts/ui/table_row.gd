class_name TableRow
extends Control

const POS_SIZE := &"body"
const NUM_SIZE := &"body"
const POINTS_SIZE := &"body"
const CLUB_COMPACT := &"body"
const CLUB_WIDE := &"body"
const EMPTY_SIZE := &"caption"
const BAND_W := 4.0

var _zebra: ColorRect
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
	_zebra = ColorRect.new()
	_zebra.name = "Zebra"
	_zebra.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_zebra.visible = false
	add_child(_zebra)
	_band = ColorRect.new()
	_band.name = "Band"
	_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_band.visible = false
	add_child(_band)
	_pos = LeafText.label("Pos", POS_SIZE, HORIZONTAL_ALIGNMENT_LEFT, false)
	add_child(_pos)
	_club = LeafText.label("Club", CLUB_WIDE, HORIZONTAL_ALIGNMENT_LEFT, true)
	add_child(_club)
	_empty = LeafText.label("Empty", EMPTY_SIZE, HORIZONTAL_ALIGNMENT_LEFT, false)
	_empty.add_theme_color_override("font_color", UiTheme.color(&"dim"))
	_empty.visible = false
	add_child(_empty)


static func club_px(reading: String) -> Variant:
	return CLUB_COMPACT if reading == LeagueTableLayout.COMPACT else CLUB_WIDE


func show_row(item: Dictionary, reading: String) -> void:
	var rect: Rect2 = item["rect"]
	var origin := rect.position
	var row: Dictionary = item["row"]
	_club_id = str(row.get("club_id", ""))
	_zebra.visible = bool(item.get("zebra", false))
	if _zebra.visible:
		_zebra.color = Color(UiTheme.color(&"text"), LeagueColumns.ZEBRA_ALPHA)
		_zebra.position = Vector2.ZERO
		_zebra.size = size
	var base: float = ChromeRhythm.row_baseline(size.y, UiTheme.bold(), club_px(reading))
	var band := str(item.get("zone", ""))
	_band.visible = band != ""
	if _band.visible:
		_band.color = LeagueChrome.zone_color(band)
		_band.position = Vector2(0.0, 2.0)
		_band.size = Vector2(BAND_W, maxf(size.y - 4.0, 0.0))
	var places: Dictionary = item["places"]
	WikiText.fill(_pos, "%d" % int(row.get("position", 0)),
		Vector2(float(places["pos_x"]) - origin.x, base), 40.0)
	var club: Variant = club_px(reading)
	var bold := UiTheme.bold()
	var club_x := float(places["club_x"]) - origin.x
	var club_w := float(places["club_w"])
	var flag: Texture2D = item.get("flag", null) as Texture2D
	var gap: float = EntityLabel.flag_at(self, 0, Vector2(club_x, rect.size.y * 0.5
		- EntityLabel.icon_size(rect.size.y).y * 0.5), EntityLabel.icon_size(rect.size.y).y, flag)
	EntityLabel.settle_flags(self, 1 if flag != null else 0)
	if gap > 0.0:
		club_x += gap + 5.0
		club_w = maxf(club_w - gap - 5.0, 20.0)
	var label := LeagueColumns.club_label(row)
	var marker := str(item.get("marker", ""))
	if marker != "":
		label = "%s · %s" % [label, marker]
	var name: String = LeagueColumns.fit_name(label, bold, club, club_w)
	_club.add_theme_font_size_override("font_size", UiTypography.size(club))
	WikiText.fill_color(_club, UiTheme.color(&"gold") if bool(item.get("interested", false))
		else UiTheme.color(&"text"))
	WikiText.fill(_club, name, Vector2(club_x, base), club_w)
	var px: int = UiTypography.size(club)
	_zone = Rect2(club_x, base - float(px),
		maxf(InterestNames.width(bold, name, club), 12.0), float(px) + 4.0)
	_place_nums(row, places, base, origin, reading)
	_place_form(item, places, base, origin)


func name_zone() -> Dictionary:
	if _club_id == "" or _zone.size.x <= 0.0:
		return {}
	return {"club_id": _club_id, "rect": Rect2(position + _zone.position, _zone.size)}


func _place_nums(row: Dictionary, places: Dictionary, base: float, origin: Vector2,
		reading: String) -> void:
	var used := 0
	for col in places["cols"]:
		if bool(col.get("form", false)):
			continue
		var key := str(col["key"])
		var points := key == "points"
		var node := _num(used)
		used += 1
		var size_px: Variant = POINTS_SIZE if points else NUM_SIZE
		node.add_theme_font_override("font", UiTheme.bold() if points else UiTheme.medium())
		node.add_theme_font_size_override("font_size", UiTypography.size(size_px))
		var ink := &"text" if points or reading == LeagueTableLayout.FULL else &"soft"
		WikiText.fill_color(node, UiTheme.color(ink))
		node.visible = true
		var right_x: float = minf(float(col["right"]) - origin.x, size.x - 2.0)
		WikiText.right(node, LeagueColumns.text(row, key), right_x, base)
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
		panel.add_theme_stylebox_override("panel", BoardPool.plate(colour, 3, colour, 0))
		label.visible = true
		label.text = mark
		label.position = Vector2.ZERO
		label.size = panel.size
	_hide_pips(marks.size())


func _hide_pips(used: int) -> void:
	for i in range(used, _pips.size()):
		((_pips[i] as Dictionary)["panel"] as Panel).visible = false


func _num(index: int) -> Label:
	return WikiNodePool.borrow(_nums, self, "Num", index, func() -> Control:
		return LeafText.label("Num", NUM_SIZE, HORIZONTAL_ALIGNMENT_LEFT, false)) as Label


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
		label.add_theme_font_size_override("font_size", UiTypography.size(&"caption"))
		label.add_theme_color_override("font_color", LeagueFormColumns.MARK_INK)
		panel.add_child(label)
		add_child(panel)
		_pips.append({"panel": panel, "label": label})
	return _pips[index] as Dictionary
