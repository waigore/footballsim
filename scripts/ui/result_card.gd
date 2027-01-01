class_name ResultCard
extends Panel

const KYLE := 20.0
const LINE_H := ResultEventLine.MARK_BOX
const EDGE := 8.0
const NAME_SIZE := LeagueReportCompact.NAME_SIZE
const SCORE_SIZE := LeagueReportCompact.NAME_SIZE
const COMMENT_SIZE := &"caption"
const COMMENT_TOP := 26.0


var kind := "result"
var home_club := ""
var away_club := ""
var _lead := 0.0
var _trail := 0.0

static func head_base() -> float:
	return ChromeRhythm.ascent(UiTheme.bold(), NAME_SIZE) + 2.0


static func min_height() -> float:
	return maxf(KYLE, float(UiTypography.size(NAME_SIZE)) * 1.4 + 8.0)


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
	_kick = ResultLabels.label("Kick", &"caption", true, UiTheme.color(&"gold"))
	add_child(_kick)
	_score = ResultLabels.label("Score", SCORE_SIZE, true, UiTheme.color(&"text"))
	add_child(_score)
	_home = ResultLabels.label("Home", NAME_SIZE, true, UiTheme.color(&"text"))
	add_child(_home)
	_between = ResultLabels.label("Between", &"caption", false, UiTheme.color(&"dim"))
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
	var base: float = head_base()
	_hide_heads()
	_home.visible = false
	_away.visible = false
	_between.visible = false
	_commentary.visible = false
	_kick.text = LeaguePlanRows.status_text(fixture)
	if _kick.text == "":
		_kick.text = "FT"
	_kick.visible = true
	_kick.add_theme_color_override("font_color", UiTheme.color(LeaguePlanRows.status_ink(fixture)))
	ResultLabels.place(_kick, Vector2(EDGE, base), &"caption",
		InterestNames.width(bold, _kick.text, &"caption") + 2.0)
	var name_px := LeagueReportCompact.name_px()
	var place := LeagueReportCompact.bands(Rect2(Vector2.ZERO, size), _lead, _trail)
	var home := _head(0)
	var away := _head(1)
	var flag_h := EntityLabel.icon_size(size.y)
	var home_x := float(place["home_x"])
	var home_w := float(place["home_w"])
	var home_flag: Texture2D = EntityLabel.club_flag(home_club)
	var home_gap: float = EntityLabel.flag_at(self, 0, Vector2(home_x,
		base - float(name_px) * 0.8), flag_h.y, home_flag)
	if home_gap > 0.0:
		home_gap += 4.0
	home_x += home_gap
	home_w = maxf(home_w - home_gap, 24.0)
	home.text = ResultLabels.fitted(str(fixture.get("home_name", "")), bold, NAME_SIZE,
		home_w)
	ResultLabels.place(home, Vector2(home_x, base), name_px, home_w)
	var away_flag: Texture2D = EntityLabel.club_flag(away_club)
	var away_w := float(place["away_w"])
	away_w = maxf(away_w - (flag_h.x + 4.0 if away_flag != null else 0.0), 24.0)
	away.text = ResultLabels.fitted(str(fixture.get("away_name", "")), bold, NAME_SIZE,
		away_w)
	ResultLabels.place_right(away, Vector2(float(place["away_r"]), base), name_px)
	var away_text_w: float = InterestNames.width(UiTypography.font(NAME_SIZE), away.text, name_px)
	EntityLabel.flag_at(self, 1, Vector2(float(place["away_r"]) - away_text_w - flag_h.x
		- 4.0 if away_flag != null else 0.0, base - float(name_px) * 0.8), flag_h.y, away_flag)
	EntityLabel.settle_flags(self, 2 if away_flag != null else (1 if home_flag != null else 0))
	_score.visible = true
	_score.text = "%d  –  %d" % [int(fixture.get("home_goals", 0)), int(fixture.get("away_goals", 0))]
	var score_w: float = bold.get_string_size(_score.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		name_px).x
	ResultLabels.place(_score, Vector2(float(place["score_x"]) - score_w * 0.5, base + 1.0),
		name_px, score_w + 4.0)
	_layout_events(events, rooms)
	settle()


func show_fixture(fixture: Dictionary, _rooms: Array = []) -> void:
	kind = "fixture"
	home_club = str(fixture.get("home_club_id", ""))
	away_club = str(fixture.get("away_club_id", ""))
	var med := UiTheme.medium()
	var base: float = head_base()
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
	var kick := LeaguePlanRows.token(fixture)
	_kick.visible = kick != ""
	_kick.text = kick
	_kick.add_theme_color_override("font_color", UiTheme.color(&"dim"))
	ResultLabels.place(_kick, Vector2(EDGE, base), &"caption",
		InterestNames.width(med, kick, &"caption") + 2.0)
	var place := LeagueReportCompact.bands(Rect2(Vector2.ZERO, size), _lead, _trail)
	var flag_h := EntityLabel.icon_size(size.y)
	var home_x := float(place["home_x"])
	var home_w := float(place["home_w"])
	var home_flag: Texture2D = EntityLabel.club_flag(home_club)
	var home_gap: float = EntityLabel.flag_at(self, 0, Vector2(home_x,
		base - float(UiTypography.size(ResultLabels.SMALL_SIZE)) * 0.8), flag_h.y, home_flag)
	if home_gap > 0.0:
		home_gap += 4.0
	home_x += home_gap
	home_w = maxf(home_w - home_gap, 24.0)
	_home.text = ResultLabels.fitted(str(fixture.get("home_name", "")), med,
		ResultLabels.SMALL_SIZE, home_w)
	ResultLabels.place(_home, Vector2(home_x, base), ResultLabels.SMALL_SIZE, home_w)
	var versus: float = ChromeRhythm.width(med, "v", &"caption")
	ResultLabels.place(_between, Vector2(float(place["score_x"]) - versus * 0.5, base), &"caption",
		versus + 2.0)
	var away_flag: Texture2D = EntityLabel.club_flag(away_club)
	var away_w := float(place["away_w"])
	away_w = maxf(away_w - (flag_h.x + 4.0 if away_flag != null else 0.0), 24.0)
	_away.text = ResultLabels.fitted(str(fixture.get("away_name", "")), med,
		ResultLabels.SMALL_SIZE, away_w)
	ResultLabels.place_right(_away, Vector2(float(place["away_r"]), base),
		UiTypography.size(ResultLabels.SMALL_SIZE))
	var away_text_w: float = InterestNames.width(med, _away.text, ResultLabels.SMALL_SIZE)
	EntityLabel.flag_at(self, 1, Vector2(float(place["away_r"]) - away_text_w - flag_h.x
		- 4.0 if away_flag != null else 0.0, base - float(UiTypography.size(ResultLabels.SMALL_SIZE)) * 0.8),
		flag_h.y, away_flag)
	EntityLabel.settle_flags(self, 2 if away_flag != null else (1 if home_flag != null else 0))
	settle()


func set_lead(lead: float) -> void:
	_lead = lead


func set_trail(trail: float) -> void:
	_trail = trail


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
	var height: float = maxf(KYLE + float(rows) * LINE_H, min_height())
	if _commentary.visible:
		height = maxf(height, COMMENT_TOP + float(UiTypography.size(COMMENT_SIZE)) * 2.0)
	size = Vector2(size.x, height)


func _shown(side: String, pool: Array) -> Array:
	if pool.size() < 2:
		return pool if side == "home" else []
	var index := 0 if side == "home" else 1
	var out: Array = [pool[index]]
	if pool.size() > 2:
		out = pool
	return out


func _layout_events(events: Array, _rooms: Array) -> void:
	var used := {"home": 0, "away": 0}
	var shown := 0
	var place := LeagueReportCompact.bands(Rect2(Vector2.ZERO, size), _lead, _trail)
	var columns := {
		"home": {"x": float(place["home_x"]), "w": float(place["home_w"])},
		"away": {"x": float(place["away_r"]) - float(place["away_w"]),
			"w": float(place["away_w"])},
	}
	for event in events:
		var entry: Dictionary = event
		var club := str(entry.get("club_id", ""))
		var side := "home" if home_club == "" or club == home_club else "away"
		var row := int(used[side])
		used[side] = row + 1
		var column: Dictionary = columns[side]
		var room: float = float(column["w"])
		var line := _line(shown)
		shown += 1
		line.visible = true
		line.position = Vector2(float(column["x"]), KYLE + float(row) * LINE_H)
		line.show_event(entry, room)
	BoardPool.hide_tail(_lines, shown)


func _hide_events() -> void:
	BoardPool.hide_tail(_lines, 0)


func _hide_heads() -> void:
	BoardPool.hide_tail(_heads, 0)


func _head(index: int) -> Label:
	var out := WikiNodePool.borrow(_heads, self, "Head", index, func() -> Control:
		return ResultLabels.label("Head", NAME_SIZE, true, UiTheme.color(&"text"))) as Label
	out.visible = true
	return out


func _line(index: int) -> ResultEventLine:
	return WikiNodePool.borrow(_lines, self, "Event", index,
		func() -> Control: return ResultEventLine.new()) as ResultEventLine