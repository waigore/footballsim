class_name MarketBoardLayout
extends RefCounted


const PAD_X := 14.0
const PAD_Y := 8.0
const NAME_SIZE := 13
const VALUE_SIZE := 15
const NOTE_SIZE := 9
const ROUTE_SIZE := 13
const METRICS_SIZE := 12
const PACKAGE_CAPTION_SIZE := 10
const PACKAGE_FEE_SIZE := 20
const PACKAGE_LINE_SIZE := 12
const PACKAGE_FOOT_SIZE := 9
const ROUTE_MIN_H := 34.0
const METRICS_MIN_H := 26.0
const DEAL_MIN_H := 92.0
const OUTCOME_TOP := 12.0
const OUTCOME_GAP := 2.0
const OUTCOME_BOTTOM := 14.0
const FLAG_CAP := 18.0
const FEE_GAP := 12.0
const FLAG_GAP := 6.0


static func card_height(min_h: float, touch: bool) -> float:
	return UiChrome.tap_h(ChromeRhythm.stack_pitch(min_h, PAD_Y, UiTheme.bold(), NAME_SIZE,
		NOTE_SIZE), touch)


static func outcome_route_h(touch: bool) -> float:
	return UiChrome.tap_h(maxf(ROUTE_MIN_H, ChromeRhythm.box_h(UiTheme.bold(), ROUTE_SIZE)
		+ ChromeRhythm.CLEAR), touch)


static func outcome_metrics_h(touch: bool) -> float:
	return UiChrome.tap_h(maxf(METRICS_MIN_H, ChromeRhythm.box_h(UiTheme.bold(), METRICS_SIZE)
		+ ChromeRhythm.CLEAR), touch)


static func outcome_height(sold: bool, touch: bool, deal_h: float) -> float:
	var height := OUTCOME_TOP + outcome_route_h(touch) + OUTCOME_GAP \
		+ outcome_metrics_h(touch) + OUTCOME_BOTTOM
	if sold:
		height += ChromeRhythm.CLEAR + deal_h
	return height


static func package_height() -> float:
	var bold := UiTheme.bold()
	return PAD_Y + ChromeRhythm.box_h(bold, PACKAGE_CAPTION_SIZE) + ChromeRhythm.CLEAR \
		+ ChromeRhythm.box_h(bold, PACKAGE_FEE_SIZE) + ChromeRhythm.CLEAR \
		+ ChromeRhythm.box_h(bold, PACKAGE_LINE_SIZE) + ChromeRhythm.CLEAR \
		+ ChromeRhythm.box_h(bold, PACKAGE_FOOT_SIZE) + PAD_Y


static func deal_card_height(touch: bool) -> float:
	return maxf(DEAL_MIN_H, maxf(outcome_route_h(touch) + PAD_X * 2.0, package_height()))


static func package_baselines(rect_h: float) -> Array:
	var bold := UiTheme.bold()
	var top := maxf((rect_h - package_height()) * 0.5, 0.0) + PAD_Y
	var out: Array = []
	for size in [PACKAGE_CAPTION_SIZE, PACKAGE_FEE_SIZE, PACKAGE_LINE_SIZE,
			PACKAGE_FOOT_SIZE]:
		out.append(top + ChromeRhythm.ascent(bold, int(size)))
		top += ChromeRhythm.box_h(bold, int(size)) + ChromeRhythm.CLEAR
	return out
