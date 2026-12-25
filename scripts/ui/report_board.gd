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
var _story_panel: Panel = null
var _story_pill: StoryPill = null
var _story_text: Label = null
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
	_story_panel = Panel.new()
	_story_panel.name = "Story"
	_story_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_story_panel.visible = false
	add_child(_story_panel)
	_story_pill = StoryPill.new()
	_story_pill.name = "StoryTag"
	_story_pill.visible = false
	_story_panel.add_child(_story_pill)
	_story_text = Label.new()
	_story_text.name = "StoryText"
	_story_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_story_text.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_story_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_story_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_story_text.clip_text = false
	_story_text.add_theme_font_override("font", UiTheme.medium())
	_story_text.add_theme_font_size_override("font_size",
		ChromeDensity.read_size(MatchStoryBlock.TEXT_SIZE))
	_story_text.add_theme_color_override("font_color", UiTheme.color(&"text"))
	_story_text.add_theme_constant_override("line_spacing", 2)
	_story_panel.add_child(_story_text)
	_hide_header()
	BoardPool.hide_tail(_captions, 0)


func settle(items: Array, vp: Vector2) -> void:
	size = Vector2(maxf(vp.x, 1.0), maxf(vp.y, 1.0))
	if names != null:
		names.clear()
	_hide_header()
	BoardPool.hide_tail(_captions, 0)
	var used := {"head": 0, "result": 0, "play": 0, "note": 0, "story": 0,
		"hl_head": 0, "headline": 0}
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
				_settle_headline(item, used)
			"story":
				_show_story(item)
				used["story"] = 1
	strip.settle(strip_items, view.get("fixture", {}) if view.get("fixture", {}) is Dictionary
		else {}, [float(places["w"]), float(places["w"])])
	if int(used["story"]) == 0:
		_story_panel.visible = false
		_story_pill.visible = false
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
		for node in _headlines:
			var card := node as HeadlineCard
			if not card.visible:
				continue
			for zone in card.name_zones():
				var rect: Rect2 = zone["rect"]
				names.add(Rect2(rect.position + card.position, rect.size),
					str(zone["club_id"]))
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


func _show_story(item: Dictionary) -> void:
	var rect: Rect2 = item["rect"]
	var story: Dictionary = item.get("story", {})
	_story_panel.position = rect.position
	_story_panel.size = rect.size
	_story_panel.visible = true
	var box := StyleBoxFlat.new()
	box.bg_color = UiTheme.color(&"panel_light")
	box.border_color = Color(UiTheme.color(&"gold"), 0.35)
	box.set_border_width_all(1)
	box.set_corner_radius_all(6)
	_story_panel.add_theme_stylebox_override("panel", box)
	var pad := MatchStoryBlock.PAD
	var tag := str(story.get("tag", ""))
	_story_pill.visible = tag != ""
	var text_top := pad
	if _story_pill.visible:
		_story_pill.show_tag(tag)
		_story_pill.position = Vector2(pad, pad)
		text_top += _story_pill.size.y + MatchStoryBlock.TAG_GAP
	_story_text.text = str(story.get("text", ""))
	_story_text.position = Vector2(pad, text_top)
	_story_text.size = Vector2(maxf(rect.size.x - pad * 2.0, 0.0),
		maxf(rect.size.y - text_top - pad, 0.0))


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


func set_mouse(p: Vector2) -> void:
	LeagueHeadHover.move(_head_hits, p)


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
	var node_name := "Result" if kind == "result" else "Play"
	var build: Callable = _build_result if kind == "result" else _build_play
	return BoardPool.pool(_pool(kind), self, index, node_name, build)


func _pool(kind: String) -> Array:
	return _pools[kind] as Array


func _settle_headline(item: Dictionary, used: Dictionary) -> void:
	var kind := str(item.get("kind", ""))
	var rect: Rect2 = item["rect"]
	if kind == "headline_head":
		while _headline_heads.size() <= int(used["hl_head"]):
			var head := WikiText.label(self, "HeadlineHead%d" % _headline_heads.size(), 10,
				true, UiTheme.color(&"gold"))
			head.vertical_alignment = VERTICAL_ALIGNMENT_TOP
			head.clip_text = true
			head.visible = false
			_headline_heads.append(head)
		var head_label: Label = _headline_heads[int(used["hl_head"])]
		used["hl_head"] = int(used["hl_head"]) + 1
		head_label.position = rect.position
		head_label.size = rect.size
		head_label.visible = true
		head_label.text = str(item.get("label", ""))
		return
	if kind == "headline":
		while _headlines.size() <= int(used["headline"]):
			var card := HeadlineCard.new()
			card.name = "Headline%d" % _headlines.size()
			card.visible = false
			add_child(card)
			_headlines.append(card)
		var head_card: HeadlineCard = _headlines[int(used["headline"])]
		used["headline"] = int(used["headline"]) + 1
		head_card.position = rect.position
		head_card.size = rect.size
		head_card.visible = true
		head_card.show_entry(item["entry"], bool(item.get("hub", false)),
			item.get("home_ink", UiTheme.color(&"text")) as Color,
			item.get("away_ink", UiTheme.color(&"text")) as Color,
			bool(item.get("touch", false)))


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
