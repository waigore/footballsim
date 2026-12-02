class_name ReportBoard
extends Control

const HEADER := LeagueChrome.HEADER

const HEAD_SIZE := 22
const DATE_SIZE := 10
const CAPTION_SIZE := 10
const HEAD_LABEL_SIZE := 10
const NEWS_SIZE := 10
const PLAY_SIZE := 10
const RESULT_SIZE := 12
const PLAY_FLOOR_W := 44.0
const PLAY_H := 26.0
const ROW_H := 20.0
const CLIP_H := 40.0


static func _bold() -> Font:
	return UiTheme.bold()


static func head_y() -> float:
	return HEADER + 34.0


static func date_y() -> float:
	return ChromeRhythm.stack_y(head_y(), _bold(), HEAD_SIZE, DATE_SIZE)


static func caption_y() -> float:
	return ChromeRhythm.stack_y(date_y(), _bold(), DATE_SIZE, CAPTION_SIZE)


static func events_top() -> float:
	return caption_y() + ChromeRhythm.CLEAR + 4.0


static func play_rect(line: Rect2) -> Rect2:
	var bold := _bold()
	var h: float = ChromeRhythm.pitch(PLAY_H, bold, PLAY_SIZE)
	var w: float = maxf(ChromeRhythm.plate_w(play_label(false), bold, PLAY_SIZE, PLAY_FLOOR_W),
		ChromeRhythm.plate_w(play_label(true), bold, PLAY_SIZE, PLAY_FLOOR_W))
	return Rect2(line.end.x - w, line.position.y + (line.size.y - h) * 0.5, w, h)


static func play_label(loading: bool) -> String:
	return "%s LOADING" % ChromeRhythm.PENDING if loading else "%s PLAY" % ChromeRhythm.PLAY

var strip := ResultEventList.new()
var hints: DateHints = null
var names: InterestNames = null
var view := {}

var _home: Label = null
var _score: Label = null
var _away: Label = null
var _date: Label = null
var _captions: Array = []
var _head_labels: Array = []
var _head_rules: Array = []
var _notes: Array = []
var _results: Array = []
var _news: Array = []
var _plays: Array = []


func _init() -> void:
	name = "ReportBoard"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	add_child(strip)
	_home = WikiText.label(self, "Home", ChromeDensity.read_size(HEAD_SIZE), true,
		UiTheme.color(&"text"))
	_score = WikiText.label(self, "Score", ChromeDensity.read_size(HEAD_SIZE), true,
		UiTheme.color(&"text"))
	_away = WikiText.label(self, "Away", ChromeDensity.read_size(HEAD_SIZE), true,
		UiTheme.color(&"text"))
	_date = WikiText.label(self, "Date", ChromeDensity.read_size(DATE_SIZE), false,
		UiTheme.color(&"dim"))
	for i in range(2):
		_captions.append(WikiText.label(self, "Caption%d" % i,
			ChromeDensity.read_size(CAPTION_SIZE), true, UiTheme.color(&"text")))
	_hide_header()
	BoardPool.hide_tail(_captions, 0)


func settle(items: Array, vp: Vector2) -> void:
	size = Vector2(maxf(vp.x, 1.0), maxf(vp.y, 1.0))
	if names != null:
		names.clear()
	_hide_header()
	BoardPool.hide_tail(_captions, 0)
	var used := {"head": 0, "result": 0, "news": 0, "play": 0, "note": 0}
	_settle_header()
	var places := LeagueReportSheet.columns(vp)
	var strip_items: Array = []
	var doors: Array = []
	for item in items:
		if str(item.get("kind", "")) == "play":
			doors.append(item["rect"])
	for item in items:
		var rect: Rect2 = item["rect"]
		match str(item.get("kind", "")):
			"league_head":
				_head_at(used["head"], rect, item)
				used["head"] += 1
			"result":
				_result_at(used["result"], rect, item)
				used["result"] += 1
			"news":
				_news_at(used["news"], rect, item)
				used["news"] += 1
			"play":
				_play_at(used["play"], rect, item)
				used["play"] += 1
			"caption":
				_note_at(used["note"], rect, item, true)
				used["note"] += 1
			"event":
				item["ink"] = _line_ink(item)
				item["room"] = _event_room(rect, doors)
				strip_items.append(item)
			"fixture", "note":
				strip_items.append(item)
	strip.settle(strip_items, view.get("fixture", {}) if view.get("fixture", {}) is Dictionary
		else {}, [float(places["w"]), float(places["w"])])
	BoardPool.hide_tail(_head_labels, used["head"])
	BoardPool.hide_tail(_head_rules, used["head"])
	BoardPool.hide_tail(_notes, used["note"])
	BoardPool.hide_tail(_results, used["result"])
	BoardPool.hide_tail(_news, used["news"])
	BoardPool.hide_tail(_plays, used["play"])
	if names != null:
		for zone in strip.name_zones():
			names.add(zone["rect"] as Rect2, str(zone["club_id"]))


func _hide_header() -> void:
	for node in [_home, _score, _away, _date]:
		(node as Control).visible = false


func _line_ink(item: Dictionary) -> Color:
	var event: Dictionary = item.get("event", {})
	if LeagueRoundup.is_goal(event):
		return UiTheme.color(&"gold")
	return LeagueInterestMark.ink(LeagueInterestMark.set_of(view.get("interests", [])),
		str(event.get("club_id", "")))


func _event_room(rect: Rect2, doors: Array) -> float:
	for door in doors:
		var chip: Rect2 = door
		if chip.position.y < rect.position.y or chip.position.y >= rect.end.y:
			continue
		if chip.position.x < rect.position.x or chip.position.x >= rect.end.x:
			continue
		return maxf(chip.position.x - rect.position.x - 8.0, 0.0)
	return maxf(rect.size.x - 8.0, 0.0)


func _settle_header() -> void:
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
	_show_name(_home, home_name, hx, head_y(), interest, home_id)
	hx += InterestNames.width(bold, home_name, HEAD_SIZE) + 10.0
	var score := "%d – %d" % [int(fx.get("home_goals", 0)), int(fx.get("away_goals", 0))]
	if int(fx.get("pens_home", -1)) >= 0:
		score += "  (%d–%d PENS)" % [int(fx.get("pens_home", 0)), int(fx.get("pens_away", 0))]
	WikiText.fill(_score, score, Vector2(hx, head_y()), maxf(size.x - hx, 0.0))
	_score.visible = true
	hx += InterestNames.width(bold, score, HEAD_SIZE) + 10.0
	_show_name(_away, str(fx.get("away_name", "")), hx, head_y(), interest, away_id)
	var date := str(view.get("day", ""))
	var label := FixtureCalendar.day_label(date)
	if str(fx.get("result_kind", "")) != "":
		label = MatchFloor.label(str(fx.get("result_kind", "")))
	WikiText.fill(_date, label, Vector2(24.0, date_y()), maxf(size.x - 48.0, 0.0))
	_date.visible = true
	if date != "" and hints != null:
		hints.add(DateHints.strip(UiTheme.medium(), label, Vector2(24.0, date_y()), DATE_SIZE), date)
	var places := LeagueReportSheet.columns(size)
	var pairs := [["home_x", "home_club_id", "home_name"], ["away_x", "away_club_id", "away_name"]]
	for i in range(2):
		var pair: Array = pairs[i]
		var x := float(places[pair[0]])
		var club := str(fx.get(pair[1], ""))
		var caption: String = LeagueColumns.fit_name(str(fx.get(pair[2], "")), bold,
			CAPTION_SIZE, float(places["w"]))
		var cap := _captions[i] as Label
		cap.add_theme_color_override("font_color", LeagueInterestMark.ink(interest, club))
		WikiText.fill(cap, caption, Vector2(x, caption_y()), float(places["w"]))
		cap.visible = true
		if names != null:
			names.add(InterestNames.strip(bold, caption, x, caption_y(), CAPTION_SIZE), club)


func _show_name(label: Label, text: String, x: float, baseline: float, interest: Dictionary,
		club: String) -> void:
	label.add_theme_color_override("font_color", LeagueInterestMark.ink(interest, club))
	WikiText.fill(label, text, Vector2(x, baseline), maxf(size.x - x, 0.0))
	label.visible = true
	if names != null:
		names.add(InterestNames.strip(UiTheme.bold(), text, x, baseline, HEAD_SIZE), club)


func _head_at(index: int, rect: Rect2, item: Dictionary) -> void:
	var text: String = LeagueExtra.league_head_text(str(item.get("competition", "")),
		int(item.get("matchday", 1)), str(item.get("stage", "")))
	var bold := UiTheme.bold()
	var label := _head_label(index)
	label.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	var base: float = rect.position.y + ChromeRhythm.ascent(bold, HEAD_LABEL_SIZE) + 2.0
	WikiText.fill(label, text, Vector2(rect.position.x, base), maxf(rect.size.x, 0.0))
	label.visible = true
	var rule := _head_rule(index)
	var width := InterestNames.width(bold, text, HEAD_LABEL_SIZE)
	rule.position = Vector2(rect.position.x + width + 10.0,
		base + ChromeRhythm.descent(bold, HEAD_LABEL_SIZE) + 2.0)
	rule.size = Vector2(maxf(rect.size.x - width - 10.0, 0.0), 1.0)
	rule.visible = true


func _result_at(index: int, rect: Rect2, item: Dictionary) -> void:
	var panel := _result(index)
	panel.position = rect.position
	panel.size = rect.size
	panel.visible = true
	var fx := LeagueReportCompact.block_fixture(item["report"])
	var bold := UiTheme.bold()
	var interest := LeagueInterestMark.set_of(view.get("interests", []))
	var place := LeagueReportCompact.cells(rect, fx, bold)
	var home_id := str(fx.get("home_club_id", ""))
	var away_id := str(fx.get("away_club_id", ""))
	var base: float = ChromeRhythm.row_baseline(rect.size.y, bold, RESULT_SIZE)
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
	var away_w := InterestNames.width(bold, away_text, RESULT_SIZE)
	var away_x := float(place["away"]["right"]) - rect.position.x - away_w
	away.add_theme_color_override("font_color", LeagueInterestMark.ink(interest, away_id))
	WikiText.fill(away, away_text, Vector2(away_x, base), away_w + 4.0)
	if names != null:
		names.add(InterestNames.strip(bold, home_text, rect.position.x + home_x, base,
			RESULT_SIZE), home_id)
		names.add(InterestNames.strip(bold, away_text, rect.position.x + away_x, base,
			RESULT_SIZE), away_id)


func _news_at(index: int, rect: Rect2, item: Dictionary) -> void:
	var panel := _news_panel(index)
	panel.position = rect.position
	panel.size = rect.size
	panel.visible = true
	var label := panel.get_node("Text") as Label
	var bold := UiTheme.bold()
	label.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	var room := ChromeRhythm.room(rect)
	var text: String = ChromeRhythm.fit(str((item["news"] as Dictionary).get("headline", "")),
		bold, NEWS_SIZE, room.x)
	WikiText.fill(label, text, Vector2(ChromeRhythm.INSET_X,
		ChromeRhythm.row_baseline(rect.size.y, bold, NEWS_SIZE)), room.x)


func _play_at(index: int, rect: Rect2, item: Dictionary) -> void:
	var panel := _play_panel(index)
	panel.position = rect.position
	panel.size = rect.size
	panel.visible = true
	var label := panel.get_node("Text") as Label
	var bold := UiTheme.bold()
	label.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	var text: String = ChromeRhythm.chip("PLAY", bold, PLAY_SIZE, rect,
		ChromeRhythm.mark("pending" if bool(item.get("loading", false)) else "play"))
	WikiText.center(label, text, rect.size.x * 0.5,
		ChromeRhythm.row_baseline(rect.size.y, bold, PLAY_SIZE))


func _note_at(index: int, rect: Rect2, item: Dictionary, caption: bool) -> void:
	var label := _note(index)
	var font: Font = UiTheme.bold() if caption else UiTheme.medium()
	label.add_theme_color_override("font_color",
		UiTheme.color(&"gold") if caption else UiTheme.color(&"soft"))
	var base: float = rect.position.y + ChromeRhythm.ascent(font, NEWS_SIZE) + 2.0
	WikiText.fill(label, ChromeRhythm.fit(str(item.get("label", "")), font, NEWS_SIZE,
		maxf(rect.size.x, 0.0)), Vector2(rect.position.x, base), maxf(rect.size.x, 0.0))
	label.visible = true


func _head_label(index: int) -> Label:
	while _head_labels.size() <= index:
		_head_labels.append(WikiText.label(self, "Head%d" % _head_labels.size(),
			ChromeDensity.read_size(HEAD_LABEL_SIZE), true, UiTheme.color(&"gold")))
	return _head_labels[index] as Label


func _head_rule(index: int) -> ColorRect:
	while _head_rules.size() <= index:
		var rule := ColorRect.new()
		rule.name = "HeadRule%d" % _head_rules.size()
		rule.color = Color(1, 1, 1, 0.10)
		rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(rule)
		_head_rules.append(rule)
	return _head_rules[index] as ColorRect


func _note(index: int) -> Label:
	while _notes.size() <= index:
		_notes.append(WikiText.label(self, "Note%d" % _notes.size(),
			ChromeDensity.read_size(NEWS_SIZE), true, UiTheme.color(&"soft")))
	return _notes[index] as Label


func _result(index: int) -> Panel:
	while _results.size() <= index:
		var panel := Panel.new()
		panel.name = "Result%d" % _results.size()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		WikiText.style_panel(panel, UiTheme.color(&"panel"), 5, UiTheme.color(&"border"), 1)
		WikiText.label(panel, "Home", ChromeDensity.read_size(RESULT_SIZE), true,
			UiTheme.color(&"text"))
		WikiText.label(panel, "Score", ChromeDensity.read_size(RESULT_SIZE), true,
			UiTheme.color(&"text"))
		WikiText.label(panel, "Away", ChromeDensity.read_size(RESULT_SIZE), true,
			UiTheme.color(&"text"))
		add_child(panel)
		_results.append(panel)
	return _results[index] as Panel


func _news_panel(index: int) -> Panel:
	while _news.size() <= index:
		var panel := Panel.new()
		panel.name = "News%d" % _news.size()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		WikiText.style_panel(panel, UiTheme.color(&"panel"), 5, UiTheme.color(&"border"), 1)
		WikiText.label(panel, "Text", ChromeDensity.read_size(NEWS_SIZE), true,
			UiTheme.color(&"gold"))
		add_child(panel)
		_news.append(panel)
	return _news[index] as Panel


func _play_panel(index: int) -> Panel:
	while _plays.size() <= index:
		var panel := Panel.new()
		panel.name = "Play%d" % _plays.size()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		WikiText.style_panel(panel, UiTheme.color(&"panel_light"), 6,
			Color(UiTheme.color(&"gold"), 0.55), 1)
		WikiText.label(panel, "Text", ChromeDensity.read_size(PLAY_SIZE), true,
			UiTheme.color(&"gold"))
		add_child(panel)
		_plays.append(panel)
	return _plays[index] as Panel
