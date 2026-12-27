class_name LeagueChromePicker
extends RefCounted


const WINNER_MODES: Array = [["draw", "ALLOW DRAW"], ["extra", "EXTRA TIME & PENS"]]

const WINNER_H := 24.0
const WINNER_GAP := 14.0

const PICKER_CHIP_H := 24.0
const TAP_POSE_MIN_H := 340.0
const PICKER_CHIP_GAP := 8.0
const PICKER_CHIP_MIN_W := 44.0
const PICKER_PAGE_MIN_W := 56.0
const PICKER_STEP_W := 44.0
const PICKER_KEY_CHIPS := 18

const NARROW_LABELS := {
	"PL": "PL", "CH": "CHAMP", "L1": "L1", "L2": "L2", "NL": "NL",
	"LL": "LL", "BL": "BL", "BL2": "2.BL", "FAC": "FAC", "EFLC": "EFLC",
	"CS": "CS", "CDR": "CDR", "SCE": "SCE", "DFBP": "DFBP", "DFLS": "DFLS",
	"SA": "SA", "SB": "SB", "UCL": "UCL", "UEL": "UEL", "UECL": "UECL",
	"CI": "CI", "SCI": "SCI", "LL2": "LL2", "ER": "ER", "ED": "ED",
	"LL3": "LL3", "LL4": "LL4",
	"FL": "FRA", "FL2": "FRA2", "CDF": "CDF", "TDC": "TDC",
	"KNVB": "KNVB", "JCS": "JCS", "BSA": "BSA", "BSB": "BSB",
	"APD": "APD", "APN": "APN", "LIB": "LIB", "SUD": "SUD", "REC": "REC",
	"CDB": "CDB", "SCB": "SCB", "CAR": "CAR", "SCA": "SCA",
	"LP1": "POR", "LP2": "POR2", "TDP": "TDP", "TDL": "TDL", "SCO": "SCO",
	"JP": "BEL", "CPL": "BEL2", "CC": "CC", "BSC": "BSC",
	"SPL": "SPL", "SCH": "SCH", "SL1": "SL1", "SL2": "SL2", "SCUP": "SCUP", "SLC": "SLC",
	"TSL": "TUR", "TL1": "TUR2", "TK": "TK", "TSK": "TSK",
	"GSL": "GR", "GSL2": "GR2", "GFC": "GRC", "GSC": "GRS",
	"CZ1": "CZE", "CZ2": "CZE2", "CZC": "CZC",
	"ELS": "NOR", "OBO": "NOR2", "NMC": "NMC",
	"ABL": "AUT", "AL2": "AUT2", "OFC": "OFC",
	"EKS": "POL", "PL1": "POL2", "PP": "PP", "SPP": "SPP",
	"DSL": "DEN", "DSL2": "DEN2", "DBP": "DBP",
	"SSL": "SUI", "SCL": "SUI2", "SC": "SC", "ASV": "SWE", "SUP": "SWE2", "SVC": "SVC",
	"CPA": "COL", "CPB": "COL2", "CCO": "CCO", "URU1": "URU", "URU2": "URU2", "CAU": "CAU",
	"ECU1": "ECU", "ECU2": "ECU2", "CEC": "CEC", "CHI1": "CHI", "CHI2": "CHI2", "CCH": "CCH",
	"ALM": "AUS", "AUC": "AUC",
	"J1L": "JPN", "J2L": "JPN2", "EMPC": "EMPC", "LEVC": "LEVC",
	"KL1": "KOR", "KL2": "KOR2", "KORC": "KORC",
	"IPL": "ISR", "IL2": "ISR2", "ISC": "ISC", "ISSC": "ISSC",
}


static func competition_chip_label(row: Dictionary, width: float) -> String:
	var name := str(row.get("short_name", row.get("name", "")))
	if width >= 100.0 or name.length() <= 5:
		return name
	var narrow := str(NARROW_LABELS.get(str(row.get("id", "")), ""))
	if narrow != "":
		return narrow
	return name.substr(0, 5)


static func competition_code(row: Dictionary) -> String:
	var cid := str(row.get("id", ""))
	var authored := str(NARROW_LABELS.get(cid, ""))
	if authored != "":
		return authored
	var codes := competition_codes()
	if codes.has(cid):
		return str(codes[cid])
	return _derived_code(row)


static func competition_codes(rows: Array = []) -> Dictionary:
	var out := {}
	var used := {}
	var source: Array = rows if not rows.is_empty() \
		else PLRepositoryCatalogue.shared().competitions()
	for row in source:
		var cid := str((row as Dictionary).get("id", ""))
		if cid == "":
			continue
		var base := str(NARROW_LABELS.get(cid, ""))
		if base == "":
			base = _derived_code(row as Dictionary)
		var code := base
		var suffix := 2
		while used.has(code) and str(used[code]) != cid:
			code = "%s%d" % [base, suffix]
			suffix += 1
		used[code] = cid
		out[cid] = code
	return out


static func _derived_code(row: Dictionary) -> String:
	var name := str(row.get("short_name", row.get("name", row.get("id", "")))).strip_edges()
	if name == "":
		return "?"
	var letters := ""
	for part in name.split(" ", false):
		var word := str(part).strip_edges()
		if word != "":
			letters += word.substr(0, 1)
	if letters.length() >= 2:
		return letters.to_upper().substr(0, 4)
	return name.substr(0, 5).to_upper()


static func winner_rects(vp: Vector2, card_bottom: float, touch := false) -> Array:
	var w: float = minf(150.0, (vp.x - 48.0) * 0.5)
	var h: float = UiChrome.tap_h(WINNER_H, touch)
	var out: Array = []
	for i in range(WINNER_MODES.size()):
		out.append({"id": str(WINNER_MODES[i][0]), "label": str(WINNER_MODES[i][1]),
			"rect": Rect2(vp.x * 0.5 - w - 4.0 + float(i) * (w + 8.0),
				card_bottom + WINNER_GAP, w, h)})
	return out


static func winner_bottom(card_bottom: float, touch := false) -> float:
	return card_bottom + WINNER_GAP + UiChrome.tap_h(WINNER_H, touch)


static func tap_pose(vp: Vector2, touch: bool) -> bool:
	return touch and vp.y >= TAP_POSE_MIN_H


static func picker_chip_h(vp: Vector2, touch: bool) -> float:
	return UiChrome.tap_h(PICKER_CHIP_H, tap_pose(vp, touch))


static func picker_header(vp: Vector2, touch := false) -> Dictionary:
	var compact: bool = vp.y < LeagueChrome.COMPACT_H
	var chip_h: float = picker_chip_h(vp, touch)
	var tap: bool = tap_pose(vp, touch)
	if tap:
		var chips_y: float = LeagueChrome.HEADER + 2.0
		var rule_y: float = chips_y + chip_h + 8.0
		return {
			"compact": compact,
			"title": not compact,
			"tap": tap,
			"chip_h": chip_h,
			"wordmark_y": 14.0,
			"rule_y": rule_y,
			"chips_y": chips_y,
			"title_y": rule_y + 26.0,
			"title_size": 30 if compact else 38,
			"rule_w": 48.0 if compact else 54.0,
		}
	var rule_y: float = vp.y * (0.135 if compact else 0.185)
	return {
		"compact": compact,
		"title": not compact,
		"tap": tap,
		"chip_h": chip_h,
		"wordmark_y": vp.y * (0.075 if compact else 0.105),
		"rule_y": rule_y,
		"chips_y": vp.y * 0.155 if compact else rule_y - chip_h - 6.0,
		"title_y": vp.y * (0.195 if compact else 0.235),
		"title_size": 30 if compact else 38,
		"rule_w": 48.0 if compact else 54.0,
	}


static func picker_chips_band(vp: Vector2, touch := false) -> Rect2:
	var head: Dictionary = picker_header(vp, touch)
	return Rect2(24.0, float(head["chips_y"]), vp.x - 48.0, float(head["chip_h"]))


static func picker_chip_page(vp: Vector2, count: int) -> int:
	var room := vp.x - 48.0
	if PICKER_CHIP_MIN_W * float(count) + PICKER_CHIP_GAP * float(count - 1) <= room:
		return count
	var inner := room - 2.0 * (PICKER_STEP_W + PICKER_CHIP_GAP)
	return maxi(1, int((inner + PICKER_CHIP_GAP) / (PICKER_PAGE_MIN_W + PICKER_CHIP_GAP)))


static func picker_chip_first(first: int, page: int, count: int, index := -1) -> int:
	var out := first
	if index >= 0 and index < out:
		out = index
	elif index >= 0 and index >= out + page:
		out = index - page + 1
	return clampi(out, 0, maxi(0, count - page))


static func picker_step_rects(vp: Vector2, touch := false) -> Array:
	var band := picker_chips_band(vp, touch)
	return [Rect2(band.position.x, band.position.y, PICKER_STEP_W, band.size.y),
		Rect2(band.end.x - PICKER_STEP_W, band.position.y, PICKER_STEP_W, band.size.y)]


static func picker_chip_rects(vp: Vector2, count: int, touch := false, first := 0) -> Array:
	var out: Array = []
	if count <= 0:
		return out
	var band := picker_chips_band(vp, touch)
	var page := picker_chip_page(vp, count)
	if page >= count:
		var w: float = minf(150.0, (band.size.x - PICKER_CHIP_GAP * float(count - 1)) / float(count))
		var total := w * float(count) + PICKER_CHIP_GAP * float(count - 1)
		var x := band.position.x + maxf(0.0, (band.size.x - total) * 0.5)
		for i in range(count):
			out.append(Rect2(x, band.position.y, w, band.size.y))
			x += w + PICKER_CHIP_GAP
		return out
	var start := picker_chip_first(first, page, count)
	var left := band.position.x + PICKER_STEP_W + PICKER_CHIP_GAP
	var inner := band.size.x - 2.0 * (PICKER_STEP_W + PICKER_CHIP_GAP)
	var pw := (inner - PICKER_CHIP_GAP * float(page - 1)) / float(page)
	for i in range(count):
		if i < start or i >= start + page:
			out.append(Rect2())
			continue
		var x := left + float(i - start) * (pw + PICKER_CHIP_GAP)
		out.append(Rect2(x, band.position.y, pw, band.size.y))
	return out


static func picker_doors(vp: Vector2, card_bottom: float, touch := false) -> Array:
	var bw: float = minf(190.0, (vp.x - 32.0) * 0.5 - 4.0)
	var bh: float = UiChrome.tap_h(50.0, touch)
	var lowest: float = winner_bottom(card_bottom, touch) + 10.0
	var floor_y: float = ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp))
	var highest: float = maxf(floor_y - bh - 8.0, 0.0)
	var by: float = clampf(card_bottom + 54.0, lowest, highest)
	return [
		{"id": "confirm", "rect": Rect2(vp.x * 0.5 - bw - 8.0, by, bw, bh)},
		{"id": "random", "rect": Rect2(vp.x * 0.5 + 8.0, by, bw, bh)},
	]


static func winner_control(c: CanvasItem, vp: Vector2, card_bottom: float, mode: String,
		bold: Font, touch := false) -> void:
	for spec in winner_rects(vp, card_bottom, touch):
		var r: Rect2 = spec["rect"]
		var on := str(spec["id"]) == mode
		c.rect(UiChrome.C_GOLD.darkened(0.1) if on else UiChrome.C_PANEL, r, 6,
			UiChrome.C_GOLD if on else Color(1, 1, 1, 0.10))
		UiChrome.text_c(c, r.get_center().x, r.position.y + r.size.y * 0.5 + 4.0,
			str(spec["label"]), 10,
			Color(0.06, 0.06, 0.05) if on else UiChrome.C_DIM, bold)
		c._add_button("win:" + str(spec["id"]), r)


static func competition_rows() -> Array:
	var rows: Array = [{"id": "", "short_name": "ALL"}]
	rows.append_array(PLCompetitions.active())
	return rows


static func picker_league_specs(rows: Array) -> Array:
	var out: Array = []
	for i in range(mini(rows.size(), PICKER_KEY_CHIPS)):
		var row: Dictionary = rows[i]
		var shift: bool = i >= 9
		var code: int = KEY_1 + (i % 9)
		out.append({"row": i, "code": code, "shift": shift,
			"label": str(row.get("short_name", row.get("name", "")))})
	return out


static func picker_league_keys(rows: Array) -> String:
	var parts: Array = []
	for spec in picker_league_specs(rows):
		var digit := int(spec["code"]) - KEY_1 + 1
		var key_text: String = str(digit)
		if bool(spec["shift"]):
			key_text = "⇧%d" % digit
		parts.append("%s  %s" % [key_text, str(spec["label"])])
	if parts.size() < 2:
		return ""
	return "   ·   ".join(PackedStringArray(parts))


static func league_key_row(code: int, rows: Array, shift := false) -> Dictionary:
	for spec in picker_league_specs(rows):
		if int(spec["code"]) == code and bool(spec["shift"]) == shift:
			return rows[int(spec["row"])]
	return {}


static func picker_hints(picker: Object, touch: bool, back_to_menu: bool) -> Array:
	var clubs := picker_clubs_line(picker)
	var gold := Color(0.96, 0.78, 0.30, 0.55)
	if touch:
		return [[-44.0, "TAP THE ARROWS TO CHANGE CLUBS  ·  TAP KICK OFF", 11, UiChrome.C_DIM],
			[-24.0, clubs, 10, gold]]
	var keys: String = picker_league_keys(competition_rows())
	var tail := "   ·   ESC  %s" % ("MENU" if back_to_menu else "BACK")
	return [[-64.0, "CLICK THE ARROWS OR USE  ← →  (HOME)   ·   ↑ ↓  (AWAY)", 11, UiChrome.C_DIM],
		[-44.0, (keys + tail) if keys != "" else "ESC  %s" % ("MENU" if back_to_menu else "BACK"),
			10, UiChrome.C_DIM],
		[-24.0, clubs, 10, gold]]


static func picker_clubs_line(picker: Object) -> String:
	if str(picker.league_filter) != "":
		return picker.clubs_line(picker.ids.size(),
			PLRepository.shared().competition_name(str(picker.league_filter)))
	var names: Array = []
	for row in PLCompetitions.active():
		names.append(str(row.get("name", "")))
	if names.size() > 1:
		return picker.clubs_line(picker.ids.size(), " + ".join(PackedStringArray(names)))
	var name := str(TeamData.get_team(str(picker.home_id())).get("competition_name", ""))
	return picker.clubs_line(picker.ids.size(), name)
