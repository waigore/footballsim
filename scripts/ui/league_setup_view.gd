class_name LeagueSetupView
extends RefCounted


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
	var groups := LeaguePicker.nations(active_leagues(save), LeagueWizardCustom.docs())
	_detail_order(groups, save)
	var flat := LeaguePicker.flat(groups)
	view["nations"] = groups
	view["leagues"] = flat
	var league := sheet.league
	if LeaguePicker.find(flat, league).is_empty():
		league = str((flat[0] as Dictionary)["id"]) if not flat.is_empty() else ""
	view["league"] = league
	if sheet.query != "":
		view["picks"] = _mark(sheet.query, marked)
	else:
		view["picks"] = _clubs_in(league, marked)
	return view


static func _detail_order(groups: Array, save: LeagueSave) -> void:
	for raw in groups:
		var group: Dictionary = raw
		for entry_raw in group.get("leagues", []):
			var entry: Dictionary = entry_raw
			entry["detail"] = save.detail_of(str(entry.get("id", "")))
		(group["leagues"] as Array).sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var ar := 0 if str(a.get("detail", "")) != "fast" else 1
			var br := 0 if str(b.get("detail", "")) != "fast" else 1
			if ar != br:
				return ar < br
			var ap := int(a.get("position", 0))
			var bp := int(b.get("position", 0))
			if ap != bp:
				return ap < bp
			return str(a.get("id", "")) < str(b.get("id", "")))
	groups.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var af := _group_full(a)
		var bf := _group_full(b)
		if af != bf:
			return af
		return int(a.get("order", 0)) < int(b.get("order", 0)))


static func _group_full(group: Dictionary) -> bool:
	for raw in group.get("leagues", []):
		if str((raw as Dictionary).get("detail", "")) != "fast":
			return true
	return false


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
