class_name RulesBoard
extends Control


const ROW_RADIUS := 7
const CHIP_RADIUS := 6
const DOOR_RADIUS := 7
const POS_SIZE := 10
const CLUB_SIZE := 11
const DEST_SIZE := 10
const WHY_SIZE := 9
const TAG_SIZE := 8
const CHIP_SIZE := 10
const CAPTION_SIZE := 10
const NOTE_SIZE := 10
const HEAD_SIZE := 11
const BAND_W := 3.0
const INSET := 12.0
const POS_X := 12.0
const CLUB_X := 34.0

var _rows: Array = []
var _heads: Array = []
var _chips: Array = []
var _doors: Array = []
var _captions: Array = []
var _notes: Array = []
var _flags := 0
var _zones: Array = []
var _head_y := 0.0


func _init() -> void:
	name = "RulesBoard"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	set_anchors_preset(Control.PRESET_TOP_LEFT)


func settle(items: Array) -> void:
	var rows := 0
	var heads := 0
	var chips := 0
	var doors := 0
	var captions := 0
	var notes := 0
	_flags = 0
	_zones = []
	for item in items:
		if bool(item.get("pinned", false)):
			continue
		var rect: Rect2 = item["rect"]
		match str(item.get("kind", "")):
			"rules_head":
				_head_at(_head(heads), rect)
				heads += 1
			"rules_row":
				_row_at(_row(rows, rect.size.y), rect, item)
				rows += 1
			"chip", "choice":
				BoardPool.chip_at(BoardPool.chip(_chips, self, chips, CHIP_SIZE, &"soft"), rect,
					str(item.get("label", "")), bool(item.get("selected", false)), CHIP_RADIUS)
				chips += 1
			"button", "door":
				_door_at(_door(doors), rect, item)
				doors += 1
			"caption":
				var caption := BoardPool.leaf(_captions, self, captions, "Caption", CAPTION_SIZE,
					true, &"dim")
				captions += 1
				WikiText.fill(caption, str(item.get("label", "")),
					Vector2(rect.position.x, rect.position.y + 13.0), rect.size.x)
			"note", "empty":
				var note := BoardPool.leaf(_notes, self, notes, "Note", NOTE_SIZE, false, &"soft")
				notes += 1
				WikiText.fill(note, str(item.get("label", "")),
					Vector2(rect.position.x, rect.position.y + 13.0), rect.size.x)
	EntityLabel.settle_flags(self, _flags)
	BoardPool.hide_tail(_chips, chips)
	BoardPool.hide_tail(_doors, doors)
	BoardPool.hide_tail(_captions, captions)
	BoardPool.hide_tail(_notes, notes)
	for index in range(rows, _rows.size()):
		(_rows[index] as Dictionary)["panel"].visible = false
	for index in range(heads, _heads.size()):
		(_heads[index] as Dictionary)["panel"].visible = false


func name_zones() -> Array:
	return _zones.duplicate()


func chip_labels() -> Array:
	var out: Array = []
	for panel in _chips:
		var node := panel as Panel
		if node == null or not node.visible:
			continue
		for child in node.get_children():
			if child is Label:
				out.append((child as Label).text)
	return out


func door_labels() -> Array:
	var out: Array = []
	for panel in _doors:
		var node := panel as Panel
		if node == null or not node.visible:
			continue
		for child in node.get_children():
			if child is Label:
				out.append((child as Label).text)
	return out


func head_labels() -> Array:
	for head in _heads:
		var panel: Panel = head["panel"]
		if not panel.visible:
			continue
		var out: Array = []
		for key in ["pos", "club", "dest"]:
			var label: Label = head[key]
			if label.visible:
				out.append(label.text)
		return out
	return []


func head_rect() -> Rect2:
	for head in _heads:
		var panel: Panel = head["panel"]
		if panel.visible:
			return Rect2(panel.position, panel.size)
	return Rect2()


var _head_rect := Rect2()


func sync_sticky(scroll: float, _hscroll: float) -> void:
	for head in _heads:
		var panel: Panel = head["panel"]
		if not panel.visible:
			continue
		_place_head(head, Rect2(_head_rect.position + Vector2(0.0, scroll), _head_rect.size))


func _row(index: int, height: float) -> Dictionary:
	while _rows.size() <= index:
		var panel := Panel.new()
		panel.name = "Row%d" % _rows.size()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(panel)
		var band := ColorRect.new()
		band.name = "Band"
		band.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(band)
		_rows.append({
			"panel": panel,
			"band": band,
			"pos": WikiText.label(panel, "Pos", POS_SIZE, false, UiTheme.color(&"dim")),
			"club": WikiText.label(panel, "Club", CLUB_SIZE, true, UiTheme.color(&"text")),
			"dest": WikiText.label(panel, "Dest", DEST_SIZE, true, UiTheme.color(&"gold")),
			"why": WikiText.label(panel, "Why", WHY_SIZE, false, UiTheme.color(&"dim")),
			"tag": WikiText.label(panel, "Tag", TAG_SIZE, true, UiTheme.color(&"soft")),
			"height": height,
		})
	return _rows[index] as Dictionary


func _row_at(row: Dictionary, rect: Rect2, item: Dictionary) -> void:
	var entry: Dictionary = item.get("row", {})
	var panel: Panel = row["panel"]
	panel.visible = true
	panel.position = rect.position
	panel.size = rect.size
	var focused := bool(item.get("focused", false))
	var edge: Color = UiTheme.color(&"gold") if focused else UiTheme.color(&"border")
	var fill: Color = UiTheme.color(&"panel_light") if focused else UiTheme.color(&"panel")
	panel.add_theme_stylebox_override("panel", BoardPool.plate(fill, ROW_RADIUS, edge))
	var band: ColorRect = row["band"]
	var colour := LeagueChrome.zone_color(str(entry.get("band", "")))
	band.color = colour
	band.position = Vector2(0.0, 3.0)
	band.size = Vector2(BAND_W, maxf(rect.size.y - 6.0, 0.0))
	var bold := UiTheme.bold()
	var top_base: float = 20.0
	var low_base: float = rect.size.y - 9.0
	WikiText.fill(row["pos"] as Label, "%d" % int(entry.get("position", 0)),
		Vector2(POS_X, top_base), 26.0)
	var flag: Texture2D = item.get("flag", null) as Texture2D
	var club_x := CLUB_X
	var club_w: float = rect.size.x - CLUB_X - 150.0
	var gap: float = EntityLabel.flag_at(self, _flags, Vector2(club_x, 8.0),
		EntityLabel.icon_size(rect.size.y).y, flag)
	_flags += 1
	if gap > 0.0:
		club_x += gap + 5.0
		club_w = maxf(club_w - gap - 5.0, 40.0)
	var club_name := str(entry.get("club_name", entry.get("name", "")))
	var shown: String = LeagueColumns.fit_name(club_name, bold, CLUB_SIZE, club_w)
	WikiText.fill(row["club"] as Label, shown, Vector2(club_x, top_base), club_w)
	WikiText.fill_color(row["club"] as Label,
		UiTheme.color(&"gold") if focused else UiTheme.color(&"text"))
	_zones.append({"club_id": str(entry.get("club_id", "")),
		"rect": Rect2(rect.position.x + club_x, rect.position.y + 8.0,
			maxf(InterestNames.width(bold, shown, CLUB_SIZE), 12.0), 18.0)})
	WikiText.right(row["dest"] as Label, str(entry.get("destination", "")),
		rect.size.x - INSET, top_base)
	WikiText.fill_color(row["dest"] as Label, colour)
	WikiText.fill(row["why"] as Label, str(entry.get("reason", "")),
		Vector2(CLUB_X, low_base), maxf(rect.size.x - CLUB_X - 96.0, 40.0))
	var tag := "PROVISIONAL" if bool(entry.get("provisional", false)) else ""
	if int(entry.get("position", 0)) == 0:
		tag = ""
	WikiText.right(row["tag"] as Label, tag, rect.size.x - INSET, low_base)


func _head(index: int) -> Dictionary:
	while _heads.size() <= index:
		var panel := Panel.new()
		panel.name = "Head%d" % _heads.size()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(panel)
		var pos := WikiText.label(self, "HeadPos%d" % _heads.size(), HEAD_SIZE, true,
			UiTheme.color(&"soft"))
		var club := WikiText.label(self, "HeadClub%d" % _heads.size(), HEAD_SIZE, true,
			UiTheme.color(&"soft"))
		var dest := WikiText.label(self, "HeadDest%d" % _heads.size(), HEAD_SIZE, true,
			UiTheme.color(&"soft"))
		panel.z_index = 1
		pos.z_index = 2
		club.z_index = 2
		dest.z_index = 2
		_heads.append({"panel": panel, "pos": pos, "club": club, "dest": dest})
	return _heads[index] as Dictionary


func _head_at(head: Dictionary, rect: Rect2) -> void:
	_head_rect = rect
	_place_head(head, rect)


func _place_head(head: Dictionary, rect: Rect2) -> void:
	var panel: Panel = head["panel"]
	panel.visible = true
	panel.position = rect.position
	panel.size = rect.size
	_head_y = rect.position.y
	panel.add_theme_stylebox_override("panel",
		BoardPool.plate(UiTheme.color(&"panel"), 4, UiTheme.color(&"border")))
	var base := rect.position.y + rect.size.y - 6.0
	WikiText.fill(head["pos"] as Label, "#", Vector2(rect.position.x + POS_X, base), 26.0)
	WikiText.fill(head["club"] as Label, "CLUB", Vector2(rect.position.x + CLUB_X, base), 160.0)
	WikiText.right(head["dest"] as Label, "PROJECTED DESTINATION",
		rect.end.x - INSET, base)


func _door(index: int) -> Panel:
	while _doors.size() <= index:
		var panel := Panel.new()
		panel.name = "Door%d" % _doors.size()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var label := WikiText.label(panel, "Text", 15, true, UiTheme.color(&"ink"))
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		add_child(panel)
		_doors.append(panel)
	return _doors[index] as Panel


func _door_at(panel: Panel, rect: Rect2, item: Dictionary) -> void:
	panel.visible = true
	panel.position = rect.position
	panel.size = rect.size
	var primary := bool(item.get("primary", false))
	panel.add_theme_stylebox_override("panel", BoardPool.plate(
		UiTheme.color(&"gold") if primary else UiTheme.color(&"panel_light"), DOOR_RADIUS,
		UiTheme.color(&"gold") if primary else UiTheme.color(&"border")))
	var label := panel.get_node("Text") as Label
	label.text = str(item.get("label", ""))
	label.position = Vector2.ZERO
	label.size = rect.size
	WikiText.fill_color(label, UiTheme.color(&"ink") if primary else UiTheme.color(&"text"))
