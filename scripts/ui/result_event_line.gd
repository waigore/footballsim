class_name ResultEventLine
extends HBoxContainer

const MARK_BOX := 10.0
const MARK_PX := 10
const MINUTE_SIZE := 10
const NAME_SIZE := 10
const EDGE := 4.0
const MARK_GAP := 4.0


var mark: ResultMark = null
var minute: Label = null
var detail: Label = null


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


func show_event(event: Dictionary, room: float) -> void:
	mark.show_event(event)
	minute.text = "%d'" % int(event.get("minute", 0))
	var bold := UiTheme.bold()
	var minute_w: float = minf(
		InterestNames.width(bold, minute.text + " ", MINUTE_SIZE), maxf(room, 0.0))
	minute.custom_minimum_size = Vector2(minute_w, float(MARK_PX) * 1.4)
	detail.text = fitted(event, room - MARK_BOX - MARK_GAP - minute_w - MARK_GAP)
	settle(room)


func set_ink(ink: Color) -> void:
	detail.add_theme_color_override("font_color", ink)


func settle(room: float) -> void:
	var height: float = maxf(float(MARK_PX) * 1.4, MARK_BOX)
	size = Vector2(maxf(room, 0.0) + EDGE * 2.0, height)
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


static func _label(node_name: String, px: int, bold: bool, ink: Color) -> Label:
	var label := Label.new()
	label.name = node_name
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	label.clip_text = true
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", UiTheme.bold() if bold else UiTheme.medium())
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", ink)
	return label