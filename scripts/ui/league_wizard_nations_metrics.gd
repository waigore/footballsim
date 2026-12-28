class_name LeagueWizardNationsMetrics
extends RefCounted


const HEAD_SIZE := 10
const LABEL_SIZE := 10
const REASON_SIZE := 8
const ROW_MAX_COLS := 2
const GUTTER := 12.0
const NAME_MIN := 64.0
const NAME_GAP := 10.0
const SELECT_MIN := 96.0
const SELECT_MAX := 280.0
const CUPS_REASON := "CUPS NEED A LEAGUE"
const SELECT_LABEL := "ALL"
const ROW_PAD := 8.0
const REGION_HEAD_H := 34.0


static func columns(vp: Vector2) -> int:
	return ROW_MAX_COLS if vp.x >= LeagueStartSheet.WIDE_AT else 1


static func row_cols(room: float) -> int:
	return columns(Vector2(room + 48.0, 0.0))


static func select_need(nation: String) -> float:
	var widest := 0.0
	for option in LeagueWizardCustom.floor_choices(nation):
		widest = maxf(widest, UiChrome.text_width(UiTheme.bold(),
			str((option as Dictionary).get("label", "")), LABEL_SIZE))
	return clampf(widest + ROW_PAD * 2.0 + FloorSelect.CARET_W + 10.0, SELECT_MIN, SELECT_MAX)


static func cups_need() -> float:
	var widest := maxf(UiChrome.text_width(UiTheme.bold(), CUPS_REASON, REASON_SIZE),
		UiChrome.text_width(UiTheme.bold(), "CUPS", LABEL_SIZE))
	return widest + TickButton.BOX + TickButton.PAD * 2.0 + 10.0


static func row_width(room: float, cols: int) -> float:
	return (room - GUTTER * float(cols - 1)) / float(cols)


static func head_h() -> float:
	return float(ChromeDensity.read_size(HEAD_SIZE)) * 1.4


static func region_head_h(touch: bool) -> float:
	return UiChrome.tap_h(REGION_HEAD_H, touch)


static func region_tick_need() -> float:
	var widest: float = UiChrome.text_width(UiTheme.bold(), SELECT_LABEL, LABEL_SIZE)
	return TickButton.PAD * 2.0 + TickButton.BOX + 8.0 + widest


static func nation_row_h(touch: bool) -> float:
	return UiChrome.tap_h(LeagueStartSheet.TOGGLE_H, touch)


static func name_column(groups: Array) -> float:
	var widest := 0.0
	for group in groups:
		for country in (group.get("countries", []) as Array):
			widest = maxf(widest, UiChrome.text_width(UiTheme.bold(),
				str(country).to_upper(), HEAD_SIZE))
	return maxf(ceilf(widest) + 10.0, NAME_MIN)
