class_name LeagueWizardNationsMetrics
extends RefCounted


const HEAD_SIZE := 10
const LABEL_SIZE := 10
const REASON_SIZE := 8
const ROW_MAX_COLS := 2
const NATION_COL_MIN := 470.0
const NAME_MIN := 64.0
const NAME_MAX := 112.0
const NAME_GAP := 10.0
const CUPS_W := 132.0
const CUPS_REASON := "CUPS NEED A LEAGUE"
const SELECT_LABEL := "ALL"
const REGION_HEAD_H := 34.0
const CONTINENTAL_PAD := 16.0


static func columns(room: float) -> int:
	return ResponsiveGrid.columns(room, NATION_COL_MIN, ROW_MAX_COLS)


static func row_cols(room: float) -> int:
	return columns(room)


static func row_width(room: float, cols: int) -> float:
	return ResponsiveGrid.cell_width(room, cols)


static func cups_need() -> float:
	var widest := maxf(UiChrome.text_width(UiTheme.bold(), CUPS_REASON, REASON_SIZE),
		UiChrome.text_width(UiTheme.bold(), "CUPS", LABEL_SIZE))
	for country in LeagueTiers.countries():
		widest = maxf(widest, UiChrome.text_width(UiTheme.bold(),
			LeagueFloors.cups_label(str(country)), LABEL_SIZE))
	return widest + TickButton.BOX + TickButton.PAD * 2.0 + 10.0


static func head_h() -> float:
	return float(ChromeDensity.read_size(HEAD_SIZE)) * 1.4


static func region_head_h(touch: bool) -> float:
	return UiChrome.tap_h(REGION_HEAD_H, touch)


static func region_tick_need() -> float:
	var widest: float = UiChrome.text_width(UiTheme.bold(), SELECT_LABEL, LABEL_SIZE)
	return TickButton.PAD * 2.0 + TickButton.BOX + 8.0 + widest


static func nation_row_h(touch: bool) -> float:
	return UiChrome.tap_h(LeagueStartSheet.TOGGLE_H, touch)


static func continental_row_h(touch: bool) -> float:
	return maxf(UiChrome.tap_h(LeagueStartSheet.TOGGLE_H, touch),
		TickButton.caption_height() + CONTINENTAL_PAD)


static func name_column(groups: Array) -> float:
	var widest := 0.0
	for group in groups:
		for country in (group.get("countries", []) as Array):
			widest = maxf(widest, UiChrome.text_width(UiTheme.bold(),
				str(country).to_upper(), HEAD_SIZE))
	return clampf(ceilf(widest) + 10.0, NAME_MIN, NAME_MAX)
