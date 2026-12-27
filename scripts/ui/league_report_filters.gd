class_name LeagueReportFilters
extends RefCounted


const ALL_CHIP := "resultleague:"
const INTEREST_CHIP := "resultinterest"

const CHIP_H := 30.0
const CHIP_GAP := 8.0
const CHIP_TOP := 8.0
const CHIP_MAX_W := 150.0


static func day_competitions(roundup: Array) -> Array:
	var out: Array = []
	for report in roundup:
		var cid := str((report.get("fixture", {}) as Dictionary).get("competition_id", ""))
		if not out.has(cid):
			out.append(cid)
	return out


static func flags(view: Dictionary, roundup: Array) -> Dictionary:
	var raw: Dictionary = view.get("filters", {})
	var comps := day_competitions(roundup)
	var league := str(raw.get("league", ""))
	if comps.size() < 2 or not comps.has(league):
		league = ""
	var marks := LeagueInterestMark.set_of(view.get("interests", []))
	var followed := false
	for report in roundup:
		var fx: Dictionary = report.get("fixture", {})
		if LeagueInterestMark.follows(marks, fx):
			followed = true
			break
	return {"mixed": comps.size() > 1, "league": league, "comps": comps, "marks": marks,
		"followed": followed, "interest": followed and bool(raw.get("interest", false))}


static func shown(roundup: Array, flags: Dictionary) -> Array:
	var out: Array = []
	for report in roundup:
		var fx: Dictionary = report.get("fixture", {})
		if str(flags["league"]) != "" and str(fx.get("competition_id", "")) != str(flags["league"]):
			continue
		if bool(flags["interest"]) and not LeagueInterestMark.follows(flags["marks"], fx):
			continue
		out.append(report)
	return out


static func chips(vp: Vector2, flags: Dictionary, touch: bool, header: float) -> Array:
	var wanted: Array = []
	if bool(flags["mixed"]):
		wanted.append({"id": ALL_CHIP, "label": "ALL", "selected": str(flags["league"]) == ""})
		for comp in flags["comps"]:
			wanted.append({"id": ALL_CHIP + str(comp), "comp": str(comp),
				"selected": str(flags["league"]) == str(comp)})
	if bool(flags["followed"]):
		wanted.append({"id": INTEREST_CHIP, "label": "FOLLOWED",
			"selected": bool(flags["interest"])})
	if wanted.is_empty():
		return []
	var h: float = UiChrome.tap_h(CHIP_H, touch)
	var gap := CHIP_GAP
	var w: float = minf(CHIP_MAX_W,
		(vp.x - 48.0 - gap * float(wanted.size() - 1)) / float(wanted.size()))
	var x := 24.0
	var out: Array = []
	for chip in wanted:
		var label := str(chip.get("label", ""))
		if chip.has("comp"):
			label = _comp_label(str(chip["comp"]), w)
		out.append({"id": str(chip["id"]), "kind": "choice", "label": label,
			"selected": bool(chip["selected"]), "pinned": true,
			"rect": Rect2(x, header + CHIP_TOP, w, h)})
		x += w + gap
	return out


static func strip_height(touch: bool) -> float:
	return UiChrome.tap_h(CHIP_H, touch) + CHIP_TOP + 8.0


static func _comp_label(competition_id: String, width: float) -> String:
	var row := PLRepository.shared().competition(competition_id)
	if row.is_empty():
		return competition_id.substr(0, 6)
	return LeagueCompetitionLabels.competition_chip_label(row, width)
