class_name PlanRow
extends Panel

const FIXTURE := "fixture"
const RESULT := "result"

const KICK_SIZE := 10
const NAME_SIZE := 13
const SCORE_SIZE := 13
const MARK_BOX := 10.0
const EVENT_SIZE := 10

var kind := FIXTURE
var tight := false
var _home_club := ""
var _away_club := ""

var _kick: Label = null
var _home: Label = null
var _between: Label = null
var _away: Label = null
var _score: Label = null
var _tag: Label = null
var _home_head: Label = null
var _away_head: Label = null
var _events: Array = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	var box := UiTheme.box(&"Panel", &"panel")
	if box != null:
		box.set_corner_radius_all(6)
		add_theme_stylebox_override("panel", box)
	_build()


func _build() -> void:
	_kick = _label("Kick", KICK_SIZE, true)
	_kick.add_theme_color_override("font_color", UiTheme.color(&"dim"))
	add_child(_kick)
	_home = _label("Home", NAME_SIZE, true)
	_home.add_theme_color_override("font_color", UiTheme.color(&"text"))
	add_child(_home)
	_between = _label("Between", KICK_SIZE, false)
	_between.text = "v"
	_between.add_theme_color_override("font_color", UiTheme.color(&"dim"))
	add_child(_between)
	_away = _label("Away", NAME_SIZE, true)
	_away.add_theme_color_override("font_color", UiTheme.color(&"text"))
	add_child(_away)
	_score = _label("Score", SCORE_SIZE, true)
	_score.add_theme_color_override("font_color", UiTheme.color(&"text"))
	add_child(_score)
	_tag = _label("Tag", KICK_SIZE, true)
	_tag.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	add_child(_tag)
	_home_head = _label("HomeHead", NAME_SIZE, true)
	_home_head.add_theme_color_override("font_color", UiTheme.color(&"text"))
	add_child(_home_head)
	_away_head = _label("AwayHead", NAME_SIZE, true)
	_away_head.add_theme_color_override("font_color", UiTheme.color(&"text"))
	add_child(_away_head)


func show_fixture(fx: Dictionary, after: Array, next_tight: bool = false) -> void:
	kind = FIXTURE
	tight = next_tight
	_home_club = str(fx.get("home_club_id", ""))
	_away_club = str(fx.get("away_club_id", ""))
	var played := str(fx.get("status", "")) == "played"
	if played:
		show_result(fx, after)
		return
	_hide_events()
	_home_head.visible = false
	_away_head.visible = false
	var bold := UiTheme.bold()
	var med := UiTheme.medium()
	var line_y: float = size.y * 0.5 + 4.0 if size.y > 0.0 else 0.0
	_kick.visible = str(fx.get("kickoff_time", "")) != ""
	_kick.text = str(fx.get("kickoff_time", ""))
	_place(_kick, Vector2(8.0, line_y), KICK_SIZE, 0.0)
	var x: float = 8.0
	if _kick.visible:
		x = 8.0 + InterestNames.width(med, _kick.text, KICK_SIZE) + 8.0
	var room: float = maxf((size.x - 96.0 - x) * 0.46, 60.0)
	_home.text = LeagueColumns.fit_name(str(fx.get("home_name", "")), bold, NAME_SIZE, room)
	_place(_home, Vector2(x, line_y), NAME_SIZE, room)
	x += InterestNames.width(bold, _home.text, NAME_SIZE) + 8.0
	_between.visible = true
	_place(_between, Vector2(x, line_y), KICK_SIZE, 0.0)
	x += InterestNames.width(med, "v", KICK_SIZE) + 8.0
	_away.text = LeagueColumns.fit_name(str(fx.get("away_name", "")), bold, NAME_SIZE,
		maxf(size.x - 96.0 - x, 60.0))
	_place(_away, Vector2(x, line_y), NAME_SIZE, maxf(size.x - x, 0.0))
	_away.visible = true
	_score.visible = false
	_tag.visible = int(fx.get("suggested", 0)) == 1
	_tag.text = "TOP-6"
	if _tag.visible:
		var tag_w: float = bold.get_string_size(_tag.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			KICK_SIZE).x
		_place(_tag, Vector2(size.x - 78.0 - tag_w, line_y - 2.0), KICK_SIZE, tag_w + 8.0)


func show_result(fx: Dictionary, events: Array) -> void:
	kind = RESULT
	_home_club = str(fx.get("home_club_id", ""))
	_away_club = str(fx.get("away_club_id", ""))
	_kick.visible = true
	_kick.text = "FT"
	_kick.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	var bold := UiTheme.bold()
	var places := LeagueBlock.columns(Rect2(Vector2.ZERO, size))
	_home_head.text = LeagueColumns.fit_name(str(fx.get("home_name", "")), bold,
		NAME_SIZE, float(places["home_w"]))
	_away_head.text = LeagueColumns.fit_name(str(fx.get("away_name", "")), bold,
		NAME_SIZE, float(places["away_w"]))
	_home_head.visible = true
	_away_head.visible = true
	_place(_home_head, Vector2(float(places["home_x"]), 15.0), NAME_SIZE,
		float(places["home_w"]))
	_place(_away_head, Vector2(float(places["away_x"]), 15.0), NAME_SIZE,
		float(places["away_w"]))
	_place(_kick, Vector2(8.0, 15.0), KICK_SIZE, 0.0)
	_home.visible = false
	_away.visible = false
	_between.visible = false
	_tag.visible = false
	_score.visible = true
	_score.add_theme_font_size_override("font_size", SCORE_SIZE)
	_score.text = "%d  –  %d" % [int(fx.get("home_goals", 0)), int(fx.get("away_goals", 0))]
	var score_w: float = bold.get_string_size(_score.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		SCORE_SIZE).x
	_place(_score, Vector2(size.x - 12.0 - score_w, 16.0), SCORE_SIZE, score_w + 4.0)
	_show_events(events, places)


func _show_events(events: Array, places: Dictionary) -> void:
	_hide_events()
	var sides := {"home": [], "away": []}
	for event in events:
		var entry: Dictionary = event
		var home_id := str(_home_club)
		var club := str(entry.get("club_id", ""))
		var bucket := "home" if home_id == "" or club == home_id else "away"
		(sides[bucket] as Array).append(entry)
	var columns := [
		{"x": float(places["home_x"]), "w": float(places["home_w"]), "rows": sides["home"]},
		{"x": float(places["away_x"]), "w": float(places["away_w"]), "rows": sides["away"]},
	]
	for column in columns:
		var rows: Array = column["rows"]
		for i in range(rows.size()):
			_add_event(rows[i], Vector2(float(column["x"]),
				LeagueBlock.BASE + float(i) * LeagueBlock.LINE), float(column["w"]))


func _add_event(event: Dictionary, at: Vector2, room: float) -> void:
	var mark := ResultMark.new()
	mark.name = "Mark%d" % _events.size()
	mark.size = Vector2(ResultMark.BOX, ResultMark.BOX)
	mark.position = at
	mark.show_event(event)
	add_child(mark)
	var minute := "%d'" % int(event.get("minute", 0))
	var bold := UiTheme.bold()
	var prefix: float = ResultMark.BOX + 4.0 + InterestNames.width(bold, minute + " ", EVENT_SIZE)
	var tail := ""
	if LeagueRoundup.is_own_goal(event):
		tail += LeagueRoundup.OG
	elif LeagueRoundup.is_penalty(event):
		tail += LeagueRoundup.PEN
	if str(event.get("assist_name", "")) != "":
		tail += " (%s)" % str(event.get("assist_name", ""))
	var name := _player(event)
	var name_room: float = maxf(room - prefix - InterestNames.width(UiTheme.medium(), tail,
		EVENT_SIZE), 18.0)
	name = LeagueColumns.fit_name(name, UiTheme.medium(), EVENT_SIZE, name_room)
	var minute_label := _label("Minute%d" % _events.size(), EVENT_SIZE, true)
	minute_label.text = minute
	minute_label.add_theme_color_override("font_color", UiTheme.color(&"dim"))
	add_child(minute_label)
	var minute_w: float = bold.get_string_size(minute + " ", HORIZONTAL_ALIGNMENT_LEFT, -1,
		EVENT_SIZE).x
	_place(minute_label, at + Vector2(ResultMark.BOX + 4.0, ResultMark.BOX - 1.0),
		EVENT_SIZE, minute_w)
	var text := _label("Event%d" % _events.size(), EVENT_SIZE, false)
	text.text = name + tail
	add_child(text)
	_place(text, at + Vector2(prefix, ResultMark.BOX - 1.0), EVENT_SIZE, name_room + 32.0)
	_events.append(mark)
	_events.append(minute_label)
	_events.append(text)


func _hide_events() -> void:
	for node in _events:
		(node as Node).queue_free()
	_events.clear()


func set_ink(side: String, ink: Color) -> void:
	var label: Label = _home if side == "home" else _away
	label.add_theme_color_override("font_color", ink)
	var head: Label = _home_head if side == "home" else _away_head
	head.add_theme_color_override("font_color", ink)


func name_zones() -> Array:
	if kind == RESULT:
		var places := LeagueBlock.columns(Rect2(Vector2.ZERO, size))
		var h := LeagueBlock.BASE
		return [
			{"club_id": _home_club, "rect": Rect2(float(places["home_x"]), 0.0,
				float(places["home_w"]), h)},
			{"club_id": _away_club, "rect": Rect2(float(places["away_x"]), 0.0,
				float(places["away_w"]), h)},
		]
	var out: Array = []
	var font := UiTheme.bold()
	if _home_club != "" and _home.text != "":
		var w: float = font.get_string_size(_home.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			NAME_SIZE).x
		out.append({"club_id": _home_club, "rect": Rect2(_home.position.x, _home.position.y,
			maxf(w, 12.0), float(NAME_SIZE) + 4.0)})
	if _away_club != "" and _away.text != "":
		var w: float = font.get_string_size(_away.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			NAME_SIZE).x
		out.append({"club_id": _away_club, "rect": Rect2(_away.position.x, _away.position.y,
			maxf(w, 12.0), float(NAME_SIZE) + 4.0)})
	return out


func _player(event: Dictionary) -> String:
	var raw = event.get("player_name", null)
	var name := "" if raw == null else str(raw)
	if name == "":
		raw = event.get("detail", null)
		name = "" if raw == null else str(raw)
	return name if name != "" else "Unknown"


func _place(label: Label, baseline: Vector2, px: int, width: float) -> void:
	var font: Font = label.get_theme_font("font")
	var ascent: float = font.get_ascent(px) if font != null else float(px)
	label.position = Vector2(baseline.x, baseline.y - ascent)
	label.size = Vector2(maxf(width, 0.0), float(px) * 1.4)


func _label(node_name: String, px: int, bold: bool) -> Label:
	var label := Label.new()
	label.name = node_name
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	label.clip_text = true
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", UiTheme.bold() if bold else UiTheme.medium())
	label.add_theme_font_size_override("font_size", px)
	return label
