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
var _date: Label = null
var _captions: Array = []
var _pools := {"head_label": [], "head_rule": [], "note": [], "result": [], "play": []}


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
	var used := {"head": 0, "result": 0, "play": 0, "note": 0}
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
				ReportRows.league_head(_leaf("head_label", used["head"], "Head", HEAD_LABEL_SIZE,
					&"gold"), _rule(used["head"]), rect, item)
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
	strip.settle(strip_items, view.get("fixture", {}) if view.get("fixture", {}) is Dictionary
		else {}, [float(places["w"]), float(places["w"])])
	BoardPool.hide_tail(_pool("head_label"), used["head"])
	BoardPool.hide_tail(_pool("head_rule"), used["head"])
	BoardPool.hide_tail(_pool("note"), used["note"])
	BoardPool.hide_tail(_pool("result"), used["result"])
	BoardPool.hide_tail(_pool("play"), used["play"])
	if names != null:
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
	ReportHeader.hide(_home, _score, _away, _date)


func _settle_header() -> void:
	ReportHeader.show(self, _home, _score, _away, _date, _captions, view, names, hints)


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


func _leaf(kind: String, index: int, node_name: String, px: int, ink: StringName) -> Label:
	return BoardPool.leaf(_pool(kind), self, index, node_name, ChromeDensity.read_size(px), true, ink)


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
	return BoardPool.pool(_pool(kind), self, index, _node_name(kind), _build_callable(kind))


func _pool(kind: String) -> Array:
	return _pools[kind] as Array


func _node_name(kind: String) -> String:
	return "Result" if kind == "result" else "Play"


func _build_callable(kind: String) -> Callable:
	return _build_result if kind == "result" else _build_play


func _build_result(panel: Panel) -> void:
	WikiText.style_panel(panel, UiTheme.color(&"panel"), 5, UiTheme.color(&"border"), 1)
	for part in ["Home", "Score", "Away"]:
		WikiText.label(panel, part, ChromeDensity.read_size(RESULT_SIZE), true,
			UiTheme.color(&"text"))


func _build_play(panel: Panel) -> void:
	WikiText.style_panel(panel, UiTheme.color(&"panel_light"), 6,
		Color(UiTheme.color(&"gold"), 0.55), 1)
	WikiText.label(panel, "Text", ChromeDensity.read_size(PLAY_SIZE), true,
		UiTheme.color(&"gold"))
