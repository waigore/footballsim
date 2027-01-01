class_name ReportChrome
extends RefCounted

const HEADER := LeagueChrome.HEADER

const HEAD_SIZE := &"section"
const DATE_SIZE := &"caption"
const CAPTION_SIZE := &"caption"
const HEAD_LABEL_SIZE := &"section"
const NEWS_SIZE := &"caption"
const PLAY_SIZE := &"label"
const RESULT_SIZE := &"body"
const PLAY_FLOOR_W := 44.0
const PLAY_H := 26.0
const ROW_H := 20.0
const CLIP_H := 40.0


static func head_y() -> float:
	return HEADER + 34.0


static func date_y() -> float:
	return ChromeRhythm.stack_y(head_y(), UiTheme.bold(), HEAD_SIZE, DATE_SIZE)


static func caption_y() -> float:
	return ChromeRhythm.stack_y(date_y(), UiTheme.bold(), DATE_SIZE, CAPTION_SIZE)


static func events_top() -> float:
	return caption_y() + ChromeRhythm.CLEAR + 4.0


static func play_rect(line: Rect2) -> Rect2:
	var bold := UiTheme.bold()
	var h: float = ChromeRhythm.pitch(PLAY_H, bold, PLAY_SIZE)
	var w: float = maxf(ChromeRhythm.plate_w(play_label(false), bold, PLAY_SIZE, PLAY_FLOOR_W),
		ChromeRhythm.plate_w(play_label(true), bold, PLAY_SIZE, PLAY_FLOOR_W))
	return Rect2(line.end.x - w, line.position.y + (line.size.y - h) * 0.5, w, h)


static func play_label(loading: bool) -> String:
	return "%s LOADING" % ChromeRhythm.PENDING if loading else "%s PLAY" % ChromeRhythm.PLAY
