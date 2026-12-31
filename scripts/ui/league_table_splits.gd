class_name LeagueTableSplits
extends RefCounted


const THREE_BANDS := {14: "GSL", 16: "CZ1"}


static func divider(view: Dictionary, order: LeagueTableSort, rows: Array) -> Dictionary:
	var marks := dividers(view, order, rows)
	return marks[0] if not marks.is_empty() else {}


static func dividers(view: Dictionary, order: LeagueTableSort, rows: Array) -> Array:
	if order.key != "":
		return []
	var rules: Dictionary = view.get("rules", {})
	if int(rules.get("split_after", 0)) <= 0:
		return []
	var bands: Variant = rules.get("split_bands", [])
	if bands is Array and (bands as Array).size() >= 3 and THREE_BANDS.has(rows.size()):
		return _three_bands(bands, rows.size(), int(rules.get("split_after", 0)))
	var after := int(rules.get("split_after", 0))
	var cid := str(view.get("league_tab", ""))
	if IsraeliSplit.META.has(cid):
		return israeli_divider(cid, after)
	if rows.size() != 12:
		return []
	if cid == "SSL":
		var locked := not TwoBandSplit.locked(LeagueSave.current, cid).is_empty()
		var label := "CHAMPIONSHIP / RELEGATION SPLIT AFTER MD %d" % after
		if locked:
			label = "CHAMPIONSHIP (1–6) / RELEGATION (7–12)"
		return [{"after": 6, "height": 18.0, "locked": locked, "label": label}]
	if DanishSplit.META.has(cid):
		var locked := not DanishSplit.locked(LeagueSave.current, cid).is_empty()
		var upper := "CHAMPIONSHIP" if cid == "DSL" else "PROMOTION"
		var lower := "QUALIFICATION" if cid == "DSL" else "RELEGATION"
		var label := "%s / %s SPLIT AFTER MD %d" % [upper, lower, after]
		if locked:
			label = "%s (1–6) / %s (7–12)" % [upper, lower]
		return [{"after": 6, "height": 18.0, "locked": locked, "label": label}]
	var korea := str(rules.get("cycle", "")) == SeasonHemisphere.KOREA
	var locked := not _split_lock(after, korea).is_empty()
	var label := "TOP SIX / BOTTOM SIX" if locked else "TOP 6 / BOTTOM 6 SPLIT AFTER MD %d" % after
	if korea:
		label = "FINAL A / FINAL B LOCKED" if locked \
			else "FINAL A / FINAL B SPLIT AFTER MD %d" % after
	return [{"after": 6, "height": 18.0, "locked": locked, "label": label}]


static func israeli_divider(cid: String, after: int) -> Array:
	var locked := not IsraeliSplit.locked(LeagueSave.current, cid).is_empty()
	var upper: String = "CHAMPIONSHIP" if cid == "IPL" else "PROMOTION"
	var label: String = "%s / RELEGATION SPLIT AFTER MD %d" % [upper, after]
	if locked and cid == "IPL":
		label = "CHAMPIONSHIP 1–6 (36 MDs) / RELEGATION 7–14 (33 MDs)"
	elif locked:
		label = "PROMOTION 1–8 / RELEGATION 9–16 (37 MDs)"
	var sizes: Dictionary = IsraeliSplit.SIZES.get(cid, {})
	return [{"after": int(sizes.get("top", 6)), "height": 18.0, "locked": locked,
		"label": label}]


static func _split_lock(after: int, korea: bool = false) -> Dictionary:
	if korea:
		return TwoBandSplit.locked(LeagueSave.current, "KL1")
	if after == AustrianSplit.AFTER:
		return AustrianSplit.locked(LeagueSave.current, AustrianSplit.ABL)
	return TwoBandSplit.locked(LeagueSave.current, "SPL")


static func _three_bands(bands: Array, clubs: int, after: int) -> Array:
	var czech := str(THREE_BANDS[clubs]) == CzechSplit.CZ1
	var lock: Dictionary = GreekSplit.locked(LeagueSave.current, GreekSplit.GSL)
	if czech:
		lock = CzechSplit.locked(LeagueSave.current, CzechSplit.CZ1)
	return band_marks(bands, clubs, after, not lock.is_empty(), czech)


static func band_marks(bands: Array, clubs: int, after: int, locked: bool, czech: bool) -> Array:
	var first := int(bands[0])
	var second := first + int(bands[1])
	var top := "1-%d" % first
	var mid := "%d-%d" % [first + 1, second]
	var low := "%d-%d" % [second + 1, clubs]
	var upper := "SPLIT AFTER MD %d · %s / %s" % [after, top, mid]
	var lower := "SPLIT AFTER MD %d · %s / %s" % [after, mid, low]
	if locked:
		upper = "%s / %s LOCKED" % [top, mid]
		lower = "%s LOCKED / %s" % [mid, low]
	if locked and not czech:
		upper += " · %s HALVED PTS" % mid
	return [
		{"after": first, "height": 18.0, "locked": locked, "label": upper},
		{"after": second, "height": 18.0, "locked": locked, "label": lower},
	]
