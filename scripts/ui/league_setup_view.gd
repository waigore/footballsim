class_name LeagueSetupView
extends RefCounted


static func build(screen: Object, _state: Dictionary, season: LeagueSeason) -> Dictionary:
	var touch := bool(screen.touch)
	var view := {"touch": touch, "query": str(screen.state.setup_query), "clubs": [],
		"results": [], "picks": [], "nations": [], "leagues": [], "nation": "",
		"league": "", "auto": false, "alerts": "", "categories": [], "mask": 0,
		"tab": str(screen.state.setup_tab), "count": 0, "name": ""}
	if season == null or season.save == null:
		return view
	var save: LeagueSave = season.save
	var marked: Array = season.record.interest.interests()
	view["name"] = save.name()
	view["count"] = marked.size()
	view["clubs"] = LeagueClubs.rows(marked)
	view["query"] = str(screen.state.setup_query)
	view["results"] = LeagueClubs.search(str(screen.state.setup_query), marked)
	view["auto"] = LeagueInterest.auto_advance(save) == "on"
	view["alerts"] = str(screen.state.setup_alerts)
	view["mask"] = LeagueInterestAlerts.mask_for(save, str(screen.state.setup_alerts)) \
		if str(screen.state.setup_alerts) != "" else 0
	view["categories"] = LeagueInterestAlerts.CATEGORIES
	var comps := _active_leagues(save)
	var nations := _nations(comps)
	view["nations"] = nations
	var nation := str(screen.state.setup_nation)
	if nation == "" and not nations.is_empty():
		nation = str((nations[0] as Dictionary)["id"])
	view["nation"] = nation
	var leagues: Array = []
	for cid in comps:
		if _nation_of(str(cid)) == nation:
			leagues.append({"id": str(cid), "label": _league_label(str(cid))})
	view["leagues"] = leagues
	var league := str(screen.state.setup_league)
	if not _has_league(leagues, league):
		league = str((leagues[0] as Dictionary)["id"]) if not leagues.is_empty() else ""
	view["league"] = league
	var query := str(screen.state.setup_query)
	if query != "":
		view["picks"] = _mark(screen.state.setup_query, marked)
	else:
		view["picks"] = _clubs_in(league, marked)
	return view


static func _active_leagues(save: LeagueSave) -> Array:
	var out: Array = []
	for cid in LeagueTiers.order():
		if save.actives.has(str(cid)):
			out.append(str(cid))
	return out


static func _nations(comps: Array) -> Array:
	var out: Array = []
	var seen := {}
	for cid in comps:
		var id := _nation_of(str(cid))
		if seen.has(id):
			continue
		seen[id] = true
		out.append({"id": id, "label": _nation_label(id)})
	return out


static func _nation_of(competition_id: String) -> String:
	var country := LeagueTiers.country_of(competition_id)
	var region := LeagueRegions.region_id(country)
	return region if region != "" else LeagueRegions.UNGROUPED


static func _nation_label(nation: String) -> String:
	var label := LeagueRegions.label(nation)
	return label if label != "" else nation


static func _league_label(competition_id: String) -> String:
	var row := PLRepository.shared().competition(competition_id)
	return str(row.get("short_name", row.get("name", competition_id))).to_upper()


static func _has_league(leagues: Array, competition_id: String) -> bool:
	for entry in leagues:
		if str(entry["id"]) == competition_id:
			return true
	return false


static func _clubs_in(competition_id: String, marked: Array) -> Array:
	if competition_id == "":
		return []
	var repo := PLRepository.shared()
	var ids := repo.club_ids(competition_id)
	var loaded := repo.clubs_by_ids(ids)
	var out: Array = []
	for raw in ids:
		var club: Dictionary = loaded.get(str(raw), {})
		if club.is_empty():
			continue
		out.append({"id": str(club["id"]), "name": str(club["name"]),
			"abbr": str(club["abbr"]), "color": club.get("color", UiChrome.C_GOLD),
			"followed": marked.has(str(club["id"]))})
	return out


static func _mark(query: String, marked: Array) -> Array:
	var out: Array = LeagueClubs.search(query, [])
	for row in out:
		row["followed"] = marked.has(str(row["id"]))
	return out
