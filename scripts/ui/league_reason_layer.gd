class_name LeagueReasonLayer
extends Control


const HEADER := LeagueExtra.HEADER
const PILL_H := 28.0
const PILL_PAD := 12.0
const TRAY_PAD := 10.0
const LINE_H := 18.0
const MAX_TRAY_W := 560.0
const EDGE := 24.0
const FLAG_H := 12.0
const PILL_SIZE := &"label"
const ROW_SIZE := &"caption"

var screen = null
var _tick := 0.0
var data := {}
var pill_rect := Rect2()
var tray_rect := Rect2()

var _pill: Panel = null
var _pill_label: Label = null
var _tray: Panel = null
var _labels: Array = []
var _zones: Array = []


static func pill_height(touch: bool) -> float:
	var pitch := ChromeRhythm.pitch(PILL_H, UiTypography.font(PILL_SIZE), PILL_SIZE, 6.0)
	return UiChrome.tap_h(pitch, touch)


static func row_height() -> float:
	var font := UiTypography.font(ROW_SIZE)
	var label_h := float(UiTypography.size(ROW_SIZE)) * 1.4
	var box := ChromeRhythm.pitch(LINE_H, font, ROW_SIZE, 4.0)
	return maxf(box, label_h)


static func _baseline(row_y: float, row_h: float) -> float:
	var px := UiTypography.size(ROW_SIZE)
	var label_h := float(px) * 1.4
	var top := row_y + maxf((row_h - label_h) * 0.5, 0.0)
	return top + ChromeRhythm.ascent(UiTypography.font(ROW_SIZE), ROW_SIZE)


func _init() -> void:
	name = "ReasonBand"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	theme = UiTheme.theme()
	_pill = Panel.new()
	_pill.name = "Pill"
	_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_pill)
	_pill_label = Label.new()
	_pill_label.name = "Text"
	_pill_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pill_label.clip_text = true
	_pill_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pill_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	UiTypography.apply(_pill_label, PILL_SIZE)
	_pill.add_child(_pill_label)
	_tray = Panel.new()
	_tray.name = "Tray"
	_tray.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_tray)


func _process(delta: float) -> void:
	if screen == null:
		return
	_tick += delta
	if _tick < 0.25:
		return
	_tick = 0.0
	var date := ""
	if screen.season != null and screen.season.save != null:
		date = str(screen.season.save.current_date())
	if str(screen.get_meta("reason_mode", "")) != str(screen.mode) \
			or str(screen.get_meta("reason_date", "")) != date:
		screen.set_meta("reason_open", false)
		screen.set_meta("reason_mode", screen.mode)
		screen.set_meta("reason_date", date)
	sync(screen.design_vp())


func sync(vp: Vector2) -> void:
	data = LeagueReason.build(screen)
	var shown := bool(data.get("visible", false))
	visible = shown
	if not shown:
		_hide_content()
		return
	var size_vp := vp
	if size_vp.x <= 0.0 or size_vp.y <= 0.0:
		size_vp = size
	var open := bool(data.get("open", false))
	_pill.visible = true
	var label := "YOU ARE SEEING THIS ▾" if not open else "YOU ARE SEEING THIS ▴"
	_pill_label.text = label
	var bold := UiTheme.bold()
	var pill_w: float = bold.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, UiTypography.size(PILL_SIZE)).x \
		+ PILL_PAD * 2.0
	var top := _top(size_vp)
	var touch := screen != null and bool(screen.touch)
	pill_rect = Rect2(size_vp.x - EDGE - pill_w, top, pill_w, pill_height(touch))
	_pill.position = pill_rect.position
	_pill.size = pill_rect.size
	_pill.add_theme_stylebox_override("panel",
		BoardPool.plate(UiTheme.color(&"panel"), 6, Color(UiTheme.color(&"gold"), 0.35)))
	_pill_label.position = Vector2.ZERO
	_pill_label.size = pill_rect.size
	_pill_label.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	var rows: Array = data.get("rows", [])
	var lines: Array = data.get("lines", [])
	if not open:
		_tray.visible = false
		_tray.size = Vector2.ZERO
		tray_rect = Rect2()
		_hide_rows()
		return
	var tray_w: float = minf(MAX_TRAY_W, maxf(size_vp.x - EDGE * 2.0, 1.0))
	var content_h: float = TRAY_PAD * 2.0 + row_height() * float(maxi(rows.size() + lines.size(), 1))
	tray_rect = Rect2(size_vp.x - EDGE - tray_w, pill_rect.end.y + 6.0, tray_w, content_h)
	_tray.visible = true
	_tray.position = tray_rect.position
	_tray.size = tray_rect.size
	_tray.add_theme_stylebox_override("panel",
		BoardPool.plate(UiTheme.color(&"panel"), 7, UiTheme.color(&"border")))
	_paint_rows(tray_rect, rows, lines)


func hit(p: Vector2) -> String:
	if not visible:
		return ""
	if pill_rect.has_point(p):
		return "reason:toggle"
	for zone in _zones:
		if (zone["rect"] as Rect2).has_point(p):
			return str(zone["id"])
	return ""


func _paint_rows(box: Rect2, rows: Array, lines: Array) -> void:
	var bold := UiTheme.bold()
	var x: float = box.position.x + TRAY_PAD
	var y: float = box.position.y + TRAY_PAD
	var width: float = box.size.x - TRAY_PAD * 2.0
	var row_h := row_height()
	var used := 0
	var flags := 0
	_zones.clear()
	for text in lines:
		var label := _label(used)
		used += 1
		WikiText.fill(label, str(text), Vector2(x, _baseline(y, row_h)), width)
		label.add_theme_color_override("font_color", UiTheme.color(&"dim"))
		y += row_h
	for row in rows:
		var club_id := str((row as Dictionary).get("club_id", ""))
		var found: String = PLRepository.shared().club_name(club_id)
		var shown: String = found if found != "" else club_id
		var name := shown.to_upper()
		var flag: Texture2D = EntityLabel.club_flag(club_id)
		var lead: float = EntityLabel.flag_at(self, flags,
			Vector2(x, y + maxf((row_h - FLAG_H) * 0.5, 0.0)), FLAG_H, flag)
		flags += 1
		var club := _label(used)
		used += 1
		WikiText.fill(club, name, Vector2(x + lead, _baseline(y, row_h)),
			maxf(width - lead, 40.0))
		club.add_theme_color_override("font_color", UiTheme.color(&"gold"))
		var name_w: float = InterestNames.width(bold, name, ROW_SIZE)
		_zones.append({"id": "club:" + club_id,
			"rect": Rect2(x + lead, y, maxf(name_w, 20.0), row_h)})
		var rest := str((row as Dictionary).get("text", ""))
		if rest != "":
			var text := _label(used)
			used += 1
			WikiText.fill(text, rest, Vector2(x + lead + name_w + 6.0, _baseline(y, row_h)),
				maxf(width - lead - name_w - 6.0, 40.0))
			text.add_theme_color_override("font_color", UiTheme.color(&"dim"))
		y += row_h
	EntityLabel.settle_flags(self, flags)
	BoardPool.hide_tail(_labels, used)


func _label(index: int) -> Label:
	var out := WikiNodePool.borrow(_labels, self, "Line", index, func() -> Control:
		var label := WikiText.new_label(ROW_SIZE, false, UiTheme.color(&"dim"))
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return label) as Label
	out.visible = true
	return out


func _hide_rows() -> void:
	for label in _labels:
		(label as Label).visible = false
	EntityLabel.settle_flags(self, 0)


func _hide_content() -> void:
	_pill.visible = false
	_tray.visible = false
	_zones.clear()
	_hide_rows()


func _top(vp: Vector2) -> float:
	var mode := str(screen.mode) if screen != null else ""
	var touch := screen != null and bool(screen.touch)
	if touch and mode == LeagueScreen.MODE_INTEREST_NEWS:
		return HEADER + 52.0
	return HEADER + 8.0
