class_name LeagueFloors
extends RefCounted


const OFF := ""

const OFF_LABEL := "NOT IN THIS SAVE"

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
	if depth < 0:
		return names_label([floor_id.to_upper()])
	var names: Array = []
	for i in range(depth + 1):
		names.append(competition_label(str(chain[i])))
	return names_label(names)


static func names_label(names: Array) -> String:
	var count := names.size()
	var noun := "LEAGUE" if count == 1 else "LEAGUES"
	return "%d %s%s%s" % [count, noun, SEP, ", ".join(PackedStringArray(names))]


static func competition_label(competition_id: String) -> String:
	if competition_id == "":
		return ""
	var row: Dictionary = PLRepository.shared().competition(competition_id)
	if row.is_empty():
		return str(competition_id).to_upper()
	return str(row.get("short_name", competition_id)).to_upper()


static func cup_ids(country: String) -> Array:
	var cups: Array = []
	var supers: Array = []
	for row in PLRepository.shared().cups():
		if str(row.get("country", "")) != country:
			continue
		var cid := str(row.get("id", ""))
		var rules: Variant = row.get("rules", {})
		var kind := str((rules as Dictionary).get("kind", "cup")) if rules is Dictionary else "cup"
		if kind == "supercup":
			supers.append(cid)
		else:
			cups.append(cid)
	return cups + supers


static func cup_names(country: String) -> Array:
	var out: Array = []
	for cid in cup_ids(country):
		out.append(competition_label(str(cid)))
	return out


static func cups_label(country: String) -> String:
	var count := cup_ids(country).size()
	if count <= 0:
		return "CUPS"
	if count == 1:
		return "1 CUP"
	return "%d CUPS" % count


static func region_live(floors: Dictionary, region_id: String) -> bool:
	for country in LeagueRegions.countries_in(region_id):
		if str(floors.get(country, OFF)) != OFF:
			return true
	return false


static func cups_eligible(country: String, floors: Dictionary) -> bool:
	return str(floors.get(country, OFF)) != OFF and CompetitionRules.countries().has(country)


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
