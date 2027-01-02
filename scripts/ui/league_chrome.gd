class_name LeagueChrome
extends RefCounted


const HEADER := 58.0


const BAR_H := 52.0

const COMPACT_H := 620.0

const ROW_H := 26.0
const ROW_GAP := 5.0


const TAP_ROW_H := 48.0
const TAP_ROW_GAP := 6.0


static func plan_row_h(touch: bool) -> float:
	var design := TAP_ROW_H if touch else ROW_H
	var name_px: int = UiTypography.size(PlanRow.NAME_SIZE)
	var fit: float = maxf(ChromeRhythm.box_h(UiTheme.bold(), PlanRow.NAME_SIZE),
		float(name_px) * 1.4) + ChromeRhythm.INSET_Y * 2.0
	return maxf(design, fit)


static func plan_row_gap(touch: bool) -> float:
	return TAP_ROW_GAP if touch else ROW_GAP


static func zone_color(band: String) -> Color:
	if band == "ucl" or band == "r16" or band == "acle":
		return UiChrome.C_GOLD
	if band == "acle_ps":
		return Color(0.42, 0.78, 0.72)
	if band == "uel" or band == "kopo":
		return UiChrome.C_LIVE
	if band == "uecl":
		return Color(0.55, 0.72, 0.92)
	if band == "europe_playoff":
		return Color(0.42, 0.78, 0.72)
	if band == "out":
		return Color(0.42, 0.44, 0.50)
	if band == "promotion":
		return Color(0.45, 0.85, 0.55)
	if band == "playoff":
		return Color(0.93, 0.68, 0.34)
	if band == "barrage":
		return Color(0.90, 0.55, 0.32)
	if band == "playout":
		return Color(0.86, 0.50, 0.36)
	if band == "relegation":
		return UiChrome.C_DANGER
	if band == "ineligible":
		return Color(0.72, 0.58, 0.86)
	if band == LeagueFinalsRules.BYE:
		return UiChrome.C_GOLD
	if band == LeagueFinalsRules.ZONE:
		return UiChrome.C_LIVE
	return UiChrome.C_DIM


static func compact(vp: Vector2) -> bool:
	return vp.y < COMPACT_H


static func watch_pending(plan: Array) -> bool:
	for fx in plan:
		if int(fx.get("watched", 0)) == 1 and str(fx.get("status", "")) != "played":
			return true
	return false
