class_name HeadlineCard
extends Panel

const PAD := 10.0
const GAP := 8.0
const TAG_SIZE := &"caption"
const CUE_W := 78.0
const CHIP_RESERVE := 92.0
const CHIP_H := 26.0

var _tag: StoryPill = null
var _comp: Label = null
var _cue: Label = null
var _home: Label = null
var _between: Label = null
var _away: Label = null
var _score: Label = null
var _hook: Label = null
var _home_club := ""
var _away_club := ""
var _home_flag: Texture2D = null
var _away_flag: Texture2D = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	var box := UiTheme.box(&"Panel", &"panel")
	if box != null:
		box.set_corner_radius_all(6)
		add_theme_stylebox_override("panel", box)
	_tag = StoryPill.new()
	_tag.name = "Tag"
	add_child(_tag)
	_comp = LeafText.label("Comp", TAG_SIZE, HORIZONTAL_ALIGNMENT_LEFT, true)
	_comp.add_theme_color_override("font_color", UiTheme.color(&"dim"))
	add_child(_comp)
	_cue = LeafText.label("Cue", TAG_SIZE, HORIZONTAL_ALIGNMENT_RIGHT, true)
	_cue.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	add_child(_cue)
	_home = LeafText.label("Home", LeagueReportCompact.NAME_SIZE, HORIZONTAL_ALIGNMENT_LEFT, true)
	_home.add_theme_color_override("font_color", UiTheme.color(&"text"))
	add_child(_home)
	_between = LeafText.label("Between", TAG_SIZE, HORIZONTAL_ALIGNMENT_LEFT, false)
	_between.add_theme_color_override("font_color", UiTheme.color(&"dim"))
	add_child(_between)
	_away = LeafText.label("Away", LeagueReportCompact.NAME_SIZE, HORIZONTAL_ALIGNMENT_LEFT, true)
	_away.add_theme_color_override("font_color", UiTheme.color(&"text"))
	add_child(_away)
	_score = LeafText.label("Score", LeagueReportCompact.NAME_SIZE, HORIZONTAL_ALIGNMENT_LEFT, true)
	_score.add_theme_color_override("font_color", UiTheme.color(&"text"))
	add_child(_score)
	_hook = LeafText.label("Hook", TAG_SIZE, HORIZONTAL_ALIGNMENT_LEFT, false)
	_hook.add_theme_color_override("font_color", UiTheme.color(&"soft"))
	add_child(_hook)


func show_entry(entry: Dictionary, hub: bool, home_ink: Color, away_ink: Color,
		touch := false) -> void:
	var fx: Dictionary = entry.get("fixture", {})
	_home_club = str(fx.get("home_club_id", ""))
	_away_club = str(fx.get("away_club_id", ""))
	_home_flag = EntityLabel.club_flag(_home_club)
	_away_flag = EntityLabel.club_flag(_away_club)
	var bold := UiTheme.bold()
	var tag_font: Font = UiTypography.font(TAG_SIZE)
	_tag.show_tag(str(entry.get("tag", "")))
	_tag.position = Vector2(PAD, PAD)
	var right_reserve: float = CHIP_RESERVE if hub else CUE_W
	var comp_text := "· " + str(entry.get("competition_short", "")).to_upper()
	var comp_x := PAD + _tag.size.x + 6.0
	var comp_room: float = maxf(size.x - comp_x - PAD - right_reserve, 20.0)
	comp_text = ChromeRhythm.fit(comp_text, tag_font, TAG_SIZE, comp_room)
	_comp.text = comp_text
	LeafText.place(_comp, Vector2(comp_x, PAD + _tag.size.y * 0.5 + 4.0), TAG_SIZE, comp_room)
	_cue.visible = not hub
	if not hub:
		_cue.text = "REPORT ›"
		LeafText.place_right(_cue, Vector2(size.x - PAD, PAD + _tag.size.y * 0.5 + 4.0),
			TAG_SIZE)
	var name_px := LeagueReportCompact.name_px()
	var l1_bottom := PAD + _tag.size.y
	var line2_top := l1_bottom + GAP
	if hub and touch:
		line2_top = maxf(line2_top, PAD + UiChrome.tap_h(CHIP_H, true) + 4.0)
	var line2 := line2_top + ChromeRhythm.ascent(bold, name_px)
	var mid := size.x * 0.5
	var flag_h := EntityLabel.icon_size(size.y)
	var score_text := "v"
	if str(fx.get("status", "")) == "played":
		score_text = "%d – %d" % [int(fx.get("home_goals", 0)), int(fx.get("away_goals", 0))]
		if int(fx.get("pens_home", -1)) >= 0:
			score_text += " (PENS)"
	var score_w: float = InterestNames.width(bold, score_text, name_px)
	var home_x := PAD
	var home_flag_w: float = EntityLabel.flag_at(self, 0, Vector2(home_x,
		line2 - float(name_px) * 0.8), flag_h.y, _home_flag)
	if home_flag_w > 0.0:
		home_flag_w += 4.0
	home_x += home_flag_w
	var home_room: float = maxf(mid - score_w * 0.5 - GAP - home_x, 24.0)
	_home.text = LeagueColumns.fit_name(str(fx.get("home_name", "")), bold, name_px, home_room)
	_home.add_theme_color_override("font_color", home_ink)
	LeafText.place(_home, Vector2(home_x, line2), name_px, home_room)
	_between.visible = str(fx.get("status", "")) != "played"
	_between.text = "v"
	var between_w: float = InterestNames.width(tag_font, "v", TAG_SIZE)
	LeafText.place(_between, Vector2(mid - between_w * 0.5, line2), TAG_SIZE, between_w + 2.0)
	_score.visible = not _between.visible
	_score.text = score_text
	LeafText.place(_score, Vector2(mid - score_w * 0.5, line2), name_px, score_w + 4.0)
	var away_w := 0.0
	var away_flag_w := flag_h.x + 4.0 if _away_flag != null else 0.0
	var away_r := size.x - PAD
	var away_room: float = maxf(away_r - mid - score_w * 0.5 - GAP - away_flag_w, 24.0)
	_away.text = LeagueColumns.fit_name(str(fx.get("away_name", "")), bold, name_px, away_room)
	_away.add_theme_color_override("font_color", away_ink)
	LeafText.place_right(_away, Vector2(away_r, line2), name_px)
	away_w = InterestNames.width(UiTheme.medium(), _away.text, name_px)
	EntityLabel.flag_at(self, 1, Vector2(away_r - away_w - flag_h.x - 4.0,
		line2 - float(name_px) * 0.8), flag_h.y, _away_flag)
	EntityLabel.settle_flags(self, 2 if _away_flag != null else (1 if _home_flag != null else 0))
	var line2_bottom := ChromeRhythm.bottom(bold, name_px, line2)
	var line3 := line2_bottom + GAP + ChromeRhythm.ascent(tag_font, TAG_SIZE)
	var hook_room: float = maxf(size.x - PAD * 2.0, 0.0)
	_hook.text = ChromeRhythm.fit(str(entry.get("hook", "")), tag_font, TAG_SIZE, hook_room)
	LeafText.place(_hook, Vector2(PAD, line3), TAG_SIZE, hook_room)


func name_zones() -> Array:
	var out: Array = []
	for pair in [[_home_club, _home], [_away_club, _away]]:
		var zone := ResultLabels.name_zone(str(pair[0]), pair[1] as Label)
		if not zone.is_empty():
			out.append(zone)
	return out
