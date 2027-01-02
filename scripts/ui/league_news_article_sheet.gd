class_name LeagueNewsArticleSheet
extends LeagueBoardSheet


const PAD := 24.0
const PARA_GAP := 8.0
const SECTION_GAP := 12.0
const CAPTION_H := 20.0
const CAPTION_GAP := 4.0
const FACT_H := 34.0
const FACT_STACK_W := 520.0
const FACT_STACK_H := 48.0
const STAGE_H := 34.0
const BUTTON_H := 34.0
const BUTTON_GAP := 8.0
const ROW_GAP := 2.0
const TITLE_ROLE := &"subhead"
const TITLE_TOUCH_ROLE := &"section"
const BODY_ROLE := &"meta"
const TRAILING := 24.0
const MISSING_NOTE := "THIS STORY IS NO LONGER AVAILABLE."


func _init() -> void:
	board = NewsBoard.new()
	names = (board as NewsBoard).names


func _chrome_title(_view: Dictionary) -> String:
	return "NEWS"


func _chrome_meta(view: Dictionary) -> String:
	return str(view.get("caption", ""))


func _layout(items: Array, vp: Vector2, view: Dictionary, start: float, _row_h: float,
		touch: bool) -> void:
	var usable := vp.x - PAD * 2.0
	var y := start
	if bool(view.get("missing", false)):
		items.append({"id": "", "kind": "note", "label": MISSING_NOTE,
			"rect": Rect2(PAD, y, usable, UiChrome.tap_h(44.0, touch))})
		return
	var copy: Dictionary = view.get("copy", {}) as Dictionary
	var article: Dictionary = view.get("article", {}) as Dictionary
	var reader_h: float = NewsHeroCard.measure(usable, "reader", copy, touch)
	items.append({"id": "", "kind": "news_reader", "variant": "reader", "article": article,
		"facts": view.get("facts", {}), "copy": copy, "touch": touch,
		"unread": int(article.get("viewed", 1)) == 0,
		"rect": Rect2(PAD, y, usable, reader_h)})
	y += reader_h + SECTION_GAP
	y = _para(items, usable, y, "news_title", str(copy.get("headline", "")),
		TITLE_TOUCH_ROLE if touch else TITLE_ROLE, PARA_GAP)
	var deck := str(copy.get("deck", ""))
	if deck != "":
		y = _para(items, usable, y, "news_deck", deck, BODY_ROLE, PARA_GAP)
	var body: Array = copy.get("body", []) as Array
	var wrote := false
	for entry in body:
		var text := str(entry)
		if text == "":
			continue
		y = _para(items, usable, y, "news_para", text, BODY_ROLE, PARA_GAP)
		wrote = true
	if wrote:
		y += SECTION_GAP - PARA_GAP
	y = _facts(items, usable, y, copy.get("key_facts", []) as Array, touch)
	y = _timeline(items, usable, y, copy.get("timeline", []) as Array, touch)
	y = _related(items, usable, y, view.get("related", []) as Array, touch)
	y = _actions(items, usable, y, view.get("actions", []) as Array, touch)
	items.append({"id": "", "kind": "caption", "label": "",
		"rect": Rect2(PAD, y, usable, TRAILING)})


func _text_h(text: String, role: Variant, width: float) -> float:
	if text == "":
		return 0.0
	var font: Font = UiTypography.font(StringName(role))
	var px: int = UiTypography.size(StringName(role))
	var measured := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT,
		maxf(width, 1.0), px)
	return maxf(ceilf(measured.y), float(px))


func _para(items: Array, usable: float, top: float, kind: String, text: String,
		role: Variant, gap: float) -> float:
	if text == "":
		return top
	var h := _text_h(text, role, usable)
	items.append({"id": "", "kind": kind, "text": text, "role": StringName(role),
		"rect": Rect2(PAD, top, usable, h)})
	return top + h + gap


func _caption(items: Array, label: String, usable: float, top: float) -> float:
	items.append({"id": "", "kind": "caption", "label": label,
		"rect": Rect2(PAD, top, usable, CAPTION_H)})
	return top + CAPTION_H + CAPTION_GAP


func _facts(items: Array, usable: float, top: float, pairs: Array, touch: bool) -> float:
	if pairs.is_empty():
		return top
	var y := _caption(items, "KEY FACTS", usable, top)
	var narrow := usable < FACT_STACK_W
	var row_h: float = UiChrome.tap_h(FACT_STACK_H if narrow else FACT_H, touch)
	for item in pairs:
		var pair: Dictionary = item as Dictionary
		items.append({"id": "", "kind": "news_fact",
			"label": str(pair.get("label", "")), "value": str(pair.get("value", "")),
			"narrow": narrow, "rect": Rect2(PAD, y, usable, row_h)})
		y += row_h
	return y + SECTION_GAP


func _timeline(items: Array, usable: float, top: float, timeline: Array,
		touch: bool) -> float:
	if timeline.is_empty():
		return top
	var y := _caption(items, "SAGA TIMELINE", usable, top)
	var row_h: float = UiChrome.tap_h(STAGE_H, touch)
	for item in timeline:
		var stage: Dictionary = item as Dictionary
		items.append({"id": "", "kind": "news_stage",
			"date_label": str(stage.get("date_label", "")),
			"text": str(stage.get("text", "")),
			"current": bool(stage.get("current", false)),
			"rect": Rect2(PAD, y, usable, row_h)})
		y += row_h + ROW_GAP
	return y + SECTION_GAP - ROW_GAP


func _related(items: Array, usable: float, top: float, related: Array,
		touch: bool) -> float:
	if related.is_empty():
		return top
	var y := _caption(items, "RELATED COVERAGE", usable, top)
	var row_h: float = UiChrome.tap_h(ROW_H, touch)
	for item in related:
		var row: Dictionary = item as Dictionary
		items.append({"id": "news:open:%d" % int(row.get("id", 0)), "kind": "news_row",
			"row": row, "rect": Rect2(PAD, y, usable, row_h)})
		y += row_h + ROW_GAP
	return y + SECTION_GAP - ROW_GAP


func _actions(items: Array, usable: float, top: float, actions: Array, touch: bool) -> float:
	if actions.is_empty():
		return top
	var y := top
	var x := PAD
	var button_h: float = UiChrome.tap_h(BUTTON_H, touch)
	for item in actions:
		var action: Dictionary = item as Dictionary
		var label := str(action.get("label", ""))
		var w: float = UiChrome.text_width(UiTheme.medium(), label, &"body") + 24.0
		w = minf(w, usable)
		if x > PAD and x + w > PAD + usable:
			x = PAD
			y += button_h + BUTTON_GAP
		items.append({"id": str(action.get("id", "")), "kind": "button", "label": label,
			"rect": Rect2(x, y, w, button_h)})
		x += w + BUTTON_GAP
	return y + button_h + BUTTON_GAP


# gd-tools: no cover start

func draw_chrome(c: CanvasItem, vp: Vector2, fonts: Dictionary, view: Dictionary,
		_hints: DateHints) -> void:
	LeagueExtra.header(c, vp, fonts, _chrome_title(view), _chrome_meta(view), 0.0, true,
		bool(view.get("touch", false)))

# gd-tools: no cover end
