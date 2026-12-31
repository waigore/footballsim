class_name LeaguePlaceView
extends RefCounted


static func build(screen: Object) -> Dictionary:
	var view := {"touch": bool(screen.touch), "customs": [], "swaps": [], "picks": [],
		"nations": [], "leagues": [], "league": "", "picker_open": false, "picker_mark": "",
		"query": "", "tab": "customs", "count": 0, "hidden": 0, "hidden_note": "",
		"notice": str(screen.state.wizard.get("place_notice", ""))}
	var sheet := LeaguePlaceSheet.sheet_of(screen)
	if sheet == null:
		return view
	var placements: Array = screen.state.wizard.get("placements", [])
	var slot_of := {}
	var custom_in := {}
	for raw in placements:
		var entry: Dictionary = raw
		slot_of[str(entry["custom_club_id"])] = str(entry["slot_id"])
		custom_in[str(entry["slot_id"])] = str(entry["custom_club_id"])
	var by_slot := {}
	for raw in sheet.clubs:
		by_slot[str((raw as Dictionary)["id"])] = raw
	var by_custom := {}
	for raw in sheet.customs:
		var club: Dictionary = (raw as Dictionary)["club"]
		by_custom[str(club["id"])] = club
	view["query"] = sheet.query
	view["tab"] = sheet.tab
	view["picker_open"] = sheet.picker_open
	view["picker_mark"] = sheet.picker_mark
	view["count"] = placements.size()
	view["hidden"] = sheet.hidden_count
	view["hidden_note"] = LeagueWizardCustomUi.hidden_note(sheet.hidden_count)
	view["customs"] = _customs(sheet, slot_of, by_slot)
	view["swaps"] = _swaps(sheet, placements, by_slot, by_custom)
	var groups := LeaguePicker.nations(_comps(sheet.clubs), LeagueWizardCustom.docs())
	for raw in groups:
		for entry in ((raw as Dictionary).get("leagues", []) as Array):
			(entry as Dictionary)["full_only"] = true
	var leagues := LeaguePicker.flat(groups)
	view["nations"] = groups
	view["leagues"] = leagues
	var league := sheet.league
	if LeaguePicker.find(leagues, league).is_empty() and not leagues.is_empty():
		league = str((leagues[0] as Dictionary)["id"])
	view["league"] = league
	view["picks"] = _picks(sheet.clubs, sheet.query, league, custom_in, by_custom)
	var customs: Array = []
	for raw in sheet.customs:
		customs.append(str(((raw as Dictionary).get("club", {}) as Dictionary).get("id", "")))
	var problems := CustomClubPlacement.problems(placements, sheet.clubs,
		screen.state.wizard.get("competitions", []), customs)
	view["valid"] = problems.is_empty()
	view["problems"] = problems
	return view


static func _customs(sheet: LeaguePlaceSheet, slot_of: Dictionary, by_slot: Dictionary) -> Array:
	var out: Array = []
	for raw in sheet.customs:
		var club: Dictionary = (raw as Dictionary)["club"]
		var id := str(club["id"])
		var status := "NOT PLACED"
		if sheet.picked == id:
			status = "SELECTED · PICK THE CLUB TO REPLACE"
		elif slot_of.has(id):
			status = "PLACED → %s" % slot_label(by_slot.get(str(slot_of[id]), {}))
		out.append({"id": id, "name": identity(club, "name"), "abbr": status,
			"color": colour(club), "picked": sheet.picked == id})
	return out


static func _swaps(sheet: LeaguePlaceSheet, placements: Array, by_slot: Dictionary,
		by_custom: Dictionary) -> Array:
	var out: Array = []
	var ctx := CustomCompetitionSchema.context({"library": LeagueWizardCustom.docs(),
		"custom_clubs": {}})
	for raw in placements:
		var entry: Dictionary = raw
		var slot := str(entry["slot_id"])
		var custom: Dictionary = by_custom.get(str(entry["custom_club_id"]), {})
		var slot_row: Dictionary = by_slot.get(slot, {})
		var cid := str(slot_row.get("competition_id", ""))
		var stature := str(custom.get("stature", CustomClubStature.DEFAULT_STATURE))
		var stadium: Dictionary = custom.get("stadium", {}) \
			if custom.get("stadium") is Dictionary else {}
		var seats := int(stadium.get("capacity", CustomClubStature.capacity(stature)))
		var clubs := maxi(CustomCompetitionSchema.club_count(cid, ctx), 1)
		var defaults := CustomClubStature.computed(stature, seats, cid, clubs)
		var over_raw: Variant = entry.get("finance_overrides")
		var over: Dictionary = over_raw if over_raw is Dictionary else {}
		var shown_defaults := {}
		for key in CustomClubSchema.FINANCE_KEYS:
			shown_defaults[key] = str(int(defaults[key])) if key == "reputation" \
				else money(int(defaults[key]))
		var errors := CustomClubSchema.finance_problems(over_raw)
		out.append({"slot_id": slot, "custom_club_id": str(entry.get("custom_club_id", "")),
			"label": "%s → REPLACES %s" % [identity(custom, "name").to_upper(),
				slot_label(slot_row)],
			"status": "Custom finances" if CustomClubPlacement.has_finance_overrides(over_raw) \
				else "Default finances",
			"expanded": sheet.expanded == slot, "competition_id": cid, "clubs": clubs,
			"defaults": shown_defaults, "overrides": over, "errors": errors,
			"focus": sheet.focus_override if sheet.expanded == slot else ""})
	return out


static func money(amount: int) -> String:
	var shown := MarketCurrency.format(amount)
	if MarketCurrency.code_of() != "GBP":
		shown += " (£%s)" % MarketCurrency.format_units(amount, "GBP")
	return shown


static func _picks(clubs: Array, query: String, league: String, custom_in: Dictionary,
		by_custom: Dictionary) -> Array:
	var out: Array = []
	var needle := query.to_lower()
	for raw in clubs:
		var club: Dictionary = raw
		var slot := str(club["id"])
		var custom: Dictionary = by_custom.get(str(custom_in.get(slot, "")), {})
		var shown: String = identity(custom, "name") if not custom.is_empty() else str(club["name"])
		if needle != "" and not shown.to_lower().contains(needle) \
				and not str(club["name"]).to_lower().contains(needle):
			continue
		if needle == "" and str(club["competition_id"]) != league:
			continue
		var swapped: bool = not custom.is_empty()
		var sub: String = "WAS %s" % str(club["name"]).to_upper() if swapped \
			else LeagueWizardCustom.competition_label(str(club["competition_id"]))
		out.append({"id": slot, "slot_id": slot, "name": shown, "abbr": sub,
			"swapped": swapped, "color": colour(custom) if swapped else UiChrome.C_GOLD})
	return out


static func league_list(clubs: Array) -> Array:
	return LeaguePicker.flat(LeaguePicker.nations(_comps(clubs), LeagueWizardCustom.docs()))


static func _comps(clubs: Array) -> Array:
	var out: Array = []
	var seen := {}
	for raw in clubs:
		var cid := str((raw as Dictionary).get("competition_id", ""))
		if cid == "" or seen.has(cid):
			continue
		seen[cid] = true
		out.append(cid)
	return out


static func slot_label(club: Dictionary) -> String:
	if club.is_empty():
		return "?"
	return "%s (%s)" % [str(club["name"]).to_upper(),
		LeagueWizardCustom.competition_label(str(club["competition_id"]))]


static func identity(club: Dictionary, key: String) -> String:
	var block: Variant = club.get("identity", {})
	return str((block as Dictionary).get(key, "")) if block is Dictionary else ""


static func colour(club: Dictionary) -> Color:
	var block: Variant = club.get("colours", {})
	var hex: String = str((block as Dictionary).get("primary", "")) if block is Dictionary else ""
	return Color.html(hex) if Color.html_is_valid(hex) else UiChrome.C_GOLD
