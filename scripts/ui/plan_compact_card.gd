class_name PlanCompactCard
extends Panel

const NAME_SIZE := LeagueReportCompact.NAME_SIZE
const SCORE_SIZE := LeagueReportCompact.NAME_SIZE
const KICK_SIZE := LeaguePlanRows.STATUS_SIZE

var _home_club := ""
var _away_club := ""

var _kick: Label = null
var _home: Label = null
var _score: Label = null
var _away: Label = null
var _pill: StoryPill = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	var box := UiTheme.box(&"Panel", &"panel")
	if box != null:
		box.set_corner_radius_all(6)
		add_theme_stylebox_override("panel", box)
	_pill = StoryPill.new()
	_pill.name = "StoryTag"
	_pill.visible = false
	add_child(_pill)
	_kick = LeafText.label("Kick", KICK_SIZE, HORIZONTAL_ALIGNMENT_LEFT, true)
	_kick.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	add_child(_kick)
	_home = LeafText.label("Home", NAME_SIZE, HORIZONTAL_ALIGNMENT_LEFT, true)
	_home.add_theme_color_override("font_color", UiTheme.color(&"text"))
	add_child(_home)
	_score = LeafText.label("Score", SCORE_SIZE, HORIZONTAL_ALIGNMENT_LEFT, true)
	_score.add_theme_color_override("font_color", UiTheme.color(&"text"))
	add_child(_score)
	_away = LeafText.label("Away", NAME_SIZE, HORIZONTAL_ALIGNMENT_LEFT, true)
	_away.add_theme_color_override("font_color", UiTheme.color(&"text"))
	add_child(_away)


func show_result(fx: Dictionary, lead: float = 0.0, trail: float = 0.0,
		base_h: float = -1.0) -> void:
	_home_club = str(fx.get("home_club_id", ""))
	_away_club = str(fx.get("away_club_id", ""))
	var bold := UiTheme.bold()
	var name_px := LeagueReportCompact.name_px()
	var place := LeagueReportCompact.cells(Rect2(Vector2.ZERO, size), fx, bold, lead, trail)
	var line_h: float = minf(size.y, base_h) if base_h > 0.0 else size.y
	var base: float = ChromeRhythm.row_baseline(line_h, bold, NAME_SIZE) if line_h > 0.0 else 0.0
	_show_status(fx, base)
	var flag_h := EntityLabel.icon_size(size.y)
	var home_place: Dictionary = place["home"]
	var away_place: Dictionary = place["away"]
	var home_x := float(home_place["x"])
	var home_w := float(home_place["w"])
	var home_lead: float = EntityLabel.flag_at(self, 0, Vector2(home_x,
		base - float(name_px) * 0.8), flag_h.y, home_place.get("flag", null) as Texture2D)
	if home_lead > 0.0:
		home_lead += 4.0
	home_x += home_lead
	home_w = maxf(home_w - home_lead, 24.0)
	_home.text = LeagueColumns.fit_name(str(home_place["text"]), UiTheme.bold(), name_px,
		home_w)
	LeafText.place(_home, Vector2(home_x, base), name_px, home_w)
	_home.visible = true
	var away_w := float(away_place["w"])
	var away_lead := flag_h.x + 5.0 if away_place.get("flag", null) != null else 0.0
	_away.text = LeagueColumns.fit_name(str(away_place["text"]), UiTheme.bold(), name_px,
		maxf(away_w - away_lead, 24.0))
	LeafText.place_right(_away, Vector2(float(away_place["right"]), base), name_px)
	var away_text_w: float = InterestNames.width(UiTypography.font(NAME_SIZE), _away.text, name_px)
	EntityLabel.flag_at(self, 1, Vector2(float(away_place["right"]) - away_text_w - flag_h.x
		- 4.0, base - float(name_px) * 0.8), flag_h.y, away_place.get("flag", null) as Texture2D)
	EntityLabel.settle_flags(self, 2 if away_place.get("flag", null) != null
		else (1 if home_place.get("flag", null) != null else 0))
	_away.visible = true
	_score.text = str((place["score"] as Dictionary)["text"])
	var score_w: float = bold.get_string_size(_score.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		name_px).x
	LeafText.place(_score, Vector2(float((place["score"] as Dictionary)["x"]) - score_w * 0.5,
		base), name_px, score_w + 4.0)
	_score.visible = true
	var tag := str(fx.get("storyline_tag", ""))
	_pill.visible = tag != ""
	var sub_y := StoryCue.subline_y(line_h, line_h, true, bold, name_px)
	var cue_x := float(home_place["x"])
	var right := size.x - LeagueReportCompact.NAME_INSET
	if _pill.visible:
		_pill.show_tag(tag)
		_pill.position = Vector2(cue_x, sub_y)
		cue_x = _pill.position.x + _pill.size.x + StoryCue.GAP
	StoryCue.show_on(self, fx, cue_x, sub_y, right)


func _show_status(fx: Dictionary, base: float) -> void:
	var text := LeaguePlanRows.status_text(fx)
	_kick.visible = text != ""
	_kick.text = text
	_kick.add_theme_color_override("font_color", UiTheme.color(LeaguePlanRows.status_ink(fx)))
	var width: float = InterestNames.width(UiTheme.bold(), text, KICK_SIZE) + 2.0
	LeafText.place(_kick, Vector2(LeagueReportCompact.KICK_INSET, base), KICK_SIZE, width)


func set_ink(side: String, ink: Color) -> void:
	var label: Label = _home if side == "home" else _away
	label.add_theme_color_override("font_color", ink)


func name_zones() -> Array:
	var out: Array = []
	for pair in [[_home_club, _home], [_away_club, _away]]:
		var zone := ResultLabels.name_zone(str(pair[0]), pair[1] as Label)
		if not zone.is_empty():
			out.append(zone)
	return out