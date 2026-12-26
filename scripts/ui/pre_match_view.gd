class_name PreMatchView
extends Control

const HEADER := 58.0
const NEWS_H := 42.0
const ROW := 15.0
const QUOTE_H := 46.0
const ROWS_MAX := 4
const NEWS_LINES := 2
const EDGE := 24.0
const GUTTER := 24.0
const PITCH_MIN := 76.0
const PITCH_MIN_COMPACT := 64.0
const GAP_PITCH_OUT := 16.0
const GAP_PITCH_OUT_COMPACT := 8.0
const GAP_OUT_QUOTE := 10.0
const GAP_OUT_QUOTE_COMPACT := 6.0
const GAP_QUOTE_SUB := 8.0
const GAP_SUB_NEWS := 8.0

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


static func kick_width(vp: Vector2) -> float:
	return clampf(vp.x * 0.28, 132.0, 210.0)


static func skip_width(vp: Vector2) -> float:
	return clampf(vp.x * 0.20, 72.0, 96.0)


static func kick_rect(vp: Vector2, touch: bool) -> Rect2:
	var h: float = UiChrome.tap_h(32.0, touch)
	var y := 6.0 if touch else 12.0
	return Rect2(vp.x - EDGE - kick_width(vp), y, kick_width(vp), h)


static func skip_rect(vp: Vector2, touch: bool) -> Rect2:
	var kick := kick_rect(vp, touch)
	var width := skip_width(vp)
	var back := LeagueExtra.back_rect(touch)
	var x: float = kick.position.x - 12.0 - width
	if x < back.end.x + 12.0:
		width = 72.0
		x = kick.position.x - 12.0 - width
	return Rect2(x, kick.position.y, width, kick.size.y)


static func _prematch_room(news_y: float, pitch_y: float, gap_po: float, gap_oq: float,
		rows: int, quote_h: float, sub_h: float) -> float:
	var need: float = gap_po + float(rows) * ROW + gap_oq + quote_h
	if sub_h > 0.0:
		need += GAP_QUOTE_SUB + sub_h + GAP_SUB_NEWS
	return news_y - pitch_y - need

static func geometry(vp: Vector2, touch: bool, offers_skip := true,
		subplot_h := 0.0) -> Dictionary:
	var compact := vp.y < 620.0 or vp.x < 860.0
	var top := HEADER + 8.0
	var lead := head_lead(vp, touch, top)
	var col_w := (vp.x - 72.0) * 0.5
	var news_y: float = ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp)) \
		- 12.0 - NEWS_H
	var pitch_min: float = PITCH_MIN_COMPACT if compact else PITCH_MIN
	var gap_po: float = GAP_PITCH_OUT_COMPACT if compact else GAP_PITCH_OUT
	var gap_oq: float = GAP_OUT_QUOTE_COMPACT if compact else GAP_OUT_QUOTE
	var rows := 3 if compact else 4
	var sub_h := maxf(subplot_h, 0.0)
	var quote_h := QUOTE_H
	var pitch_y := top + lead
	var room: float = _prematch_room(news_y, pitch_y, gap_po, gap_oq, rows, quote_h, sub_h)
	while room < pitch_min and rows > 1:
		rows -= 1
		room = _prematch_room(news_y, pitch_y, gap_po, gap_oq, rows, quote_h, sub_h)
	if sub_h > 0.0 and room < pitch_min:
		sub_h = 0.0
		rows = 3 if compact else 4
		room = _prematch_room(news_y, pitch_y, gap_po, gap_oq, rows, quote_h, sub_h)
		while room < pitch_min and rows > 1:
			rows -= 1
			room = _prematch_room(news_y, pitch_y, gap_po, gap_oq, rows, quote_h, sub_h)
	if room < pitch_min:
		quote_h = maxf(quote_h - (pitch_min - room), 0.0)
		room = _prematch_room(news_y, pitch_y, gap_po, gap_oq, rows, quote_h, sub_h)
	var pitch_h: float = clampf(minf(col_w * 0.56, room), pitch_min, 268.0) \
		if room >= pitch_min else maxf(room, 0.0)
	var out_y := pitch_y + pitch_h + gap_po
	var quote_y: float = out_y + float(rows) * ROW + gap_oq
	var sub_rect := Rect2(GUTTER, news_y - GAP_SUB_NEWS - sub_h, vp.x - 2.0 * GUTTER, sub_h) \
		if sub_h > 0.0 else Rect2(GUTTER, news_y - GAP_SUB_NEWS, vp.x - 2.0 * GUTTER, 0.0)
	var kick := kick_rect(vp, touch)
	var buttons := [{"id": "back", "rect": LeagueExtra.back_rect(touch)}]
	if offers_skip:
		buttons.append({"id": "skip", "rect": skip_rect(vp, touch)})
	buttons.append({"id": "kick", "rect": kick})
	return {
		"compact": compact,
		"home_pitch": Rect2(GUTTER, pitch_y, col_w, pitch_h),
		"away_pitch": Rect2(GUTTER + col_w + GUTTER, pitch_y, col_w, pitch_h),
		"home_out": Rect2(GUTTER, out_y, col_w, rows * ROW),
		"away_out": Rect2(GUTTER + col_w + GUTTER, out_y, col_w, rows * ROW),
		"home_quote": Rect2(GUTTER, quote_y, col_w, quote_h),
		"away_quote": Rect2(GUTTER + col_w + GUTTER, quote_y, col_w, quote_h),
		"subplots": sub_rect,
		"subplot_h": sub_h,
		"news": Rect2(GUTTER, news_y, vp.x - 2.0 * GUTTER, NEWS_H),
		"rows": rows,
		"buttons": buttons,
	}


static func head_lead(vp: Vector2, touch: bool, top: float) -> float:
	var doors_end: float = maxf(kick_rect(vp, touch).end.y, LeagueExtra.back_rect(touch).end.y)
	return maxf(26.0, doors_end + 1.0 + club_door_h(touch) - top)


static func club_door_h(touch: bool) -> float:
	return UiChrome.tap_h(26.0, touch)


static func wrap_text(text: String, width: float, max_lines: int, px: int) -> Array:
	var out: Array = []
	var font := UiTheme.medium()
	if font == null or width <= 0.0:
		return out
	var line := ""
	for word in text.split(" ", false):
		var trial := word if line == "" else line + " " + word
		if font.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= width:
			line = trial
			continue
		out.append(line)
		line = word
		if out.size() >= max_lines:
			break
	if out.size() < max_lines and line != "":
		out.append(line)
	return out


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

	_title = LeafText.label("Title", 16, HORIZONTAL_ALIGNMENT_LEFT, true)
	_title.text = "PRE-MATCH"
	_title.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	add_child(_title)

	_caption = LeafText.label("Caption", 10, HORIZONTAL_ALIGNMENT_RIGHT, true)
	_caption.add_theme_color_override("font_color", UiTheme.color(&"dim"))
	add_child(_caption)

	for which in [0, 1]:
		var side := PreMatchSide.new(self, which)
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
	_news_title = LeafText.label("NewsTitle", 10, HORIZONTAL_ALIGNMENT_LEFT, true)
	_news_title.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	add_child(_news_title)
	for i in range(NEWS_LINES):
		var line := LeafText.label("NewsLine%d" % i, 11, HORIZONTAL_ALIGNMENT_LEFT, false)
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
	_geo = geometry(vp, bool(sheet.touch), _offers_skip(), plan_h)
	_backdrop.position = Vector2.ZERO
	_backdrop.size = vp
	_place_header(vp)
	_place_doors(vp)
	var rows := int(_geo.get("rows", ROWS_MAX))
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
	for i in range(_sides.size()):
		var key := "home" if i == 0 else "away"
		var team: Dictionary = sheet.view.get(key, {})
		var pitch: Rect2 = _geo.get(key + "_pitch", Rect2())
		var club := str(team.get("id", ""))
		if club != "":
			var door_h: float = club_door_h(bool(sheet.touch))
			doors.append({"id": EntityLabel.club_door(club),
				"rect": Rect2(pitch.position.x + 4.0, pitch.position.y - door_h,
					maxf(pitch.size.x - 8.0, 40.0), door_h)})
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
		return skip_rect(vp, touch).position.x
	return kick_rect(vp, touch).position.x


func _place_header(vp: Vector2) -> void:
	var bold := UiTheme.bold()
	var door_left := _doors_left(vp)
	var title_room: float = door_left - 12.0 - 136.0
	var full := "PRE-MATCH"
	var full_w: float = bold.get_string_size(full, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	var title := ""
	var title_w := 0.0
	if title_room >= full_w:
		title = full
		title_w = full_w
	elif title_room >= 40.0:
		title = LeagueColumns.fit_name(full, bold, 16, title_room)
		title_w = bold.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	_title.text = title
	_title.visible = title != ""
	LeafText.place(_title, Vector2(136.0, 36.0), 16, title_w + 8.0)
	var title_end: float = 136.0 + title_w
	var room: float = door_left - 12.0 - title_end
	var line := ""
	if title != "" and room >= 60.0:
		line = LeagueColumns.fit_name(_kicker(), bold, 10, room)
	_caption.text = line
	_caption.visible = line != ""
	LeafText.place(_caption, Vector2(title_end, 34.0), 10, maxf(room, 0.0))
	_rule.position = Vector2(EDGE, HEADER - 8.0)
	_rule.size = Vector2(maxf(vp.x - 2.0 * EDGE, 0.0), 1.0)


func _place_doors(vp: Vector2) -> void:
	_place_door("back", LeagueExtra.back_rect(bool(sheet.touch)), "‹  BACK",
		PickerDoor.PLAIN, 13)
	_place_door("kick", rect_for("kick"), str(sheet.view.get("kick", "KICK OFF")),
		PickerDoor.PRIMARY, 16)
	if _offers_skip():
		_place_door("skip", rect_for("skip"), "SKIP", PickerDoor.PLAIN, 12)
	else:
		(_doors["skip"] as PickerDoor).visible = false


func _place_door(id: String, rect: Rect2, label: String, mode: String, px: int) -> void:
	var door: PickerDoor = _doors[id]
	door.position = rect.position
	door.size = rect.size
	door.visible = true
	door.setup(label, mode, px)


func _place_news(geo: Dictionary) -> void:
	var rect: Rect2 = geo["news"]
	_news.position = rect.position
	_news.size = rect.size
	_news_title.text = "◈ " + str((sheet.view.get("news", {}) as Dictionary).get("title", ""))
	LeafText.place(
		_news_title,
		Vector2(rect.position.x + 12.0, rect.position.y + 16.0),
		10,
		maxf(rect.size.x - 130.0, 0.0)
	)
	var lines := wrap_text(_news_body(), rect.size.x - 190.0, NEWS_LINES, 11)
	for i in range(NEWS_LINES):
		var line := _news_lines[i] as Label
		line.visible = i < lines.size()
		if line.visible:
			line.text = str(lines[i])
			LeafText.place(
				line,
				Vector2(rect.position.x + 118.0, rect.position.y + 16.0 + float(i) * 14.0),
				11,
				maxf(rect.end.x - (rect.position.x + 118.0) - 12.0, 0.0)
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
