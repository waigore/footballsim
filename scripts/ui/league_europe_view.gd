class_name LeagueEuropeView
extends RefCounted


static func hub(screen: Object) -> Dictionary:
	var season = screen.season
	var save: LeagueSave = season.save if season != null else null
	var ids: Array = LeagueEurope.active_ids(save) if save != null else []
	var date: String = save.current_date() if save != null else ""
	var plan: Array = []
	if season != null:
		for fx in season.plan():
			if ids.has(str(fx.get("competition_id", ""))):
				plan.append(fx)
	var cards: Array = []
	var has_fast := false
	for cid in ids:
		var card := LeagueEurope.card(save, str(cid))
		card["detail"] = LeagueContinental.detail_of(save, str(cid))
		if str(card["detail"]) == "fast":
			has_fast = true
		cards.append(card)
	var draws: Array = LeagueEuropeDraws.pending_draws(save) if save != null else []
	return {"date": date, "day": FixtureCalendar.day_label(date) if date != "" else "",
		"cards": cards, "tonight": plan, "fast_notice": has_fast,
		"carried": LeagueEuropeEntries.carried(save) if save != null else [],
		"draws": draws.slice(0, 1), "draws_more": maxi(draws.size() - 1, 0),
		"interests": season.record.interest.interests() if season != null else [],
		"touch": bool(screen.touch)}


static func stage(screen: Object) -> Dictionary:
	var season = screen.season
	var save: LeagueSave = season.save if season != null else null
	var ids: Array = LeagueEurope.active_ids(save) if save != null else []
	var comp := str(screen.state.europe.get("comp", ""))
	if comp == "" or not ids.has(comp):
		comp = str(ids[0]) if not ids.is_empty() else ""
	var states := LeagueUefa.stage_states(comp)
	var stage := LeagueEurope.stage_of(comp, states)
	var draw_round := ""
	if save != null and stage != "" and LeagueEuropeDraws.seen(save, comp, stage):
		draw_round = stage
	var tab := str(screen.state.europe.get("tab", ""))
	if tab == "":
		tab = "table" if stage == LeagueUefa.LEAGUE_STAGE else "qualifying"
		if LeagueEurope.KO_ROUNDS.has(stage):
			tab = "bracket"
	var comps: Array = []
	for cid in ids:
		var row := PLRepository.shared().competition(str(cid))
		comps.append({"id": str(cid), "short": str(row.get("short_name", cid))})
	var interests: Array = season.record.interest.interests() if season != null else []
	var entrants: Array = LeagueEuropeEntries.entrants(save, comp) if save != null else []
	var tabs: Array = [
		{"id": "qualifying", "label": "QUALIFYING"},
		{"id": "table", "label": "LEAGUE PHASE"},
		{"id": "bracket", "label": "BRACKET"},
		{"id": "entrants", "label": "ENTRANTS"},
		{"id": "rankings", "label": "RANKINGS"},
	]
	var detail := LeagueContinental.detail_of(save, comp)
	return {"comp": comp, "short": _short(comp),
		"stage": LeagueEurope.stage_label(comp, states),
		"detail": detail, "fast_notice": detail == "fast",
		"tab": tab, "comps": comps, "tabs": tabs, "touch": bool(screen.touch),
		"draw_round": draw_round,
		"table": PLRepository.shared().table(comp) if season != null else [],
		"qualifying": LeagueEuropeTies.qualifying(comp, interests) if season != null else [],
		"bracket": LeagueEuropeTies.bracket(comp, interests) if season != null else [],
		"entrants": entrants,
		"entrants_caption": LeagueEuropeEntries.caption(save, comp, entrants) if save != null else "",
		"entrants_notes": SwissCrossBorder.entrants_notes(comp, entrants),
		"rankings": rankings(save) if save != null else [],
		"round": str(screen.state.europe.get("round", "")),
		"interests": interests}


static func rankings(save: LeagueSave) -> Array:
	if save == null:
		return []
	var season_index := save.season_index()
	var single := LeagueUefaCoefficients.single_season(save, season_index)
	var order := LeagueUefaCoefficients.rank(save, season_index)
	var active := LeagueUefaAccess.binding(save, season_index + 1)
	var upcoming := LeagueUefaAccess.binding(save, season_index + 2)
	var rows: Array = []
	for entry in order:
		var iso := str((entry as Dictionary)["association"])
		rows.append({
			"rank": int((entry as Dictionary)["rank"]),
			"association": iso,
			"five_year": float((entry as Dictionary).get("five_year", 0.0)),
			"this_season": float(single.get(iso, 0.0)),
			"places_now": _places_in(active, iso),
			"places_next": _places_in(upcoming, iso),
			"special": _special(iso),
		})
	return rows


static func _places_in(bound: Dictionary, iso: String) -> int:
	var total := 0
	for cid in LeagueUefa.IDS:
		var rows: Variant = bound.get(str(cid), {})
		if not (rows is Dictionary) or not (rows as Dictionary).has(iso):
			continue
		for round_id in ((rows as Dictionary)[iso] as Dictionary).keys():
			total += int((((rows as Dictionary)[iso] as Dictionary)[round_id] as Dictionary)["slots"])
	return total


static func _special(iso: String) -> String:
	if iso == "LIE":
		return "CUP ONLY"
	if iso == "RUS":
		return "NO ENTRY"
	return ""


static func draw(screen: Object) -> Dictionary:
	var season = screen.season
	var save: LeagueSave = season.save if season != null else null
	var competition_id := str(screen.state.europe_draw.get("competition", ""))
	var round_id := str(screen.state.europe_draw.get("round", ""))
	var out: Dictionary = LeagueEuropeDraws.draw_data(save, competition_id, round_id) \
		if save != null else {}
	out["revealed"] = int(screen.state.europe_draw.get("revealed", 0))
	out["done"] = bool(screen.state.europe_draw.get("done", false))
	out["touch"] = bool(screen.touch)
	out["stage"] = LeagueEurope.badge(round_id)
	return out


static func _short(competition_id: String) -> String:
	return str(PLRepository.shared().competition(competition_id).get("short_name",
		competition_id))
