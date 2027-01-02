class_name MarketBoardLayout
extends RefCounted


const PAD_X := 14.0
const PAD_Y := 8.0
const NAME_SIZE := &"body"
const VALUE_SIZE := &"lead"
const NOTE_SIZE := &"caption"
const ROUTE_SIZE := &"body"
const METRICS_SIZE := &"meta"
const PACKAGE_CAPTION_SIZE := &"caption"
const PACKAGE_FEE_SIZE := &"section"
const PACKAGE_LINE_SIZE := &"meta"
const PACKAGE_FOOT_SIZE := &"caption"
const ROUTE_MIN_H := 34.0
const METRICS_MIN_H := 26.0
const DEAL_MIN_H := 92.0
const OUTCOME_TOP := 12.0
const OUTCOME_GAP := 2.0
const OUTCOME_BOTTOM := 14.0
const FLAG_CAP := 18.0
const FEE_GAP := 12.0
const FLAG_GAP := 6.0


static func card_height(min_h: float, touch: bool, extra: float = 0.0) -> float:
	return UiChrome.tap_h(ChromeRhythm.stack_pitch(min_h, PAD_Y, UiTypography.font(NAME_SIZE),
		NAME_SIZE, NOTE_SIZE) + maxf(extra, 0.0), touch)


static func card_flag_gap() -> float:
	var box := EntityLabel.flag_box(clampf(float(UiTypography.size(NAME_SIZE)), 10.0,
		FLAG_CAP))
	return box.x + ChromeRhythm.CLEAR


static func card_extra(note: String, rationale: String, width: float,
		pickable: bool = false) -> float:
	var mark := BoardPool.MARK_SIZE + ChromeRhythm.CLEAR if pickable else 0.0
	var note_font: Font = UiTypography.font(NOTE_SIZE)
	var note_box := ChromeRhythm.box_h(note_font, NOTE_SIZE)
	var note_room := maxf(width - PAD_X * 2.0 - mark - card_flag_gap(), 1.0)
	var note_lines := maxi(1, WikiWrap.lines(note_font, note,
		UiTypography.size(NOTE_SIZE), note_room))
	var extra := float(note_lines - 1) * note_box
	if rationale.strip_edges() != "":
		var room := maxf(width - PAD_X * 2.0 - mark, 1.0)
		extra += ChromeRhythm.CLEAR + rationale_band(rationale, room,
			UiTypography.font(&"caption"), UiTypography.size(&"caption"))
	return extra


static func rationale_band(text: String, room: float, font: Font, size: int) -> float:
	if text.strip_edges() == "" or room <= 0.0:
		return 0.0
	var lines := WikiWrap.lines(font, text, size, room)
	return float(lines) * ChromeRhythm.box_h(font, size)


static func bid_row_height(base_h: float, touch: bool, text: String, room: float) -> float:
	var base: float = UiChrome.tap_h(base_h, touch)
	if text.strip_edges() == "":
		return base
	var label_font: Font = UiTypography.font(&"label")
	var caption_font: Font = UiTypography.font(&"caption")
	var lines := WikiWrap.lines(caption_font, text, UiTypography.size(&"caption"),
		maxf(room, 1.0))
	var need := ChromeRhythm.INSET_Y * 2.0 + ChromeRhythm.box_h(label_font, &"label") \
		+ ChromeRhythm.CLEAR + float(lines) * ChromeRhythm.box_h(caption_font, &"caption")
	return maxf(base, need)


static func outcome_rationale_band(text: String, room: float) -> float:
	var body := rationale_band(text, room, UiTypography.font(&"meta"), UiTypography.size(&"meta"))
	return 0.0 if body <= 0.0 else 2.0 + body


static func outcome_route_h(touch: bool) -> float:
	return UiChrome.tap_h(maxf(ROUTE_MIN_H,
		ChromeRhythm.box_h(UiTypography.font(ROUTE_SIZE), ROUTE_SIZE)
		+ ChromeRhythm.CLEAR), touch)


static func outcome_metrics_h(touch: bool) -> float:
	var box := ChromeRhythm.box_h(UiTypography.font(METRICS_SIZE), METRICS_SIZE)
	return UiChrome.tap_h(maxf(METRICS_MIN_H, box * 2.0 + ChromeRhythm.CLEAR), touch)


static func outcome_height(sold: bool, touch: bool, deal_h: float, extra: float = 0.0) -> float:
	var height := OUTCOME_TOP + outcome_route_h(touch) + OUTCOME_GAP \
		+ outcome_metrics_h(touch) + OUTCOME_BOTTOM
	if sold:
		height += ChromeRhythm.CLEAR + deal_h + maxf(extra, 0.0)
	return height


static func package_height() -> float:
	var out: float = PAD_Y
	for role in [PACKAGE_CAPTION_SIZE, PACKAGE_FEE_SIZE, PACKAGE_LINE_SIZE, PACKAGE_FOOT_SIZE]:
		out += ChromeRhythm.box_h(UiTypography.font(role), role) + ChromeRhythm.CLEAR
	return out - ChromeRhythm.CLEAR + PAD_Y


static func deal_card_height(touch: bool) -> float:
	return maxf(DEAL_MIN_H, maxf(outcome_route_h(touch) + PAD_X * 2.0, package_height()))


static func package_baselines(rect_h: float) -> Array:
	var top := maxf((rect_h - package_height()) * 0.5, 0.0) + PAD_Y
	var out: Array = []
	for role in [PACKAGE_CAPTION_SIZE, PACKAGE_FEE_SIZE, PACKAGE_LINE_SIZE,
			PACKAGE_FOOT_SIZE]:
		var font: Font = UiTypography.font(role)
		out.append(top + ChromeRhythm.ascent(font, role))
		top += ChromeRhythm.box_h(font, role) + ChromeRhythm.CLEAR
	return out
