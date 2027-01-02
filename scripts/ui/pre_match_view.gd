class_name PreMatchView
extends Control

var sheet = null
var _backdrop: ColorRect = null
var _title: Label = null
var _caption: Label = null
var _rule: ColorRect = null
var _doors: Dictionary = {}
var _sides: Array = []
var _news: Panel = null
var _news_title: Label = null
var _news_lines: Array = []
var _sub: PreMatchSubplots = null
var _geo: Dictionary = {}

func _init(host: Control) -> void:
	sheet = host
	name = "View"
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	_build()


func _build() -> void:
	_backdrop = ColorRect.new()
	_backdrop.name = "Backdrop"
	_backdrop.color = UiTheme.color(&"bg")
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_backdrop)

	_rule = ColorRect.new()
	_rule.name = "Rule"
	_rule.color = UiTheme.color(&"border")
	_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rule)

	_title = LeafText.label("Title", &"subhead", HORIZONTAL_ALIGNMENT_LEFT, true)
	_title.text = "PRE-MATCH"
	_title.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	add_child(_title)

	_caption = LeafText.label("Caption", &"caption", HORIZONTAL_ALIGNMENT_RIGHT, true)
	_caption.add_theme_color_override("font_color", UiTheme.color(&"dim"))
	add_child(_caption)

	for which in [0, 1]:
		var side := PreMatchSide.new(sheet, which)
		add_child(side)
		_sides.append(side)

	_news = Panel.new()
	_news.name = "News"
	_news.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var news_box := UiTheme.box(&"Panel", &"panel_light")
	if news_box != null:
		news_box.set_corner_radius_all(6)
		news_box.border_color = Color(1.0, 1.0, 1.0, 0.10)
		_news.add_theme_stylebox_override("panel", news_box)
	add_child(_news)
	_news_title = LeafText.label("NewsTitle", &"caption", HORIZONTAL_ALIGNMENT_LEFT, true)
	_news_title.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	add_child(_news_title)
	for i in range(PreMatchGeometry.NEWS_LINES):
		var line := LeafText.label("NewsLine%d" % i, &"label", HORIZONTAL_ALIGNMENT_LEFT, false)
		line.add_theme_color_override("font_color", UiTheme.color(&"text"))
		add_child(line)
		_news_lines.append(line)

	_sub = PreMatchSubplots.new()
	_sub.name = "Subplots"
	add_child(_sub)

	for id in ["back", "kick", "skip"]:
		var door := PickerDoor.new()
		door.name = "Door_" + id
		add_child(door)
		_doors[id] = door


func layout(vp: Vector2) -> Dictionary:
	size = vp
	position = Vector2.ZERO
	var items: Array = (sheet.view.get("narrative", {}) as Dictionary).get("subplots", [])
	var plan_h: float = PreMatchSubplots.height(vp, bool(sheet.touch), items)
	_geo = PreMatchGeometry.geometry(vp, bool(sheet.touch), _offers_skip(), plan_h,
		str((sheet.view.get("news", {}) as Dictionary).get("title", "")))
	_backdrop.position = Vector2.ZERO
	_backdrop.size = vp
	_place_header(vp)
	_place_doors(vp)
	var rows := int(_geo.get("rows", PreMatchGeometry.ROWS_MAX))
	for side in _sides:
		(side as PreMatchSide).data = sheet.view
		(side as PreMatchSide).touch = bool(sheet.touch)
	(_sides[0] as PreMatchSide).settle(
		_geo["home_pitch"], _geo["home_out"], _geo["home_quote"], rows
	)
	(_sides[1] as PreMatchSide).settle(
		_geo["away_pitch"], _geo["away_out"], _geo["away_quote"], rows
	)
	_place_news(_geo)
	_sub.settle(_geo["subplots"], items, bool(sheet.touch), vp)
	_entity_doors()
	return _geo


func _entity_doors() -> void:
	var doors := []
	doors.append_array(_geo.get("buttons", []) as Array)
	sheet.names.clear()
	var header_zones: Array = []
	for i in range(_sides.size()):
		var key := "home" if i == 0 else "away"
		var team: Dictionary = sheet.view.get(key, {})
		var pitch: Rect2 = _geo.get(key + "_pitch", Rect2())
		var club := str(team.get("id", ""))
		if club != "":
			var door_h: float = PreMatchGeometry.club_door_h(bool(sheet.touch))
			var door := Rect2(pitch.position.x + 4.0, pitch.position.y - door_h,
				maxf(pitch.size.x - 8.0, 40.0), door_h)
			doors.append({"id": EntityLabel.club_door(club), "rect": door})
			header_zones.append({"rect": door, "club": club})
		var side := _sides[i] as PreMatchSide
		for zone in side.player_zones():
			doors.append({"id": EntityLabel.player_door(str(zone["player_id"])),
				"rect": zone["rect"]})
			sheet.names.add_player(zone["rect"] as Rect2, str(zone["player_id"]))
		for zone in side.out_zones:
			sheet.names.add_player(zone["rect"] as Rect2, str(zone["player_id"]))
	for raw in _sub.zones:
		var zone: Dictionary = raw
		var kind := str(zone.get("kind", ""))
		var id := str(zone.get("id", ""))
		var rect: Rect2 = zone.get("rect", Rect2())
		if id == "" or rect.size.x <= 0.0:
			continue
		if kind == "player":
			doors.append({"id": EntityLabel.player_door(id), "rect": rect})
			sheet.names.add_player(rect, id)
		elif kind == "club":
			doors.append({"id": EntityLabel.club_door(id), "rect": rect})
			sheet.names.add(rect, id)
	for raw in header_zones:
		var zone: Dictionary = raw
		sheet.names.add(zone["rect"] as Rect2, str(zone["club"]))
	_geo["buttons"] = doors


func _kicker() -> String:
	var caption := str(sheet.view.get("caption", ""))
	var when := str(sheet.view.get("date_label", ""))
	var time := str(sheet.view.get("time", ""))
	if time != "":
		when = when + " · " + time if when != "" else time
	return caption if when == "" else caption + " · " + when


func _offers_skip() -> bool:
	return bool(sheet.view.get("skip", false))


func _doors_left(vp: Vector2) -> float:
	var touch := bool(sheet.touch)
	if _offers_skip():
		return PreMatchGeometry.skip_rect(vp, touch).position.x
	return PreMatchGeometry.kick_rect(vp, touch).position.x


func _place_header(vp: Vector2) -> void:
	var bold := UiTheme.bold()
	var door_left := _doors_left(vp)
	var title_px: int = UiTypography.size(&"subhead")
	var caption_px: int = UiTypography.size(&"caption")
	var title_room: float = door_left - 12.0 - 136.0
	var full := "PRE-MATCH"
	var full_w: float = bold.get_string_size(full, HORIZONTAL_ALIGNMENT_LEFT, -1, title_px).x
	var title := ""
	var title_w := 0.0
	if title_room >= full_w:
		title = full
		title_w = full_w
	elif title_room >= 40.0:
		title = LeagueColumns.fit_name(full, bold, &"subhead", title_room)
		title_w = bold.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_px).x
	_title.text = title
	_title.visible = title != ""
	LeafText.place(_title, Vector2(136.0, 36.0), &"subhead", title_w + 8.0)
	var title_end: float = 136.0 + title_w
	var room: float = door_left - 12.0 - title_end
	var line := ""
	if title != "" and room >= 60.0:
		line = LeagueColumns.fit_name(_kicker(), bold, &"caption", room)
	_caption.text = line
	_caption.visible = line != ""
	LeafText.place(_caption, Vector2(title_end, 34.0), &"caption", maxf(room, 0.0))
	_rule.position = Vector2(PreMatchGeometry.EDGE, PreMatchGeometry.HEADER - 8.0)
	_rule.size = Vector2(maxf(vp.x - 2.0 * PreMatchGeometry.EDGE, 0.0), 1.0)


func _place_doors(vp: Vector2) -> void:
	_place_door("back", LeagueExtra.back_rect(bool(sheet.touch)), "‹  BACK",
		PickerDoor.PLAIN, &"body")
	_place_door("kick", rect_for("kick"), str(sheet.view.get("kick", "KICK OFF")),
		PickerDoor.PRIMARY, &"subhead")
	if _offers_skip():
		_place_door("skip", rect_for("skip"), "SKIP", PickerDoor.PLAIN, &"body")
	else:
		(_doors["skip"] as PickerDoor).visible = false


func _place_door(id: String, rect: Rect2, label: String, mode: String, role: StringName) -> void:
	var door: PickerDoor = _doors[id]
	door.position = rect.position
	door.size = rect.size
	door.visible = true
	door.setup(label, mode, role)


func _place_news(geo: Dictionary) -> void:
	var rect: Rect2 = geo["news"]
	_news.position = rect.position
	_news.size = rect.size
	var title := str((sheet.view.get("news", {}) as Dictionary).get("title", ""))
	_news_title.text = PreMatchGeometry.NEWS_PREFIX + title
	var title_px := PreMatchGeometry.news_title_px()
	var line_px := PreMatchGeometry.news_line_px()
	var title_w := PreMatchGeometry.news_title_w(title)
	var title_base := rect.position.y + PreMatchGeometry.NEWS_PAD_Y \
		+ ChromeRhythm.ascent(UiTheme.bold(), &"caption")
	LeafText.place(
		_news_title,
		Vector2(rect.position.x + PreMatchGeometry.NEWS_PAD_X, title_base),
		title_px,
		maxf(rect.size.x - PreMatchGeometry.NEWS_PAD_X * 2.0, 0.0)
	)
	var stacked := PreMatchGeometry.news_stacked(rect, title)
	var body_x := rect.position.x + PreMatchGeometry.NEWS_PAD_X
	var body_base := rect.position.y + PreMatchGeometry.NEWS_PAD_Y \
		+ ChromeRhythm.ascent(UiTheme.medium(), &"label")
	if stacked:
		body_base = title_base + PreMatchGeometry.news_title_box() \
			- ChromeRhythm.ascent(UiTheme.bold(), &"caption") \
			+ PreMatchGeometry.NEWS_STACK_GAP \
			+ ChromeRhythm.ascent(UiTheme.medium(), &"label")
	else:
		body_x = rect.position.x + PreMatchGeometry.NEWS_PAD_X + title_w \
			+ PreMatchGeometry.NEWS_TITLE_GAP
	var line_room := maxf(rect.end.x - body_x - PreMatchGeometry.NEWS_PAD_X, 0.0)
	var line_step := PreMatchGeometry.news_line_box()
	var lines := PreMatchGeometry.wrap_text(_news_body(), line_room,
		PreMatchGeometry.NEWS_LINES, line_px)
	for i in range(PreMatchGeometry.NEWS_LINES):
		var line := _news_lines[i] as Label
		line.visible = i < lines.size()
		if line.visible:
			line.text = str(lines[i])
			LeafText.place(
				line,
				Vector2(body_x, body_base + float(i) * line_step),
				line_px,
				line_room
			)


func _news_body() -> String:
	var news: Dictionary = sheet.view.get("news", {})
	var notice := str(sheet.view.get("floor_notice", ""))
	var body := str(news.get("line", ""))
	return "%s  %s" % [notice, body] if notice != "" else body


func all_buttons() -> Array:
	return _geo.get("buttons", [])


func rect_for(id: String) -> Rect2:
	for item in all_buttons():
		if str(item["id"]) == id:
			return item["rect"]
	return Rect2()


func hit(p: Vector2) -> String:
	for item in all_buttons():
		if (item["rect"] as Rect2).has_point(p):
			return str(item["id"])
	return ""


func set_mouse(p: Vector2) -> void:
	var hit_id := hit(p)
	for id in _doors:
		(_doors[id] as PickerDoor).set_hover(hit_id == id)
