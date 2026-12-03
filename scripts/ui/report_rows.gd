class_name ReportRows
extends RefCounted


static func league_head(label: Label, rule: Panel, rect: Rect2, item: Dictionary) -> void:
	var text: String = LeagueExtra.league_head_text(str(item.get("competition", "")),
		int(item.get("matchday", 1)), str(item.get("stage", "")))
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
	var place := LeagueReportCompact.cells(rect, fx, bold)
	var home_id := str(fx.get("home_club_id", ""))
	var away_id := str(fx.get("away_club_id", ""))
	var base: float = ChromeRhythm.row_baseline(rect.size.y, bold, ReportChrome.RESULT_SIZE)
	var home := panel.get_node("Home") as Label
	var home_x := float(place["home"]["x"]) - rect.position.x
	var home_text := str(place["home"]["text"])
	home.add_theme_color_override("font_color", LeagueInterestMark.ink(interest, home_id))
	WikiText.fill(home, home_text, Vector2(home_x, base), float(place["home"]["w"]))
	var score := panel.get_node("Score") as Label
	WikiText.center(score, str(place["score"]["text"]),
		float(place["score"]["x"]) - rect.position.x, base)
	var away := panel.get_node("Away") as Label
	var away_text := str(place["away"]["text"])
	var away_w := InterestNames.width(bold, away_text, ReportChrome.RESULT_SIZE)
	var away_x := float(place["away"]["right"]) - rect.position.x - away_w
	away.add_theme_color_override("font_color", LeagueInterestMark.ink(interest, away_id))
	WikiText.fill(away, away_text, Vector2(away_x, base), away_w + 4.0)
	if names != null:
		names.add(InterestNames.strip(bold, home_text, rect.position.x + home_x, base,
			ReportChrome.RESULT_SIZE), home_id)
		names.add(InterestNames.strip(bold, away_text, rect.position.x + away_x, base,
			ReportChrome.RESULT_SIZE), away_id)


static func news(panel: Panel, rect: Rect2, item: Dictionary) -> void:
	panel.position = rect.position
	panel.size = rect.size
	panel.visible = true
	var label := panel.get_node("Text") as Label
	var bold := UiTheme.bold()
	label.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	var room := ChromeRhythm.room(rect)
	var text: String = ChromeRhythm.fit(str((item["news"] as Dictionary).get("headline", "")),
		bold, ReportChrome.NEWS_SIZE, room.x)
	WikiText.fill(label, text, Vector2(ChromeRhythm.INSET_X,
		ChromeRhythm.row_baseline(rect.size.y, bold, ReportChrome.NEWS_SIZE)), room.x)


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
