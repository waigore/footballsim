class_name CompetitionProjection
extends RefCounted


const DOMESTIC := ["PL", "CH", "L1", "L2", "NL", "LL", "LL2", "LL3", "LL4", "BL", "BL2",
	"SA", "SB", "ER", "ED", "FL", "FL2", "LP1", "LP2", "JP", "CPL", "BSA", "BSB", "APD", "APN"]
const UEFA_COMPETITIONS := ["UCL", "UEL", "UECL"]
const CONMEBOL_COMPETITIONS := ["LIB", "SUD", "REC"]
const EXCLUDED := ["RUS"]


static func project(season: LeagueSeason, competition_id: String,
		overrides: Dictionary = {}) -> Dictionary:
	var out := {
		"ok": false, "target": competition_id, "competition": competition_id,
		"as_it_stands": overrides.is_empty(), "rows": [], "notes": [], "banners": [],
		"provisional": false,
	}
	if season == null or season.save == null:
		return out
	if UEFA_COMPETITIONS.has(competition_id) or CONMEBOL_COMPETITIONS.has(competition_id):
		return _project_continental(season, competition_id, overrides)
	if not DOMESTIC.has(competition_id):
		return out
	return _project_domestic(season, competition_id, overrides, out)


static func _project_domestic(season: LeagueSeason, competition_id: String,
		overrides: Dictionary, out: Dictionary) -> Dictionary:
	var save := season.save
	var rules := save.rules_for(competition_id)
	var cups := cup_winners(season, overrides)
	var provisional := cups_provisional(season, overrides)
	var rows := ordered(season, competition_id, overrides)
	var outcomes := CompetitionProjectionDomestic.outcomes(season, competition_id, rules, rows)
	var notes: Array = CompetitionProjectionDomestic.notes(competition_id, rules)
	var banners: Array = []
	var entries: Dictionary = {}
	if continental_on(save):
		entries = flat_entries(_uefa_entries(season, overrides, cups, provisional,
			iso_of(competition_id)))
	elif UFA_domestic(competition_id):
		banners.append("UEFA OFF IN THIS SAVE")
		notes.append_array(cup_off_notes(competition_id))
	if conmebol_on(save):
		entries = flatten_conmebol(entries, CompetitionProjectionConmebol.entries(season, overrides))
		notes.append_array(CompetitionProjectionConmebol.notes(season, competition_id))
	if UFA_domestic(competition_id):
		notes.append_array(cup_notes(season, overrides, provisional))
	if overrides.has("club_id"):
		notes.append(CompetitionProjectionDomestic.LADDER_NOTE)
		banners.append("WHAT-IF ACTIVE")
	var projected: Array = []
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
		projected.append(row)
	out["ok"] = true
	out["rows"] = projected
	out["notes"] = dedupe(notes)
	out["banners"] = dedupe(banners)
	out["provisional"] = provisional
	out["rules"] = rules_summary(rules)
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
	if not continental_on(season.save):
		out["banners"] = ["UEFA OFF IN THIS SAVE"]
		out["ok"] = true
		return out
	var cups := cup_winners(season, overrides)
	var provisional := cups_provisional(season, overrides)
	var by_comp := _uefa_entries(season, overrides, cups, provisional)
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


static func _uefa_entries(season: LeagueSeason, overrides: Dictionary, cups: Dictionary,
		provisional: bool, only_iso: String = "") -> Dictionary:
	var save := season.save
	var bound := CompetitionProjectionAccess.binding(save, save.season_index() + 1)
	var out: Dictionary = {}
	for iso in CompetitionProjectionAccess.associations(bound):
		if EXCLUDED.has(str(iso)):
			continue
		if only_iso != "" and str(iso) != only_iso:
			continue
		var places := association_places(season, str(iso), overrides)
		var taken := {}
		for cid in UEFA_COMPETITIONS:
			var rows: Variant = (bound.get(cid, {}) as Dictionary).get(iso, {})
			if not (rows is Dictionary) or (rows as Dictionary).is_empty():
				continue
			var picks := LeagueEuropePicks.fill(str(iso), str(cid), rows, places, cups, taken)
			for pick in picks:
				var comp := str((pick as Dictionary).get("comp", ""))
				var by_club: Dictionary = out.get(comp, {})
				var kind := str(pick["kind"])
				by_club[str(pick["club"])] = {
					"comp": comp,
					"round": str(pick["round"]),
					"round_label": LeagueEurope.badge(str(pick["round"])),
					"kind": kind,
					"reason": str(pick["source"]),
					"provisional": provisional and kind == "fallback",
				}
				out[comp] = by_club
	return out


static func flat_entries(by_comp: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for cid in by_comp.keys():
		var rows: Dictionary = by_comp[cid]
		for club in rows.keys():
			out[str(club)] = rows[club]
	return out


static func flatten_conmebol(entries: Dictionary, by_comp: Dictionary) -> Dictionary:
	var out := entries.duplicate()
	for cid in by_comp.keys():
		var rows: Dictionary = by_comp[cid]
		for club in rows.keys():
			var row: Dictionary = rows[club]
			out[str(club)] = {
				"comp": str(cid),
				"round": str(row["round"]),
				"round_label": str(row["round_label"]),
				"kind": "conmebol",
				"reason": str(row["reason"]),
				"provisional": false,
			}
	return out


static func table(season: LeagueSeason, competition_id: String) -> Array:
	if season == null:
		return []
	if season.record != null:
		var live: Array = season.record.standings.table(competition_id)
		if not live.is_empty():
			return live
	if season.save == null:
		return []
	return SeasonArchive.table(season.save.season_index(), competition_id)


static func association_places(season: LeagueSeason, iso: String, overrides: Dictionary) -> Array:
	var league := str(LeagueEuropePicks.ASSOCIATION_LEAGUE.get(iso, ""))
	if league == "":
		return []
	if season == null or season.record == null or season.save == null:
		return []
	if not season.save.actives.has(league):
		return []
	var rows: Array = table(season, league)
	var focus := str(overrides.get("club_id", ""))
	var rank := int(overrides.get("rank", 0))
	if focus != "" and rank > 0:
		rows = move(rows, focus, rank)
	var out: Array = []
	for row in rows:
		out.append(str((row as Dictionary).get("club_id", "")))
	return out


static func ordered(season: LeagueSeason, competition_id: String,
		overrides: Dictionary) -> Array:
	if season == null or season.record == null:
		return []
	var rows: Array = table(season, competition_id)
	var focus := str(overrides.get("club_id", ""))
	var rank := int(overrides.get("rank", 0))
	if focus == "" or rank <= 0:
		return rows
	return move(rows, focus, rank)


static func move(rows: Array, club_id: String, rank: int) -> Array:
	var picked: Dictionary = {}
	var group := ""
	for row in rows:
		if str((row as Dictionary).get("club_id", "")) == club_id:
			picked = row
			group = str((row as Dictionary).get("group", ""))
			break
	if picked.is_empty():
		return rows
	var band: Array = []
	for row in rows:
		if str((row as Dictionary).get("group", "")) == group:
			band.append(row)
	band.erase(picked)
	band.insert(clampi(rank - 1, 0, band.size()), picked)
	for index in range(band.size()):
		(band[index] as Dictionary)["position"] = index + 1
	if group == "":
		return band
	var out: Array = []
	var emitted := false
	for row in rows:
		if str((row as Dictionary).get("group", "")) != group:
			out.append(row)
			continue
		if emitted:
			continue
		out.append_array(band)
		emitted = true
	return out


static func cup_winners(season: LeagueSeason, overrides: Dictionary) -> Dictionary:
	var save := season.save
	var cups := {}
	var modes: Variant = overrides.get("cups", {})
	var focus := str(overrides.get("club_id", ""))
	var active := LeagueCup.active_ids(save)
	for iso in LeagueEuropePicks.CUP_BY_ASSOCIATION.keys():
		var per_iso: Dictionary = LeagueEuropePicks.CUP_BY_ASSOCIATION[iso]
		for competition_id in per_iso.keys():
			var cup := str(per_iso[competition_id])
			var winner := ""
			if active.has(cup):
				winner = LeagueCupState.winner(cup)
			var mode := ""
			if modes is Dictionary:
				mode = str((modes as Dictionary).get(cup, ""))
			if mode == "focus":
				winner = focus
			elif mode == "cascade":
				winner = ""
			elif mode == "outside":
				winner = outside_winner(season, str(iso), focus)
			cups[cup] = winner
	var playoff := str(overrides.get("europe_playoff", ""))
	if playoff == "focus":
		cups["_europe_playoff_winner"] = focus
	elif playoff != "":
		cups["_europe_playoff_winner"] = ""
	else:
		var settled: Variant = SeasonSettle.stored_payload(season)
		var bracket: Variant = (settled as Dictionary).get("europe_playoff", {}) \
			if settled is Dictionary else {}
		cups["_europe_playoff_winner"] = str((bracket as Dictionary).get(
			"winner_club_id", "")) if bracket is Dictionary else ""
	return cups


static func outside_winner(season: LeagueSeason, iso: String, focus: String) -> String:
	var league := str(LeagueEuropePicks.ASSOCIATION_LEAGUE.get(iso, ""))
	if league == "" or season.record == null or season.save == null:
		return ""
	if not season.save.actives.has(league):
		return ""
	var table: Array = CompetitionProjection.table(season, league)
	for index in range(table.size() - 1, -1, -1):
		var club := str((table[index] as Dictionary).get("club_id", ""))
		if club != focus:
			return club
	return ""


static func cups_provisional(season: LeagueSeason, overrides: Dictionary) -> bool:
	var active := LeagueCup.active_ids(season.save)
	var modes: Variant = overrides.get("cups", {})
	for iso in LeagueEuropePicks.CUP_BY_ASSOCIATION.keys():
		var per_iso: Dictionary = LeagueEuropePicks.CUP_BY_ASSOCIATION[iso]
		for competition_id in per_iso.keys():
			var cup := str(per_iso[competition_id])
			var mode := ""
			if modes is Dictionary:
				mode = str((modes as Dictionary).get(cup, ""))
			if mode != "":
				continue
			if active.has(cup) and LeagueCupState.winner(cup) == "":
				return true
	return false


static func cup_notes(season: LeagueSeason, overrides: Dictionary, provisional: bool) -> Array:
	var out: Array = []
	var active := LeagueCup.active_ids(season.save)
	var modes: Variant = overrides.get("cups", {})
	for cup in LeagueEuropePicks.CUP_NAMES.keys():
		var name := str(LeagueEuropePicks.CUP_NAMES[cup])
		if not active.has(str(cup)):
			out.append("%s OFF · LEAGUE PLACE" % name)
			continue
		var mode := ""
		if modes is Dictionary:
			mode = str((modes as Dictionary).get(cup, ""))
		if provisional and mode == "" and LeagueCupState.winner(str(cup)) == "":
			out.append("IF %s WINNER IS ALREADY IN THE TOP SPOTS" % name)
	return out


static func cup_off_notes(competition_id: String) -> Array:
	var out: Array = []
	for iso in LeagueEuropePicks.CUP_BY_ASSOCIATION.keys():
		if str(LeagueEuropePicks.ASSOCIATION_LEAGUE.get(iso, "")) != competition_id:
			continue
		var per_iso: Dictionary = LeagueEuropePicks.CUP_BY_ASSOCIATION[iso]
		for key in per_iso.keys():
			var cup := str(per_iso[key])
			out.append("%s OFF · LEAGUE PLACE"
				% str(LeagueEuropePicks.CUP_NAMES.get(cup, cup)))
	return out


static func rules_summary(rules: Dictionary) -> Dictionary:
	return {
		"win_points": int(rules.get("win_points", 3)),
		"draw_points": int(rules.get("draw_points", 1)),
		"clubs": int(rules.get("clubs", 0)),
		"matchdays": int(rules.get("matchdays", 0)),
		"groups": int(rules.get("groups", 1)),
		"wins_before_gd": bool(rules.get("wins_before_gd", false)),
		"playoff_format": str(rules.get("playoff_format", "")),
		"promotion_places": int(rules.get("promotion_places", 0)),
		"promotion_playoff_places": int(rules.get("promotion_playoff_places", 0)),
		"relegation_places": int(rules.get("relegation_places", 0)),
		"relegation_playoff_places": int(rules.get("relegation_playoff_places", 0)),
		"playout_places": int(rules.get("playout_places", 0)),
		"floor_places": int(rules.get("floor_places", 0)),
		"permanence_places": int(rules.get("permanence_places", 0)),
		"ucl_places": int(rules.get("ucl_places", 0)),
		"uel_places": int(rules.get("uel_places", 0)),
		"uecl_places": int(rules.get("uecl_places", 0)),
		"europe_playoff_places": int(rules.get("europe_playoff_places", 0)),
	}


static func iso_of(competition_id: String) -> String:
	for iso in LeagueEuropePicks.ASSOCIATION_LEAGUE.keys():
		if str(LeagueEuropePicks.ASSOCIATION_LEAGUE[iso]) == competition_id:
			return str(iso)
	return ""


static func UFA_domestic(competition_id: String) -> bool:
	return iso_of(competition_id) != ""


static func continental_on(save: LeagueSave) -> bool:
	return save != null and str(save.meta.get("uefa", "off")) == "on" \
		and not LeagueUefa.active_ids(save).is_empty()


static func conmebol_on(save: LeagueSave) -> bool:
	return save != null and str(save.meta.get("conmebol", "off")) == "on"


static func dedupe(list: Array) -> Array:
	var out: Array = []
	for entry in list:
		if entry == null or str(entry) == "":
			continue
		if not out.has(str(entry)):
			out.append(str(entry))
	return out
