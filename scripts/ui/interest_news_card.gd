class_name InterestNewsCard
extends Panel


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
	_badge = LeafText.label("Badge", InterestNewsGeometry.BADGE_SIZE,
		HORIZONTAL_ALIGNMENT_LEFT, true)
	_badge.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	add_child(_badge)
	_date = LeafText.label("Date", InterestNewsGeometry.DATE_SIZE,
		HORIZONTAL_ALIGNMENT_RIGHT, false)
	_date.add_theme_color_override("font_color", UiTheme.color(&"dim"))
	add_child(_date)
	_club = LeafText.label("Club", InterestNewsGeometry.CLUB_SIZE,
		HORIZONTAL_ALIGNMENT_LEFT, true)
	_club.add_theme_color_override("font_color", UiTheme.color(&"soft"))
	add_child(_club)
	_headline = LeafText.label("Headline", InterestNewsGeometry.HEAD_SIZE,
		HORIZONTAL_ALIGNMENT_LEFT, true)
	_headline.add_theme_color_override("font_color", UiTheme.color(&"text"))
	add_child(_headline)
	_detail = LeafText.label("Detail", InterestNewsGeometry.DETAIL_SIZE,
		HORIZONTAL_ALIGNMENT_LEFT, false)
	_detail.add_theme_color_override("font_color", UiTheme.color(&"dim"))
	add_child(_detail)
	_rationale = LeafText.label("Rationale", InterestNewsGeometry.DETAIL_SIZE,
		HORIZONTAL_ALIGNMENT_LEFT, false)
	_rationale.add_theme_color_override("font_color", UiTheme.color(&"soft"))
	_rationale.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rationale.visible = false
	add_child(_rationale)
	_new = LeafText.label("New", InterestNewsGeometry.BADGE_SIZE,
		HORIZONTAL_ALIGNMENT_RIGHT, true)
	_new.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	add_child(_new)
	_seller = LeafText.label("Seller", InterestNewsGeometry.CLUB_SIZE,
		HORIZONTAL_ALIGNMENT_LEFT, true)
	_seller.add_theme_color_override("font_color", UiTheme.color(&"text"))
	_seller.visible = false
	add_child(_seller)
	_arrow = LeafText.label("Arrow", InterestNewsGeometry.DETAIL_SIZE,
		HORIZONTAL_ALIGNMENT_LEFT, true)
	_arrow.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	_arrow.visible = false
	add_child(_arrow)
	_buyer = LeafText.label("Buyer", InterestNewsGeometry.CLUB_SIZE,
		HORIZONTAL_ALIGNMENT_LEFT, true)
	_buyer.add_theme_color_override("font_color", UiTheme.color(&"text"))
	_buyer.visible = false
	add_child(_buyer)
	_rule = ColorRect.new()
	_rule.name = "Rule"
	_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rule.color = UiTheme.color(&"border")
	_rule.visible = false
	add_child(_rule)
	_earlier = LeafText.label("Earlier", InterestNewsGeometry.DETAIL_SIZE,
		HORIZONTAL_ALIGNMENT_LEFT, false)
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
	_stacked = InterestNewsGeometry.stacked(event, size.x)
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
		var label := LeafText.label("Stage", InterestNewsGeometry.STAGE_SIZE,
			HORIZONTAL_ALIGNMENT_LEFT, false)
		label.add_theme_color_override("font_color", UiTheme.color(&"soft"))
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		return label) as Label


func settle() -> void:
	var w := size.x
	var h := size.y
	_stripe.position = Vector2(0.0, 8.0)
	_stripe.size = Vector2(InterestNewsGeometry.STRIPE_W, maxf(h - 16.0, 0.0))
	if not _saga:
		_settle_flat(w)
		return
	_settle_saga(w)


func _settle_flat(w: float) -> void:
	EntityLabel.settle_flags(self, 0)
	var bases := InterestNewsGeometry.flat_baselines()
	var badge_y := float(bases[0])
	var club_y := float(bases[1])
	var head_y := float(bases[2])
	var detail_y := float(bases[3])
	var flag_h := InterestNewsGeometry.flag_h()
	var date_px := InterestNewsGeometry.DATE_SIZE
	var date_left := maxf(w - InterestNewsGeometry.EDGE 		- _width_of(_date.text, date_px, false), 0.0)
	LeafText.place(_badge, Vector2(InterestNewsGeometry.INSET, badge_y),
		InterestNewsGeometry.BADGE_SIZE,
		maxf(date_left - InterestNewsGeometry.CLEAR_AIR - InterestNewsGeometry.INSET, 0.0))
	_right_text(_date, Vector2(w - InterestNewsGeometry.EDGE, badge_y), date_px, false)
	var flag: Texture2D = EntityLabel.club_flag(str(_event.get("club_id", "")))
	var flag_w: float = EntityLabel.flag_box(flag_h).x
	var flag_gap := InterestNewsGeometry.FLAT_FLAG_GAP
	var club_x: float = InterestNewsGeometry.INSET + (flag_w + flag_gap if flag != null else 0.0)
	var fresh := _new.text != ""
	var badge_px := InterestNewsGeometry.BADGE_SIZE
	var new_total: float = _width_of(_new.text, badge_px, true) if fresh else 0.0
	var new_left := maxf(w - InterestNewsGeometry.EDGE - new_total, 0.0)
	var club_right: float = (new_left - InterestNewsGeometry.CLEAR_AIR) if fresh else (
		w - InterestNewsGeometry.EDGE)
	var club_px := UiTypography.size(InterestNewsGeometry.CLUB_SIZE)
	UiTypography.apply(_club, InterestNewsGeometry.CLUB_SIZE)
	_club.position = Vector2(club_x, club_y - ChromeRhythm.ascent(
		UiTypography.font(InterestNewsGeometry.CLUB_SIZE), club_px))
	_club.size = Vector2(maxf(club_right - club_x, 0.0), float(club_px) * 1.4)
	_right_text(_new, Vector2(w - InterestNewsGeometry.EDGE, club_y), badge_px, true)
	if flag != null:
		EntityLabel.flag_at(self, 0, Vector2(InterestNewsGeometry.INSET, club_y - flag_h),
			flag_h, flag)
	var head_role := InterestNewsGeometry.HEAD_SIZE
	var detail_role := InterestNewsGeometry.DETAIL_SIZE
	var sizes := UiTypography.apply_pair(_headline, _detail, head_role, detail_role)
	_place_baseline(_headline, Vector2(InterestNewsGeometry.INSET, head_y), sizes.x,
		maxf(w - InterestNewsGeometry.EDGE - InterestNewsGeometry.INSET, 0.0))
	_place_baseline(_detail, Vector2(InterestNewsGeometry.INSET, detail_y), sizes.y,
		maxf(w - InterestNewsGeometry.EDGE - InterestNewsGeometry.INSET, 0.0))


func _settle_saga(w: float) -> void:
	EntityLabel.settle_flags(self, 0)
	var g := InterestNewsGeometry.saga_layout(_event, w)
	var edge := InterestNewsGeometry.EDGE
	var inset := InterestNewsGeometry.INSET
	var header_room := maxf(w - edge - inset, 40.0)
	LeafText.place(_badge, Vector2(inset, float(g["badge_y"])),
		InterestNewsGeometry.BADGE_SIZE, header_room)
	_right_text(_date, Vector2(w - edge, float(g["date_y"])),
		InterestNewsGeometry.DATE_SIZE, false)
	_right_text(_new, Vector2(w - edge, float(g["new_y"])),
		InterestNewsGeometry.BADGE_SIZE, true)
	var head_role := InterestNewsGeometry.HEAD_SIZE
	var detail_role := InterestNewsGeometry.DETAIL_SIZE
	var sizes := UiTypography.apply_pair(_headline, _detail, head_role, detail_role)
	_place_baseline(_headline, Vector2(inset, float(g["head_y"])), sizes.x, header_room)
	_place_baseline(_detail, Vector2(inset, float(g["outcome_y"])), sizes.y,
		maxf(w - edge - inset, 40.0))
	var seller_text_x := float(g["seller_text_x"])
	LeafText.place(_seller, Vector2(seller_text_x, float(g["seller_y"])),
		InterestNewsGeometry.CLUB_SIZE, maxf(w - edge - seller_text_x, 40.0))
	var arrow_x := float(g["arrow_x"])
	LeafText.place(_arrow, Vector2(arrow_x, float(g["arrow_y"])),
		InterestNewsGeometry.DETAIL_SIZE, maxf(w - edge - arrow_x, 20.0))
	var buyer_x := float(g["buyer_x"])
	LeafText.place(_buyer, Vector2(buyer_x, float(g["buyer_y"])),
		InterestNewsGeometry.CLUB_SIZE, maxf(w - edge - buyer_x, 40.0))
	var flag_h := float(g["flag_h"])
	var px := InterestNewsGeometry.caption_px()
	var font := InterestNewsGeometry.caption_font()
	var flag_pad := maxf((ChromeRhythm.box_h(font, px) - flag_h) * 0.5, 0.0)
	var seller_tex: Texture2D = EntityLabel.club_flag(str(_event.get("seller_id", "")))
	var buyer_tex: Texture2D = EntityLabel.club_flag(str(_event.get("buyer_id", "")))
	if seller_tex != null:
		var seller_top := float(g["seller_y"]) - ChromeRhythm.ascent(font, px) + flag_pad
		EntityLabel.flag_at(self, 0, Vector2(inset, seller_top), flag_h, seller_tex)
	if buyer_tex != null:
		var buyer_top := float(g["buyer_y"]) - ChromeRhythm.ascent(font, px) + flag_pad
		EntityLabel.flag_at(self, 1, Vector2(float(g["buyer_flag_x"]), buyer_top),
			flag_h, buyer_tex)
	if _rationale.visible:
		UiTypography.apply(_rationale, detail_role)
		var avail_r := float(g["avail"])
		var rline := InterestNewsGeometry.rationale_line()
		_rationale.position = Vector2(inset, float(g["rationale_top"]))
		_rationale.size = Vector2(avail_r, float(g["rationale_lines"]) * rline)
	_rule.position = Vector2(inset, float(g["rule_y"]))
	_rule.size = Vector2(maxf(w - edge - inset, 0.0), 1.0)
	var avail := float(g["avail"])
	var rows: Array = g["stage_rows"]
	for index in range(_visible_stages):
		var label: Label = _stages[index]
		UiTypography.apply(label, InterestNewsGeometry.STAGE_SIZE)
		var row: Dictionary = rows[index]
		label.position = Vector2(inset, float(row["top"]))
		label.size = Vector2(avail, float(row["height"]))
	if _earlier.visible:
		LeafText.place(_earlier, Vector2(inset, float(g["earlier_y"])),
			detail_role, avail)


static func _place_baseline(label: Label, at: Vector2, px: int, width: float) -> void:
	var font := label.get_theme_font("font")
	label.position = Vector2(at.x, at.y - ChromeRhythm.ascent(font, px))
	label.size = Vector2(maxf(width, 0.0), float(px) * 1.4)


static func _width_of(text: String, px: Variant, bold: bool) -> float:
	if px is StringName or px is String:
		var role := StringName(px)
		return ChromeRhythm.width(UiTypography.font(role), text, role)
	var font: Font = UiTheme.bold() if bold else UiTheme.medium()
	return ChromeRhythm.width(font, text, px)


static func _right_text(label: Label, end: Vector2, px: Variant, bold: bool) -> void:
	label.clip_text = false
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var value: int
	if px is StringName or px is String:
		var role := StringName(px)
		UiTypography.apply(label, role)
		value = UiTypography.size(role)
	else:
		value = UiTypography.resolve(px)
		label.add_theme_font_size_override("font_size", UiTypography.resolve(px))
	var text_w: float = _width_of(label.text, px, bold)
	var font := label.get_theme_font("font")
	label.position = Vector2(maxf(end.x - text_w, 0.0),
		end.y - ChromeRhythm.ascent(font, value))
	label.size = Vector2(text_w + 1.0, float(value) * 1.4)
