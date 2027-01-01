class_name LeagueNewsArticleSheet
extends LeagueBoardSheet


const SURFACE_GAP := 8.0
const SECTION_GAP := 10.0
const NOTE_H := 24.0
const TRAILING := 24.0
const BUTTON_H := 34.0
const BUTTON_GAP := 8.0
const FACT_STACK := 520.0
const TITLE_ROLE := &"title"
const DECK_ROLE := &"meta"
const PARA_ROLE := &"meta"
const FACT_LABEL_ROLE := &"caption"
const FACT_VALUE_ROLE := &"meta"
const STAGE_DATE_ROLE := &"caption"
const STAGE_TEXT_ROLE := &"label"
const LINE_FACTOR := 1.35

var news_board := NewsBoard.new()
var screen: Object = null


func body_board() -> Control:
	return news_board


func settle(items: Array, vp: Vector2) -> void:
	news_board.screen = screen
	news_board.settle(items, vp)


func _layout(items: Array, vp: Vector2, view: Dictionary, start: float, row_h: float,
		touch: bool) -> void:
	news_board.touch = touch
	var lane := SheetLane.new(vp, start, row_h, LeagueExtra.GAP)
	if bool(view.get("missing", false)):
		lane.note(items, "THIS STORY IS NO LONGER AVAILABLE.", NOTE_H, 0.0)
		lane.skip(TRAILING)
		return
	var article: Dictionary = view.get("article", {})
	var copy: Dictionary = view.get("copy", {})
	var usable := lane.width()
	var box := lane.rect(NewsHeroCard.measure(usable, "reader", copy, touch))
	items.append({"id": "", "kind": "news_reader", "variant": "reader",
		"entry": {"article": article, "copy": copy,
			"facts": NewsCopyText.row_facts(article),
			"unread": int(article.get("viewed", 0)) == 0}, "rect": box})
	lane.skip(box.size.y + SURFACE_GAP)
	_wrapped(items, lane, "news_title", str(copy.get("headline", "")), TITLE_ROLE, SURFACE_GAP)
	_wrapped(items, lane, "news_deck", str(copy.get("deck", "")), DECK_ROLE, SURFACE_GAP)
	var first := true
	for raw in copy.get("body", []):
		var text := str(raw)
		if text == "":
			continue
		if not first:
			lane.skip(SURFACE_GAP)
		_wrapped(items, lane, "news_para", text, PARA_ROLE, SURFACE_GAP)
		first = false
	lane.skip(SURFACE_GAP)
	var facts: Array = copy.get("key_facts", [])
	if not facts.is_empty():
		lane.caption(items, "KEY FACTS")
		for raw in facts:
			var fact: Dictionary = raw
			var value := str(fact.get("value", ""))
			lane.row(items, {"id": "", "kind": "news_fact",
				"row": {"label": str(fact.get("label", "")), "value": value}},
				_fact_h(usable, value), 4.0)
		lane.skip(SURFACE_GAP)
	var timeline: Array = copy.get("timeline", [])
	if not timeline.is_empty():
		lane.caption(items, "SAGA TIMELINE")
		for raw in timeline:
			var stage: Dictionary = raw
			var text := str(stage.get("text", ""))
			lane.row(items, {"id": "", "kind": "news_stage",
				"row": {"date_label": str(stage.get("date_label", "")), "text": text,
					"current": bool(stage.get("current", false))}},
				_stage_h(usable, text), 4.0)
		lane.skip(SURFACE_GAP)
	var actions: Array = view.get("actions", [])
	if not actions.is_empty():
		_action_buttons(items, lane, actions, touch)
	var related: Array = view.get("related", [])
	if not related.is_empty():
		lane.caption(items, "RELATED COVERAGE")
		for raw in related:
			var entry: Dictionary = raw
			var rel_article: Dictionary = entry.get("article", {})
			var rel_copy: Dictionary = entry.get("copy", {})
			lane.row(items, {"id": "news:open:%d" % int(rel_article.get("id", 0)),
				"kind": "news_row",
				"row": {"headline": str(rel_copy.get("headline", "")),
					"date_label": FixtureCalendar.day_label(str(rel_article.get("date", ""))),
					"new": bool(entry.get("unread", false))}}, row_h, 4.0)
	lane.skip(TRAILING)


func _wrapped(items: Array, lane: SheetLane, kind: String, text: String, role: StringName,
		after: float = 4.0) -> void:
	if text == "":
		return
	var font: Font = UiTypography.font(role)
	var count := WikiWrap.lines(font, text, UiTypography.size(role), lane.width())
	var h := float(count) * float(UiTypography.size(role)) * LINE_FACTOR + 4.0
	lane.row(items, {"id": "", "kind": kind, "text": text}, h, after)


func _fact_h(usable: float, value: String) -> float:
	if usable < FACT_STACK:
		var main: float = ChromeRhythm.box_h(UiTheme.bold(), FACT_LABEL_ROLE)
		var count := WikiWrap.lines(UiTheme.bold(), value, UiTypography.size(FACT_VALUE_ROLE),
			usable - 24.0)
		var sub := float(count) * float(UiTypography.size(FACT_VALUE_ROLE)) * LINE_FACTOR
		return 2.0 * ChromeRhythm.INSET_Y + main + ChromeRhythm.CLEAR + sub + 4.0
	return maxf(2.0 * ChromeRhythm.INSET_Y + ChromeRhythm.box_h(UiTheme.bold(),
		FACT_VALUE_ROLE) + 4.0, 34.0)


func _stage_h(usable: float, text: String) -> float:
	var main: float = ChromeRhythm.box_h(UiTheme.bold(), STAGE_DATE_ROLE)
	var count := WikiWrap.lines(UiTheme.medium(), text, UiTypography.size(STAGE_TEXT_ROLE),
		usable - 24.0)
	var sub := float(count) * float(UiTypography.size(STAGE_TEXT_ROLE)) * LINE_FACTOR
	return maxf(2.0 * ChromeRhythm.INSET_Y + main + ChromeRhythm.CLEAR + sub + 4.0, 44.0)


func _action_buttons(items: Array, lane: SheetLane, actions: Array, touch: bool) -> void:
	var h: float = UiChrome.tap_h(BUTTON_H, touch)
	var bold := UiTheme.bold()
	var left := SheetLane.MARGIN
	var right: float = lane.vp.x - SheetLane.MARGIN
	var x := left
	var y := lane.y
	for raw in actions:
		var action: Dictionary = raw
		var label := str(action.get("label", ""))
		var w: float = maxf(ChromeRhythm.plate_w(label, bold, &"meta", 120.0), 120.0)
		w = minf(w, right - left)
		if x > left and x + w > right:
			x = left
			y += h + BUTTON_GAP
		items.append({"id": str(action.get("id", "")), "kind": "button", "label": label,
			"rect": Rect2(x, y, w, h)})
		x += w + BUTTON_GAP
	lane.y = y + h + BUTTON_GAP
	lane.skip(SURFACE_GAP)


func _chrome_title(_view: Dictionary) -> String:
	return "NEWS"


func _chrome_meta(view: Dictionary) -> String:
	return str(view.get("caption", ""))
