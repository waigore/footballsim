class_name PlanRow
extends Panel

const FIXTURE := "fixture"
const RESULT := "result"

const KICK_SIZE := 10
const NAME_SIZE := LeagueReportCompact.NAME_SIZE
const SCORE_SIZE := LeagueReportCompact.NAME_SIZE
const MARK_BOX := 10.0
const EVENT_SIZE := 10

var kind := FIXTURE
var tight := false
var _home_club := ""
var _away_club := ""
var _lead := 0.0
var _trail := 0.0

var _kick: Label = null
var _home: Label = null
var _between: Label = null
var _away: Label = null
var _score: Label = null
var _pill: StoryPill = null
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
	_kick = LeafText.label("Kick", KICK_SIZE, HORIZONTAL_ALIGNMENT_LEFT, true)
	_kick.add_theme_color_override("font_color", UiTheme.color(&"dim"))
	add_child(_kick)
	_home = LeafText.label("Home", NAME_SIZE, HORIZONTAL_ALIGNMENT_LEFT, true)
	_home.add_theme_color_override("font_color", UiTheme.color(&"text"))
	add_child(_home)
	_between = LeafText.label("Between", KICK_SIZE, HORIZONTAL_ALIGNMENT_LEFT, false)
	_between.text = "v"
	_between.add_theme_color_override("font_color", UiTheme.color(&"dim"))
	add_child(_between)
	_away = LeafText.label("Away", NAME_SIZE, HORIZONTAL_ALIGNMENT_LEFT, true)
	_away.add_theme_color_override("font_color", UiTheme.color(&"text"))
	add_child(_away)
	_score = LeafText.label("Score", SCORE_SIZE, HORIZONTAL_ALIGNMENT_LEFT, true)
	_score.add_theme_color_override("font_color", UiTheme.color(&"text"))
	add_child(_score)
	_pill = StoryPill.new()
	_pill.name = "StoryTag"
	_pill.visible = false
	add_child(_pill)
	_home_head = LeafText.label("HomeHead", NAME_SIZE, HORIZONTAL_ALIGNMENT_LEFT, true)
	_home_head.add_theme_color_override("font_color", UiTheme.color(&"text"))
	add_child(_home_head)
	_away_head = LeafText.label("AwayHead", NAME_SIZE, HORIZONTAL_ALIGNMENT_LEFT, true)
	_away_head.add_theme_color_override("font_color", UiTheme.color(&"text"))
	add_child(_away_head)


func show_fixture(fx: Dictionary, after: Array, next_tight: bool = false,
		lead: float = 0.0, trail: float = 0.0, base_h: float = -1.0) -> void:
	kind = FIXTURE
	tight = next_tight
	_home_club = str(fx.get("home_club_id", ""))
	_away_club = str(fx.get("away_club_id", ""))
	var played := str(fx.get("status", "")) == "played"
	_lead = lead
	_trail = trail
	if played:
		show_result(fx, after, lead, trail, base_h)
		return
	_hide_events()
	_home_head.visible = false
	_away_head.visible = false
	var bold := UiTheme.bold()
	var med := UiTheme.medium()
	var name_px := LeagueReportCompact.name_px()
	var line_h: float = minf(size.y, base_h) if base_h > 0.0 else size.y
	var line_y: float = ChromeRhythm.row_baseline(line_h, bold, NAME_SIZE) if line_h > 0.0 else 0.0
	_kick.visible = str(fx.get("kickoff_time", "")) != ""
	_kick.text = str(fx.get("kickoff_time", ""))
	LeafText.place(_kick, Vector2(8.0, line_y), KICK_SIZE,
		InterestNames.width(med, _kick.text, KICK_SIZE) + 2.0)
	var place := LeagueReportCompact.bands(Rect2(Vector2.ZERO, size), lead, trail)
	var flag_h := EntityLabel.icon_size(size.y)
	var home_x := float(place["home_x"])
	var home_w := float(place["home_w"])
	var home_lead: float = EntityLabel.flag_at(self, 0, Vector2(home_x,
		line_y - float(name_px) * 0.8), flag_h.y, EntityLabel.club_flag(_home_club))
	home_x += home_lead
	home_w = maxf(home_w - home_lead, 24.0)
	_home.text = LeagueColumns.fit_name(str(fx.get("home_name", "")), bold, NAME_SIZE,
		home_w)
	LeafText.place(_home, Vector2(home_x, line_y), name_px, home_w)
	_between.visible = true
	var versus: float = InterestNames.width(med, "v", KICK_SIZE)
	LeafText.place(_between, Vector2(float(place["score_x"]) - versus * 0.5, line_y),
		KICK_SIZE, versus + 2.0)
	var away_w := float(place["away_w"])
	var away_lead := flag_h.x + 5.0 if EntityLabel.club_flag(_away_club) != null else 0.0
	_away.text = LeagueColumns.fit_name(str(fx.get("away_name", "")), bold, NAME_SIZE,
		maxf(away_w - away_lead, 24.0))
	LeafText.place_right(_away, Vector2(float(place["away_r"]), line_y), name_px)
	var away_text_w: float = InterestNames.width(bold, _away.text, name_px)
	EntityLabel.flag_at(self, 1, Vector2(float(place["away_r"]) - away_text_w - flag_h.x - 4.0,
		line_y - float(name_px) * 0.8), flag_h.y, EntityLabel.club_flag(_away_club))
	EntityLabel.settle_flags(self, 2 if EntityLabel.club_flag(_away_club) != null
		else (1 if EntityLabel.club_flag(_home_club) != null else 0))
	_away.visible = true
	_score.visible = false
	_show_pill(fx, float(place["home_x"]), line_y, bold, name_px)


func show_result(fx: Dictionary, events: Array, lead: float = 0.0,
		trail: float = 0.0, base_h: float = -1.0) -> void:
	kind = RESULT
	_home_club = str(fx.get("home_club_id", ""))
	_away_club = str(fx.get("away_club_id", ""))
	var status := LeaguePlanRows.status_text(fx)
	_kick.visible = status != ""
	_kick.text = status
	_kick.add_theme_color_override("font_color", UiTheme.color(LeaguePlanRows.status_ink(fx)))
	var bold := UiTheme.bold()
	var name_px := LeagueReportCompact.name_px()
	var places := LeagueReportCompact.bands(Rect2(Vector2.ZERO, size), lead, trail)
	var flag_h := EntityLabel.icon_size(size.y)
	var home_x := float(places["home_x"])
	var home_w := float(places["home_w"])
	var home_lead: float = EntityLabel.flag_at(self, 0, Vector2(home_x,
		15.0 - float(name_px) * 0.8), flag_h.y, EntityLabel.club_flag(_home_club))
	home_x += home_lead
	home_w = maxf(home_w - home_lead, 24.0)
	_home_head.text = LeagueColumns.fit_name(str(fx.get("home_name", "")), bold,
		NAME_SIZE, home_w)
	var away_w := float(places["away_w"])
	var away_lead := flag_h.x + 5.0 if EntityLabel.club_flag(_away_club) != null else 0.0
	_away_head.text = LeagueColumns.fit_name(str(fx.get("away_name", "")), bold,
		NAME_SIZE, maxf(away_w - away_lead, 24.0))
	_home_head.visible = true
	_away_head.visible = true
	LeafText.place(_home_head, Vector2(home_x, 15.0), name_px, home_w)
	LeafText.place_right(_away_head, Vector2(float(places["away_r"]), 15.0), name_px)
	var away_text_w: float = InterestNames.width(bold, _away_head.text, name_px)
	EntityLabel.flag_at(self, 1, Vector2(float(places["away_r"]) - away_text_w - flag_h.x
		- 4.0, 15.0 - float(name_px) * 0.8), flag_h.y, EntityLabel.club_flag(_away_club))
	EntityLabel.settle_flags(self, 2 if EntityLabel.club_flag(_away_club) != null
		else (1 if EntityLabel.club_flag(_home_club) != null else 0))
	LeafText.place(_kick, Vector2(LeagueReportCompact.KICK_INSET, 15.0), KICK_SIZE,
		InterestNames.width(UiTheme.bold(), _kick.text, KICK_SIZE) + 2.0)
	_home.visible = false
	_away.visible = false
	_between.visible = false
	_score.visible = true
	_score.text = "%d  –  %d" % [int(fx.get("home_goals", 0)), int(fx.get("away_goals", 0))]
	var score_w: float = bold.get_string_size(_score.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		name_px).x
	LeafText.place(_score, Vector2(float(places["score_x"]) - score_w * 0.5, 16.0),
		name_px, score_w + 4.0)
	_show_pill(fx, float(places["home_x"]), 15.0, bold, name_px)
	_show_events(events, places)


func _show_pill(fx: Dictionary, x: float, line_baseline: float, bold: Font, name_px: int) -> void:
	var tag := str(fx.get("storyline_tag", ""))
	_pill.visible = tag != ""
	if not _pill.visible:
		return
	_pill.show_tag(tag)
	_pill.position = Vector2(x, line_baseline + ChromeRhythm.descent(bold, name_px) + 8.0)


func _show_events(events: Array, places: Dictionary) -> void:
	_hide_events()
	var sides := {"home": [], "away": []}
	for event in events:
		var entry: Dictionary = event
		var home_id := str(_home_club)
		var club := str(entry.get("club_id", ""))
		var bucket := "home" if home_id == "" or club == home_id else "away"
		(sides[bucket] as Array).append(entry)
	var away_x: float = float(places["away_r"]) - float(places["away_w"])
	var columns := [
		{"x": float(places["home_x"]), "w": float(places["home_w"]), "rows": sides["home"]},
		{"x": away_x, "w": float(places["away_w"]), "rows": sides["away"]},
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
	var minute_label := LeafText.label("Minute%d" % _events.size(), EVENT_SIZE, HORIZONTAL_ALIGNMENT_LEFT, true)
	minute_label.text = minute
	minute_label.add_theme_color_override("font_color", UiTheme.color(&"dim"))
	add_child(minute_label)
	var minute_w: float = bold.get_string_size(minute + " ", HORIZONTAL_ALIGNMENT_LEFT, -1,
		EVENT_SIZE).x
	LeafText.place(minute_label, at + Vector2(ResultMark.BOX + 4.0, ResultMark.BOX - 1.0),
		EVENT_SIZE, minute_w)
	var text := LeafText.label("Event%d" % _events.size(), EVENT_SIZE, HORIZONTAL_ALIGNMENT_LEFT, false)
	text.text = name + tail
	add_child(text)
	LeafText.place(text, at + Vector2(prefix, ResultMark.BOX - 1.0), EVENT_SIZE, name_room + 32.0)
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


func bands() -> Dictionary:
	return LeagueReportCompact.bands(Rect2(Vector2.ZERO, size), _lead, _trail)


func name_zones() -> Array:
	if kind == RESULT:
		var places := bands()
		var h := LeagueBlock.BASE
		var away_w: float = float(places["away_w"])
		return [
			{"club_id": _home_club, "rect": Rect2(float(places["home_x"]), 0.0,
				float(places["home_w"]), h)},
			{"club_id": _away_club, "rect": Rect2(float(places["away_r"]) - away_w, 0.0,
				away_w, h)},
		]
	var out: Array = []
	var font := UiTheme.bold()
	if _home_club != "" and _home.text != "":
		var w: float = font.get_string_size(_home.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			NAME_SIZE).x
		out.append({"club_id": _home_club, "rect": Rect2(_home.position.x, _home.position.y,
			maxf(w, 12.0), float(NAME_SIZE) + 4.0)})
	if _away_club != "" and _away.text != "":
		var px: int = _away.get_theme_font_size("font_size")
		var w: float = font.get_string_size(_away.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		out.append({"club_id": _away_club, "rect": Rect2(_away.position.x, _away.position.y,
			maxf(w, 12.0), float(px) + 4.0)})
	return out


func _player(event: Dictionary) -> String:
	var raw = event.get("player_name", null)
	var name := "" if raw == null else str(raw)
	if name == "":
		raw = event.get("detail", null)
		name = "" if raw == null else str(raw)
	return name if name != "" else "Unknown"
