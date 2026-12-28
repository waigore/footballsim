class_name LeagueWizardNationsMetrics
extends RefCounted


const HEAD_SIZE := 10
const LABEL_SIZE := 10
const REASON_SIZE := 8
const ROW_MIN := 320.0
const ROW_MAX_COLS := 3
const GUTTER := 12.0
const NAME_MIN := 64.0
const NAME_GAP := 10.0
const SELECT_MIN := 96.0
const SELECT_MAX := 280.0
const CUPS_REASON := "CUPS NEED A LEAGUE"
const SELECT_LABEL := "ALL"
const ROW_PAD := 8.0
const INLINE_MIN := 360.0


static func row_cols(room: float) -> int:
	return columns(room, ROW_MIN)


static func columns(room: float, need: float) -> int:
	return clampi(int(floor((room + GUTTER) / (maxf(need, ROW_MIN) + GUTTER))), 1, ROW_MAX_COLS)


static func select_need(nation: String) -> float:
	var widest := 0.0
	for option in LeagueWizardCustom.floor_choices(nation):
		widest = maxf(widest, UiChrome.text_width(UiTheme.bold(),
			str((option as Dictionary).get("label", "")), LABEL_SIZE))
	return clampf(widest + ROW_PAD * 2.0 + FloorSelect.CARET_W + 10.0, SELECT_MIN, SELECT_MAX)


static func cups_need() -> float:
	var widest := maxf(UiChrome.text_width(UiTheme.bold(), CUPS_REASON, REASON_SIZE),
		UiChrome.text_width(UiTheme.bold(), "CUPS", LABEL_SIZE))
	for country in LeagueTiers.countries():
		widest = maxf(widest, UiChrome.text_width(UiTheme.bold(),
			LeagueFloors.cups_label(str(country)), LABEL_SIZE))
	return widest + TickButton.BOX + TickButton.PAD * 2.0 + 10.0


static func row_need(groups: Array) -> float:
	var name := name_column(groups)
	var cups := cups_need()
	var want := name + NAME_GAP + cups + SELECT_MIN
	for group in groups:
		for country in (group.get("countries", []) as Array):
			want = maxf(want, name + NAME_GAP + cups + select_need(str(country)))
	return want


static func row_width(room: float, cols: int) -> float:
	return (room - GUTTER * float(cols - 1)) / float(cols)


static func head_h() -> float:
	return float(ChromeDensity.read_size(HEAD_SIZE)) * 1.4


static func region_head_h(touch: bool) -> float:
	return maxf(head_h(), UiChrome.tap_h(TickButton.BOX + 8.0, touch))


static func region_tick_need() -> float:
	var widest: float = UiChrome.text_width(UiTheme.bold(), SELECT_LABEL, LABEL_SIZE)
	return TickButton.PAD * 2.0 + TickButton.BOX + 8.0 + widest


static func nation_row_h(touch: bool) -> float:
	return maxf(UiChrome.tap_h(LeagueStartSheet.TOGGLE_H, touch), TickButton.caption_height() + 4.0)


static func name_column(groups: Array) -> float:
	var widest := 0.0
	for group in groups:
		for country in (group.get("countries", []) as Array):
			widest = maxf(widest, UiChrome.text_width(UiTheme.bold(),
				str(country).to_upper(), HEAD_SIZE))
	return maxf(ceilf(widest) + 10.0, NAME_MIN)


static func inline_x(line: int, cols: int, cell_w: float, room: float) -> float:
	var used := line % cols
	if line == 0 or used == 0:
		return -1.0
	var at := float(used) * (cell_w + GUTTER)
	return at if room - at >= INLINE_MIN else -1.0
