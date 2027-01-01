class_name CupTieCard
extends Panel

const NAME_SIZE := &"lead"
const SCORE_SIZE := &"lead"
const DETAIL_SIZE := &"caption"
const EDGE := 10.0
const NAME_X := 10.0
const LINE_1 := 17.0
const LINE_2 := 32.0


static func line_baselines() -> Vector2:
	var font: Font = UiTypography.font(NAME_SIZE)
	var first: float = maxf(LINE_1, ChromeRhythm.ascent(font, NAME_SIZE) + 3.0)
	return Vector2(first, maxf(LINE_2,
		ChromeRhythm.stack_y(first, font, NAME_SIZE, NAME_SIZE, 6.0)))


static func tie_height(design: float) -> float:
	var font: Font = UiTypography.font(NAME_SIZE)
	var detail_font: Font = UiTypography.font(DETAIL_SIZE)
	var used: float = line_baselines().y + ChromeRhythm.descent(font, NAME_SIZE) + 6.0 \
		+ ChromeRhythm.ascent(detail_font, DETAIL_SIZE) + 2.0
	return maxf(design, used)


var home_club := ""
var away_club := ""

var _home: Label = null
var _away: Label = null
var _home_score: Label = null
var _away_score: Label = null
var _to_play: Label = null
var _detail: Label = null
var _agg: Label = null
var _report: Label = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	_build()


func _build() -> void:
	_home = LeafText.label("Home", NAME_SIZE, HORIZONTAL_ALIGNMENT_LEFT, true)
	_away = LeafText.label("Away", NAME_SIZE, HORIZONTAL_ALIGNMENT_LEFT, true)
	_home_score = LeafText.label("HomeScore", SCORE_SIZE, HORIZONTAL_ALIGNMENT_LEFT, true)
	_away_score = LeafText.label("AwayScore", SCORE_SIZE, HORIZONTAL_ALIGNMENT_LEFT, true)
	_to_play = LeafText.label("ToPlay", DETAIL_SIZE, HORIZONTAL_ALIGNMENT_LEFT, true)
	_to_play.text = "TO PLAY"
	_to_play.add_theme_color_override("font_color", UiTheme.color(&"dim"))
	_detail = LeafText.label("Detail", DETAIL_SIZE, HORIZONTAL_ALIGNMENT_LEFT, false)
	_detail.add_theme_color_override("font_color", UiTheme.color(&"soft"))
	_agg = LeafText.label("Agg", DETAIL_SIZE, HORIZONTAL_ALIGNMENT_LEFT, false)
	_agg.add_theme_color_override("font_color", UiTheme.color(&"dim"))
	_agg.text = "AGG"
	_report = LeafText.label("Report", DETAIL_SIZE, HORIZONTAL_ALIGNMENT_LEFT, true)
	_report.add_theme_color_override("font_color", UiTheme.color(&"soft"))
	_report.visible = false
	for node in [_home, _away, _home_score, _away_score, _to_play, _detail, _agg, _report]:
		add_child(node)


func show_tie(tie: Dictionary) -> void:
	home_club = str(tie.get("home", ""))
	away_club = str(tie.get("away", ""))
	var played := bool(tie.get("played", false))
	_style(played)
	var winner := str(tie.get("winner", ""))
	var home_ink: Color = UiTheme.color(&"gold") if winner != "" and winner == str(tie.get("home", "")) \
		else UiTheme.color(&"text")
	var away_ink: Color = UiTheme.color(&"gold") if winner != "" and winner == str(tie.get("away", "")) \
		else UiTheme.color(&"text")
	var flag := EntityLabel.icon_size(size.y)
	var home_gap: float = EntityLabel.flag_at(self, 0, Vector2(NAME_X,
		LINE_1 - float(UiTypography.size(NAME_SIZE)) * 0.8), flag.y,
		EntityLabel.club_flag(home_club))
	var away_gap: float = EntityLabel.flag_at(self, 1, Vector2(NAME_X,
		LINE_2 - float(UiTypography.size(NAME_SIZE)) * 0.8), flag.y,
		EntityLabel.club_flag(away_club))
	EntityLabel.settle_flags(self, 2 if EntityLabel.club_flag(away_club) != null
		else (1 if EntityLabel.club_flag(home_club) != null else 0))
	var room: float = maxf(size.x - (LeagueCupSheet.SCORE_W if played else 0.0) - 34.0
		- maxf(home_gap, away_gap) - 5.0, 40.0)
	var name_font: Font = UiTypography.font(NAME_SIZE)
	_home.text = LeagueColumns.fit_name(str(tie.get("home_name", "")), name_font, NAME_SIZE, room)
	_away.text = LeagueColumns.fit_name(str(tie.get("away_name", "")), name_font, NAME_SIZE, room)
	_home.add_theme_color_override("font_color", home_ink)
	_away.add_theme_color_override("font_color", away_ink)
	var followed := not played and bool(tie.get("followed", false))
	var venue := str(tie.get("venue", ""))
	_to_play.visible = not played
	if venue != "":
		_to_play.text = venue.to_upper()
	else:
		_to_play.text = "FOLLOWED" if followed else "TO PLAY"
	_to_play.add_theme_color_override("font_color",
		UiTheme.color(&"gold") if followed else UiTheme.color(&"dim"))
	_home_score.visible = played
	_away_score.visible = played
	_detail.visible = played
	_agg.visible = played and int(tie.get("legs", 1)) > 1
	_home_score.text = "%d" % int(tie.get("home_goals", 0))
	_away_score.text = "%d" % int(tie.get("away_goals", 0))
	_home_score.add_theme_color_override("font_color", home_ink)
	_away_score.add_theme_color_override("font_color", away_ink)
	var detail := ""
	if int(tie.get("pens_home", -1)) >= 0:
		detail = "PENS %d–%d" % [int(tie.get("pens_home", 0)), int(tie.get("pens_away", 0))]
	elif bool(tie.get("extra_time", false)):
		detail = "AET"
	_detail.text = detail
	_detail.visible = played and detail != ""
	_report.text = "REPORT ›"
	_report.visible = played
	settle()


func name_zones() -> Array:
	var out: Array = []
	var font: Font = UiTypography.font(NAME_SIZE)
	var bases: Vector2 = line_baselines()
	var lead := EntityLabel.icon_size(size.y).x + 5.0 if home_club != "" else 0.0
	var px: float = float(UiTypography.size(NAME_SIZE))
	for pair in [[home_club, _home, bases.x], [away_club, _away, bases.y]]:
		var club := str(pair[0])
		if club == "":
			continue
		var label := pair[1] as Label
		var w: float = InterestNames.width(font, label.text, NAME_SIZE)
		out.append({"club_id": club, "rect": Rect2(NAME_X + lead, float(pair[2]) - px,
			maxf(w, 12.0), px + 4.0)})
	return out


func _style(played: bool) -> void:
	var box := UiTheme.box(&"Panel", &"panel")
	if box != null:
		box.set_corner_radius_all(5)
		box.border_width_left = 1
		box.border_width_top = 1
		box.border_width_right = 1
		box.border_width_bottom = 1
		box.border_color = UiTheme.color(&"gold") if played else UiTheme.color(&"border")
		add_theme_stylebox_override("panel", box)


func settle() -> void:
	var score_w: float = LeagueCupSheet.SCORE_W if not _to_play.visible else 0.0
	var bases: Vector2 = line_baselines()
	var room: float = maxf(size.x - score_w - 34.0, 40.0)
	var lead := 0.0
	if home_club != "":
		lead = EntityLabel.icon_size(size.y).x + 5.0
	LeafText.place(_home, Vector2(NAME_X + lead, bases.x), NAME_SIZE, maxf(room - lead, 20.0))
	LeafText.place(_away, Vector2(NAME_X + lead, bases.y), NAME_SIZE, maxf(room - lead, 20.0))
	if _report != null:
		LeafText.place(_report, Vector2(NAME_X, size.y - 2.0), DETAIL_SIZE,
			maxf(size.x - NAME_X * 2.0, 20.0))
	LeafText.place_right(_to_play, Vector2(size.x - EDGE, size.y * 0.5 + 4.0), DETAIL_SIZE)
	LeafText.place_right(_home_score, Vector2(size.x - EDGE, bases.x), SCORE_SIZE)
	LeafText.place_right(_away_score, Vector2(size.x - EDGE, bases.y), SCORE_SIZE)
	if _detail.text != "":
		LeafText.place_right(_detail, Vector2(size.x - score_w - 8.0, bases.y), DETAIL_SIZE)
	if _agg.visible:
		LeafText.place_right(_agg, Vector2(size.x - score_w - 8.0, bases.x), DETAIL_SIZE)
