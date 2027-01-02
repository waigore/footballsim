class_name ResultEventLine
extends HBoxContainer

const MARK_BOX := 10.0
const MINUTE_SIZE := &"label"
const NAME_SIZE := &"body"
const EDGE := 4.0
const MARK_GAP := 4.0


static func line_h() -> float:
	return maxf(MARK_BOX * 1.4, ChromeRhythm.box_h(UiTheme.bold(), NAME_SIZE))


var mark: ResultMark = null
var minute: Label = null
var detail: Label = null
var event: Dictionary = {}


func _init() -> void:
	name = "EventLine"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	add_theme_constant_override("separation", 0)
	_build()


func _build() -> void:
	mark = ResultMark.new()
	mark.name = "Mark"
	mark.custom_minimum_size = Vector2(MARK_BOX, MARK_BOX)
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	add_child(mark)
	var left := _gap(MARK_GAP)
	add_child(left)
	minute = _label("Minute", MINUTE_SIZE, true, UiTheme.color(&"dim"))
	add_child(minute)
	var right := _gap(MARK_GAP)
	add_child(right)
	detail = _label("Detail", NAME_SIZE, false, UiTheme.color(&"text"))
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(detail)


func show_event(line_event: Dictionary, room: float) -> void:
	event = line_event
	mark.show_event(event)
	UiTypography.apply(minute, MINUTE_SIZE)
	UiTypography.apply(detail, NAME_SIZE)
	minute.text = "%d'" % int(event.get("minute", 0))
	var bold := UiTheme.bold()
	var minute_w: float = minf(
		InterestNames.width(bold, minute.text + " ", MINUTE_SIZE), maxf(room, 0.0))
	minute.custom_minimum_size = Vector2(minute_w, line_h())
	detail.text = fitted(event, room - MARK_BOX - MARK_GAP - minute_w - MARK_GAP)
	settle(room)


func set_ink(ink: Color) -> void:
	detail.add_theme_color_override("font_color", ink)


func player_zone() -> Dictionary:
	return name_zone(str(event.get("player_id", "")), event)


func name_zone(player_id: String, line_event: Dictionary) -> Dictionary:
	if player_id == "":
		return {}
	var label := player_of(line_event)
	var px: int = detail.get_theme_font_size("font_size")
	var font: Font = detail.get_theme_font("font")
	var w: float = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x \
		if font != null else 0.0
	var x: float = EDGE + MARK_BOX + MARK_GAP + minute.custom_minimum_size.x + MARK_GAP
	return {"player_id": player_id, "rect": Rect2(x, 0.0, maxf(w, 12.0), size.y)}


func settle(room: float) -> void:
	size = Vector2(maxf(room, 0.0) + EDGE * 2.0, line_h())
	detail.size = Vector2(maxf(size.x - EDGE * 2.0 - MARK_BOX - minute.custom_minimum_size.x
		- MARK_GAP * 2.0, 0.0), detail.size.y)


static func fitted(event: Dictionary, room: float) -> String:
	var tail := ""
	if LeagueRoundup.is_own_goal(event):
		tail += LeagueRoundup.OG
	elif LeagueRoundup.is_penalty(event):
		tail += LeagueRoundup.PEN
	var assist := str(event.get("assist_name", ""))
	if assist != "":
		tail += " (%s)" % assist
	var name := player_of(event)
	var name_room: float = maxf(room - InterestNames.width(UiTheme.medium(), tail, NAME_SIZE),
		18.0)
	return LeagueColumns.fit_name(name, UiTheme.medium(), NAME_SIZE, name_room) + tail


static func player_of(event: Dictionary) -> String:
	var raw = event.get("player_name", null)
	var name := "" if raw == null else str(raw)
	if name == "":
		raw = event.get("detail", null)
		name = "" if raw == null else str(raw)
	return name if name != "" else "Unknown"


static func _gap(width: float) -> Control:
	var out := Control.new()
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.custom_minimum_size = Vector2(width, 0.0)
	return out


static func _label(node_name: String, px: Variant, bold: bool, ink: Color) -> Label:
	var label := WikiText.new_label(px, bold, ink)
	label.name = node_name
	return label