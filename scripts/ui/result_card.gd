class_name ResultCard
extends Panel

const KYLE := 20.0
const LINE_H := ResultEventLine.MARK_BOX
const EDGE := 8.0
const NAME_SIZE := 13
const SCORE_SIZE := 13
const OPEN_W := 52.0
const COMMENT_SIZE := 10
const COMMENT_TOP := 26.0


var kind := "result"
var home_club := ""
var away_club := ""

var _kick: Label = null
var _score: Label = null
var _home: Label = null
var _between: Label = null
var _away: Label = null
var _commentary: Label = null
var _heads: Array = []
var _lines: Array = []


func _init() -> void:
	name = "Result"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	var box := UiTheme.box(&"Panel", &"panel")
	if box != null:
		box.set_corner_radius_all(6)
		add_theme_stylebox_override("panel", box)
	_build()


func _build() -> void:
	_kick = ResultLabels.label("Kick", 10, true, UiTheme.color(&"gold"))
	add_child(_kick)
	_score = ResultLabels.label("Score", SCORE_SIZE, true, UiTheme.color(&"text"))
	add_child(_score)
	_home = ResultLabels.label("Home", NAME_SIZE, true, UiTheme.color(&"text"))
	add_child(_home)
	_between = ResultLabels.label("Between", 10, false, UiTheme.color(&"dim"))
	_between.text = "v"
	add_child(_between)
	_away = ResultLabels.label("Away", NAME_SIZE, true, UiTheme.color(&"text"))
	add_child(_away)
	_commentary = ResultLabels.label("Commentary", COMMENT_SIZE, false, UiTheme.color(&"soft"))
	_commentary.visible = false
	add_child(_commentary)


func show_result(fixture: Dictionary, events: Array, rooms: Array = []) -> void:
	kind = "result"
	home_club = str(fixture.get("home_club_id", ""))
	away_club = str(fixture.get("away_club_id", ""))
	var bold := UiTheme.bold()
	_hide_heads()
	_home.visible = false
	_away.visible = false
	_between.visible = false
	_commentary.visible = false
	_kick.text = "FT" if str(fixture.get("result_kind", "")) == "" else "FORFEIT"
	_kick.visible = true
	_kick.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	ResultLabels.place(_kick, Vector2(EDGE, 15.0), 10)
	_score.visible = true
	_score.text = "%d  –  %d" % [int(fixture.get("home_goals", 0)), int(fixture.get("away_goals", 0))]
	var score_w: float = InterestNames.width(bold, _score.text, SCORE_SIZE)
	ResultLabels.place(_score, Vector2(size.x - EDGE - score_w, 16.0), SCORE_SIZE, score_w + 4.0)
	var half: float = maxf((size.x - score_w - EDGE * 3.0 - 12.0) * 0.5, 40.0)
	var home := _head(0)
	var away := _head(1)
	home.text = ResultLabels.fitted(str(fixture.get("home_name", "")), bold, NAME_SIZE, half)
	away.text = ResultLabels.fitted(str(fixture.get("away_name", "")), bold, NAME_SIZE, half)
	ResultLabels.place(home, Vector2(EDGE, 15.0), NAME_SIZE, half)
	ResultLabels.place(away, Vector2(EDGE + half + 12.0, 15.0), NAME_SIZE, half)
	_layout_events(events, rooms)
	settle()


func show_fixture(fixture: Dictionary, _rooms: Array = []) -> void:
	kind = "fixture"
	home_club = str(fixture.get("home_club_id", ""))
	away_club = str(fixture.get("away_club_id", ""))
	var med := UiTheme.medium()
	_hide_heads()
	_hide_events()
	_commentary.visible = false
	_score.visible = false
	_between.visible = true
	_home.visible = true
	_away.visible = true
	ResultLabels.set_kind(_home, ResultLabels.SMALL_SIZE, med)
	ResultLabels.set_kind(_away, ResultLabels.SMALL_SIZE, med)
	_between.add_theme_color_override("font_color", UiTheme.color(&"dim"))
	var kick := str(fixture.get("kickoff_time", ""))
	_kick.visible = kick != ""
	_kick.text = kick
	_kick.add_theme_color_override("font_color", UiTheme.color(&"dim"))
	ResultLabels.place(_kick, Vector2(EDGE, 15.0), 10)
	var x: float = EDGE
	if kick != "":
		x += InterestNames.width(med, kick, 10) + EDGE
	var room: float = maxf((size.x - OPEN_W - x) * 0.46, 50.0)
	_home.text = ResultLabels.fitted(str(fixture.get("home_name", "")), med,
		ResultLabels.SMALL_SIZE, room)
	ResultLabels.place(_home, Vector2(x, 15.0), ResultLabels.SMALL_SIZE, room)
	x += InterestNames.width(med, _home.text, ResultLabels.SMALL_SIZE) + 5.0
	ResultLabels.place(_between, Vector2(x, 15.0), 10)
	x += InterestNames.width(med, "v", 10) + 6.0
	_away.text = ResultLabels.fitted(str(fixture.get("away_name", "")), med,
		ResultLabels.SMALL_SIZE, size.x - OPEN_W - x)
	ResultLabels.place(_away, Vector2(x, 15.0), ResultLabels.SMALL_SIZE, maxf(size.x - x, 0.0))
	settle()


func set_commentary(text: String, baseline: Vector2) -> void:
	_commentary.visible = text != ""
	var fit := maxi(int((size.x - EDGE * 2.0) / 5.4), 12)
	_commentary.text = text.substr(0, fit)
	ResultLabels.place(_commentary, baseline, COMMENT_SIZE, maxf(size.x - EDGE * 2.0, 0.0))


func set_ink(side: String, ink: Color) -> void:
	var shown: Array = [_home, _away] if kind == "fixture" else _heads
	for node in _shown(side, shown):
		(node as Label).add_theme_color_override("font_color", ink)


func name_zones() -> Array:
	var out: Array = []
	var labels: Array = [_home, _away] if kind == "fixture" else _heads
	for pair in [[home_club, _shown("home", labels)], [away_club, _shown("away", labels)]]:
		for node in pair[1]:
			var zone := ResultLabels.name_zone(str(pair[0]), node as Label)
			if not zone.is_empty():
				out.append(zone)
	return out


func settle() -> void:
	var rows := 0
	for line in _lines:
		var node := line as ResultEventLine
		if node.visible:
			rows = maxi(rows, int((node.position.y - KYLE) / LINE_H) + 1)
	var height: float = maxf(KYLE + float(rows) * LINE_H, float(NAME_SIZE) * 1.4 + 8.0)
	if _commentary.visible:
		height = maxf(height, COMMENT_TOP + float(COMMENT_SIZE) * 2.0)
	size = Vector2(size.x, height)


func _shown(side: String, pool: Array) -> Array:
	if pool.size() < 2:
		return pool if side == "home" else []
	var index := 0 if side == "home" else 1
	var out: Array = [pool[index]]
	if pool.size() > 2:
		out = pool
	return out


func _layout_events(events: Array, rooms: Array) -> void:
	var used := {"home": 0, "away": 0}
	var shown := 0
	for event in events:
		var entry: Dictionary = event
		var club := str(entry.get("club_id", ""))
		var side := "home" if home_club == "" or club == home_club else "away"
		var row := int(used[side])
		used[side] = row + 1
		var column := 0 if side == "home" else 1
		var room: float = float(rooms[column]) if rooms.size() > column else size.x - EDGE * 2.0
		var line := _line(shown)
		shown += 1
		line.visible = true
		var x := EDGE if side == "home" else EDGE + maxf(room, 0.0) + 12.0
		line.position = Vector2(x, KYLE + float(row) * LINE_H)
		line.show_event(entry, room)
	_hide_from(_lines, shown)


func _hide_events() -> void:
	_hide_from(_lines, 0)


func _hide_heads() -> void:
	_hide_from(_heads, 0)


func _hide_from(pool: Array, used: int) -> void:
	for i in range(used, pool.size()):
		(pool[i] as Control).visible = false


func _head(index: int) -> Label:
	while _heads.size() <= index:
		var head := ResultLabels.label("Head%d" % _heads.size(), NAME_SIZE, true,
			UiTheme.color(&"text"))
		add_child(head)
		_heads.append(head)
	(_heads[index] as Control).visible = true
	return _heads[index] as Label


func _line(index: int) -> ResultEventLine:
	while _lines.size() <= index:
		var line := ResultEventLine.new()
		line.name = "Event%d" % _lines.size()
		add_child(line)
		_lines.append(line)
	return _lines[index] as ResultEventLine