class_name CupDrawBoard
extends Control

const POT_H := 20.0
const CHIP_SIZE := 9
const POT_SIZE := 8
const NAME_SIZE := 12
const NOTE_SIZE := 11
const SETTLED_SIZE := 10
const RISE := 5.0

var _chips: Array = []
var _pairs: Array = []
var _notes: Array = []
var _settled: Label = null


func _init() -> void:
	name = "CupDrawBoard"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	_settled = WikiText.label(self, "Settled", SETTLED_SIZE, true, UiTheme.color(&"gold"))
	_settled.visible = false


func settle(items: Array, vp: Vector2, settled := "") -> void:
	size = Vector2(maxf(vp.x, 1.0), maxf(vp.y, 1.0))
	var chips := 0
	var pairs := 0
	var notes := 0
	var pot_w := _pot_column(items)
	for item in items:
		var rect: Rect2 = item["rect"]
		match str(item.get("kind", "")):
			"pots":
				_pot_at(_chip(chips), rect, item.get("pots", []))
				chips += 1
			"note":
				_note_at(_note(notes), rect, str(item.get("label", "")))
				notes += 1
			"pair":
				_pair_at(_pair(pairs), rect, item.get("pair", {}), pot_w)
				pairs += 1
	BoardPool.hide_tail(_chips, chips)
	BoardPool.hide_tail(_pairs, pairs)
	BoardPool.hide_tail(_notes, notes)
	_settle_footer(settled)


static func zones(rect: Rect2, pair: Dictionary, pot_w: float) -> Array:
	var place := LeagueReportCompact.pair_bands(Rect2(Vector2.ZERO, rect.size), pot_w)
	var bold := UiTheme.bold()
	var px := ChromeDensity.read_size(NAME_SIZE)
	var box := EntityLabel.icon_size(rect.size.y)
	var out: Array = []
	for side in ["home", "away"]:
		var club := str(pair.get(side, ""))
		if club == "":
			continue
		var name := str(pair.get(side + "_name", ""))
		var lead: float = box.x + 5.0 if EntityLabel.club_flag(club) != null else 0.0
		var room: float = float(place[side + "_w"])
		var fitted := LeagueColumns.fit_name(name, bold, px, maxf(room - lead, 30.0))
		var width: float = InterestNames.width(bold, fitted, px)
		var x: float = float(place["home_x"]) if side == "home" \
			else float(place["away_r"]) - width - lead
		out.append({"club_id": club,
			"rect": Rect2(rect.position.x + x, rect.position.y, maxf(width + lead, 14.0),
				rect.size.y)})
	return out


static func _pot_column(items: Array) -> float:
	var med := UiTheme.medium()
	var widest := 0.0
	for item in items:
		if str(item.get("kind", "")) != "pair":
			continue
		var pair: Dictionary = item.get("pair", {})
		var text := str(pair.get("pot", ""))
		if text == "":
			continue
		widest = maxf(widest, WikiText.width(med, text, ChromeDensity.read_size(POT_SIZE)))
	if widest <= 0.0:
		return 0.0
	return widest + 16.0


func _settle_footer(line: String) -> void:
	_settled.visible = line != ""
	if line == "":
		return
	var floor_y: float = ChromeRhythm.usable_bottom(size, DisplayCaps.safe_bottom(size))
	WikiText.fill(_settled, line, Vector2(24.0, floor_y - 22.0), size.x - 48.0)


func _pot_at(root: Control, rect: Rect2, pots: Array) -> void:
	root.position = rect.position
	root.size = rect.size
	root.visible = true
	var label := root.get_node("Label") as Label
	label.add_theme_font_size_override("font_size", ChromeDensity.read_size(CHIP_SIZE))
	if pots.is_empty():
		label.visible = true
		WikiText.fill(label, "POTS",
			Vector2(0.0, ChromeRhythm.row_baseline(rect.size.y, UiTheme.bold(), CHIP_SIZE)),
			rect.size.x)
		return
	label.visible = false
	var x := 0.0
	var bold := UiTheme.bold()
	for pot in pots:
		var text := str(pot)
		var w: float = bold.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			ChromeDensity.read_size(CHIP_SIZE)).x + 20.0
		var chip := _chip_box(root, w)
		chip.position = Vector2(x, 0.0)
		chip.size = Vector2(w, POT_H)
		var chip_label := chip.get_node("Text") as Label
		chip_label.add_theme_font_size_override("font_size",
			ChromeDensity.read_size(CHIP_SIZE))
		WikiText.center(chip_label, text, w * 0.5,
			ChromeRhythm.row_baseline(POT_H, bold, CHIP_SIZE))
		x += w + 8.0


func _pair_at(row: SheetRow, rect: Rect2, pair: Dictionary, pot_w: float) -> void:
	row.show_row(rect, "", "", {"body": true, "radius": 5})
	(row.get_node("Right") as Label).visible = false
	var pot := str(pair.get("pot", ""))
	var local := Rect2(Vector2.ZERO, rect.size)
	var name_size := ChromeDensity.read_size(NAME_SIZE)
	var place := LeagueReportCompact.pair_bands(local, pot_w)
	var pot_label := row.get_node("Left") as Label
	pot_label.visible = pot != ""
	pot_label.add_theme_font_override("font", UiTheme.medium())
	pot_label.add_theme_font_size_override("font_size", ChromeDensity.read_size(POT_SIZE))
	pot_label.add_theme_color_override("font_color", UiTheme.color(&"dim"))
	WikiText.fill(pot_label, pot,
		Vector2(float(place["pot_x"]),
			ChromeRhythm.row_baseline(rect.size.y, UiTheme.medium(), POT_SIZE)),
		maxf(pot_w, 0.0))
	_name_at(row, "Home", rect, float(place["home_x"]), float(place["home_w"]),
		str(pair.get("home_name", "")), name_size, str(pair.get("home", "")), 0)
	var versus := row.get_node("Versus") as Label
	versus.add_theme_font_size_override("font_size", ChromeDensity.read_size(POT_SIZE))
	versus.visible = true
	WikiText.center(versus, "v", float(place["score_x"]),
		ChromeRhythm.row_baseline(rect.size.y, UiTheme.medium(), POT_SIZE))
	_name_at(row, "Away", rect, float(place["away_r"]) - float(place["away_w"]),
		float(place["away_w"]), str(pair.get("away_name", "")), name_size,
		str(pair.get("away", "")), 1)


func _name_at(row: SheetRow, node_name: String, rect: Rect2, x: float, room: float,
		name: String, px: int, club: String, flag_index: int) -> void:
	var label := row.get_node(node_name) as Label
	label.visible = true
	label.add_theme_font_override("font", UiTheme.bold())
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", UiTheme.color(&"text"))
	var base: float = ChromeRhythm.row_baseline(rect.size.y, UiTheme.bold(), NAME_SIZE)
	var box := EntityLabel.icon_size(rect.size.y)
	var tex: Texture2D = EntityLabel.club_flag(club)
	var lead: float = box.x + 5.0 if tex != null else 0.0
	var fitted := LeagueColumns.fit_name(name, UiTheme.bold(), ChromeDensity.read_size(NAME_SIZE),
		maxf(room - lead, 30.0))
	if node_name == "Away":
		var width: float = InterestNames.width(UiTheme.bold(), fitted,
			ChromeDensity.read_size(NAME_SIZE))
		WikiText.right(label, fitted, x + room, base)
		EntityLabel.flag_at(row, flag_index, Vector2(x + room - width - box.x - 4.0,
			rect.size.y * 0.5 - box.y * 0.5), box.y, tex)
		EntityLabel.settle_flags(row, flag_index + 1 if tex != null else flag_index)
		return
	EntityLabel.flag_at(row, flag_index, Vector2(x, rect.size.y * 0.5 - box.y * 0.5),
		box.y, tex)
	EntityLabel.settle_flags(row, flag_index + 1 if tex != null else flag_index)
	WikiText.fill(label, fitted, Vector2(x + lead, base), maxf(room - lead, 30.0))


func _note_at(label: Label, rect: Rect2, text: String) -> void:
	label.visible = true
	label.add_theme_font_size_override("font_size", ChromeDensity.read_size(NOTE_SIZE))
	WikiText.fill(label, text,
		Vector2(rect.position.x,
			rect.position.y + ChromeRhythm.row_baseline(rect.size.y, UiTheme.medium(), NOTE_SIZE)),
		rect.size.x)


func _chip(index: int) -> Control:
	while _chips.size() <= index:
		var root := Control.new()
		root.name = "Pots%d" % _chips.size()
		root.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var label := WikiText.label(root, "Label", CHIP_SIZE, true, UiTheme.color(&"dim"))
		label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		add_child(root)
		_chips.append(root)
	return _chips[index] as Control


func _chip_box(parent: Control, width: float) -> Panel:
	var panel := Panel.new()
	panel.name = "Chip%.0f" % width
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.bg_color = UiTheme.color(&"panel_light")
	box.set_corner_radius_all(4)
	box.border_color = UiTheme.color(&"border")
	box.set_border_width_all(1)
	panel.add_theme_stylebox_override("panel", box)
	parent.add_child(panel)
	var label := WikiText.label(panel, "Text", CHIP_SIZE, true, UiTheme.color(&"gold"))
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	return panel


func _pair(index: int) -> SheetRow:
	while _pairs.size() <= index:
		var row := SheetRow.new()
		row.name = "Pair%d" % _pairs.size()
		var versus := WikiText.label(row, "Versus", POT_SIZE, false, UiTheme.color(&"dim"))
		versus.visible = false
		for side in ["Home", "Away"]:
			var name_label := WikiText.label(row, side, NAME_SIZE, true, UiTheme.color(&"text"))
			name_label.visible = false
		add_child(row)
		_pairs.append(row)
	return _pairs[index] as SheetRow


func _note(index: int) -> Label:
	while _notes.size() <= index:
		var label := WikiText.label(self, "Note%d" % _notes.size(), NOTE_SIZE, false,
			UiTheme.color(&"soft"))
		label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		_notes.append(label)
	return _notes[index] as Label
