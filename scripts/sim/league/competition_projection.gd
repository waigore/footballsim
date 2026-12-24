class_name CompetitionProjection
extends RefCounted

const DOMESTIC := ["PL", "CH", "L1", "L2", "NL", "LL", "LL2", "LL3", "LL4", "BL", "BL2",
	"SA", "SB", "ER", "ED", "FL", "FL2", "LP1", "LP2", "JP", "CPL", "SPL", "SCH",
	"SL1", "SL2",
	"TSL", "TL1", "GSL", "GSL2", "CZ1", "CZ2", "ABL", "AL2", "ELS", "OBO",
	"EKS", "PL1", "ASV", "SUP", "DSL", "DSL2", "BSA", "BSB", "APD", "APN", "CPA", "CPB", "URU1", "URU2",
	"ECU1", "ECU2", "CHI1", "CHI2", "ALM", "J1L", "J2L", "KL1", "KL2"]
const UEFA_COMPETITIONS := ["UCL", "UEL", "UECL"]
const CONMEBOL_COMPETITIONS := ["LIB", "SUD", "REC"]
const AFC_COMPETITIONS := ["ACLE", "ACL2"]
const EXCLUDED := ["RUS"]

static func project(season: LeagueSeason, competition_id: String,
		overrides: Dictionary = {}) -> Dictionary:
	var key := CompetitionProjectionMemo.key(season,
		"%s|%s" % [competition_id, str(overrides)])
	var found := CompetitionProjectionMemo.hit("project", key)
	if not found.is_empty():
		return found
	return CompetitionProjectionMemo.keep("project", key,
		_read(season, competition_id, overrides))


static func _read(season: LeagueSeason, competition_id: String,
		overrides: Dictionary = {}) -> Dictionary:
	var out := {
		"ok": false, "target": competition_id, "competition": competition_id,
		"as_it_stands": overrides.is_empty(), "rows": [], "notes": [], "banners": [],
		"provisional": false,
	}
	if season == null or season.save == null:
		return out
	if UEFA_COMPETITIONS.has(competition_id) or CONMEBOL_COMPETITIONS.has(competition_id) \
			or AFC_COMPETITIONS.has(competition_id):
		return _project_continental(season, competition_id, overrides)
	if not DOMESTIC.has(competition_id):
		return out
	return _project_domestic(season, competition_id, overrides, out)


static func _project_domestic(season: LeagueSeason, competition_id: String,
		overrides: Dictionary, out: Dictionary) -> Dictionary:
	var save := season.save
	var rules := save.rules_for(competition_id)
	var cups := CompetitionProjectionCups.winners(season, overrides)
	var provisional := CompetitionProjectionCups.provisional(season, overrides, cups)
	var rows := CompetitionProjectionTables.ordered(season, competition_id, overrides)
	var outcomes := CompetitionProjectionDomestic.outcomes(season, competition_id, rules, rows)
	var notes: Array = CompetitionProjectionDomestic.notes(competition_id, rules)
	var banners: Array = []
	var entries: Dictionary = {}
	if LeagueEurope.runs(save):
		entries = CompetitionProjectionEntries.flat(
			CompetitionProjectionEntries.uefa(season, overrides, cups, provisional,
				CompetitionProjectionTables.iso_of(competition_id)))
	elif CompetitionProjectionTables.association_league(competition_id):
		banners.append("UEFA OFF IN THIS SAVE")
		notes.append_array(CompetitionProjectionCups.off_notes(competition_id))
	if CompetitionProjectionConmebol.runs(season):
		entries = CompetitionProjectionEntries.merge_conmebol(entries,
			CompetitionProjectionConmebol.entries(season, overrides))
		notes.append_array(CompetitionProjectionConmebol.notes(season, competition_id))
	if CompetitionProjectionAsia.applies(competition_id):
		entries.merge(CompetitionProjectionAsia.entries(season, competition_id, rows), true)
		notes.append_array(CompetitionProjectionAsia.notes(season, competition_id, rows))
	if CompetitionProjectionTables.association_league(competition_id):
		notes.append_array(CompetitionProjectionCups.notes(season, overrides, cups, provisional))
	if overrides.has("club_id"):
		notes.append(CompetitionProjectionDomestic.LADDER_NOTE)
		banners.append("WHAT-IF ACTIVE")
	var projected: Array = []
	var club_ids: Array = []
	for entry in outcomes:
		club_ids.append(str((entry as Dictionary)["club_id"]))
	var danish := {}
	if competition_id == "DSL":
		var order: Array = []
		for entry in outcomes:
			order.append(str((entry as Dictionary)["club_id"]))
		var cup_mode := CompetitionProjectionCups.mode_of(overrides.get("cups", {}), "DBP")
		var cups_on := LeagueCup.country_cups_enabled(save, "Denmark") and cup_mode != "cascade"
		danish = DanishEuropePlayoff.bands_for(order, str(cups.get("DBP", "")), cups_on)
	PLRepository.shared().clubs_by_ids(club_ids)
	for entry in outcomes:
		var row: Dictionary = entry
		var club := str(row["club_id"])
		row["name"] = LeagueUefa.club_name(club)
		var pick: Dictionary = entries.get(club, {})
		row["destination"] = str(row["label"]) if str(row["label"]) != "" else "—"
		if not pick.is_empty():
			row["destination"] = "%s · %s" % [str(pick["comp"]), str(pick["round_label"])]
			var why := str(row["reason"])
			row["reason"] = str(pick["reason"]) if why == "" \
				else "%s · %s" % [str(pick["reason"]), why]
			row["continental_comp"] = str(pick["comp"])
			row["continental_round"] = str(pick["round"])
			row["kind"] = str(pick["kind"])
			row["provisional"] = bool(pick.get("provisional", false))
		elif not danish.is_empty():
			var at := int(row.get("position", 0))
			if at == int(danish.get("host", 0)):
				row["destination"] = "ECL PLAY-OFF (HOST)"
				row["reason"] = "HIGHEST FREE TOP-6"
				row["kind"] = "europe_playoff"
			elif at == int(danish.get("guest", 0)):
				row["destination"] = "ECL PLAY-OFF (GUEST)"
				row["reason"] = "QUALIFICATION WINNER"
				row["kind"] = "europe_playoff"
		projected.append(row)
	out["ok"] = true
	out["rows"] = projected
	out["notes"] = CompetitionProjectionEntries.dedupe(notes)
	out["banners"] = CompetitionProjectionEntries.dedupe(banners)
	out["provisional"] = provisional
	out["rules"] = CompetitionProjectionRules.rules_summary(rules)
	return out


static func _project_continental(season: LeagueSeason, competition_id: String,
		overrides: Dictionary) -> Dictionary:
	var out := {"ok": false, "target": competition_id, "competition": competition_id,
		"rows": [], "notes": [], "banners": [], "provisional": false,
		"as_it_stands": overrides.is_empty()}
	if CONMEBOL_COMPETITIONS.has(competition_id):
		for row in CompetitionProjectionConmebol.field(season, competition_id, overrides):
			var entry: Dictionary = row
			entry["name"] = LeagueUefa.club_name(str(entry["club_id"]))
			entry["destination"] = "%s · %s" % [competition_id, str(entry["round_label"])]
			out["rows"].append(entry)
		out["notes"] = CompetitionProjectionConmebol.notes(season, competition_id)
		out["ok"] = true
		return out
	if AFC_COMPETITIONS.has(competition_id):
		return _project_afc_continental(season, competition_id, out)
	if not LeagueEurope.runs(season.save):
		out["banners"] = ["UEFA OFF IN THIS SAVE"]
		out["ok"] = true
		return out
	var cups := CompetitionProjectionCups.winners(season, overrides)
	var provisional := CompetitionProjectionCups.provisional(season, overrides, cups)
	var by_comp := CompetitionProjectionEntries.uefa(season, overrides, cups, provisional)
	var rows: Array = []
	var by_club: Dictionary = by_comp.get(competition_id, {})
	for club in by_club.keys():
		var pick: Dictionary = by_club[club]
		rows.append({
			"club_id": str(club),
			"name": LeagueUefa.club_name(str(club)),
			"competition": competition_id,
			"round": str(pick["round"]),
			"round_label": str(pick["round_label"]),
			"kind": str(pick["kind"]),
			"reason": str(pick["reason"]),
			"continenents": "",
			"destination": "%s · %s" % [str(pick["comp"]), str(pick["round_label"])],
			"provisional": bool(pick.get("provisional", false)),
		})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a["name"]) < str(b["name"]))
	out["rows"] = rows
	out["provisional"] = provisional
	out["notes"] = ["ENTRY ROUNDS COME FROM THE LIVE SEASON + 1 ACCESS BINDING"]
	out["ok"] = true
	return out


static func _project_afc_continental(season: LeagueSeason, competition_id: String,
		out: Dictionary) -> Dictionary:
	var rows: Array = []
	for source in CompetitionProjectionAfcContinental.field(season, competition_id):
		var entry: Dictionary = source
		entry["name"] = LeagueUefa.club_name(str(entry["club_id"]))
		entry["destination"] = "%s · %s" % [competition_id, str(entry["round_label"])]
		entry["position"] = rows.size() + 1
		rows.append(entry)
	out["rows"] = rows
	out["notes"] = CompetitionProjectionAfcContinental.notes(season, competition_id)
	out["ok"] = true
	return out
