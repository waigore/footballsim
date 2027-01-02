class_name InterestRows
extends RefCounted


const RESULT_NAME_SIZE := &"body"
const RESULT_DOOR_SIZE := &"caption"
const CLUB_NAME_SIZE := &"body"
const CLUB_ABBR_SIZE := &"caption"
const PLAYER_NAME_SIZE := &"body"
const PLAYER_META_SIZE := &"caption"
const PLAYER_STATUS_SIZE := &"caption"
const REMOVE_SIZE := &"caption"
const RESULT_RADIUS := 6
const CLUB_RADIUS := 6
const PLAYER_RADIUS := 6
const REMOVE_RADIUS := 5
const SWATCH_W := 3.0
const RESULT_EDGE := 0.35
const NAME_INSET := 18.0
const RESULT_DOOR_W := 60.0
const PLATE_PAD := ChromeRhythm.ROW_PAD + 1.0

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
	return UiTypography.pair(CLUB_NAME_SIZE, CLUB_ABBR_SIZE)


static func player_sizes() -> Vector2i:
	return UiTypography.pair(PLAYER_NAME_SIZE, PLAYER_META_SIZE)


static func club_height(min_h: float) -> float:
	var sizes := club_sizes()
	return ChromeRhythm.stack_pitch(min_h, PLATE_PAD,
		UiTypography.font(CLUB_NAME_SIZE), sizes.x, sizes.y, ChromeRhythm.CLEAR)


static func player_height(min_h: float) -> float:
	var sizes := player_sizes()
	return ChromeRhythm.stack_pitch(min_h, PLATE_PAD,
		UiTypography.font(PLAYER_NAME_SIZE), sizes.x, sizes.y, ChromeRhythm.CLEAR)


static func remove_height(design_h: float, touch: bool = false) -> float:
	var floor_h: float = ChromeRhythm.box_h(UiTypography.font(&"caption"), &"caption") + 10.0
	return UiChrome.tap_h(maxf(design_h, floor_h), touch)


func result_at(parent: Node, index: int, rect: Rect2, club: Dictionary,
		right_reserve: float = RESULT_DOOR_W) -> void:
	var panel := _result(parent, index)
	panel.visible = true
	panel.position = rect.position
	panel.size = rect.size
	_swatch(panel, rect, club)
	var lead := _flag_lead(panel, rect, club)
	var name := panel.get_node("Name") as Label
	var door := panel.get_node("Door") as Label
	var sizes := UiTypography.apply_pair(name, door, RESULT_NAME_SIZE, RESULT_DOOR_SIZE)
	var reserve: float = maxf(right_reserve, RESULT_DOOR_W) if not bool(club.get("followed", false)) else maxf(right_reserve, 96.0)
	WikiText.fill(name, str(club["name"]),
		Vector2(NAME_INSET + lead,
			ChromeRhythm.row_baseline(rect.size.y, UiTypography.font(RESULT_NAME_SIZE), sizes.x)),
		maxf(rect.size.x - NAME_INSET - lead - reserve, 0.0))
	if bool(club.get("followed", false)):
		door.text = ""
		door.visible = false
		return
	door.visible = true
	WikiText.right(door, "ADD  +", rect.size.x - 12.0,
		ChromeRhythm.row_baseline(rect.size.y, UiTypography.font(RESULT_DOOR_SIZE), sizes.y))


func player_result_at(parent: Node, index: int, rect: Rect2, player: Dictionary) -> void:
	var panel := _result(parent, index)
	panel.visible = true
	panel.position = rect.position
	panel.size = rect.size
	_swatch(panel, rect, player)
	var lead := _flag_lead(panel, rect, player)
	var name := panel.get_node("Name") as Label
	var door := panel.get_node("Door") as Label
	var sizes := UiTypography.apply_pair(name, door, RESULT_NAME_SIZE, RESULT_DOOR_SIZE)
	var line := "%s · %s · %s" % [str(player.get("name", "")), str(player.get("pos", "")),
		str(player.get("ovr", ""))]
	WikiText.fill(name, line,
		Vector2(NAME_INSET + lead,
			ChromeRhythm.row_baseline(rect.size.y, UiTypography.font(RESULT_NAME_SIZE), sizes.x)),
		maxf(rect.size.x - NAME_INSET - lead - RESULT_DOOR_W, 0.0))
	WikiText.right(door, "ADD  +", rect.size.x - 12.0,
		ChromeRhythm.row_baseline(rect.size.y, UiTypography.font(RESULT_DOOR_SIZE), sizes.y))


func club_at(parent: Node, index: int, rect: Rect2, club: Dictionary,
		right_reserve: float = RESULT_DOOR_W) -> void:
	var panel := _club(parent, index)
	panel.visible = true
	panel.position = rect.position
	panel.size = rect.size
	_swatch(panel, rect, club)
	var lead := _flag_lead(panel, rect, club)
	var room := maxf(rect.size.x - (NAME_INSET + lead) - right_reserve, 0.0)
	var name := panel.get_node("Name") as Label
	var abbr := panel.get_node("Abbr") as Label
	var sizes := UiTypography.apply_pair(name, abbr, CLUB_NAME_SIZE, CLUB_ABBR_SIZE)
	var bases := ChromeRhythm.stack_baselines(rect.size.y, PLATE_PAD,
		UiTypography.font(CLUB_NAME_SIZE), sizes.x, sizes.y, ChromeRhythm.CLEAR)
	WikiText.fill(name, ChromeRhythm.fit(str(club["name"]), UiTypography.font(CLUB_NAME_SIZE),
		sizes.x, room), Vector2(NAME_INSET + lead, float(bases[0])), room)
	WikiText.fill(abbr, ChromeRhythm.fit(str(club["abbr"]), UiTypography.font(CLUB_ABBR_SIZE),
		sizes.y, room), Vector2(NAME_INSET + lead, float(bases[1])), room)


func player_at(parent: Node, index: int, rect: Rect2, player: Dictionary) -> void:
	var panel := _player(parent, index)
	panel.visible = true
	panel.position = rect.position
	panel.size = rect.size
	_swatch(panel, rect, player)
	var lead := _flag_lead(panel, rect, player)
	var status := panel.get_node("Status") as Label
	var name := panel.get_node("Name") as Label
	var meta := panel.get_node("Meta") as Label
	var sizes := UiTypography.apply_pair(name, meta, PLAYER_NAME_SIZE, PLAYER_META_SIZE)
	UiTypography.apply(status, PLAYER_STATUS_SIZE)
	var bases := ChromeRhythm.stack_baselines(rect.size.y, PLATE_PAD,
		UiTypography.font(PLAYER_NAME_SIZE), sizes.x, sizes.y, ChromeRhythm.CLEAR)
	var status_size: int = UiTypography.size(PLAYER_STATUS_SIZE)
	var status_font := UiTypography.font(PLAYER_STATUS_SIZE)
	var status_text := str(player.get("status", ""))
	var status_right := rect.size.x - 100.0
	var status_room := maxf(status_right - (NAME_INSET + lead), 0.0)
	var shown_status := ChromeRhythm.fit(status_text, status_font, status_size, status_room)
	WikiText.right(status, shown_status, status_right, float(bases[0]))
	var status_w := ChromeRhythm.width(status_font, shown_status, status_size)
	var name_right := rect.size.x - 104.0
	if shown_status != "":
		name_right = status_right - status_w - 8.0
	var name_room := maxf(name_right - (NAME_INSET + lead), 0.0)
	var head := "%s · %s · %s" % [str(player.get("name", "")), str(player.get("pos", "")),
		str(player.get("ovr", ""))]
	WikiText.fill(name, ChromeRhythm.fit(head, UiTypography.font(PLAYER_NAME_SIZE), sizes.x,
		name_room), Vector2(NAME_INSET + lead, float(bases[0])), name_room)
	var tail := "%s · %s" % [str(player.get("club", "")), str(player.get("next", ""))]
	var meta_room := maxf(rect.size.x - 104.0 - (NAME_INSET + lead), 0.0)
	WikiText.fill(meta, ChromeRhythm.fit(tail, UiTypography.font(PLAYER_META_SIZE), sizes.y,
		meta_room), Vector2(NAME_INSET + lead, float(bases[1])), meta_room)


func remove_at(parent: Node, index: int, rect: Rect2) -> void:
	var panel := _remove(parent, index)
	panel.visible = true
	panel.position = rect.position
	panel.size = rect.size
	var label := panel.get_node("Text") as Label
	label.text = "REMOVE"
	label.position = Vector2.ZERO
	label.size = rect.size
	UiTypography.apply(label, REMOVE_SIZE)


func _result(parent: Node, index: int) -> Panel:
	return WikiNodePool.borrow(_results, parent, "Result", index, func() -> Control:
		var panel := _plate(RESULT_RADIUS, _gold_edge())
		WikiText.block(panel, "Swatch", UiTheme.color(&"gold"), Vector2.ZERO, Vector2(SWATCH_W, 1.0))
		WikiText.label(panel, "Name", RESULT_NAME_SIZE, true, UiTheme.color(&"text"))
		WikiText.label(panel, "Door", RESULT_DOOR_SIZE, true, UiTheme.color(&"gold"))
		return panel) as Panel


func _club(parent: Node, index: int) -> Panel:
	return WikiNodePool.borrow(_clubs, parent, "Club", index, func() -> Control:
		var panel := _plate(CLUB_RADIUS, UiTheme.color(&"border"))
		WikiText.block(panel, "Swatch", UiTheme.color(&"gold"), Vector2.ZERO, Vector2(SWATCH_W, 1.0))
		WikiText.label(panel, "Name", CLUB_NAME_SIZE, true, UiTheme.color(&"gold"))
		WikiText.label(panel, "Abbr", CLUB_ABBR_SIZE, false, UiTheme.color(&"dim"))
		return panel) as Panel


func _player(parent: Node, index: int) -> Panel:
	return WikiNodePool.borrow(_players, parent, "Player", index, func() -> Control:
		var panel := _plate(PLAYER_RADIUS, UiTheme.color(&"border"))
		WikiText.block(panel, "Swatch", UiTheme.color(&"gold"), Vector2.ZERO, Vector2(SWATCH_W, 1.0))
		WikiText.label(panel, "Name", PLAYER_NAME_SIZE, true, UiTheme.color(&"gold"))
		WikiText.label(panel, "Meta", PLAYER_META_SIZE, false, UiTheme.color(&"dim"))
		var status := WikiText.label(panel, "Status", PLAYER_STATUS_SIZE, true,
			UiTheme.color(&"gold"))
		status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		return panel) as Panel


func _remove(parent: Node, index: int) -> Panel:
	return WikiNodePool.borrow(_removes, parent, "Remove", index, func() -> Control:
		var panel := _plate(REMOVE_RADIUS, UiTheme.color(&"border"), &"panel_light")
		var label := WikiText.label(panel, "Text", REMOVE_SIZE, true, UiTheme.color(&"soft"))
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		return panel) as Panel


static func _plate(radius: int, edge: Color, fill: StringName = &"panel") -> Panel:
	var panel := Panel.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.clip_contents = true
	panel.add_theme_stylebox_override("panel",
		BoardPool.plate(UiTheme.color(fill), radius, edge))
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
