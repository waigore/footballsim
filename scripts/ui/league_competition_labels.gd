class_name LeagueCompetitionLabels
extends RefCounted


const PICKER_KEY_CHIPS := 18

const NARROW_LABELS := {
	"PL": "PL", "CH": "CHAMP", "L1": "L1", "L2": "L2", "NL": "NL",
	"LL": "LL", "BL": "BL", "BL2": "2.BL", "FAC": "FAC", "EFLC": "EFLC",
	"CS": "CS", "CDR": "CDR", "SCE": "SCE", "DFBP": "DFBP", "DFLS": "DFLS",
	"SA": "SA", "SB": "SB", "SC3": "SC3", "SD": "SD", "UCL": "UCL", "UEL": "UEL", "UECL": "UECL",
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
