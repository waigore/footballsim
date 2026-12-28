class_name InterestRows
extends RefCounted


const RESULT_NAME_SIZE := 13
const RESULT_DOOR_SIZE := 10
const CLUB_NAME_SIZE := 13
const CLUB_ABBR_SIZE := 8
const PLAYER_NAME_SIZE := 12
const PLAYER_META_SIZE := 9
const PLAYER_STATUS_SIZE := 9
const REMOVE_SIZE := 9
const RESULT_RADIUS := 6
const CLUB_RADIUS := 6
const PLAYER_RADIUS := 6
const REMOVE_RADIUS := 5
const SWATCH_W := 3.0
const RESULT_EDGE := 0.35
const NAME_INSET := 18.0
const RESULT_DOOR_W := 60.0

var _results: Array = []
var _clubs: Array = []
var _players: Array = []
var _removes: Array = []


func controls(kind: String) -> Array:
	match kind:
		"result":
			return _results
		"club":
			return _clubs
		"player":
			return _players
		"remove":
			return _removes
	return []


static func club_sizes() -> Vector2i:
	return ChromeDensity.read_pair(CLUB_NAME_SIZE, CLUB_ABBR_SIZE)


static func player_sizes() -> Vector2i:
	return ChromeDensity.read_pair(PLAYER_NAME_SIZE, PLAYER_META_SIZE)


static func club_height(min_h: float) -> float:
	var sizes := club_sizes()
	return ChromeRhythm.stack_pitch(min_h, ChromeRhythm.ROW_PAD, UiTheme.bold(), sizes.x,
		sizes.y, ChromeRhythm.CLEAR)


static func player_height(min_h: float) -> float:
	var sizes := player_sizes()
	return ChromeRhythm.stack_pitch(min_h, ChromeRhythm.ROW_PAD, UiTheme.bold(), sizes.x,
		sizes.y, ChromeRhythm.CLEAR)


func result_at(parent: Node, index: int, rect: Rect2, club: Dictionary) -> void:
	var panel := _result(parent, index)
	panel.visible = true
	panel.position = rect.position
	panel.size = rect.size
	_swatch(panel, rect, club)
	var lead := _flag_lead(panel, rect, club)
	var name := panel.get_node("Name") as Label
	name.add_theme_font_size_override("font_size", ChromeDensity.read_size(RESULT_NAME_SIZE))
	WikiText.fill(name, str(club["name"]),
		Vector2(NAME_INSET + lead,
			ChromeRhythm.row_baseline(rect.size.y, UiTheme.bold(), RESULT_NAME_SIZE)),
		maxf(rect.size.x - NAME_INSET - lead - RESULT_DOOR_W, 0.0))
	var door := panel.get_node("Door") as Label
	door.add_theme_font_size_override("font_size", ChromeDensity.read_size(RESULT_DOOR_SIZE))
	WikiText.right(door, "ADD  +", rect.size.x - 12.0,
		ChromeRhythm.row_baseline(rect.size.y, UiTheme.bold(), RESULT_DOOR_SIZE))


func player_result_at(parent: Node, index: int, rect: Rect2, player: Dictionary) -> void:
	var panel := _result(parent, index)
	panel.visible = true
	panel.position = rect.position
	panel.size = rect.size
	_swatch(panel, rect, player)
	var lead := _flag_lead(panel, rect, player)
	var name := panel.get_node("Name") as Label
	name.add_theme_font_size_override("font_size", ChromeDensity.read_size(RESULT_NAME_SIZE))
	var line := "%s · %s · %s" % [str(player.get("name", "")), str(player.get("pos", "")),
		str(player.get("ovr", ""))]
	WikiText.fill(name, line,
		Vector2(NAME_INSET + lead,
			ChromeRhythm.row_baseline(rect.size.y, UiTheme.bold(), RESULT_NAME_SIZE)),
		maxf(rect.size.x - NAME_INSET - lead - RESULT_DOOR_W, 0.0))
	var door := panel.get_node("Door") as Label
	door.add_theme_font_size_override("font_size", ChromeDensity.read_size(RESULT_DOOR_SIZE))
	WikiText.right(door, "ADD  +", rect.size.x - 12.0,
		ChromeRhythm.row_baseline(rect.size.y, UiTheme.bold(), RESULT_DOOR_SIZE))


func club_at(parent: Node, index: int, rect: Rect2, club: Dictionary,
		right_reserve: float = RESULT_DOOR_W) -> void:
	var panel := _club(parent, index)
	panel.visible = true
	panel.position = rect.position
	panel.size = rect.size
	_swatch(panel, rect, club)
	var lead := _flag_lead(panel, rect, club)
	var sizes := club_sizes()
	var bases := ChromeRhythm.stack_baselines(rect.size.y, ChromeRhythm.ROW_PAD,
		UiTheme.bold(), sizes.x, sizes.y, ChromeRhythm.CLEAR)
	var room := maxf(rect.size.x - (NAME_INSET + lead) - right_reserve, 0.0)
	var name := panel.get_node("Name") as Label
	name.add_theme_font_size_override("font_size", sizes.x)
	WikiText.fill(name, ChromeRhythm.fit(str(club["name"]), UiTheme.bold(), sizes.x, room),
		Vector2(NAME_INSET + lead, float(bases[0])), room)
	var abbr := panel.get_node("Abbr") as Label
	abbr.add_theme_font_size_override("font_size", sizes.y)
	WikiText.fill(abbr, ChromeRhythm.fit(str(club["abbr"]), UiTheme.medium(), sizes.y, room),
		Vector2(NAME_INSET + lead, float(bases[1])), room)


func player_at(parent: Node, index: int, rect: Rect2, player: Dictionary) -> void:
	var panel := _player(parent, index)
	panel.visible = true
	panel.position = rect.position
	panel.size = rect.size
	_swatch(panel, rect, player)
	var lead := _flag_lead(panel, rect, player)
	var sizes := player_sizes()
	var bases := ChromeRhythm.stack_baselines(rect.size.y, ChromeRhythm.ROW_PAD,
		UiTheme.bold(), sizes.x, sizes.y, ChromeRhythm.CLEAR)
	var status := panel.get_node("Status") as Label
	status.add_theme_font_size_override("font_size", sizes.y)
	var status_text := str(player.get("status", ""))
	var status_right := rect.size.x - 100.0
	var status_room := maxf(status_right - (NAME_INSET + lead), 0.0)
	var shown_status := ChromeRhythm.fit(status_text, UiTheme.bold(), sizes.y, status_room)
	WikiText.right(status, shown_status, status_right, float(bases[0]))
	var status_w := ChromeRhythm.width(UiTheme.bold(), shown_status, sizes.y)
	var name_right := rect.size.x - 104.0
	if shown_status != "":
		name_right = status_right - status_w - 8.0
	var name_room := maxf(name_right - (NAME_INSET + lead), 0.0)
	var name := panel.get_node("Name") as Label
	name.add_theme_font_size_override("font_size", sizes.x)
	var head := "%s · %s · %s" % [str(player.get("name", "")), str(player.get("pos", "")),
		str(player.get("ovr", ""))]
	WikiText.fill(name, ChromeRhythm.fit(head, UiTheme.bold(), sizes.x, name_room),
		Vector2(NAME_INSET + lead, float(bases[0])), name_room)
	var meta := panel.get_node("Meta") as Label
	meta.add_theme_font_size_override("font_size", sizes.y)
	var tail := "%s · %s" % [str(player.get("club", "")), str(player.get("next", ""))]
	var meta_room := maxf(rect.size.x - 104.0 - (NAME_INSET + lead), 0.0)
	WikiText.fill(meta, ChromeRhythm.fit(tail, UiTheme.medium(), sizes.y, meta_room),
		Vector2(NAME_INSET + lead, float(bases[1])), meta_room)


func remove_at(parent: Node, index: int, rect: Rect2) -> void:
	var panel := _remove(parent, index)
	panel.visible = true
	panel.position = rect.position
	panel.size = rect.size
	var label := panel.get_node("Text") as Label
	label.text = "REMOVE"
	label.position = Vector2.ZERO
	label.size = rect.size
	label.add_theme_font_size_override("font_size", ChromeDensity.read_size(REMOVE_SIZE))


func _result(parent: Node, index: int) -> Panel:
	while _results.size() <= index:
		var panel := _plate(parent, "Result%d" % _results.size(), RESULT_RADIUS, _gold_edge())
		WikiText.block(panel, "Swatch", UiTheme.color(&"gold"), Vector2.ZERO, Vector2(SWATCH_W, 1.0))
		WikiText.label(panel, "Name", RESULT_NAME_SIZE, true, UiTheme.color(&"text"))
		WikiText.label(panel, "Door", RESULT_DOOR_SIZE, true, UiTheme.color(&"gold"))
		_results.append(panel)
	return _results[index] as Panel


func _club(parent: Node, index: int) -> Panel:
	while _clubs.size() <= index:
		var panel := _plate(parent, "Club%d" % _clubs.size(), CLUB_RADIUS,
			UiTheme.color(&"border"))
		WikiText.block(panel, "Swatch", UiTheme.color(&"gold"), Vector2.ZERO, Vector2(SWATCH_W, 1.0))
		WikiText.label(panel, "Name", CLUB_NAME_SIZE, true, UiTheme.color(&"gold"))
		WikiText.label(panel, "Abbr", CLUB_ABBR_SIZE, false, UiTheme.color(&"dim"))
		_clubs.append(panel)
	return _clubs[index] as Panel


func _player(parent: Node, index: int) -> Panel:
	while _players.size() <= index:
		var panel := _plate(parent, "Player%d" % _players.size(), PLAYER_RADIUS,
			UiTheme.color(&"border"))
		WikiText.block(panel, "Swatch", UiTheme.color(&"gold"), Vector2.ZERO, Vector2(SWATCH_W, 1.0))
		WikiText.label(panel, "Name", PLAYER_NAME_SIZE, true, UiTheme.color(&"gold"))
		WikiText.label(panel, "Meta", PLAYER_META_SIZE, false, UiTheme.color(&"dim"))
		var status := WikiText.label(panel, "Status", PLAYER_STATUS_SIZE, true,
			UiTheme.color(&"gold"))
		status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_players.append(panel)
	return _players[index] as Panel


func _remove(parent: Node, index: int) -> Panel:
	while _removes.size() <= index:
		var panel := _plate(parent, "Remove%d" % _removes.size(), REMOVE_RADIUS,
			UiTheme.color(&"border"), &"panel_light")
		var label := WikiText.label(panel, "Text", REMOVE_SIZE, true, UiTheme.color(&"soft"))
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_removes.append(panel)
	return _removes[index] as Panel


static func _plate(parent: Node, node_name: String, radius: int, edge: Color,
		fill: StringName = &"panel") -> Panel:
	var panel := Panel.new()
	panel.name = node_name
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel",
		BoardPool.plate(UiTheme.color(fill), radius, edge))
	parent.add_child(panel)
	return panel


func _flag_lead(panel: Panel, rect: Rect2, row: Dictionary) -> float:
	var club_id := str(row.get("club_id", ""))
	var flag: Texture2D = EntityLabel.club_flag(club_id) if club_id != "" \
		else EntityLabel.club_flag(str(row.get("id", "")))
	var box := EntityLabel.icon_size(rect.size.y)
	var lead: float = EntityLabel.flag_at(panel, 0, Vector2(NAME_INSET,
		rect.size.y * 0.5 - box.y * 0.5), box.y, flag)
	EntityLabel.settle_flags(panel, 1 if flag != null else 0)
	return lead + (6.0 if lead > 0.0 else 0.0)


func _swatch(panel: Panel, rect: Rect2, row: Dictionary) -> void:
	var stripe := panel.get_node("Swatch") as ColorRect
	stripe.color = row.get("color", UiTheme.color(&"gold"))
	stripe.position = Vector2(0.0, 4.0)
	stripe.size = Vector2(SWATCH_W, maxf(rect.size.y - 8.0, 0.0))


static func _gold_edge() -> Color:
	var gold := UiTheme.color(&"gold")
	return Color(gold.r, gold.g, gold.b, RESULT_EDGE)
