class_name PreMatchGeometry
extends RefCounted

const HEADER := 58.0
const NEWS_H := 42.0
const ROW := 15.0
const ROW_ROLE := &"caption"
const QUOTE_ROLE := &"label"
const QUOTE_BY_ROLE := &"caption"
const QUOTE_LINES := 2
const QUOTE_TAIL := 6.0
const QUOTE_TOP_PAD := 6.0
const QUOTE_LINE_GAP := 1.0
const QUOTE_PITCH_PAD := 1.0
const ROWS_MAX := 4
const NEWS_LINES_MIN := 2
const NEWS_LINES_MAX := 4
const EDGE := 24.0
const GUTTER := 24.0
const PITCH_MIN := 76.0
const PITCH_MIN_COMPACT := 64.0
const GAP_PITCH_OUT := 16.0
const GAP_PITCH_OUT_COMPACT := 8.0
const GAP_OUT_QUOTE := 10.0
const GAP_OUT_QUOTE_COMPACT := 6.0
const GAP_QUOTE_SUB := 8.0
const GAP_SUB_NEWS := 8.0
const NEWS_PAD_X := 12.0
const NEWS_PAD_Y := 6.0
const NEWS_TITLE_GAP := 12.0
const NEWS_STACK_MIN := 220.0
const NEWS_STACK_GAP := 4.0
const NEWS_LINE_FLOOR := 14.0
const NEWS_PREFIX := "◈ "


static func row_h() -> float:
	return ChromeRhythm.pitch(ROW, UiTheme.medium(), ROW_ROLE, 0.0)


static func out_head_baseline() -> float:
	return 2.0


static func out_row_baseline() -> float:
	return row_h() + 6.0


static func out_height(rows: int) -> float:
	return float(rows) * row_h()


static func quote_by_baseline() -> float:
	return QUOTE_TOP_PAD + ChromeRhythm.ascent(UiTheme.medium(), QUOTE_BY_ROLE)


static func quote_first_baseline() -> float:
	return quote_by_baseline() + ChromeRhythm.descent(UiTheme.medium(), QUOTE_BY_ROLE) \
		+ QUOTE_LINE_GAP + ChromeRhythm.ascent(UiTheme.medium(), QUOTE_ROLE)


static func quote_line_pitch() -> float:
	return ChromeRhythm.box_h(UiTheme.medium(), QUOTE_ROLE) - QUOTE_PITCH_PAD


static func quote_h() -> float:
	return quote_first_baseline() + float(QUOTE_LINES - 1) * quote_line_pitch() \
		+ ChromeRhythm.descent(UiTheme.medium(), QUOTE_ROLE)


static func news_title_px() -> int:
	return UiTypography.size(&"caption")


static func news_line_px() -> int:
	return UiTypography.size(&"label")


static func news_title_w(title: String) -> float:
	return InterestNames.width(UiTheme.bold(), NEWS_PREFIX + title, &"caption")


static func news_title_box() -> float:
	return ceilf(ChromeRhythm.box_h(UiTheme.bold(), &"caption"))


static func news_line_box() -> float:
	return maxf(NEWS_LINE_FLOOR, ceilf(ChromeRhythm.box_h(UiTheme.medium(), &"label")))


static func news_stacked(rect: Rect2, title: String) -> bool:
	var body_x := rect.position.x + NEWS_PAD_X + news_title_w(title) + NEWS_TITLE_GAP
	return rect.end.x - body_x - NEWS_PAD_X < NEWS_STACK_MIN


static func news_stacked_width(rect_w: float, title: String) -> bool:
	return rect_w - NEWS_PAD_X * 3.0 - news_title_w(title) < NEWS_STACK_MIN


static func news_body_room(rect_w: float, title: String) -> float:
	if news_stacked_width(rect_w, title):
		return maxf(rect_w - NEWS_PAD_X * 2.0, 0.0)
	return maxf(rect_w - NEWS_PAD_X * 3.0 - news_title_w(title), 0.0)


static func news_lines(rect_w: float, title: String, body: String) -> Array:
	if body.strip_edges() == "":
		return []
	return wrap_text(body, news_body_room(rect_w, title), NEWS_LINES_MAX,
		news_line_px())


static func news_height(rect_w: float, title: String, body := "") -> float:
	var width := maxf(rect_w, 0.0)
	var stacked := news_stacked_width(width, title)
	var count: int = clampi(news_lines(width, title, body).size(), NEWS_LINES_MIN,
		NEWS_LINES_MAX)
	var h := NEWS_PAD_Y * 2.0 + maxf(news_title_box(), news_line_box() * float(count))
	if stacked:
		h = NEWS_PAD_Y * 2.0 + news_title_box() + NEWS_STACK_GAP \
			+ news_line_box() * float(count)
	return maxf(NEWS_H, h)


static func kick_width(vp: Vector2) -> float:
	return clampf(vp.x * 0.28, 132.0, 210.0)


static func skip_width(vp: Vector2) -> float:
	return clampf(vp.x * 0.20, 72.0, 96.0)


static func kick_rect(vp: Vector2, touch: bool) -> Rect2:
	var h: float = UiChrome.tap_h(32.0, touch)
	var y := 6.0 if touch else 12.0
	return Rect2(vp.x - EDGE - kick_width(vp), y, kick_width(vp), h)


static func skip_rect(vp: Vector2, touch: bool) -> Rect2:
	var kick := kick_rect(vp, touch)
	var width := skip_width(vp)
	var back := LeagueExtra.back_rect(touch)
	var x: float = kick.position.x - 12.0 - width
	if x < back.end.x + 12.0:
		width = 72.0
		x = kick.position.x - 12.0 - width
	return Rect2(x, kick.position.y, width, kick.size.y)


static func _prematch_room(news_y: float, pitch_y: float, gap_po: float, gap_oq: float,
		rows: int, quote_h: float, sub_h: float) -> float:
	var need: float = gap_po + out_height(rows) + gap_oq + quote_h
	if sub_h > 0.0:
		need += GAP_QUOTE_SUB + sub_h + GAP_SUB_NEWS
	return news_y - pitch_y - need


static func geometry(vp: Vector2, touch: bool, offers_skip := true,
		subplot_h := 0.0, news_title := "", news_body := "") -> Dictionary:
	var compact := vp.y < 620.0 or vp.x < 860.0
	var top := HEADER + 8.0
	var lead := head_lead(vp, touch, top)
	var col_w := (vp.x - 72.0) * 0.5
	var news_w: float = maxf(vp.x - 2.0 * GUTTER, 0.0)
	var news_h := news_height(news_w, news_title, news_body)
	var news_y: float = ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp)) \
		- 12.0 - news_h
	var pitch_min: float = PITCH_MIN_COMPACT if compact else PITCH_MIN
	var gap_po: float = GAP_PITCH_OUT_COMPACT if compact else GAP_PITCH_OUT
	var gap_oq: float = GAP_OUT_QUOTE_COMPACT if compact else GAP_OUT_QUOTE
	var rows := 3 if compact else 4
	var sub_h := maxf(subplot_h, 0.0)
	var quote_h := quote_h()
	var pitch_y := top + lead
	var room: float = _prematch_room(news_y, pitch_y, gap_po, gap_oq, rows, quote_h, sub_h)
	while room < pitch_min and rows > 1:
		rows -= 1
		room = _prematch_room(news_y, pitch_y, gap_po, gap_oq, rows, quote_h, sub_h)
	if sub_h > 0.0 and room < pitch_min:
		sub_h = 0.0
		rows = 3 if compact else 4
		room = _prematch_room(news_y, pitch_y, gap_po, gap_oq, rows, quote_h, sub_h)
		while room < pitch_min and rows > 1:
			rows -= 1
			room = _prematch_room(news_y, pitch_y, gap_po, gap_oq, rows, quote_h, sub_h)
	if room < pitch_min:
		quote_h = maxf(quote_h - (pitch_min - room), 0.0)
		room = _prematch_room(news_y, pitch_y, gap_po, gap_oq, rows, quote_h, sub_h)
	var pitch_h: float = clampf(minf(col_w * 0.56, room), pitch_min, 268.0) \
		if room >= pitch_min else maxf(room, 0.0)
	var out_y := pitch_y + pitch_h + gap_po
	var quote_y: float = out_y + out_height(rows) + gap_oq
	var sub_rect := Rect2(GUTTER, news_y - GAP_SUB_NEWS - sub_h, vp.x - 2.0 * GUTTER, sub_h) \
		if sub_h > 0.0 else Rect2(GUTTER, news_y - GAP_SUB_NEWS, vp.x - 2.0 * GUTTER, 0.0)
	var kick := kick_rect(vp, touch)
	var buttons := [{"id": "back", "rect": LeagueExtra.back_rect(touch)}]
	if offers_skip:
		buttons.append({"id": "skip", "rect": skip_rect(vp, touch)})
	buttons.append({"id": "kick", "rect": kick})
	return {
		"compact": compact,
		"home_pitch": Rect2(GUTTER, pitch_y, col_w, pitch_h),
		"away_pitch": Rect2(GUTTER + col_w + GUTTER, pitch_y, col_w, pitch_h),
		"home_out": Rect2(GUTTER, out_y, col_w, out_height(rows)),
		"away_out": Rect2(GUTTER + col_w + GUTTER, out_y, col_w, out_height(rows)),
		"home_quote": Rect2(GUTTER, quote_y, col_w, quote_h),
		"away_quote": Rect2(GUTTER + col_w + GUTTER, quote_y, col_w, quote_h),
		"subplots": sub_rect,
		"subplot_h": sub_h,
		"news": Rect2(GUTTER, news_y, news_w, news_h),
		"rows": rows,
		"buttons": buttons,
	}


static func head_lead(vp: Vector2, touch: bool, top: float) -> float:
	var doors_end: float = maxf(kick_rect(vp, touch).end.y, LeagueExtra.back_rect(touch).end.y)
	var clear: float = maxf(doors_end, HEADER - 8.0) + 1.0
	return maxf(26.0, clear + club_door_h(touch) - top)


static func club_door_h(touch: bool) -> float:
	var px: int = UiTypography.pair(&"section", &"label").x
	var box: Vector2 = EntityLabel.heading_flag_size(float(px))
	var font: Font = UiTypography.font(&"section")
	var text_h: float = font.get_height(px) if font != null else float(px) * 1.4
	var band: float = maxf(26.0, maxf(box.y, text_h) + 2.0)
	return UiChrome.tap_h(band, touch)


static func wrap_text(text: String, width: float, max_lines: int,
		role: Variant = QUOTE_ROLE) -> Array:
	var out: Array = []
	var font := UiTheme.medium()
	if font == null or width <= 0.0:
		return out
	var line := ""
	for word in text.split(" ", false):
		var trial := word if line == "" else line + " " + word
		if ChromeRhythm.width(font, trial, role) <= width:
			line = trial
			continue
		out.append(line)
		line = word
		if out.size() >= max_lines:
			break
	if out.size() < max_lines and line != "":
		out.append(line)
	return out
