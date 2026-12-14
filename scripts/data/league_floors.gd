class_name LeagueFloors
extends RefCounted


const OFF := ""

const OFF_LABEL := "NOT IN THIS SAVE"

const REGION_EMPTY := 0

const REGION_PARTIAL := 1

const REGION_FULL := 2

const SEP := " · "


static func floor_choices(country: String) -> Array:
	var out: Array = [{"id": OFF, "label": OFF_LABEL, "competition": ""}]
	var chain: Array = LeagueTiers.chain(country)
	for i in range(chain.size()):
		var cid := str(chain[i])
		out.append({"id": cid, "label": floor_label(country, cid), "competition": cid})
	return out


static func floor_set(floors: Dictionary) -> Array:
	var wanted: Array = []
	for country in floors.keys():
		var floor_id := str(floors[country])
		if floor_id == OFF:
			continue
		wanted.append(floor_id)
	var out: Array = LeagueTiers.close_up(wanted)
	for cid in wanted:
		if not out.has(cid):
			out.append(cid)
	return out


static func floors_from(competitions: Array) -> Dictionary:
	var out := {}
	for entry in competitions:
		var cid := str(entry)
		var country := LeagueTiers.country_of(cid)
		if country == "":
			if not out.has(cid):
				out[cid] = cid
			continue
		var depth := LeagueTiers.tier_of(cid)
		if not out.has(country) or LeagueTiers.tier_of(str(out[country])) < depth:
			out[country] = cid
	return out


static func floor_label(country: String, floor_id: String) -> String:
	if floor_id == OFF:
		return OFF_LABEL
	var chain: Array = LeagueTiers.chain(country)
	var depth := chain.find(floor_id)
	var tiers := depth + 1 if depth >= 0 else 1
	var noun := "LEAGUE" if tiers == 1 else "LEAGUES"
	return "%s%s%d %s" % [competition_label(floor_id), SEP, tiers, noun]


static func competition_label(competition_id: String) -> String:
	if competition_id == "":
		return ""
	var row: Dictionary = PLRepository.shared().competition(competition_id)
	if row.is_empty():
		return str(competition_id).to_upper()
	return str(row.get("short_name", competition_id)).to_upper()


static func region_live(floors: Dictionary, region_id: String) -> bool:
	for country in LeagueRegions.countries_in(region_id):
		if str(floors.get(country, OFF)) != OFF:
			return true
	return false


static func region_state(floors: Dictionary, countries: Array) -> int:
	var on := 0
	for country in countries:
		if str(floors.get(str(country), OFF)) != OFF:
			on += 1
	if on == 0:
		return REGION_EMPTY
	return REGION_FULL if on == countries.size() else REGION_PARTIAL


static func deepest_floor(country: String) -> String:
	var chain := LeagueTiers.chain(country)
	return str(chain[chain.size() - 1]) if not chain.is_empty() else OFF


static func cups_eligible(country: String, floors: Dictionary) -> bool:
	return str(floors.get(country, OFF)) != OFF and LeagueCup.countries().has(country)


static func cups_on(floors: Dictionary, cups_off: Array) -> Array:
	var out: Array = []
	for group in LeagueRegions.groups(floors.keys()):
		for country in (group.get("countries", []) as Array):
			var name := str(country)
			if not cups_eligible(name, floors) or (cups_off as Array).has(name):
				continue
			out.append(name)
	return out


static func default_floors() -> Dictionary:
	var out := {}
	for country in LeagueTiers.countries():
		out[str(country)] = OFF
	var first := ""
	for region in LeagueRegions.regions():
		for country in (region.get("countries", []) as Array):
			if first == "" and LeagueTiers.countries().has(country):
				first = str(country)
		if first != "":
			break
	var chain: Array = LeagueTiers.chain(first)
	if not chain.is_empty():
		out[first] = str(chain[0])
	return out
