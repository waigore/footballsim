class_name CupCard
extends Panel

const NAME_SIZE := &"lead"
const STAGE_SIZE := &"caption"
const FULL_SIZE := &"caption"
const LINE_SIZE := &"label"
const HINT_SIZE := &"caption"
const STRIPE_W := 3.0
const PILL_H := 18.0
const PILL_PAD := 18.0
const EDGE := 12.0
const INSET := 14.0
const LINE_Y := 48.0


static func pill_h() -> float:
	return maxf(PILL_H, ChromeRhythm.box_h(UiTypography.font(STAGE_SIZE), STAGE_SIZE) + 6.0)


static func name_y() -> float:
	return maxf(26.0, 8.0 + ChromeRhythm.ascent(UiTypography.font(NAME_SIZE), NAME_SIZE))


static func line_y() -> float:
	var name_font: Font = UiTypography.font(NAME_SIZE)
	var line_font: Font = UiTypography.font(LINE_SIZE)
	return maxf(LINE_Y, name_y() + ChromeRhythm.descent(name_font, NAME_SIZE) + 6.0
		+ ChromeRhythm.ascent(line_font, LINE_SIZE))


static func card_height(design: float) -> float:
	var line_font: Font = UiTypography.font(LINE_SIZE)
	var hint_font: Font = UiTypography.font(HINT_SIZE)
	var used: float = line_y() + ChromeRhythm.descent(line_font, LINE_SIZE) + 8.0 \
		+ ChromeRhythm.box_h(hint_font, HINT_SIZE) + 12.0
	return maxf(design, used)

var complete := false

var pending := false

var _stripe: ColorRect = null
var _name: Label = null
var _full: Label = null
var _badge: Label = null
var _pill: Panel = null
var _stage: Label = null
var _line: Label = null
var _hint: Label = null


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
	var pill_box := UiTheme.box(&"Panel", &"panel_light")
	if pill_box != null:
		pill_box.set_corner_radius_all(4)
		pill_box.border_width_left = 1
		pill_box.border_width_top = 1
		pill_box.border_width_right = 1
		pill_box.border_width_bottom = 1
		pill_box.border_color = UiTheme.color(&"border")
		pill_box.content_margin_left = 0.0
		pill_box.content_margin_right = 0.0
		pill_box.content_margin_top = 0.0
		pill_box.content_margin_bottom = 0.0
	_build(pill_box)


func _build(pill_box: StyleBoxFlat) -> void:
	_stripe = ColorRect.new()
	_stripe.name = "Stripe"
	_stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stripe)
	_name = LeafText.label("Name", NAME_SIZE, HORIZONTAL_ALIGNMENT_LEFT, true)
	_name.add_theme_color_override("font_color", UiTheme.color(&"text"))
	add_child(_name)
	_full = LeafText.label("Full", FULL_SIZE, HORIZONTAL_ALIGNMENT_LEFT, false)
	_full.add_theme_color_override("font_color", UiTheme.color(&"dim"))
	add_child(_full)
	_badge = LeafText.label("Badge", STAGE_SIZE, HORIZONTAL_ALIGNMENT_RIGHT, true)
	_badge.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	_badge.visible = false
	add_child(_badge)
	_pill = Panel.new()
	_pill.name = "Stage"
	_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if pill_box != null:
		_pill.add_theme_stylebox_override("panel", pill_box)
	add_child(_pill)
	_stage = LeafText.label("StageText", STAGE_SIZE, HORIZONTAL_ALIGNMENT_LEFT, true)
	_stage.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	_stage.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stage.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_pill.add_child(_stage)
	_line = LeafText.label("Line", LINE_SIZE, HORIZONTAL_ALIGNMENT_LEFT, true)
	add_child(_line)
	_hint = LeafText.label("Hint", HINT_SIZE, HORIZONTAL_ALIGNMENT_LEFT, false)
	_hint.add_theme_color_override("font_color", UiTheme.color(&"dim"))
	add_child(_hint)


func show_cup(cup: Dictionary, winner: Dictionary = {}) -> void:
	var winner_flag: Texture2D = winner.get("flag", null) as Texture2D
	pending = bool(cup.get("pending_draw", false))
	complete = bool(cup.get("complete", false))
	_stripe.color = UiTheme.color(&"gold") if pending else UiTheme.color(&"panel_light")
	_name.text = str(cup.get("name", ""))
	_full.text = str(cup.get("full", ""))
	_badge.visible = str(cup.get("detail", "full")) == "fast"
	_badge.text = "FAST"
	var lines := LeagueCupsSheet.card_lines(cup)
	_stage.text = str(lines[0])
	_line.text = str(lines[1])
	var lead: float = EntityLabel.flag_at(self, 0, Vector2(INSET, line_y() - 14.0), 12.0,
		winner_flag if complete else null)
	EntityLabel.settle_flags(self, 1 if complete and winner_flag != null else 0)
	_line.position.x = INSET + lead
	_line.add_theme_color_override("font_color",
		UiTheme.color(&"gold") if complete else UiTheme.color(&"soft"))
	_hint.text = "THE DRAW IS READY" if pending \
		else str(cup.get("hint", "BRACKET ›"))
	settle()


func settle() -> void:
	var w := size.x
	var h := size.y
	_stripe.position = Vector2(0.0, 8.0)
	_stripe.size = Vector2(STRIPE_W, maxf(h - 16.0, 0.0))
	var stage_w: float = ChromeRhythm.width(UiTypography.font(STAGE_SIZE), _stage.text,
		STAGE_SIZE) + PILL_PAD
	var pill_x: float = maxf(w - EDGE - stage_w, INSET)
	var pill_top: float = 12.0
	var stage_h: float = pill_h()
	_pill.position = Vector2(pill_x, pill_top)
	_pill.size = Vector2(stage_w, stage_h)
	_stage.position = Vector2.ZERO
	_stage.size = Vector2(stage_w, stage_h)
	var badge_w: float = 0.0
	if _badge.visible:
		badge_w = ChromeRhythm.width(UiTypography.font(STAGE_SIZE), _badge.text, STAGE_SIZE)
	var badge_x: float = maxf(pill_x - badge_w - 8.0, INSET)
	if _badge.visible:
		_badge.position = Vector2(badge_x, pill_top)
		_badge.size = Vector2(badge_w, stage_h)
	var right_edge: float = badge_x - 6.0 if _badge.visible else pill_x - 8.0
	var name_room: float = maxf(right_edge - INSET, 40.0)
	LeafText.place(_name, Vector2(INSET, name_y()), NAME_SIZE, name_room)
	var name_w: float = minf(ChromeRhythm.width(UiTypography.font(NAME_SIZE), _name.text,
		NAME_SIZE), name_room)
	var full_end: float = maxf(right_edge, INSET + 40.0)
	var full_room: float = full_end - (INSET + name_w)
	_full.visible = full_room >= 8.0 and not _badge.visible
	_full.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_full.clip_text = true
	_full.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if _full.visible:
		UiTypography.apply(_full, FULL_SIZE)
		var full_font: Font = UiTypography.font(FULL_SIZE)
		var full_ascent: float = ChromeRhythm.ascent(full_font, FULL_SIZE)
		_full.position = Vector2(full_end - full_room, name_y() - 1.0 - full_ascent)
		_full.size = Vector2(full_room, float(UiTypography.size(FULL_SIZE)) * 1.4)
	var line_x: float = INSET + (EntityLabel.icon_size(12.0).x + 6.0 if complete else 0.0)
	LeafText.place(_line, Vector2(line_x, line_y()), LINE_SIZE, maxf(w - EDGE - line_x, 40.0))
	var hint_room: float = maxf(w - EDGE - INSET, 40.0)
	if pending:
		hint_room = maxf(w - minf(LeagueCupsSheet.DRAW_W, w * 0.34) - 18.0 - INSET, 40.0)
	LeafText.place(_hint, Vector2(INSET, h - 12.0), HINT_SIZE, hint_room)
