class_name LeagueTiers
extends RefCounted


static func order() -> Array:
	var out: Array = []
	var all := LeaguePyramidLinks.chains()
	for country in all.keys():
		out.append_array(all[country])
	return out


static func countries() -> Array:
	return LeaguePyramidLinks.chains().keys()


static func chain(country: String) -> Array:
	return (LeaguePyramidLinks.chains().get(country, []) as Array).duplicate()


static func country_of(competition_id: String) -> String:
	var cell: Variant = LeaguePyramidLinks.index().get(competition_id, null)
	return str((cell as Dictionary)["chain"]) if cell is Dictionary else ""


static func tier_of(competition_id: String) -> int:
	var cell: Variant = LeaguePyramidLinks.index().get(competition_id, null)
	return int((cell as Dictionary)["tier"]) if cell is Dictionary else -1


static func above(competition_id: String) -> String:
	var tier := tier_of(competition_id)
	if tier <= 0:
		return ""
	return str(chain(country_of(competition_id))[tier - 1])


static func below(competition_id: String) -> String:
	var tier := tier_of(competition_id)
	var ids := chain(country_of(competition_id))
	if tier < 0 or tier + 1 >= ids.size():
		return ""
	return str(ids[tier + 1])


static func close_up(wanted: Array) -> Array:
	var keep := {}
	for entry in wanted:
		var cid := str(entry)
		if country_of(cid) == "":
			keep[cid] = true
			continue
		var chain_ids := chain(country_of(cid))
		for i in range(tier_of(cid) + 1):
			keep[str(chain_ids[i])] = true
	var out: Array = []
	for cid in order():
		if keep.has(cid):
			out.append(cid)
	return out


static func pairs(actives: Array) -> Array:
	var out: Array = []
	var open := actives.filter(func(cid): return not closed(str(cid)))
	var all := LeaguePyramidLinks.chains()
	for country in all.keys():
		var chain_ids: Array = all[country]
		for i in range(chain_ids.size() - 1):
			var top := str(chain_ids[i])
			var bottom := str(chain_ids[i + 1])
			if open.has(top) and open.has(bottom):
				out.append([top, bottom])
	return out


static func closed(competition_id: String) -> bool:
	return bool(LeagueRulesStore.declared(competition_id).get("closed", false))


static func cascading_on(chosen: Array, competition_id: String) -> Array:
	var wanted: Array = chosen.duplicate()
	var country := country_of(competition_id)
	if country == "":
		if not wanted.has(competition_id):
			wanted.append(competition_id)
		return wanted
	var chain_ids := chain(country)
	for i in range(tier_of(competition_id) + 1):
		var cid := str(chain_ids[i])
		if not wanted.has(cid):
			wanted.append(cid)
	return wanted


static func cascading_off(chosen: Array, competition_id: String) -> Array:
	var country := country_of(competition_id)
	var doomed := {competition_id: true}
	if country != "":
		var chain_ids := chain(country)
		for i in range(tier_of(competition_id), chain_ids.size()):
			doomed[str(chain_ids[i])] = true
	var out: Array = []
	for entry in chosen:
		if not doomed.has(str(entry)):
			out.append(str(entry))
	return out
