class_name ReportHeader
extends RefCounted


static func show(
		board: Control,
		home: Label,
		score_label: Label,
		away: Label,
		date_label: Label,
		codes: Array,
		captions: Array,
		view: Dictionary,
		names: InterestNames,
		hints: DateHints
		) -> void:
	hide(home, score_label, away, date_label, codes)
	if not (view.get("roundup", []) as Array).is_empty():
		return
	var fx: Dictionary = view.get("fixture", {})
	if fx.is_empty():
		return
	var bold := UiTheme.bold()
	var interest := LeagueInterestMark.set_of(view.get("interests", []))
	var shift := float(view.get("head_shift", 0.0))
	var head_y := ReportChrome.head_y() + shift
	var plan := ReportChrome.head_plan(fx, board.size.x, bold)
	var role: StringName = plan["role"]
	var px: int = int(plan["px"])
	var home_id := str(fx.get("home_club_id", ""))
	var away_id := str(fx.get("away_club_id", ""))
	var home_code := codes[0] as Label
	var away_code := codes[1] as Label
	if home_code != null:
		home_code.visible = false
	if away_code != null:
		away_code.visible = false
	var hx := ReportChrome.EDGE
	var lead: float = EntityLabel.heading_flag_at(board, 0, hx, head_y, bold,
		float(px), plan["home_flag"])
	hx += lead
	hx = _show_side(home, home_code, names, plan, "home", home_id, role,
		hx, head_y, interest)
	hx += ReportChrome.SCORE_AIR
	UiTypography.apply_pair(score_label, null, role, &"label")
	WikiText.fill_color(score_label, UiTheme.color(&"text"))
	WikiText.fill(score_label, str(plan["score"]), Vector2(hx, head_y),
		float(plan["score_w"]) + 4.0)
	score_label.visible = true
	hx += float(plan["score_w"]) + ReportChrome.SCORE_AIR
	lead = EntityLabel.heading_flag_at(board, 1, hx, head_y, bold,
		float(px), plan["away_flag"])
	hx += lead
	_show_side(away, away_code, names, plan, "away", away_id, role,
		hx, head_y, interest)
	var date := str(view.get("day", ""))
	var label := date_text(fx, date)
	var date_y := ReportChrome.date_y(role) + shift
	UiTypography.apply(date_label, ReportChrome.DATE_SIZE)
	WikiText.fill(date_label, label, Vector2(ReportChrome.EDGE, date_y),
		maxf(board.size.x - ReportChrome.EDGE * 2.0, 0.0))
	date_label.visible = true
	if date != "" and hints != null:
		hints.add(DateHints.strip(UiTheme.medium(), label, Vector2(ReportChrome.EDGE, date_y),
			ReportChrome.DATE_SIZE), date)
	var story_h := float(view.get("story_height", 0.0))
	var summary := bool(view.get("summary_only", false))
	if not summary:
		_show_captions(captions, fx, board.size, bold, interest, names,
			MatchStoryBlock.caption_shift(story_h) + shift, role)
	EntityLabel.settle_flags(board, 2 if summary else 4)


static func _show_side(label: Label, code_label: Label, names: InterestNames,
		plan: Dictionary, side: String, club: String, role: StringName,
		x: float, baseline: float, interest: Dictionary) -> float:
	var text := str(plan[side + "_text"])
	var text_w := float(plan[side + "_w"])
	var sizes := UiTypography.apply_pair(label, code_label, role, &"label")
	WikiText.fill_color(label, LeagueInterestMark.ink(interest, club))
	WikiText.fill(label, text, Vector2(x, baseline), maxf(text_w + 4.0, 0.0))
	label.visible = true
	var end_x := x + text_w
	var muted := str(plan[side + "_muted"])
	if muted != "" and code_label != null:
		var muted_w := float(plan[side + "_muted_w"])
		var code_x := end_x + ReportChrome.CODE_GAP
		WikiText.fill_color(code_label, UiTheme.color(&"dim"))
		WikiText.fill(code_label, muted, Vector2(code_x, baseline), maxf(muted_w + 4.0, 0.0))
		code_label.visible = true
		end_x = code_x + muted_w
	if names != null:
		names.add(Rect2(x, baseline - float(sizes.x), end_x - x, float(sizes.x) + 4.0), club)
	return end_x


static func scoreline(fx: Dictionary) -> String:
	return ReportChrome.scoreline(fx)


static func date_text(fx: Dictionary, date: String) -> String:
	var label := FixtureCalendar.day_label(date)
	if str(fx.get("result_kind", "")) != "":
		label = MatchFloor.label(str(fx.get("result_kind", "")))
	return label


static func hide(home: Label, score_label: Label, away: Label, date_label: Label,
		codes: Array = []) -> void:
	for node in [home, score_label, away, date_label] + codes:
		if node != null:
			(node as Control).visible = false
	var board := home.get_parent() as Control
	if board != null:
		EntityLabel.settle_flags(board, 0)


static func _show_captions(captions: Array, fx: Dictionary, vp: Vector2, bold: Font,
		interest: Dictionary, names: InterestNames, shift: float = 0.0,
		head_role: StringName = ReportChrome.HEAD_SIZE) -> void:
	var places := LeagueReportSheet.columns(vp)
	var caption_y := ReportChrome.caption_y(head_role) + shift
	var cap_px := float(UiTypography.size(ReportChrome.CAPTION_SIZE))
	var box: Vector2 = EntityLabel.flag_box(clampf(cap_px, 10.0, 13.0))
	var pairs := [["home_x", "home_club_id", "home_name"], ["away_x", "away_club_id", "away_name"]]
	for i in range(2):
		var pair: Array = pairs[i]
		var x := float(places[pair[0]])
		var club := str(fx.get(pair[1], ""))
		var room := float(places["w"])
		var cap := captions[i] as Label
		var lead: float = EntityLabel.flag_at(cap.get_parent() as Control, 2 + i,
			Vector2(x, EntityLabel.heading_flag_y(caption_y, bold, cap_px, box.y)),
			box.y, EntityLabel.club_flag(club))
		if lead > 0.0:
			lead += ReportChrome.CAPTION_GAP
		x += lead
		room = maxf(room - lead, 40.0)
		var caption: String = LeagueColumns.fit_name(str(fx.get(pair[2], "")), bold,
			ReportChrome.CAPTION_SIZE, room)
		UiTypography.apply(cap, ReportChrome.CAPTION_SIZE)
		cap.add_theme_color_override("font_color", LeagueInterestMark.ink(interest, club))
		WikiText.fill(cap, caption, Vector2(x, caption_y), room)
		cap.visible = true
		if names != null:
			names.add(InterestNames.strip(bold, caption, x, caption_y,
				ReportChrome.CAPTION_SIZE), club)
