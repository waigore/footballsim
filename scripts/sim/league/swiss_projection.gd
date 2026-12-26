class_name SwissProjection
extends RefCounted


const CROSS_MARKER := "LIE · SWISS CUP ONLY"
const SCL_NOTICE := "BARRAGE · SSL 11TH v SCL 2ND · TWO LEGS · SCL 2ND HOSTS LEG 1"
const EURO_BANDS := ["ucl", "uel", "uecl"]


static func table(competition_id: String, rows: Array, rules: Dictionary) -> Dictionary:
	if competition_id == SwissSplit.SSL:
		return _ssl(rows, rules)
	if competition_id == SwissSplit.SCL:
		return _scl(rows, rules)
	return {"zones": {}, "markers": {}, "notice": "", "passed_down": [],
		"ineligible": []}


static func _ssl(rows: Array, rules: Dictionary) -> Dictionary:
	var zones := {}
	var markers := {}
	var ineligible: Array = []
	var pending: Array = []
	var excluded := false
	var waiting := false
	var recipient := ""
	var recipient_pos := 0
	for raw in rows:
		var row: Dictionary = raw
		var club := str(row.get("club_id", ""))
		var position := int(row.get("position", 0))
		var nominal := LeagueRules.zone(position, rules)
		var european := EURO_BANDS.has(nominal)
		if european:
			pending.append(nominal)
		if not SwissCrossBorder.eligible(club):
			markers[club] = CROSS_MARKER
			ineligible.append(club)
			if european:
				zones[club] = "ineligible"
				excluded = true
				if recipient == "":
					waiting = true
			else:
				zones[club] = nominal
			continue
		var band := ""
		if not pending.is_empty():
			band = str(pending.pop_front())
		elif not european:
			band = nominal
		zones[club] = band
		if waiting:
			recipient = club
			recipient_pos = position
			waiting = false
	var passed: Array = []
	for raw in rows:
		var row: Dictionary = raw
		var club := str(row.get("club_id", ""))
		if not SwissCrossBorder.eligible(club):
			continue
		var nominal := LeagueRules.zone(int(row.get("position", 0)), rules)
		var assigned := str(zones.get(club, ""))
		if EURO_BANDS.has(assigned) and assigned != nominal:
			passed.append(club)
	if recipient != "" and not passed.has(recipient):
		passed.append(recipient)
	var notice := ""
	if excluded and recipient != "":
		notice = "FC VADUZ (LIE) CANNOT TAKE A SWISS UEFA PLACE · SLOT PASSES TO %s (%s)" % [
			LeagueUefa.club_name(recipient).to_upper(),
			LeagueEuropePicks.ordinal(recipient_pos)]
	return {"zones": zones, "markers": markers, "notice": notice,
		"passed_down": passed, "ineligible": ineligible}


static func _scl(rows: Array, rules: Dictionary) -> Dictionary:
	var zones := {}
	var markers := {}
	var ineligible: Array = []
	for raw in rows:
		var row: Dictionary = raw
		var club := str(row.get("club_id", ""))
		var band := LeagueRules.zone(int(row.get("position", 0)), rules)
		if band == "playoff":
			band = "barrage"
		zones[club] = band
		if not SwissCrossBorder.eligible(club):
			markers[club] = CROSS_MARKER
			ineligible.append(club)
	return {"zones": zones, "markers": markers, "notice": SCL_NOTICE,
		"passed_down": [], "ineligible": ineligible}


static func summary_uefa(season: LeagueSeason) -> Array:
	var out: Array = []
	if season == null or season.save == null or not LeagueEurope.runs(season.save):
		return out
	var rows: Array = CompetitionProjection.project(season, SwissSplit.SSL).get("rows", [])
	for raw in rows:
		var row: Dictionary = raw
		var ineligible := bool(row.get("ineligible", false))
		if not ineligible and str(row.get("continental_comp", "")) == "":
			continue
		var destination := str(row.get("destination", ""))
		var label := destination.replace(" · ", " ")
		var reason := str(row.get("reason", ""))
		if ineligible:
			reason = "UEFA VIA LIECHTENSTEIN CUP"
		out.append({"label": label, "club": str(row.get("name", "")),
			"club_id": str(row.get("club_id", "")), "reason": reason})
	return out


static func annotate(competition_id: String, rows: Array, rules: Dictionary) -> void:
	var swiss := table(competition_id, rows, rules)
	var zones: Dictionary = swiss["zones"]
	if zones.is_empty():
		return
	var markers: Dictionary = swiss["markers"]
	var ineligible: Array = swiss["ineligible"]
	var passed_down: Array = swiss["passed_down"]
	for raw in rows:
		var row: Dictionary = raw
		var club := str(row.get("club_id", ""))
		var zone := str(zones.get(club, ""))
		row["table_zone"] = zone
		if markers.has(club):
			row["marker"] = str(markers[club])
		if ineligible.has(club):
			row["ineligible"] = true
		if passed_down.has(club):
			row["passed_down"] = true
		if bool(row.get("ineligible", false)) and zone == "ineligible":
			row["destination"] = "LIE · UECL Q2MP"
			row["reason"] = "LIECHTENSTEIN CUP · NOT ELIGIBLE FOR SUI PLACE"
