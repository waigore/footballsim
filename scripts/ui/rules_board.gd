class_name RulesBoard
extends Control


const ROW_RADIUS := 7
const CHIP_RADIUS := 6
const POS_SIZE := &"caption"
const CLUB_SIZE := &"label"
const DEST_SIZE := &"label"
const WHY_SIZE := &"caption"
const TAG_SIZE := &"label"
const CHIP_SIZE := &"label"
const CAPTION_SIZE := &"section"
const NOTE_SIZE := &"caption"
const HEAD_SIZE := &"label"
const BAND_W := 3.0
const INSET := 12.0
const MARK_X := 10.0
const POS_X := 26.0
const CLUB_X := 46.0

var _rows: Array = []
var _heads: Array = []
var _chips: Array = []
var _captions: Array = []
var _notes: Array = []
var _flags := 0
var _zones: Array = []
var _head_y := 0.0
var _sticky_hidden: Array = []


func _init() -> void:
	name = "RulesBoard"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	set_anchors_preset(Control.PRESET_TOP_LEFT)


static func row_span() -> float:
	var top_box: float = maxf(ChromeRhythm.box_h(UiTypography.font(CLUB_SIZE), CLUB_SIZE),
		maxf(ChromeRhythm.box_h(UiTypography.font(POS_SIZE), POS_SIZE),
			ChromeRhythm.box_h(UiTypography.font(DEST_SIZE), DEST_SIZE)))
	var low_box: float = maxf(ChromeRhythm.box_h(UiTypography.font(TAG_SIZE), TAG_SIZE),
		ChromeRhythm.box_h(UiTypography.font(WHY_SIZE), WHY_SIZE))
	return top_box + ChromeRhythm.CLEAR + low_box


static func row_pitch(design_h: float) -> float:
	return maxf(design_h, row_span() + (ChromeRhythm.INSET_Y + 1.0) * 2.0 + 2.0)


static func row_bases(rect_h: float) -> Array:
	var top_font: Font = UiTypography.font(CLUB_SIZE)
	var low_font: Font = UiTypography.font(WHY_SIZE)
	var top_box: float = maxf(ChromeRhythm.box_h(top_font, CLUB_SIZE),
		maxf(ChromeRhythm.box_h(UiTypography.font(POS_SIZE), POS_SIZE),
			ChromeRhythm.box_h(UiTypography.font(DEST_SIZE), DEST_SIZE)))
	var low_asc: float = maxf(ChromeRhythm.ascent(UiTypography.font(TAG_SIZE), TAG_SIZE),
		ChromeRhythm.ascent(low_font, WHY_SIZE))
	var top: float = maxf((rect_h - row_span()) * 0.5, ChromeRhythm.INSET_Y + 1.0)
	return [top + ChromeRhythm.ascent(top_font, CLUB_SIZE),
		top + top_box + ChromeRhythm.CLEAR + low_asc]


static func caption_pitch(design_h: float) -> float:
	return maxf(design_h, ChromeRhythm.box_h(UiTypography.font(CAPTION_SIZE), CAPTION_SIZE) \
		+ ChromeRhythm.ROW_PAD + 6.0)


static func caption_height() -> float:
	return ChromeRhythm.box_h(UiTypography.font(CAPTION_SIZE), CAPTION_SIZE) \
		+ ChromeRhythm.ROW_PAD


static func note_height() -> float:
	return ChromeRhythm.box_h(UiTypography.font(NOTE_SIZE), NOTE_SIZE) + 3.0


static func head_pitch(design_h: float) -> float:
	return maxf(design_h, ChromeRhythm.box_h(UiTypography.font(HEAD_SIZE), HEAD_SIZE) \
		+ ChromeRhythm.CLEAR)


static func head_base(rect_h: float) -> float:
	var font: Font = UiTypography.font(HEAD_SIZE)
	var box: float = ChromeRhythm.box_h(font, HEAD_SIZE)
	return maxf((rect_h - box) * 0.5, ChromeRhythm.INSET_Y) + ChromeRhythm.ascent(font, HEAD_SIZE)


func settle(items: Array) -> void:
	var rows := 0
	var heads := 0
	var chips := 0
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
					str(item.get("label", "")), bool(item.get("selected", false)), CHIP_RADIUS,
					bool(item.get("disabled", false)))
				chips += 1
			"caption":
				var caption := BoardPool.leaf(_captions, self, captions, "Caption", CAPTION_SIZE,
					true, &"dim")
				captions += 1
				WikiText.fill(caption, str(item.get("label", "")),
					Vector2(rect.position.x, rect.position.y
						+ ChromeRhythm.ascent(UiTypography.font(CAPTION_SIZE), CAPTION_SIZE) + 2.0),
					rect.size.x)
			"note", "empty":
				var note := BoardPool.leaf(_notes, self, notes, "Note", NOTE_SIZE, false, &"soft")
				notes += 1
				WikiText.fill(note, str(item.get("label", "")),
					Vector2(rect.position.x, rect.position.y
						+ ChromeRhythm.ascent(UiTypography.font(NOTE_SIZE), NOTE_SIZE) + 2.0),
					rect.size.x)
	EntityLabel.settle_flags(self, _flags)
	BoardPool.hide_tail(_chips, chips)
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
	for node in _sticky_hidden:
		if is_instance_valid(node):
			(node as CanvasItem).visible = true
	_sticky_hidden.clear()
	var head_ink: Array = []
	for head in _heads:
		var panel: Panel = head["panel"]
		if not panel.visible:
			continue
		_place_head(head, Rect2(_head_rect.position + Vector2(0.0, scroll), _head_rect.size))
		for key in ["pos", "club", "dest"]:
			var label: Label = head[key]
			if label.visible:
				head_ink.append(_ink_rect(label))
	if scroll <= 0.0 or head_ink.is_empty():
		return
	for row in _rows:
		var panel2: Panel = row["panel"]
		if not panel2.visible:
			continue
		for key in ["pos", "club", "dest", "why", "tag"]:
			_hide_under(row[key] as Label, head_ink)
	for pool in [_captions, _notes]:
		for node in pool:
			_hide_under(node as Label, head_ink)
	for chip in _chips:
		var chip_panel := chip as Panel
		if chip_panel == null or not chip_panel.visible:
			continue
		for child in chip_panel.get_children():
			if child is Label:
				_hide_under(child as Label, head_ink)


func _ink_rect(label: Label) -> Rect2:
	var font: Font = label.get_theme_font("font")
	var fs: int = label.get_theme_font_size("font_size")
	var w: float = font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var h: float = font.get_height(fs)
	var r: Rect2 = label.get_global_rect()
	var x: float = r.position.x
	if label.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER:
		x += (r.size.x - w) * 0.5
	elif label.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT:
		x += r.size.x - w
	return Rect2(x, r.position.y, w, h)


func _hide_under(label: Label, head_ink: Array) -> void:
	if label == null or not label.visible:
		return
	var ink: Rect2 = _ink_rect(label)
	for head_rect in head_ink:
		var hit: Rect2 = ink.intersection(head_rect as Rect2)
		if hit.size.x > 1.0 and hit.size.y > 1.0:
			label.visible = false
			_sticky_hidden.append(label)
			return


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
		var mark := BoardPool.make_mark(panel)
		_rows.append({
			"panel": panel,
			"band": band,
			"mark": mark,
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
	var colour := LeagueChrome.zone_color(str(entry.get("table_zone", entry.get("band", ""))))
	band.color = colour
	band.position = Vector2(0.0, 3.0)
	band.size = Vector2(BAND_W, maxf(rect.size.y - 6.0, 0.0))
	var mark: Panel = row["mark"]
	mark.visible = true
	BoardPool.mark_at(mark, Vector2(MARK_X + BoardPool.MARK_SIZE * 0.5, rect.size.y * 0.5),
		focused)
	var bold := UiTheme.bold()
	var bases := row_bases(rect.size.y)
	var top_base: float = float(bases[0])
	var low_base: float = float(bases[1])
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
		"rect": Rect2(rect.position.x + club_x,
			rect.position.y + top_base - ChromeRhythm.ascent(bold, CLUB_SIZE),
			maxf(InterestNames.width(bold, shown, CLUB_SIZE), 12.0),
			ChromeRhythm.box_h(bold, CLUB_SIZE))})
	WikiText.right(row["dest"] as Label, str(entry.get("destination", "")),
		rect.size.x - INSET, top_base)
	WikiText.fill_color(row["dest"] as Label, colour)
	var why := str(entry.get("reason", ""))
	if bool(entry.get("passed_down", false)) and why != "":
		why += " (PASS-DOWN)"
	WikiText.fill(row["why"] as Label, why,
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
	var base := rect.position.y + head_base(rect.size.y)
	WikiText.fill(head["pos"] as Label, "#", Vector2(rect.position.x + POS_X, base), 26.0)
	WikiText.fill(head["club"] as Label, "CLUB", Vector2(rect.position.x + CLUB_X, base), 160.0)
	WikiText.right(head["dest"] as Label, "PROJECTED DESTINATION",
		rect.end.x - INSET, base)
