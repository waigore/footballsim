class_name CompetitionProjectionEntries
extends RefCounted


static func uefa(season: LeagueSeason, overrides: Dictionary, cups: Dictionary,
		provisional: bool, only_iso: String = "") -> Dictionary:
	var save := season.save
	var bound := CompetitionProjectionAccess.binding(save, save.season_index() + 1)
	var out: Dictionary = {}
	for iso in CompetitionProjectionAccess.associations(bound):
		if LeagueUefaAccess.EXCLUDED.has(str(iso)):
			continue
		if only_iso != "" and str(iso) != only_iso:
			continue
		var places := CompetitionProjectionTables.association_places(season, str(iso), overrides)
		var taken := {}
		var danish_playoff := str(cups.get(EuropePlayoffs.cup_key("DEN"), ""))
		var danish_cup := str(cups.get("DBP", ""))
		var danish_cups := LeagueCup.country_cups_enabled(save, "Denmark") \
			and CompetitionProjectionCups.mode_of(overrides.get("cups", {}), "DBP") != "cascade"
		for cid in LeagueUefa.IDS:
			var rows: Variant = (bound.get(cid, {}) as Dictionary).get(iso, {})
			if not (rows is Dictionary) or (rows as Dictionary).is_empty():
				continue
			var shaped: Dictionary = (rows as Dictionary).duplicate()
			if str(iso) == "DEN" and save.actives.has("DSL"):
				for key in (rows as Dictionary).keys():
					var slot: Dictionary = (rows as Dictionary)[key]
					var kind := str(slot.get("slot_kind", ""))
					if kind == "playoff" and danish_playoff == "":
						shaped.erase(key)
					elif kind == "cup" and danish_cup == "" and danish_cups:
						shaped.erase(key)
			var allow := not save.is_world() \
				or not LeagueEuropePicks.ASSOCIATION_LEAGUE.has(str(iso))
			var picks := LeagueEuropePicks.fill(str(iso), str(cid), shaped, places, cups,
				taken, allow)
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


static func flat(by_comp: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for cid in by_comp.keys():
		var rows: Dictionary = by_comp[cid]
		for club in rows.keys():
			out[str(club)] = rows[club]
	return out


static func merge_conmebol(entries: Dictionary, by_comp: Dictionary) -> Dictionary:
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


static func dedupe(list: Array) -> Array:
	var out: Array = []
	for entry in list:
		if entry == null or str(entry) == "":
			continue
		if not out.has(str(entry)):
			out.append(str(entry))
	return out
