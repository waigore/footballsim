class_name CupTieCard
extends Panel

const NAME_SIZE := 12
const SCORE_SIZE := 13
const DETAIL_SIZE := 9
const EDGE := 10.0
const NAME_X := 10.0
const LINE_1 := 17.0
const LINE_2 := 32.0


var _home: Label = null
var _away: Label = null
var _home_score: Label = null
var _away_score: Label = null
var _to_play: Label = null
var _detail: Label = null
var _agg: Label = null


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
	for node in [_home, _away, _home_score, _away_score, _to_play, _detail, _agg]:
		add_child(node)


func show_tie(tie: Dictionary) -> void:
	var played := bool(tie.get("played", false))
	_style(played)
	var winner := str(tie.get("winner", ""))
	var home_ink: Color = UiTheme.color(&"gold") if winner != "" and winner == str(tie.get("home", "")) \
		else UiTheme.color(&"text")
	var away_ink: Color = UiTheme.color(&"gold") if winner != "" and winner == str(tie.get("away", "")) \
		else UiTheme.color(&"text")
	var room: float = maxf(size.x - (LeagueCupSheet.SCORE_W if played else 0.0) - 34.0, 40.0)
	var bold := UiTheme.bold()
	_home.text = LeagueColumns.fit_name(str(tie.get("home_name", "")), bold, NAME_SIZE, room)
	_away.text = LeagueColumns.fit_name(str(tie.get("away_name", "")), bold, NAME_SIZE, room)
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
	settle()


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
	var room: float = maxf(size.x - score_w - 34.0, 40.0)
	LeafText.place(_home, Vector2(NAME_X, LINE_1), NAME_SIZE, room)
	LeafText.place(_away, Vector2(NAME_X, LINE_2), NAME_SIZE, room)
	LeafText.place_right(_to_play, Vector2(size.x - EDGE, size.y * 0.5 + 4.0), DETAIL_SIZE)
	LeafText.place_right(_home_score, Vector2(size.x - EDGE, LINE_1), SCORE_SIZE)
	LeafText.place_right(_away_score, Vector2(size.x - EDGE, LINE_2), SCORE_SIZE)
	if _detail.text != "":
		LeafText.place_right(_detail, Vector2(size.x - score_w - 8.0, LINE_2), DETAIL_SIZE)
	if _agg.visible:
		LeafText.place_right(_agg, Vector2(size.x - score_w - 8.0, LINE_1), DETAIL_SIZE)
