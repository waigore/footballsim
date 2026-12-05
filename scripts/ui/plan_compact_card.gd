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


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	var box := UiTheme.box(&"Panel", &"panel")
	if box != null:
		box.set_corner_radius_all(6)
		add_theme_stylebox_override("panel", box)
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


func show_result(fx: Dictionary, lead: float = 0.0, trail: float = 0.0) -> void:
	_home_club = str(fx.get("home_club_id", ""))
	_away_club = str(fx.get("away_club_id", ""))
	var bold := UiTheme.bold()
	var name_px := LeagueReportCompact.name_px()
	var place := LeagueReportCompact.cells(Rect2(Vector2.ZERO, size), fx, bold, lead, trail)
	var base: float = ChromeRhythm.row_baseline(size.y, bold, NAME_SIZE) if size.y > 0.0 else 0.0
	_show_status(fx, base)
	_home.text = str((place["home"] as Dictionary)["text"])
	LeafText.place(_home, Vector2(float((place["home"] as Dictionary)["x"]), base), name_px,
		float((place["home"] as Dictionary)["w"]))
	_home.visible = true
	_away.text = str((place["away"] as Dictionary)["text"])
	LeafText.place_right(_away, Vector2(float((place["away"] as Dictionary)["right"]), base),
		name_px)
	_away.visible = true
	_score.text = str((place["score"] as Dictionary)["text"])
	var score_w: float = bold.get_string_size(_score.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		name_px).x
	LeafText.place(_score, Vector2(float((place["score"] as Dictionary)["x"]) - score_w * 0.5,
		base), name_px, score_w + 4.0)
	_score.visible = true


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