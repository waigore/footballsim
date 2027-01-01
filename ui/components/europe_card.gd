class_name EuropeCard
extends Panel


const NAME_SIZE := &"lead"
const STAGE_SIZE := &"meta"
const TAIL_SIZE := &"caption"
const ENTRY_SIZE := &"caption"


static func baselines() -> Vector2:
	var name_font: Font = UiTypography.font(NAME_SIZE)
	var stage_font: Font = UiTypography.font(STAGE_SIZE)
	var first: float = maxf(26.0, 12.0 + ChromeRhythm.ascent(name_font, NAME_SIZE))
	var second: float = maxf(46.0, first + ChromeRhythm.descent(name_font, NAME_SIZE) + 5.0 \
		+ ChromeRhythm.ascent(stage_font, STAGE_SIZE))
	return Vector2(first, second)


static func card_height(design: float) -> float:
	var bases := baselines()
	var stage_font: Font = UiTypography.font(STAGE_SIZE)
	var entry_font: Font = UiTypography.font(ENTRY_SIZE)
	var used: float = 10.0 + ChromeRhythm.ascent(entry_font, ENTRY_SIZE) + bases.y \
		+ ChromeRhythm.descent(stage_font, STAGE_SIZE) + 10.0
	return maxf(design, used)

var _accent: ColorRect = null
var _name: Label = null
var _stage: Label = null
var _next: Label = null
var _alive: Label = null
var _entry: Label = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	var card_box := UiTheme.box(&"Panel", &"panel")
	if card_box != null:
		var box := card_box.duplicate() as StyleBoxFlat
		box.set_corner_radius_all(7)
		box.border_color = UiTheme.color(&"border")
		add_theme_stylebox_override("panel", box)
	_build()


func _build() -> void:
	_accent = ColorRect.new()
	_accent.name = "Accent"
	_accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_accent)
	_name = _label("Name", NAME_SIZE)
	_name.add_theme_color_override("font_color", UiTheme.color(&"text"))
	_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(_name)
	_stage = _label("Stage", STAGE_SIZE)
	_stage.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_stage.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	add_child(_stage)
	_next = _label("Next", TAIL_SIZE)
	_next.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_next.add_theme_color_override("font_color", UiTheme.color(&"soft"))
	add_child(_next)
	_alive = _label("Alive", TAIL_SIZE)
	_alive.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_alive.add_theme_color_override("font_color", UiTheme.color(&"dim"))
	add_child(_alive)
	_entry = _label("Entry", ENTRY_SIZE)
	_entry.add_theme_color_override("font_color", UiTheme.color(&"soft"))
	add_child(_entry)


func show_card(rect: Rect2, card: Dictionary) -> void:
	position = rect.position
	size = rect.size
	visible = true
	var short := str(card.get("short", ""))
	_accent.color = LeagueChrome.zone_color(_band(short))
	_name.text = str(card.get("name", short))
	var stage := str(card.get("stage", ""))
	if str(card.get("detail", "full")) == "fast":
		stage = "FAST  ·  " + stage
	_stage.text = stage
	var next := str(card.get("next", ""))
	_next.text = "COMPLETE" if bool(card.get("done", false)) else \
		("NEXT " + FixtureCalendar.day_label(next) if next != "" else "NO NIGHT AHEAD")
	_alive.text = "%d CLUBS STILL IN" % int(card.get("alive", 0))
	_entry.text = str(card.get("entry", ""))
	_settle()


func _settle() -> void:
	var h := size.y
	_accent.position = Vector2(1.0, 8.0)
	_accent.size = Vector2(4.0, maxf(h - 16.0, 0.0))
	var cap: float = size.x * 0.44
	var next_w: float = minf(_text_width(_next, TAIL_SIZE), cap)
	var alive_w: float = minf(_text_width(_alive, TAIL_SIZE), cap)
	var next_x: float = maxf(size.x - 12.0 - next_w, 16.0)
	var alive_x: float = maxf(size.x - 12.0 - alive_w, 16.0)
	var bases := baselines()
	_place_left(_name, NAME_SIZE, 16.0, bases.x, maxf(next_x - 24.0, 40.0))
	_place_left(_stage, STAGE_SIZE, 16.0, bases.y, maxf(alive_x - 24.0, 40.0))
	_place_right(_next, TAIL_SIZE, next_x, next_w, bases.x)
	_place_right(_alive, TAIL_SIZE, alive_x, alive_w, bases.y)
	_place_left(_entry, ENTRY_SIZE, 16.0, h - 10.0, maxf(size.x - 28.0, 0.0))


static func _text_width(label: Label, px: StringName) -> float:
	return ChromeRhythm.width(UiTypography.font(px), label.text, px)


func _place_left(label: Label, px: StringName, x: float, baseline: float, room: float) -> void:
	label.position = Vector2(x, baseline - ChromeRhythm.ascent(UiTypography.font(px), px))
	label.size = Vector2(room, float(UiTypography.size(px)) * 1.4)


func _place_right(label: Label, px: StringName, x: float, width: float, baseline: float) -> void:
	label.position = Vector2(x, baseline - ChromeRhythm.ascent(UiTypography.font(px), px))
	label.size = Vector2(maxf(width, 0.0), float(UiTypography.size(px)) * 1.4)


func _label(node_name: String, px: StringName) -> Label:
	var label := Label.new()
	label.name = node_name
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	label.clip_text = true
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiTypography.apply(label, px)
	return label


static func _band(short: String) -> String:
	match short:
		"CHAMPIONS LEAGUE":
			return "ucl"
		"EUROPA LEAGUE":
			return "uel"
		"CONFERENCE LEAGUE":
			return "uecl"
	return "ucl"
