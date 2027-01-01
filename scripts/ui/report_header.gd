class_name ReportHeader
extends RefCounted


static func show(
		board: Control,
		home: Label,
		score_label: Label,
		away: Label,
		date_label: Label,
		captions: Array,
		view: Dictionary,
		names: InterestNames,
		hints: DateHints
		) -> void:
	hide(home, score_label, away, date_label)
	if not (view.get("roundup", []) as Array).is_empty():
		return
	var fx: Dictionary = view.get("fixture", {})
	if fx.is_empty():
		return
	var bold := UiTheme.bold()
	var interest := LeagueInterestMark.set_of(view.get("interests", []))
	var home_id := str(fx.get("home_club_id", ""))
	var away_id := str(fx.get("away_club_id", ""))
	var home_name := str(fx.get("home_name", ""))
	var hx := 24.0
	var shift := float(view.get("head_shift", 0.0))
	var head_y := ReportChrome.head_y() + shift
	var flag_h := float(UiTypography.size(ReportChrome.HEAD_SIZE))
	var home_lead: float = EntityLabel.flag_at(board, 0, Vector2(hx,
		head_y - flag_h * 1.1), flag_h, EntityLabel.club_flag(home_id))
	hx += home_lead
	_show_name(board, home, names, home_name, hx, head_y, interest, home_id)
	hx += InterestNames.width(bold, home_name, ReportChrome.HEAD_SIZE) + 10.0
	var score := scoreline(fx)
	WikiText.fill(score_label, score, Vector2(hx, head_y), maxf(board.size.x - hx, 0.0))
	score_label.visible = true
	hx += InterestNames.width(bold, score, ReportChrome.HEAD_SIZE) + 10.0
	var away_lead: float = EntityLabel.flag_at(board, 1, Vector2(hx,
		head_y - flag_h * 1.1), flag_h, EntityLabel.club_flag(away_id))
	hx += away_lead
	_show_name(board, away, names, str(fx.get("away_name", "")), hx, head_y,
		interest, away_id)
	EntityLabel.settle_flags(board, 2)
	var date := str(view.get("day", ""))
	var label := date_text(fx, date)
	var date_y := ReportChrome.date_y() + shift
	WikiText.fill(date_label, label, Vector2(24.0, date_y), maxf(board.size.x - 48.0, 0.0))
	date_label.visible = true
	if date != "" and hints != null:
		hints.add(DateHints.strip(UiTheme.medium(), label, Vector2(24.0, date_y),
			ReportChrome.DATE_SIZE), date)
	var story_h := float(view.get("story_height", 0.0))
	var summary := bool(view.get("summary_only", false))
	if not summary:
		_show_captions(captions, fx, board.size, bold, interest, names,
			MatchStoryBlock.caption_shift(story_h) + shift)
	EntityLabel.settle_flags(board, 2 if summary else 4)


static func scoreline(fx: Dictionary) -> String:
	var score := "%d – %d" % [int(fx.get("home_goals", 0)), int(fx.get("away_goals", 0))]
	if int(fx.get("pens_home", -1)) >= 0:
		score += "  (%d–%d PENS)" % [int(fx.get("pens_home", 0)), int(fx.get("pens_away", 0))]
	elif bool(fx.get("extra_time", false)):
		score += "  AET"
	return score


static func date_text(fx: Dictionary, date: String) -> String:
	var label := FixtureCalendar.day_label(date)
	if str(fx.get("result_kind", "")) != "":
		label = MatchFloor.label(str(fx.get("result_kind", "")))
	return label


static func hide(home: Label, score_label: Label, away: Label, date_label: Label) -> void:
	for node in [home, score_label, away, date_label]:
		(node as Control).visible = false
	var board := home.get_parent() as Control
	if board != null:
		EntityLabel.settle_flags(board, 0)


static func _show_captions(captions: Array, fx: Dictionary, vp: Vector2, bold: Font,
		interest: Dictionary, names: InterestNames, shift: float = 0.0) -> void:
	var places := LeagueReportSheet.columns(vp)
	var caption_y := ReportChrome.caption_y() + shift
	var pairs := [["home_x", "home_club_id", "home_name"], ["away_x", "away_club_id", "away_name"]]
	for i in range(2):
		var pair: Array = pairs[i]
		var x := float(places[pair[0]])
		var club := str(fx.get(pair[1], ""))
		var room := float(places["w"])
		var lead: float = EntityLabel.flag_at(captions[i].get_parent(), 2 + i,
			Vector2(x, caption_y - float(UiTypography.size(ReportChrome.CAPTION_SIZE)) * 1.1),
			float(UiTypography.size(ReportChrome.CAPTION_SIZE)), EntityLabel.club_flag(club))
		x += lead
		room = maxf(room - lead, 40.0)
		var caption: String = LeagueColumns.fit_name(str(fx.get(pair[2], "")), bold,
			ReportChrome.CAPTION_SIZE, room)
		var cap := captions[i] as Label
		cap.add_theme_color_override("font_color", LeagueInterestMark.ink(interest, club))
		WikiText.fill(cap, caption, Vector2(x, caption_y), room)
		cap.visible = true
		if names != null:
			names.add(InterestNames.strip(bold, caption, x, caption_y,
				ReportChrome.CAPTION_SIZE), club)


static func _show_name(board: Control, label: Label, names: InterestNames, text: String,
		x: float, baseline: float, interest: Dictionary, club: String) -> void:
	label.add_theme_color_override("font_color", LeagueInterestMark.ink(interest, club))
	WikiText.fill(label, text, Vector2(x, baseline), maxf(board.size.x - x, 0.0))
	label.visible = true
	if names != null:
		names.add(InterestNames.strip(UiTheme.bold(), text, x, baseline,
			ReportChrome.HEAD_SIZE), club)
