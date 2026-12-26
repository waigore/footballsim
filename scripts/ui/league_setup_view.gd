class_name LeagueSetupView
extends RefCounted


const OTHER := "Other"


static func build(screen: Object, _state: Dictionary, season: LeagueSeason) -> Dictionary:
	var touch := bool(screen.touch)
	var view := {"touch": touch, "query": "", "clubs": [],
		"results": [], "picks": [], "nations": [], "leagues": [],
		"league": "", "picker_open": false, "picker_mark": "",
		"auto": false, "alerts": "", "categories": [], "mask": 0,
		"tab": "pick", "count": 0, "name": ""}
	var sheets = screen.get("sheets")
	var sheet: LeagueSetupSheet = sheets.get("setup") if sheets != null else null
	if sheet == null:
		return view
	view["query"] = sheet.query
	view["tab"] = sheet.tab
	view["picker_open"] = sheet.picker_open
	view["picker_mark"] = sheet.picker_mark
	if season == null or season.save == null:
		return view
	var save: LeagueSave = season.save
	var marked: Array = season.record.interest.interests()
	view["name"] = save.name()
	view["count"] = marked.size()
	view["clubs"] = LeagueClubs.rows(marked)
	view["results"] = LeagueClubs.search(sheet.query, marked)
	view["auto"] = LeagueInterest.auto_advance(save) == "on"
	view["alerts"] = sheet.alerts
	view["mask"] = LeagueInterestAlerts.mask_for(save, sheet.alerts) \
		if sheet.alerts != "" else 0
	view["categories"] = LeagueInterestAlerts.CATEGORIES
	var groups := _nations(active_leagues(save))
	var flat: Array = []
	for group in groups:
		for entry in (group as Dictionary)["leagues"]:
			flat.append(entry)
	view["nations"] = groups
	view["leagues"] = flat
	var league := sheet.league
	if not _has_league(flat, league):
		league = str((flat[0] as Dictionary)["id"]) if not flat.is_empty() else ""
	view["league"] = league
	if sheet.query != "":
		view["picks"] = _mark(sheet.query, marked)
	else:
		view["picks"] = _clubs_in(league, marked)
	return view


static func active_leagues(save: LeagueSave) -> Array:
	var out: Array = []
	for cid in LeagueTiers.order():
		if save.actives.has(str(cid)):
			out.append(str(cid))
	for raw in save.actives:
		var cid := str(raw)
		if cid != "" and not out.has(cid):
			out.append(cid)
	return out


static func _nations(comps: Array) -> Array:
	var out: Array = []
	var other: Dictionary = {}
	var by := {}
	for raw in comps:
		var cid := str(raw)
		var country := LeagueTiers.country_of(cid)
		var known := country != "" and LeagueRegions.region_id(country) != ""
		var nation := country if known else OTHER
		var flag: Texture2D = null
		if known:
			flag = EntityLabel.flag(country)
			if flag == null:
				flag = EntityLabel.flag(MarketNationalities.code_of(country))
		var group: Dictionary
		if by.has(nation):
			group = by[nation]
		else:
			group = {"nation": nation, "flag": flag, "leagues": []}
			by[nation] = group
			if known:
				out.append(group)
			else:
				other = group
		(group["leagues"] as Array).append({"id": cid, "label": _league_label(cid),
			"nation": nation, "flag": flag})
	if not other.is_empty():
		out.append(other)
	return out


static func _league_label(competition_id: String) -> String:
	var row := PLRepository.shared().competition(competition_id)
	var name := str(row.get("name", ""))
	if name != "":
		return name
	var short := str(row.get("short_name", competition_id))
	return _title_case(short)


static func _title_case(raw: String) -> String:
	var words := raw.strip_edges().split(" ", false)
	var out: Array = []
	for word in words:
		out.append(str(word).to_lower().capitalize())
	return " ".join(PackedStringArray(out))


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
