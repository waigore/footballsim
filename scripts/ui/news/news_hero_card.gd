class_name NewsHeroCard
extends PanelContainer

signal card_pressed(article_id: int)

const VARIANT_LEAD := "lead"
const VARIANT_GRID := "grid"
const VARIANT_BANNER := "banner"
const PAD := 8.0
const CLEAR := 8.0
const WIDE_MIN := 600.0
const LEAD_WIDE_ASPECT := 9.0 / 16.0
const LEAD_NARROW_ASPECT := 10.0 / 16.0
const LEAD_CAP_WIDE := 300.0
const BANNER_CAP_WIDE := 260.0
const BANNER_CAP_PHONE := 180.0
const FALLBACK_HEADLINE := "NEWS UPDATE"
const FALLBACK_DECK := "Latest from the newsroom."

var article_id := 0
var variant := VARIANT_GRID
var _article: Dictionary = {}
var _facts: Dictionary = {}
var _copy: Dictionary = {}
var _currency := ""
var _unread := false
var _touch := false
var _pressed := false
var _body: Control = null
var _visual: NewsHeroVisual = null
var _headline: Label = null
var _deck: Label = null


func _init() -> void:
	theme = UiTheme.theme()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	clip_contents = true
	_body = Control.new()
	_body.name = "Body"
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.clip_contents = true
	add_child(_body)
	_visual = NewsHeroVisual.new()
	_visual.name = "Visual"
	_body.add_child(_visual)
	_headline = WikiText.label(_body, "Headline", &"lead", true, UiTheme.color(&"text"))
	_headline.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_headline.clip_text = false
	_deck = WikiText.label(_body, "Deck", &"meta", false, UiTheme.color(&"soft"))
	_deck.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_deck.clip_text = false
	resized.connect(_layout)
	focus_entered.connect(_repaint)
	focus_exited.connect(_repaint)
	gui_input.connect(_on_gui_input)
	_paint_frame()


static func resolve_variant(variant_name: String) -> String:
	var key := variant_name.strip_edges().to_lower()
	if key == "hero" or key == VARIANT_LEAD:
		return VARIANT_LEAD
	if key == "card" or key == VARIANT_GRID:
		return VARIANT_GRID
	if key == "reader" or key == VARIANT_BANNER:
		return VARIANT_BANNER
	return VARIANT_GRID


static func size_bucket_for(width: float, variant_name: String) -> String:
	if resolve_variant(variant_name) == VARIANT_GRID:
		return "thumb"
	return "hero_wide" if width >= WIDE_MIN else "hero_narrow"


static func visual_height(width: float, variant_name: String) -> float:
	var w := maxf(width, 1.0)
	var resolved := resolve_variant(variant_name)
	if resolved == VARIANT_GRID:
		return w * LEAD_WIDE_ASPECT
	if resolved == VARIANT_BANNER:
		var cap := BANNER_CAP_WIDE if w >= WIDE_MIN else BANNER_CAP_PHONE
		var aspect := LEAD_WIDE_ASPECT if w >= WIDE_MIN else LEAD_NARROW_ASPECT
		return minf(w * aspect, cap)
	var aspect := LEAD_WIDE_ASPECT if w >= WIDE_MIN else LEAD_NARROW_ASPECT
	var height: float = w * aspect
	if w >= WIDE_MIN:
		return minf(height, LEAD_CAP_WIDE)
	return height


static func measure(width: float, variant_name: String = VARIANT_GRID,
		card_copy: Dictionary = {}, _touch: bool = false) -> float:
	var w := maxf(width, 1.0)
	var resolved := resolve_variant(variant_name)
	var vh := visual_height(w, resolved)
	if resolved == VARIANT_BANNER:
		return vh
	var roles := _roles_for(w, resolved)
	var inner := maxf(w - PAD * 2.0, 1.0)
	var headline := _pick_text(card_copy, "headline", FALLBACK_HEADLINE)
	var deck := _pick_text(card_copy, "deck", FALLBACK_DECK)
	var hh := _text_block_height(headline, roles["headline"], inner, roles["headline_lines"])
	var dh := _text_block_height(deck, roles["deck"], inner, roles["deck_lines"])
	return vh + CLEAR + hh + CLEAR + dh + PAD


func layout_now() -> void:
	_layout()


func name_zones() -> Array:
	var out: Array = []
	if _visual == null:
		return out
	var offset := _visual.position
	for zone in _visual.club_zones():
		var rect: Rect2 = zone["rect"] as Rect2
		out.append({"rect": Rect2(offset + rect.position, rect.size),
			"id": str(zone.get("id", "")), "kind": InterestNames.CLUB})
	var player_id := str(_facts.get("player_id", ""))
	var player_name := str(_facts.get("player_name", "")).strip_edges().to_lower()
	if player_id == "" or player_name == "":
		return out
	var player_rect := _player_rect(player_name)
	if player_rect.size.x > 0.0:
		out.append({"rect": player_rect, "id": player_id, "kind": InterestNames.PLAYER})
	return out


func _player_rect(player_name: String) -> Rect2:
	for label in [_headline, _deck]:
		var control: Label = label as Label
		if control == null or not control.visible or control.text == "":
			continue
		if control.text.to_lower().contains(player_name):
			return Rect2(control.position, control.size)
	return Rect2()


func _ready() -> void:
	_paint_frame()
	_layout()


func show_article(article: Dictionary = {}, facts: Dictionary = {}, card_copy: Dictionary = {},
		variant_name: String = VARIANT_GRID, currency: String = "",
		unread_followed: bool = false, touch: bool = false) -> void:
	_article = article
	_facts = facts.duplicate()
	if _facts.is_empty():
		_facts = NewsCopyText.row_facts(article)
	_copy = card_copy.duplicate()
	variant = resolve_variant(variant_name)
	_currency = currency
	_unread = unread_followed
	_touch = touch
	article_id = int(article.get("id", card_copy.get("article_id", 0)))
	_layout()


static func _pick_text(copy: Dictionary, key: String, fallback: String) -> String:
	var value := NewsCopyText.clean(copy.get(key, ""))
	if value == "":
		return fallback
	return value


static func _roles_for(width: float, variant_name: String) -> Dictionary:
	if variant_name == VARIANT_LEAD:
		var headline_role: StringName = &"headline" if width >= WIDE_MIN else &"title"
		return {"headline": headline_role, "deck": &"body", "headline_lines": 2,
			"deck_lines": 2}
	return {"headline": &"lead", "deck": &"meta", "headline_lines": 2, "deck_lines": 1}


static func _fit_text(font: Font, text: String, px: int, width: float,
		max_lines: int) -> String:
	if text == "" or font == null:
		return ""
	var limit := font.get_height(px) * float(max_lines) + 0.5
	if _wrapped_h(font, text, px, width) <= limit:
		return text
	var words: Array = Array(text.split(" ", false))
	while words.size() > 1:
		words.pop_back()
		var probe := " ".join(words).strip_edges() + "…"
		if _wrapped_h(font, probe, px, width) <= limit:
			return probe
	return ChromeRhythm.fit(text, font, px, width)


static func _wrapped_h(font: Font, text: String, px: int, width: float) -> float:
	return font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT,
		maxf(width, 1.0), px).y


static func _text_block_height(text: String, role: StringName, width: float,
		max_lines: int) -> float:
	var font := UiTypography.font(role)
	var px := UiTypography.size(role)
	var fitted := _fit_text(font, text, px, width, max_lines)
	if fitted == "":
		return 0.0
	return maxf(_wrapped_h(font, fitted, px, width), ChromeRhythm.box_h(font, role))


func _layout() -> void:
	var w := size.x
	if w <= 0.0:
		return
	var resolved := resolve_variant(variant)
	var bucket := size_bucket_for(w, resolved)
	var vh := visual_height(w, resolved)
	var inner := maxf(w - PAD * 2.0, 1.0)
	_body.position = Vector2.ZERO
	_body.size = Vector2(w, maxf(size.y, vh))
	_visual.position = Vector2.ZERO
	_visual.size = Vector2(w, vh)
	_visual.show_article(_article, _facts, _copy, bucket, _currency, _unread)
	if resolved == VARIANT_BANNER:
		_headline.visible = false
		_deck.visible = false
		custom_minimum_size = Vector2(0.0, vh)
		return
	var roles := _roles_for(w, resolved)
	var headline := _pick_text(_copy, "headline", FALLBACK_HEADLINE)
	var deck := _pick_text(_copy, "deck", FALLBACK_DECK)
	var hf := UiTypography.font(roles["headline"])
	var hp := UiTypography.size(roles["headline"])
	var hfitted := _fit_text(hf, headline, hp, inner, roles["headline_lines"])
	var hh := maxf(_wrapped_h(hf, hfitted, hp, inner),
		ChromeRhythm.box_h(hf, roles["headline"]))
	var df := UiTypography.font(roles["deck"])
	var dp := UiTypography.size(roles["deck"])
	var dfitted := _fit_text(df, deck, dp, inner, roles["deck_lines"])
	var dh := maxf(_wrapped_h(df, dfitted, dp, inner), ChromeRhythm.box_h(df, roles["deck"]))
	UiTypography.apply(_headline, roles["headline"])
	_headline.text = hfitted
	_headline.position = Vector2(PAD, vh + CLEAR)
	_headline.size = Vector2(inner, hh)
	_headline.visible = true
	UiTypography.apply(_deck, roles["deck"])
	_deck.text = dfitted
	_deck.position = Vector2(PAD, vh + CLEAR + hh + CLEAR)
	_deck.size = Vector2(inner, dh)
	_deck.visible = true
	var needed := vh + CLEAR + hh + CLEAR + dh + PAD
	custom_minimum_size = Vector2(0.0, needed)
	_body.size = Vector2(w, maxf(size.y, needed))


func _paint_frame() -> void:
	var fill := UiTheme.color(&"panel")
	var edge := UiTheme.color(&"border")
	var width := 1
	if has_focus():
		edge = UiTheme.color(&"gold")
		width = 2
	if _pressed:
		fill = UiTheme.color(&"panel_light")
		edge = UiTheme.color(&"gold")
		width = 2
	var box := BoardPool.plate(fill, 12, edge, width)
	box.content_margin_left = 0.0
	box.content_margin_top = 0.0
	box.content_margin_right = 0.0
	box.content_margin_bottom = 0.0
	add_theme_stylebox_override("panel", box)


func _repaint() -> void:
	_paint_frame()


func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press()
		elif _pressed:
			_release(Rect2(Vector2.ZERO, size).has_point(event.position))
		_consume()
	elif event is InputEventScreenTouch and event.index == 0:
		if event.pressed:
			_press()
		elif _pressed:
			_release(Rect2(Vector2.ZERO, size).has_point(event.position))
		_consume()
	elif event is InputEventScreenDrag and _pressed:
		if not Rect2(Vector2.ZERO, size).has_point(event.position):
			_pressed = false
			_repaint()
		_consume()
	elif event.is_action_pressed("ui_accept"):
		_press()
		_release(true)
		_consume()


func _press() -> void:
	if _pressed:
		return
	_pressed = true
	grab_focus()
	_repaint()


func _release(inside: bool) -> void:
	var was_pressed := _pressed
	_pressed = false
	_repaint()
	if inside and was_pressed:
		card_pressed.emit(article_id)


func _consume() -> void:
	if is_inside_tree():
		accept_event()
