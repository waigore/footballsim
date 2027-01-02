class_name ReportBoard
extends Control

const HEADER := ReportChrome.HEADER

const HEAD_SIZE := ReportChrome.HEAD_SIZE
const DATE_SIZE := ReportChrome.DATE_SIZE
const CAPTION_SIZE := ReportChrome.CAPTION_SIZE
const HEAD_LABEL_SIZE := ReportChrome.HEAD_LABEL_SIZE
const NEWS_SIZE := ReportChrome.NEWS_SIZE
const PLAY_SIZE := ReportChrome.PLAY_SIZE
const RESULT_SIZE := ReportChrome.RESULT_SIZE
const PLAY_FLOOR_W := ReportChrome.PLAY_FLOOR_W
const PLAY_H := ReportChrome.PLAY_H
const ROW_H := ReportChrome.ROW_H
const CLIP_H := ReportChrome.CLIP_H


static func head_y() -> float:
	return ReportChrome.head_y()


static func date_y() -> float:
	return ReportChrome.date_y()


static func caption_y() -> float:
	return ReportChrome.caption_y()


static func head_band_h() -> float:
	return ChromeRhythm.box_h(UiTheme.bold(), HEAD_LABEL_SIZE) + 4.0 + ChromeRhythm.CLEAR


static func events_top() -> float:
	return ReportChrome.events_top()


static func play_rect(line: Rect2) -> Rect2:
	return ReportChrome.play_rect(line)


static func play_label(loading: bool) -> String:
	return ReportChrome.play_label(loading)

var strip := ResultEventList.new()
var hints: DateHints = null
var names: InterestNames = null
var view := {}

var _home: Label = null
var _score: Label = null
var _away: Label = null
var _home_code: Label = null
var _away_code: Label = null
var _date: Label = null
var _story: ReportStory = null
var _summary: Label = null
var _captions: Array = []
var _headline_heads: Array = []
var _headlines: Array = []
var _head_hovers: Array = []
var _head_hits: Array = []
var _pools := {"head_label": [], "head_rule": [], "note": [], "result": [], "play": []}


func _init() -> void:
	name = "ReportBoard"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	add_child(strip)
	_home = WikiText.label(self, "Home", HEAD_SIZE, true,
		UiTheme.color(&"text"))
	_score = WikiText.label(self, "Score", HEAD_SIZE, true,
		UiTheme.color(&"text"))
	_away = WikiText.label(self, "Away", HEAD_SIZE, true,
		UiTheme.color(&"text"))
	_home_code = WikiText.label(self, "HomeCode", &"label", true,
		UiTheme.color(&"dim"))
	_away_code = WikiText.label(self, "AwayCode", &"label", true,
		UiTheme.color(&"dim"))
	_date = WikiText.label(self, "Date", DATE_SIZE, false,
		UiTheme.color(&"dim"))
	for i in range(2):
		_captions.append(WikiText.label(self, "Caption%d" % i,
			CAPTION_SIZE, true, UiTheme.color(&"text")))
	_story = ReportStory.new()
	add_child(_story)
	_summary = WikiText.wrapped(self, "SummaryNote",
		MatchStoryBlock.TEXT_SIZE, false, UiTheme.color(&"text"),
		"", Vector2.ZERO, Vector2.ZERO)
	_summary.add_theme_constant_override("line_spacing", 2)
	_summary.visible = false
	_hide_header()
	BoardPool.hide_tail(_captions, 0)


func settle(items: Array, vp: Vector2) -> void:
	size = Vector2(maxf(vp.x, 1.0), maxf(vp.y, 1.0))
	if names != null:
		names.clear()
	_hide_header()
	BoardPool.hide_tail(_captions, 0)
	var used := {"head": 0, "result": 0, "play": 0, "note": 0, "story": 0,
		"summary": 0, "hl_head": 0, "headline": 0}
	_head_hits.clear()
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
				var head_index := int(used["head"])
				ReportRows.league_head(_leaf("head_label", head_index, "Head", HEAD_LABEL_SIZE,
					&"gold"), _rule(head_index), rect, item)
				LeagueHeadHover.place(self, _head_hovers, head_index, rect,
					bool(item.get("clickable", false)), _head_hits)
				used["head"] += 1
			"result":
				ReportRows.result(_panel("result", used["result"]), rect, item, _interest(), names)
				used["result"] += 1
			"play":
				ReportRows.play(_panel("play", used["play"]), rect, item)
				used["play"] += 1
			"caption":
				ReportRows.note(_leaf("note", used["note"], "Note", NEWS_SIZE, &"soft"), rect, item)
				used["note"] += 1
			"event":
				item["ink"] = _line_ink(item)
				item["room"] = _event_room(rect, doors)
				strip_items.append(item)
			"fixture", "note":
				strip_items.append(item)
			"headline_head", "headline":
				HeadlinePool.settle(item, used, self, _headline_heads, _headlines,
					"HeadlineHead")
			"story":
				_story.show_item(rect, item.get("story", {}))
				used["story"] = 1
			"summary":
				_show_summary(rect, item)
				used["summary"] = 1
	strip.settle(strip_items, view.get("fixture", {}) if view.get("fixture", {}) is Dictionary
		else {}, [float(places["w"]), float(places["w"])])
	if int(used["story"]) == 0:
		_story.dismiss()
	if int(used["summary"]) == 0:
		_summary.visible = false
	BoardPool.hide_tail(_pool("head_label"), used["head"])
	BoardPool.hide_tail(_pool("head_rule"), used["head"])
	for i in range(int(used["head"]), _head_hovers.size()):
		(_head_hovers[i] as Control).visible = false
	BoardPool.hide_tail(_pool("note"), used["note"])
	BoardPool.hide_tail(_pool("result"), used["result"])
	BoardPool.hide_tail(_pool("play"), used["play"])
	BoardPool.hide_tail(_headline_heads, used["hl_head"])
	BoardPool.hide_tail(_headlines, used["headline"])
	if names != null:
		for zone in HeadlinePool.name_zones(_headlines):
			names.add(zone["rect"] as Rect2, str(zone["club_id"]))
		for zone in strip.name_zones():
			names.add(zone["rect"] as Rect2, str(zone["club_id"]))
		for line in strip._lines:
			var node := line as ResultEventLine
			if not node.visible:
				continue
			var zone: Dictionary = node.player_zone()
			if zone.is_empty():
				continue
			var local: Rect2 = zone["rect"]
			names.add_player(Rect2(node.position + local.position, local.size),
				str(zone["player_id"]))


func _hide_header() -> void:
	ReportHeader.hide(_home, _score, _away, _date, [_home_code, _away_code])


func _show_summary(rect: Rect2, item: Dictionary) -> void:
	_summary.text = ""
	UiTypography.apply(_summary, MatchStoryBlock.TEXT_SIZE)
	_summary.position = rect.position
	_summary.size = rect.size
	_summary.text = str(item.get("label", ""))
	_summary.visible = true


func _settle_header() -> void:
	ReportHeader.show(self, _home, _score, _away, _date, [_home_code, _away_code],
		_captions, view, names, hints)


func _interest() -> Dictionary:
	return LeagueInterestMark.set_of(view.get("interests", []))


func _line_ink(item: Dictionary) -> Color:
	var event: Dictionary = item.get("event", {})
	if LeagueRoundup.is_goal(event):
		return UiTheme.color(&"gold")
	var player_id := str(event.get("player_id", ""))
	if player_id != "" and _player_interest().has(player_id):
		return UiTheme.color(&"gold")
	return LeagueInterestMark.ink(_interest(), str(event.get("club_id", "")))


func _player_interest() -> Dictionary:
	return LeagueInterestMark.set_of(view.get("player_interests", []))


func _event_room(rect: Rect2, doors: Array) -> float:
	for door in doors:
		var chip: Rect2 = door
		if chip.position.y < rect.position.y or chip.position.y >= rect.end.y:
			continue
		if chip.position.x < rect.position.x or chip.position.x >= rect.end.x:
			continue
		return maxf(chip.position.x - rect.position.x - 8.0, 0.0)
	return maxf(rect.size.x - 8.0, 0.0)


func set_mouse(p: Vector2) -> void:
	LeagueHeadHover.move(_head_hits, p)


func _leaf(kind: String, index: int, node_name: String, px: Variant, ink: StringName) -> Label:
	var label := BoardPool.leaf(_pool(kind), self, index, node_name, px, true, ink)
	if px is StringName or px is String:
		UiTypography.apply(label, StringName(px))
	return label


func _rule(index: int) -> Panel:
	var rule := BoardPool.pool(_pool("head_rule"), self, index, "HeadRule", _build_rule)
	rule.visible = true
	return rule


func _build_rule(panel: Panel) -> void:
	var rule := ColorRect.new()
	rule.name = "Fill"
	rule.color = Color(1, 1, 1, 0.10)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(rule)


func _panel(kind: String, index: int) -> Panel:
	var node_name := "Result" if kind == "result" else "Play"
	var build: Callable = ReportRows.build_result if kind == "result" else ReportRows.build_play
	return BoardPool.pool(_pool(kind), self, index, node_name, build)


func _pool(kind: String) -> Array:
	return _pools[kind] as Array
