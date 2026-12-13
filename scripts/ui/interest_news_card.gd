class_name InterestNewsCard
extends Panel


const BADGE_SIZE := 9
const DATE_SIZE := 9
const CLUB_SIZE := 9
const HEAD_SIZE := 12
const DETAIL_SIZE := 10
const STRIPE_W := 3.0
const INSET := 14.0
const EDGE := 12.0


var _stripe: ColorRect = null
var _badge: Label = null
var _date: Label = null
var _club: Label = null
var _headline: Label = null
var _detail: Label = null
var _new: Label = null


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
	_new = LeafText.label("New", BADGE_SIZE, HORIZONTAL_ALIGNMENT_RIGHT, true)
	_new.add_theme_color_override("font_color", UiTheme.color(&"ink"))
	add_child(_new)


func show_event(event: Dictionary) -> void:
	var fresh := bool(event.get("new", false))
	_stripe.color = UiTheme.color(&"gold") if fresh else UiTheme.color(&"panel_light")
	_badge.text = str(event.get("badge", ""))
	_date.text = FixtureCalendar.day_label(str(event.get("date", "")))
	_club.text = str(event.get("club_name", "")).to_upper()
	_headline.text = str(event.get("headline", ""))
	_detail.text = str(event.get("detail", ""))
	_new.text = "NEW" if fresh else ""
	var flag: Texture2D = EntityLabel.club_flag(str(event.get("club_id", "")))
	EntityLabel.flag_at(self, 0, Vector2(INSET, 34.0), 11.0, flag)
	EntityLabel.settle_flags(self, 1 if flag != null else 0)
	settle()


func settle() -> void:
	var w := size.x
	var h := size.y
	_stripe.position = Vector2(0.0, 8.0)
	_stripe.size = Vector2(STRIPE_W, maxf(h - 16.0, 0.0))
	LeafText.place(_badge, Vector2(INSET, 22.0), BADGE_SIZE, maxf(w - EDGE - INSET, 40.0))
	LeafText.place_right(_date, Vector2(w - EDGE, 21.0), DATE_SIZE)
	LeafText.place_right(_new, Vector2(w - EDGE, 37.0), BADGE_SIZE)
	var flag_w: float = EntityLabel.icon_size(11.0).x + 6.0
	_club.position = Vector2(INSET + flag_w, 34.0 - WikiText.ascent(_club, CLUB_SIZE))
	_club.size = Vector2(maxf(w - EDGE - INSET - flag_w, 40.0), float(CLUB_SIZE) * 1.4)
	LeafText.place(_headline, Vector2(INSET, 52.0), HEAD_SIZE, maxf(w - EDGE - INSET, 40.0))
	LeafText.place(_detail, Vector2(INSET, 70.0), DETAIL_SIZE, maxf(w - EDGE - INSET, 40.0))
