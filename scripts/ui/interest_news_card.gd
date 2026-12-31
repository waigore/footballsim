class_name InterestNewsCard
extends Panel


const BADGE_SIZE := 9
const DATE_SIZE := 9
const CLUB_SIZE := 9
const HEAD_SIZE := 12
const DETAIL_SIZE := 10
const STAGE_SIZE := 10
const STRIPE_W := 3.0
const INSET := 14.0
const EDGE := 12.0
const CLEAR_AIR := 8.0
const FLAT_BADGE_Y := 17.0
const FLAT_CLUB_Y := 38.0
const FLAT_HEADLINE_Y := 58.0
const FLAT_DETAIL_Y := 78.0
const FLAT_FLAG_H := 11.0
const FLAT_FLAG_GAP := 6.0
const SAGA_TOP := 8.0
const SAGA_HEADER := 24.0
const PLAYER_H := 18.0
const MOVE_H := 20.0
const MOVE_STACK_H := 46.0
const OUTCOME_H := 18.0
const RATIONALE_LINE := 14.0
const RULE_BLOCK := 12.0
const STAGE_LINE := 14.0
const STAGE_GAP := 2.0
const EARLIER_H := 16.0
const SAGA_BOTTOM := 10.0
const STAGE_CHARS := 5.6

var _stripe: ColorRect = null
var _badge: Label = null
var _date: Label = null
var _club: Label = null
var _headline: Label = null
var _detail: Label = null
var _rationale: Label = null
var _new: Label = null
var _seller: Label = null
var _buyer: Label = null
var _arrow: Label = null
var _rule: ColorRect = null
var _earlier: Label = null
var _stages: Array = []
var _event: Dictionary = {}
var _saga := false
var _stacked := false
var _visible_stages := 0


static func measure_saga(event: Dictionary, width: float) -> float:
	var cursor := SAGA_TOP + SAGA_HEADER + PLAYER_H
	cursor += MOVE_STACK_H if stacked(event, width) else MOVE_H
	cursor += OUTCOME_H
	var rationale := str(event.get("rationale", ""))
	if rationale != "":
		cursor += float(_rationale_lines(rationale, maxf(width - EDGE - INSET, 80.0))) \
			* RATIONALE_LINE
	cursor += RULE_BLOCK
	var avail := maxf(width - EDGE - INSET, 80.0)
	for raw in event.get("stages", []):
		var stage: Dictionary = raw
		var text := "%s  %s" % [str(stage.get("date_label", "")), str(stage.get("text", ""))]
		cursor += float(_lines_for(text, avail)) * STAGE_LINE + STAGE_GAP
	if int(event.get("earlier", 0)) > 0:
		cursor += EARLIER_H
	return cursor + SAGA_BOTTOM


static func stacked(event: Dictionary, width: float) -> bool:
	var seller := str(event.get("seller_name", "")).to_upper()
	var buyer := str(event.get("buyer_name", "")).to_upper()
	if seller == "" or buyer == "":
		return false
	var needed := float(seller.length() + buyer.length()) * 6.5 + 58.0
	return needed > maxf(width - EDGE - INSET, 80.0)


static func _lines_for(text: String, width: float) -> int:
	var chars := maxi(int(width / STAGE_CHARS), 18)
	return maxi(int(ceil(float(text.length()) / float(chars))), 1)


static func _rationale_lines(text: String, width: float) -> int:
	return WikiWrap.lines(UiTheme.medium(), text, UiTypography.base_size(&"caption"), width)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	var box := UiTheme.box(&"Panel", &"panel")
	if box != null:
		box.set_corner_radius_all(7)
		box.border_width_left = 1
		box.border_width_top = 1
		box.border_width_right = 1
		box.border_width_bottom = 1
		box.border_color = UiTheme.color(&"border")
		add_theme_stylebox_override("panel", box)
	_build()


func _build() -> void:
	_stripe = ColorRect.new()
	_stripe.name = "Stripe"
	_stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stripe)
	_badge = LeafText.label("Badge", BADGE_SIZE, HORIZONTAL_ALIGNMENT_LEFT, true)
	_badge.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	add_child(_badge)
	_date = LeafText.label("Date", DATE_SIZE, HORIZONTAL_ALIGNMENT_RIGHT, false)
	_date.add_theme_color_override("font_color", UiTheme.color(&"dim"))
	add_child(_date)
	_club = LeafText.label("Club", CLUB_SIZE, HORIZONTAL_ALIGNMENT_LEFT, true)
	_club.add_theme_color_override("font_color", UiTheme.color(&"soft"))
	add_child(_club)
	_headline = LeafText.label("Headline", HEAD_SIZE, HORIZONTAL_ALIGNMENT_LEFT, true)
	_headline.add_theme_color_override("font_color", UiTheme.color(&"text"))
	add_child(_headline)
	_detail = LeafText.label("Detail", DETAIL_SIZE, HORIZONTAL_ALIGNMENT_LEFT, false)
	_detail.add_theme_color_override("font_color", UiTheme.color(&"dim"))
	add_child(_detail)
	_rationale = LeafText.label("Rationale", UiTypography.base_size(&"caption"), HORIZONTAL_ALIGNMENT_LEFT, false)
	_rationale.add_theme_color_override("font_color", UiTheme.color(&"soft"))
	_rationale.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rationale.visible = false
	add_child(_rationale)
	_new = LeafText.label("New", BADGE_SIZE, HORIZONTAL_ALIGNMENT_RIGHT, true)
	_new.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	add_child(_new)
	_seller = LeafText.label("Seller", CLUB_SIZE, HORIZONTAL_ALIGNMENT_LEFT, true)
	_seller.add_theme_color_override("font_color", UiTheme.color(&"text"))
	_seller.visible = false
	add_child(_seller)
	_arrow = LeafText.label("Arrow", DETAIL_SIZE, HORIZONTAL_ALIGNMENT_LEFT, true)
	_arrow.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	_arrow.visible = false
	add_child(_arrow)
	_buyer = LeafText.label("Buyer", CLUB_SIZE, HORIZONTAL_ALIGNMENT_LEFT, true)
	_buyer.add_theme_color_override("font_color", UiTheme.color(&"text"))
	_buyer.visible = false
	add_child(_buyer)
	_rule = ColorRect.new()
	_rule.name = "Rule"
	_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rule.color = UiTheme.color(&"border")
	_rule.visible = false
	add_child(_rule)
	_earlier = LeafText.label("Earlier", DETAIL_SIZE, HORIZONTAL_ALIGNMENT_LEFT, false)
	_earlier.add_theme_color_override("font_color", UiTheme.color(&"dim"))
	_earlier.visible = false
	add_child(_earlier)


func show_event(event: Dictionary) -> void:
	_event = event
	_saga = bool(event.get("saga", false))
	var fresh := bool(event.get("new", false))
	_stripe.color = UiTheme.color(&"gold") if fresh else UiTheme.color(&"panel_light")
	_badge.text = str(event.get("badge", ""))
	_date.text = LeagueInterestNewsCopy.day_label(str(event.get("date", "")))
	_new.text = "NEW" if fresh else ""
	if _saga:
		_show_saga(event)
	else:
		_show_flat(event)
	settle()


func _show_flat(event: Dictionary) -> void:
	_club.visible = true
	_club.text = str(event.get("club_name", "")).to_upper()
	_headline.text = str(event.get("headline", ""))
	_detail.text = str(event.get("detail", ""))
	_rationale.visible = false
	_seller.visible = false
	_buyer.visible = false
	_arrow.visible = false
	_rule.visible = false
	_earlier.visible = false
	for stage in _stages:
		(stage as Label).visible = false
	_visible_stages = 0


func _show_saga(event: Dictionary) -> void:
	_club.visible = false
	_headline.text = str(event.get("player_name", "")).to_upper()
	_detail.text = str(event.get("outcome", ""))
	_rationale.text = str(event.get("rationale", ""))
	_rationale.visible = _rationale.text != ""
	_seller.visible = true
	_buyer.visible = true
	_rule.visible = true
	_seller.text = str(event.get("seller_name", "")).to_upper()
	_buyer.text = str(event.get("buyer_name", "")).to_upper()
	_arrow.visible = _seller.text != "" and _buyer.text != ""
	_stacked = stacked(event, size.x)
	_arrow.text = "↓" if _stacked else "→"
	var stages: Array = event.get("stages", [])
	_visible_stages = stages.size()
	for index in range(stages.size()):
		var stage_label := _stage_label(index)
		var stage: Dictionary = stages[index]
		stage_label.text = "%s  %s" % [str(stage.get("date_label", "")),
			str(stage.get("text", ""))]
		stage_label.visible = true
	for index in range(stages.size(), _stages.size()):
		(_stages[index] as Label).visible = false
	var earlier := int(event.get("earlier", 0))
	_earlier.visible = earlier > 0
	if earlier > 0:
		_earlier.text = "+%d earlier stage%s" % [earlier, "" if earlier == 1 else "s"]


func _stage_label(index: int) -> Label:
	return WikiNodePool.borrow(_stages, self, "Stage", index, func() -> Control:
		var label := LeafText.label("Stage", STAGE_SIZE, HORIZONTAL_ALIGNMENT_LEFT, false)
		label.add_theme_color_override("font_color", UiTheme.color(&"soft"))
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		return label) as Label


func settle() -> void:
	var w := size.x
	var h := size.y
	_stripe.position = Vector2(0.0, 8.0)
	_stripe.size = Vector2(STRIPE_W, maxf(h - 16.0, 0.0))
	if not _saga:
		_settle_flat(w)
		return
	_settle_saga(w)


func _settle_flat(w: float) -> void:
	EntityLabel.settle_flags(self, 0)
	var date_left := maxf(w - EDGE - _width_of(_date.text, DATE_SIZE, false), 0.0)
	LeafText.place(_badge, Vector2(INSET, FLAT_BADGE_Y), BADGE_SIZE,
		maxf(date_left - CLEAR_AIR - INSET, 0.0))
	_right_text(_date, Vector2(w - EDGE, FLAT_BADGE_Y), DATE_SIZE, false)
	var flag: Texture2D = EntityLabel.club_flag(str(_event.get("club_id", "")))
	var flag_w: float = EntityLabel.flag_box(FLAT_FLAG_H).x
	var club_x: float = INSET + (flag_w + FLAT_FLAG_GAP if flag != null else 0.0)
	var fresh := _new.text != ""
	var new_total: float = _width_of(_new.text, BADGE_SIZE, true) if fresh else 0.0
	var new_left := maxf(w - EDGE - new_total, 0.0)
	var club_right: float = (new_left - CLEAR_AIR) if fresh else (w - EDGE)
	_club.position = Vector2(club_x, FLAT_CLUB_Y - WikiText.ascent(_club, CLUB_SIZE))
	_club.size = Vector2(maxf(club_right - club_x, 0.0), float(CLUB_SIZE) * 1.4)
	_right_text(_new, Vector2(w - EDGE, FLAT_CLUB_Y), BADGE_SIZE, true)
	if flag != null:
		EntityLabel.flag_at(self, 0, Vector2(INSET, FLAT_CLUB_Y - FLAT_FLAG_H),
			FLAT_FLAG_H, flag)
	LeafText.place(_headline, Vector2(INSET, FLAT_HEADLINE_Y), HEAD_SIZE,
		maxf(w - EDGE - INSET, 0.0))
	LeafText.place(_detail, Vector2(INSET, FLAT_DETAIL_Y), DETAIL_SIZE,
		maxf(w - EDGE - INSET, 0.0))


func _settle_saga(w: float) -> void:
	EntityLabel.settle_flags(self, 0)
	LeafText.place(_badge, Vector2(INSET, SAGA_TOP + 10.0), BADGE_SIZE,
		maxf(w - EDGE - INSET, 40.0))
	_right_text(_date, Vector2(w - EDGE, SAGA_TOP + 10.0), DATE_SIZE, false)
	_right_text(_new, Vector2(w - EDGE, SAGA_TOP + 25.0), BADGE_SIZE, true)
	var cursor := SAGA_TOP + SAGA_HEADER
	LeafText.place(_headline, Vector2(INSET, cursor + 12.0), HEAD_SIZE,
		maxf(w - EDGE - INSET, 40.0))
	cursor += PLAYER_H
	cursor = _place_move(w, cursor)
	LeafText.place(_detail, Vector2(INSET, cursor + 12.0), DETAIL_SIZE,
		maxf(w - EDGE - INSET, 40.0))
	cursor += OUTCOME_H
	if _rationale.visible:
		var avail_r := maxf(w - EDGE - INSET, 80.0)
		var lines_r := _rationale_lines(_rationale.text, avail_r)
		_rationale.position = Vector2(INSET, cursor)
		_rationale.size = Vector2(avail_r, float(lines_r) * RATIONALE_LINE)
		cursor += float(lines_r) * RATIONALE_LINE
	_rule.position = Vector2(INSET, cursor + 4.0)
	_rule.size = Vector2(maxf(w - EDGE - INSET, 0.0), 1.0)
	cursor += RULE_BLOCK
	var avail := maxf(w - EDGE - INSET, 80.0)
	for index in range(_visible_stages):
		var label: Label = _stages[index]
		var lines := _lines_for(label.text, avail)
		label.position = Vector2(INSET, cursor)
		label.size = Vector2(avail, float(lines) * STAGE_LINE)
		cursor += float(lines) * STAGE_LINE + STAGE_GAP
	if _earlier.visible:
		LeafText.place(_earlier, Vector2(INSET, cursor + 10.0), DETAIL_SIZE, avail)


func _place_move(w: float, cursor: float) -> float:
	var flag_h := 11.0
	var flag_w: float = EntityLabel.flag_box(flag_h).x
	var gap := 6.0
	var seller_id := str(_event.get("seller_id", ""))
	var buyer_id := str(_event.get("buyer_id", ""))
	var seller_tex: Texture2D = EntityLabel.club_flag(seller_id)
	var buyer_tex: Texture2D = EntityLabel.club_flag(buyer_id)
	var seller_x := INSET
	var seller_text_x := INSET + flag_w + gap
	if _stacked:
		if seller_tex != null:
			EntityLabel.flag_at(self, 0, Vector2(seller_x, cursor + 1.0), flag_h, seller_tex)
		LeafText.place(_seller, Vector2(seller_text_x, cursor + 11.0), CLUB_SIZE,
			maxf(w - EDGE - seller_text_x, 40.0))
		if _arrow.visible:
			LeafText.place(_arrow, Vector2(seller_text_x, cursor + 26.0), DETAIL_SIZE,
				maxf(w - EDGE - seller_text_x, 40.0))
		if buyer_tex != null:
			EntityLabel.flag_at(self, 1, Vector2(seller_x, cursor + 28.0), flag_h, buyer_tex)
		LeafText.place(_buyer, Vector2(seller_text_x, cursor + 39.0), CLUB_SIZE,
			maxf(w - EDGE - seller_text_x, 40.0))
		return cursor + MOVE_STACK_H
	if seller_tex != null:
		EntityLabel.flag_at(self, 0, Vector2(seller_x, cursor + 1.0), flag_h, seller_tex)
	LeafText.place(_seller, Vector2(seller_text_x, cursor + 12.0), CLUB_SIZE,
		maxf(w - EDGE - seller_text_x, 40.0))
	var seller_w := _text_width(_seller.text, CLUB_SIZE)
	var arrow_x := seller_text_x + seller_w + 8.0
	LeafText.place(_arrow, Vector2(arrow_x, cursor + 12.0), DETAIL_SIZE,
		maxf(w - EDGE - arrow_x, 20.0))
	var arrow_w := _text_width(_arrow.text, DETAIL_SIZE)
	var buyer_flag_x := arrow_x + arrow_w + 8.0
	if buyer_tex != null:
		EntityLabel.flag_at(self, 1, Vector2(buyer_flag_x, cursor + 1.0), flag_h, buyer_tex)
	var buyer_x := buyer_flag_x + flag_w + gap
	LeafText.place(_buyer, Vector2(buyer_x, cursor + 12.0), CLUB_SIZE,
		maxf(w - EDGE - buyer_x, 40.0))
	return cursor + MOVE_H


static func _text_width(text: String, px: int) -> float:
	return UiTheme.bold().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x


static func _width_of(text: String, px: int, bold: bool) -> float:
	var font: Font = UiTheme.bold() if bold else UiTheme.medium()
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x


static func _right_text(label: Label, end: Vector2, px: int, bold: bool) -> void:
	label.add_theme_font_size_override("font_size", px)
	label.clip_text = false
	var text_w: float = _width_of(label.text, px, bold)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.position = Vector2(maxf(end.x - text_w, 0.0), end.y - WikiText.ascent(label, px))
	label.size = Vector2(text_w + 1.0, float(px) * 1.4)
