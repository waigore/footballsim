class_name ReportRows
extends RefCounted


static func league_head(label: Label, rule: Panel, rect: Rect2, item: Dictionary) -> void:
	var text: String = LeagueExtra.league_head_text(str(item.get("competition", "")),
		int(item.get("matchday", 1)), str(item.get("stage", "")))
	var day := str(item.get("day", ""))
	if day != "":
		text = "%s  ·  %s" % [text, FixtureCalendar.day_label(day)]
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
	var name_px := LeagueReportCompact.name_px()
	var place := LeagueReportCompact.cells(rect, fx, bold, LeaguePlanRows.frame_lead(),
		LeaguePlanRows.chip_trail())
	var home_id := str(fx.get("home_club_id", ""))
	var away_id := str(fx.get("away_club_id", ""))
	var base: float = ChromeRhythm.row_baseline(rect.size.y, bold, name_px)
	var home := panel.get_node("Home") as Label
	var home_x := float(place["home"]["x"]) - rect.position.x
	var home_text := str(place["home"]["text"])
	home.add_theme_font_size_override("font_size", name_px)
	home.add_theme_color_override("font_color", LeagueInterestMark.ink(interest, home_id))
	WikiText.fill(home, home_text, Vector2(home_x, base), float(place["home"]["w"]))
	var score := panel.get_node("Score") as Label
	score.add_theme_font_size_override("font_size", name_px)
	WikiText.center(score, str(place["score"]["text"]),
		float(place["score"]["x"]) - rect.position.x, base)
	var away := panel.get_node("Away") as Label
	var away_text := str(place["away"]["text"])
	var away_right := float(place["away"]["right"]) - rect.position.x
	away.add_theme_font_size_override("font_size", name_px)
	away.add_theme_color_override("font_color", LeagueInterestMark.ink(interest, away_id))
	WikiText.right(away, away_text, away_right, base)
	var away_x := away.position.x
	if names != null:
		names.add(InterestNames.strip(bold, home_text, rect.position.x + home_x, base,
			name_px), home_id)
		names.add(InterestNames.strip(bold, away_text, rect.position.x + away_x, base,
			name_px), away_id)


static func play(panel: Panel, rect: Rect2, item: Dictionary) -> void:
	panel.position = rect.position
	panel.size = rect.size
	panel.visible = true
	var label := panel.get_node("Text") as Label
	var bold := UiTheme.bold()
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
