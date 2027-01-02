class_name ReportRows
extends RefCounted


static func league_head(label: Label, rule: Panel, rect: Rect2, item: Dictionary) -> void:
	var text: String = LeagueExtra.league_head_text(str(item.get("competition", "")),
		int(item.get("matchday", 1)), str(item.get("stage", "")))
	var day := str(item.get("day", ""))
	if day != "":
		text = "%s  ·  %s" % [text, FixtureCalendar.day_label(day)]
	if bool(item.get("clickable", false)):
		text += "  ›"
	var bold := UiTheme.bold()
	label.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	var base: float = rect.position.y + ChromeRhythm.ascent(bold, ReportChrome.HEAD_LABEL_SIZE) + 2.0
	WikiText.fill(label, text, Vector2(rect.position.x, base), maxf(rect.size.x, 0.0))
	label.visible = true
	var width := InterestNames.width(bold, text, ReportChrome.HEAD_LABEL_SIZE)
	var fill := rule.get_node("Fill") as ColorRect
	fill.position = Vector2(rect.position.x + width + 10.0,
		base + ChromeRhythm.descent(bold, ReportChrome.HEAD_LABEL_SIZE) + 2.0)
	fill.size = Vector2(maxf(rect.size.x - width - 10.0, 0.0), 1.0)
	rule.position = Vector2.ZERO
	rule.size = fill.size
	rule.visible = true


static func result(panel: Panel, rect: Rect2, item: Dictionary, interest: Dictionary,
		names: InterestNames) -> void:
	panel.position = rect.position
	panel.size = rect.size
	panel.visible = true
	var fx := LeagueReportCompact.block_fixture(item["report"])
	var bold := UiTheme.bold()
	var name_px: int = UiTypography.size(LeagueReportCompact.NAME_SIZE)
	var place := LeagueReportCompact.cells(rect, fx, bold, LeaguePlanRows.frame_lead(),
		LeaguePlanRows.chip_trail())
	var home_id := str(fx.get("home_club_id", ""))
	var away_id := str(fx.get("away_club_id", ""))
	var line_h: float = minf(rect.size.y, float(item.get("base_h", rect.size.y)))
	var base: float = ChromeRhythm.row_baseline(line_h, bold, name_px)
	var home := panel.get_node("Home") as Label
	var home_x := float(place["home"]["x"]) - rect.position.x
	var home_w := float(place["home"]["w"])
	var flag_h := EntityLabel.icon_size(rect.size.y)
	var home_flag: Texture2D = (place["home"] as Dictionary).get("flag", null) as Texture2D
	var home_gap: float = EntityLabel.flag_at(panel, 0, Vector2(home_x,
		base - float(name_px) * 0.8), flag_h.y, home_flag)
	if home_gap > 0.0:
		home_gap += 4.0
	home_x += home_gap
	home_w = maxf(home_w - home_gap, 24.0)
	var home_text: String = LeagueColumns.fit_name(str(fx.get("home_name", "")), bold,
		name_px, home_w)
	home.add_theme_font_size_override("font_size", name_px)
	home.add_theme_color_override("font_color", LeagueInterestMark.ink(interest, home_id))
	WikiText.fill(home, home_text, Vector2(home_x, base), home_w)
	var score := panel.get_node("Score") as Label
	score.add_theme_font_size_override("font_size", name_px)
	WikiText.center(score, str(place["score"]["text"]),
		float(place["score"]["x"]) - rect.position.x, base)
	var away := panel.get_node("Away") as Label
	var away_flag: Texture2D = (place["away"] as Dictionary).get("flag", null) as Texture2D
	var away_w := float(place["away"]["w"])
	away_w = maxf(away_w - (flag_h.x + 4.0 if away_flag != null else 0.0), 24.0)
	var away_text: String = LeagueColumns.fit_name(str(fx.get("away_name", "")), bold,
		name_px, away_w)
	var away_right := float(place["away"]["right"]) - rect.position.x
	away.add_theme_font_size_override("font_size", name_px)
	away.add_theme_color_override("font_color", LeagueInterestMark.ink(interest, away_id))
	WikiText.right(away, away_text, away_right, base)
	var away_text_w: float = InterestNames.width(UiTheme.medium(), away_text, name_px)
	EntityLabel.flag_at(panel, 1, Vector2(away_right - away_text_w - flag_h.x - 4.0,
		base - float(name_px) * 0.8), flag_h.y, away_flag)
	EntityLabel.settle_flags(panel, 2 if away_flag != null else (1 if home_flag != null else 0))
	var away_x := away.position.x
	if names != null:
		names.add(InterestNames.strip(bold, home_text, rect.position.x + home_x, base,
			name_px), home_id)
		names.add(InterestNames.strip(bold, away_text, rect.position.x + away_x, base,
			name_px), away_id)
	var pill := panel.get_node_or_null("StoryTag") as StoryPill
	var tag := str(fx.get("storyline_tag", ""))
	if tag == "":
		if pill != null:
			pill.visible = false
		var stale := panel.get_node_or_null("StoryCue") as StoryCue
		if stale != null:
			stale.hide_cue()
		return
	if pill == null:
		pill = StoryPill.new()
		pill.name = "StoryTag"
		panel.add_child(pill)
	pill.show_tag(tag)
	var sub_y := StoryCue.subline_y(line_h, line_h, true, bold, name_px)
	pill.position = Vector2(float(place["home"]["x"]) - rect.position.x, sub_y)
	var right := rect.size.x - LeagueReportCompact.NAME_INSET
	StoryCue.show_on(panel, fx, pill.position.x + pill.size.x + StoryCue.GAP, sub_y, right)


static func play(panel: Panel, rect: Rect2, item: Dictionary) -> void:
	panel.position = rect.position
	panel.size = rect.size
	panel.visible = true
	var label := panel.get_node("Text") as Label
	var bold := UiTheme.bold()
	UiTypography.apply(label, ReportChrome.PLAY_SIZE)
	label.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	var text: String = ChromeRhythm.chip("PLAY", bold, ReportChrome.PLAY_SIZE, rect,
		ChromeRhythm.mark("pending" if bool(item.get("loading", false)) else "play"))
	WikiText.center(label, text, rect.size.x * 0.5,
		ChromeRhythm.row_baseline(rect.size.y, bold, ReportChrome.PLAY_SIZE))


static func note(label: Label, rect: Rect2, item: Dictionary) -> void:
	var font: Font = UiTheme.bold()
	label.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	var base: float = rect.position.y + ChromeRhythm.ascent(font, ReportChrome.NEWS_SIZE) + 2.0
	WikiText.fill(label, ChromeRhythm.fit(str(item.get("label", "")), font,
		ReportChrome.NEWS_SIZE, maxf(rect.size.x, 0.0)),
		Vector2(rect.position.x, base), maxf(rect.size.x, 0.0))
	label.visible = true


static func build_result(panel: Panel) -> void:
	WikiText.style_panel(panel, UiTheme.color(&"panel"), 5, UiTheme.color(&"border"), 1)
	for part in ["Home", "Score", "Away"]:
		WikiText.label(panel, part, ReportChrome.RESULT_SIZE, true,
			UiTheme.color(&"text"))


static func build_play(panel: Panel) -> void:
	WikiText.style_panel(panel, UiTheme.color(&"panel_light"), 6,
		Color(UiTheme.color(&"gold"), 0.55), 1)
	WikiText.label(panel, "Text", ReportChrome.PLAY_SIZE, true,
		UiTheme.color(&"gold"))
