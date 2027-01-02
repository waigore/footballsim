class_name ReportChrome
extends RefCounted

const HEADER := LeagueChrome.HEADER

const HEAD_SIZE := &"title"
const HEAD_ROLES: Array = [&"title", &"section", &"subhead", &"lead"]
const DATE_SIZE := &"caption"
const CAPTION_SIZE := &"caption"
const HEAD_LABEL_SIZE := &"section"
const NEWS_SIZE := &"caption"
const PLAY_SIZE := &"label"
const RESULT_SIZE := &"body"
const PLAY_FLOOR_W := 44.0
const PLAY_H := 26.0
const ROW_H := 20.0
const CLIP_H := 40.0
const EDGE := 24.0
const CODE_GAP := 8.0
const CAPTION_GAP := 6.0
const SCORE_AIR := 12.0


static func head_y() -> float:
	return HEADER + 34.0


static func date_y(head_role: StringName = HEAD_SIZE) -> float:
	return ChromeRhythm.stack_y(head_y(), UiTheme.bold(), head_role, DATE_SIZE)


static func caption_y(head_role: StringName = HEAD_SIZE) -> float:
	return ChromeRhythm.stack_y(date_y(head_role), UiTheme.bold(), DATE_SIZE, CAPTION_SIZE)


static func events_top(head_role: StringName = HEAD_SIZE) -> float:
	return caption_y(head_role) + ChromeRhythm.CLEAR + 4.0


static func play_rect(line: Rect2) -> Rect2:
	var bold := UiTheme.bold()
	var h: float = ChromeRhythm.pitch(PLAY_H, bold, PLAY_SIZE)
	var w: float = maxf(ChromeRhythm.plate_w(play_label(false), bold, PLAY_SIZE, PLAY_FLOOR_W),
		ChromeRhythm.plate_w(play_label(true), bold, PLAY_SIZE, PLAY_FLOOR_W))
	return Rect2(line.end.x - w, line.position.y + (line.size.y - h) * 0.5, w, h)


static func play_label(loading: bool) -> String:
	return "%s LOADING" % ChromeRhythm.PENDING if loading else "%s PLAY" % ChromeRhythm.PLAY


static func club_code(fx: Dictionary, side: String, club_id: String, name: String) -> String:
	var code := str(fx.get(side + "_abbr", "")).to_upper().strip_edges()
	if code == "" and club_id != "":
		code = PLRepository.shared().club_abbr(club_id).to_upper().strip_edges()
	if code == "" or code == name.strip_edges().to_upper():
		return ""
	return code


static func head_plan(fx: Dictionary, width: float, bold: Font) -> Dictionary:
	var home_id := str(fx.get("home_club_id", ""))
	var away_id := str(fx.get("away_club_id", ""))
	var home_name := str(fx.get("home_name", ""))
	var away_name := str(fx.get("away_name", ""))
	var home_flag: Texture2D = EntityLabel.club_flag(home_id)
	var away_flag: Texture2D = EntityLabel.club_flag(away_id)
	var score := scoreline(fx)
	var lane: float = maxf(width - EDGE * 2.0, 0.0)
	var options: Array = EntityLabel.heading_role_options(HEAD_ROLES)
	var ctx := {
		"bold": bold, "lane": lane, "score": score,
		"home_name": home_name, "away_name": away_name,
		"home_code": club_code(fx, "home", home_id, home_name),
		"away_code": club_code(fx, "away", away_id, away_name),
		"home_flag": home_flag != null, "away_flag": away_flag != null,
	}
	var chosen := {}
	for raw in options:
		chosen = _fit_plan(raw as Dictionary, ctx)
		if not chosen.is_empty():
			break
	if chosen.is_empty():
		chosen = _narrow_plan(options[options.size() - 1] as Dictionary, ctx)
	chosen["home_flag"] = home_flag
	chosen["away_flag"] = away_flag
	chosen["score"] = score
	return chosen


static func _fit_plan(opt: Dictionary, ctx: Dictionary) -> Dictionary:
	var bold: Font = ctx["bold"]
	var lane: float = float(ctx["lane"])
	var px: int = int(opt["px"])
	var code_px: int = int(opt["code_px"])
	var home_adv: float = _flag_advance(float(px), bool(ctx["home_flag"]))
	var away_adv: float = _flag_advance(float(px), bool(ctx["away_flag"]))
	var home_name := str(ctx["home_name"])
	var away_name := str(ctx["away_name"])
	var home_code := str(ctx["home_code"])
	var away_code := str(ctx["away_code"])
	var score := str(ctx["score"])
	var h_name_w: float = _w(bold, home_name, px)
	var a_name_w: float = _w(bold, away_name, px)
	var h_code_w: float = _w(bold, home_code, code_px) if home_code != "" else 0.0
	var a_code_w: float = _w(bold, away_code, code_px) if away_code != "" else 0.0
	var score_w: float = _w(bold, score, px)
	var fixed: float = home_adv + away_adv + SCORE_AIR * 2.0 + score_w
	var inline_codes: float = (CODE_GAP + h_code_w if home_code != "" else 0.0) \
		+ (CODE_GAP + a_code_w if away_code != "" else 0.0)
	if fixed + h_name_w + a_name_w + inline_codes <= lane:
		return _plan(opt, home_adv, away_adv, score_w, home_name, h_name_w, home_code,
			h_code_w, away_name, a_name_w, away_code, a_code_w, 1)
	if fixed + h_name_w + a_name_w <= lane:
		return _plan(opt, home_adv, away_adv, score_w, home_name, h_name_w, "", 0.0,
			away_name, a_name_w, "", 0.0, 2)
	var half: float = maxf(lane - fixed, 0.0) * 0.5
	var home_text := home_code
	var home_w: float = _w(bold, home_code, px)
	if home_code == "":
		home_text = ChromeRhythm.fit(home_name, bold, px, half)
		home_w = _w(bold, home_text, px)
	var away_text := away_code
	var away_w: float = _w(bold, away_code, px)
	if away_code == "":
		away_text = ChromeRhythm.fit(away_name, bold, px, half)
		away_w = _w(bold, away_text, px)
	if home_w > half + 0.01 or away_w > half + 0.01 or (home_text == "" and home_name != "") \
			or (away_text == "" and away_name != ""):
		return {}
	return _plan(opt, home_adv, away_adv, score_w, home_text, home_w, "", 0.0,
		away_text, away_w, "", 0.0, 3)


static func _narrow_plan(opt: Dictionary, ctx: Dictionary) -> Dictionary:
	var bold: Font = ctx["bold"]
	var lane: float = float(ctx["lane"])
	var px: int = int(opt["px"])
	var home_adv: float = _flag_advance(float(px), bool(ctx["home_flag"]))
	var away_adv: float = _flag_advance(float(px), bool(ctx["away_flag"]))
	var score := str(ctx["score"])
	var score_w: float = _w(bold, score, px)
	var half: float = maxf(lane - home_adv - away_adv - SCORE_AIR * 2.0 - score_w, 0.0) * 0.5
	var home_code := str(ctx["home_code"])
	var away_code := str(ctx["away_code"])
	var home_name := str(ctx["home_name"])
	var away_name := str(ctx["away_name"])
	var home_text := home_code if home_code != "" \
		else ChromeRhythm.fit(home_name, bold, px, half)
	var away_text := away_code if away_code != "" \
		else ChromeRhythm.fit(away_name, bold, px, half)
	return _plan(opt, home_adv, away_adv, score_w, home_text, _w(bold, home_text, px), "",
		0.0, away_text, _w(bold, away_text, px), "", 0.0, 3)


static func _plan(opt: Dictionary, home_adv: float, away_adv: float, score_w: float,
		home_text: String, home_w: float, home_muted: String, home_muted_w: float,
		away_text: String, away_w: float, away_muted: String, away_muted_w: float,
		step: int) -> Dictionary:
	return {"role": opt["role"], "px": opt["px"], "code_px": opt["code_px"], "step": step,
		"home_adv": home_adv, "away_adv": away_adv, "score_w": score_w,
		"home_text": home_text, "home_w": home_w,
		"home_muted": home_muted, "home_muted_w": home_muted_w,
		"away_text": away_text, "away_w": away_w,
		"away_muted": away_muted, "away_muted_w": away_muted_w}


static func scoreline(fx: Dictionary) -> String:
	var score := "%d – %d" % [int(fx.get("home_goals", 0)), int(fx.get("away_goals", 0))]
	if int(fx.get("pens_home", -1)) >= 0:
		score += "  (%d–%d PENS)" % [int(fx.get("pens_home", 0)), int(fx.get("pens_away", 0))]
	elif bool(fx.get("extra_time", false)):
		score += "  AET"
	return score


static func _flag_advance(heading_px: float, has_flag: bool) -> float:
	if not has_flag:
		return 0.0
	var box: Vector2 = EntityLabel.heading_flag_size(heading_px)
	return box.x + EntityLabel.heading_flag_gap(heading_px)


static func _w(font: Font, text: String, px: int) -> float:
	if text == "":
		return 0.0
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
