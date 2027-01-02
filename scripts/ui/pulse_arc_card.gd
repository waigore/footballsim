class_name PulseArcCard
extends Control


const STRIPE_W := 3.0
const INSET := 14.0
const EDGE := 12.0
const TOP := 8.0
const BADGE_H := 16.0
const CLUB_PX := &"caption"
const HEAD_PX := &"body"
const SUB_PX := &"caption"
const BEAT_PX := &"caption"
const CLUB_LINE_H := 13.0
const HEAD_LINE_H := 16.0
const SUB_LINE_H := 14.0
const BEAT_LINE_H := 13.0
const BEAT_GAP := 2.0
const RULE_BLOCK := 12.0
const BOTTOM := 8.0
const FLAG_SIZE := 11.0
const STRIP_BTN_H := 32.0
const STRIP_PAD := 12.0
const DOOR_GAP := 8.0

var _bg: Panel = null
var _stripe: ColorRect = null
var _rule: ColorRect = null
var _sep: ColorRect = null
var _badge: Label = null
var _date: Label = null
var _club: Label = null
var _headline: Label = null
var _subline: Label = null
var _earlier: Label = null
var _beats: Array = []


static func strip_height(touch: bool) -> float:
	return UiChrome.tap_h(STRIP_BTN_H, touch) + STRIP_PAD


static func _flag_lead() -> float:
	return EntityLabel.flag_box(FLAG_SIZE).x + 6.0


static func _text_width(text: String, px: Variant) -> float:
	return ChromeRhythm.width(UiTypography.font(StringName(px)), text, px)


static func _line_h(design_h: float, px: Variant) -> float:
	var key := StringName(px)
	return ChromeRhythm.pitch(design_h, UiTypography.font(key), key, 0.0)


static func _text_h(text: String, width: float, px: Variant, design_h: float) -> float:
	var key := StringName(px)
	var font := UiTypography.font(key)
	var box := ChromeRhythm.box_h(font, key)
	var line_h := _line_h(design_h, key)
	if font == null or text == "":
		return maxf(box, line_h)
	var measured := ceilf(font.get_multiline_string_size(text,
		HORIZONTAL_ALIGNMENT_LEFT, maxf(width, 1.0), UiTypography.size(key)).y)
	var lines := maxi(WikiWrap.lines(font, text, key, width), 1)
	return maxf(measured, maxf(box, line_h * float(lines)))


static func _date_text(arc: Dictionary) -> String:
	var stamp := str(arc.get("date_label", ""))
	if bool(arc.get("star", false)):
		return "★ · %s" % stamp
	return stamp


static func _date_x(width: float, arc: Dictionary) -> float:
	return maxf(width - EDGE - _text_width(_date_text(arc), &"caption"), INSET)


static func _badge_w(width: float, arc: Dictionary) -> float:
	return maxf(_date_x(width, arc) - INSET - 8.0, 40.0)


static func _badge_h(arc: Dictionary, width: float) -> float:
	var date_w := _text_width(_date_text(arc), &"caption") + 2.0
	return maxf(_text_h(_date_text(arc), date_w, &"caption", BADGE_H),
		_text_h(str(arc.get("badge", "")), _badge_w(width, arc), &"label", BADGE_H))


static func _earlier_text(arc: Dictionary) -> String:
	var earlier := int(arc.get("earlier", 0))
	return "+%d earlier beat%s" % [earlier, "" if earlier == 1 else "s"]


static func _club_text(arc: Dictionary) -> String:
	return "%s · %s" % [str(arc.get("club_name", "")).to_upper(),
		str(arc.get("competition_name", "")).to_upper()]


static func _beat_text(beat: Dictionary) -> String:
	var stamp := str(beat.get("date_label", ""))
	if stamp == "":
		stamp = WorldPulseCopy.short_date(str(beat.get("date", "")))
	return "%s  %s" % [stamp, str(beat.get("text", ""))]


static func measure(arc: Dictionary, width: float, touch: bool) -> float:
	var avail := maxf(width - EDGE - INSET, 80.0)
	var cursor := TOP + _badge_h(arc, width) + 2.0
	var club_avail := maxf(width - EDGE - (INSET + _flag_lead()), 40.0)
	cursor += _text_h(_club_text(arc), club_avail, CLUB_PX, CLUB_LINE_H) + 4.0
	cursor += _text_h(str(arc.get("headline", "")), avail, HEAD_PX, HEAD_LINE_H) + 1.0
	cursor += _text_h(str(arc.get("subline", "")), avail, SUB_PX, SUB_LINE_H) + 6.0
	cursor += RULE_BLOCK
	for raw in arc.get("beats", []):
		cursor += _text_h(_beat_text(raw as Dictionary), avail, BEAT_PX, BEAT_LINE_H) \
			+ BEAT_GAP
	if int(arc.get("earlier", 0)) > 0:
		cursor += _text_h(_earlier_text(arc), avail, BEAT_PX, BEAT_LINE_H) + 2.0
	return cursor + BOTTOM + strip_height(touch)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	_bg = Panel.new()
	_bg.name = "Bg"
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.bg_color = UiTheme.color(&"panel")
	box.border_color = UiTheme.color(&"border")
	box.set_border_width_all(1)
	box.set_corner_radius_all(7)
	_bg.add_theme_stylebox_override("panel", box)
	add_child(_bg)
	_stripe = ColorRect.new()
	_stripe.name = "Stripe"
	_stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stripe)
	_rule = ColorRect.new()
	_rule.name = "Rule"
	_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rule.color = UiTheme.color(&"border")
	add_child(_rule)
	_sep = ColorRect.new()
	_sep.name = "Sep"
	_sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sep.color = UiTheme.color(&"border")
	add_child(_sep)
	_badge = _label("Badge", &"label", true)
	_date = _label("Date", &"caption", true)
	_club = _label("Club", CLUB_PX, true)
	_headline = _label("Headline", HEAD_PX, true)
	_subline = _label("Subline", SUB_PX, false)
	_earlier = _label("Earlier", BEAT_PX, false)


func _label(node_name: String, px: Variant, bold: bool) -> Label:
	var label := LeafText.label(node_name, px, HORIZONTAL_ALIGNMENT_LEFT, bold)
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(label)
	return label


func _beat_label(index: int) -> Label:
	return WikiNodePool.borrow(_beats, self, "Beat", index, func() -> Control:
		var label := LeafText.label("Beat", BEAT_PX, HORIZONTAL_ALIGNMENT_LEFT, false)
		label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		return label) as Label


func show_arc(arc: Dictionary, width: float, touch: bool) -> void:
	var height := measure(arc, width, touch)
	size = Vector2(width, height)
	var avail := maxf(width - EDGE - INSET, 80.0)
	var tone := str(arc.get("tone", "soft"))
	_bg.position = Vector2.ZERO
	_bg.size = Vector2(width, height)
	_bg.visible = true
	_stripe.color = UiTheme.color(StringName(tone))
	_stripe.position = Vector2(0.0, 8.0)
	_stripe.size = Vector2(STRIPE_W, maxf(height - 16.0, 0.0))
	var badge_h := _badge_h(arc, width)
	var cursor := TOP
	_badge.text = str(arc.get("badge", ""))
	_place_date(width, cursor, arc, badge_h)
	_place(_badge, INSET, cursor, _badge_w(width, arc), badge_h, &"label", true,
		UiTheme.color(StringName(tone)))
	cursor += badge_h + 2.0
	var flag_tex: Texture2D = EntityLabel.club_flag(str(arc.get("club_id", "")))
	EntityLabel.flag_at(self, 0, Vector2(INSET, cursor + 1.0), FLAG_SIZE, flag_tex)
	EntityLabel.settle_flags(self, 1 if flag_tex != null else 0)
	var club_text := _club_text(arc)
	var club_x := INSET + _flag_lead()
	var club_avail := maxf(width - EDGE - club_x, 40.0)
	_club.text = club_text
	var club_h := _text_h(club_text, club_avail, CLUB_PX, CLUB_LINE_H)
	_place(_club, club_x, cursor, club_avail, club_h, CLUB_PX, true, UiTheme.color(&"soft"))
	cursor += club_h + 4.0
	_headline.text = str(arc.get("headline", ""))
	var head_h := _text_h(_headline.text, avail, HEAD_PX, HEAD_LINE_H)
	_place(_headline, INSET, cursor, avail, head_h, HEAD_PX, true, UiTheme.color(&"text"))
	cursor += head_h + 1.0
	_subline.text = str(arc.get("subline", ""))
	var sub_h := _text_h(_subline.text, avail, SUB_PX, SUB_LINE_H)
	_place(_subline, INSET, cursor, avail, sub_h, SUB_PX, false, UiTheme.color(&"soft"))
	cursor += sub_h + 6.0
	_rule.position = Vector2(INSET, cursor)
	_rule.size = Vector2(avail, 1.0)
	cursor += RULE_BLOCK
	var beats: Array = arc.get("beats", [])
	for i in range(beats.size()):
		var label := _beat_label(i)
		label.text = _beat_text(beats[i] as Dictionary)
		var beat_h := _text_h(label.text, avail, BEAT_PX, BEAT_LINE_H)
		_place(label, INSET, cursor, avail, beat_h, BEAT_PX, false, UiTheme.color(&"soft"))
		label.visible = true
		cursor += beat_h + BEAT_GAP
	for i in range(beats.size(), _beats.size()):
		(_beats[i] as Label).visible = false
	var earlier := int(arc.get("earlier", 0))
	_earlier.visible = earlier > 0
	if earlier > 0:
		_earlier.text = _earlier_text(arc)
		var earlier_h := _text_h(_earlier.text, avail, BEAT_PX, BEAT_LINE_H)
		_place(_earlier, INSET, cursor, avail, earlier_h, BEAT_PX, false,
			UiTheme.color(&"dim"))
		cursor += earlier_h + 2.0
	var body_bottom := cursor + BOTTOM
	_sep.position = Vector2(INSET, body_bottom)
	_sep.size = Vector2(avail, 1.0)


func _place(label: Label, x: float, y: float, width: float, height: float, px: Variant,
		_bold: bool, ink: Color) -> void:
	label.position = Vector2(x, y)
	label.size = Vector2(width, height)
	UiTypography.apply(label, StringName(px))
	label.add_theme_color_override("font_color", ink)


func _place_date(width: float, y: float, arc: Dictionary, badge_h: float) -> void:
	_date.text = _date_text(arc)
	var starred := bool(arc.get("star", false))
	var ink: Color = UiTheme.color(&"gold") if starred else UiTheme.color(&"dim")
	_date.add_theme_color_override("font_color", ink)
	var text_w := _text_width(_date.text, &"caption") + 2.0
	_place(_date, _date_x(width, arc), y, text_w, badge_h, &"caption", true, ink)


static func primary_door(arc: Dictionary) -> String:
	var family := str(arc.get("family", ""))
	if family == "hot_seat":
		var manager_id := str(arc.get("manager_id", ""))
		if manager_id != "":
			return "manager:" + manager_id
	return "%s:%s" % [family if family == "player" else "club",
		str(arc.get("player_id", "")) if family == "player" else str(arc.get("club_id", ""))]


static func door_items(arc: Dictionary, rect: Rect2, touch: bool) -> Array:
	var out: Array = []
	var strip_h := strip_height(touch)
	var btn_h: float = UiChrome.tap_h(STRIP_BTN_H, touch)
	var y := rect.end.y - strip_h + (strip_h - btn_h) * 0.5
	var x := rect.position.x + INSET
	var avail := maxf(rect.size.x - EDGE - INSET, 80.0)
	var family := str(arc.get("family", ""))
	var secondary_label := "TABLE" if family == "club" else "CLUB"
	var secondary_id := "table" if family == "club" \
		else "club:" + str(arc.get("club_id", ""))
	var sec_w := clampf(_text_width(secondary_label, &"caption") + 24.0, 56.0, avail * 0.35)
	out.append({"id": secondary_id, "kind": "pulse_button", "label": secondary_label,
		"selected": false, "touch": touch, "rect": Rect2(x, y, sec_w, btn_h)})
	var next: Dictionary = arc.get("next_fixture", {})
	if next.is_empty():
		return out
	var watch_x := x + sec_w + DOOR_GAP
	var watch_w := avail - sec_w - DOOR_GAP
	if watch_w <= 24.0:
		return out
	out.append({"id": "toggle:" + str(next.get("id", "")), "kind": "pulse_button",
		"label": str(next.get("label", "")), "selected": bool(next.get("watched", false)),
		"touch": touch, "rect": Rect2(watch_x, y, watch_w, btn_h)})
	return out
