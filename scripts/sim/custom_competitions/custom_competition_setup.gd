class_name CustomCompetitionSetup
extends RefCounted


static func ref_for(id: String) -> String:
	var own := CustomCompetitionSchema.custom_id(id)
	if own == "":
		own = id
	return CustomCompetitionSchema.ref_for(own)


static func raw_id(ref: String) -> String:
	var own := CustomCompetitionSchema.custom_id(ref)
	return own if own != "" else ref


static func library() -> Dictionary:
	var out := {}
	for raw in CustomCompetitionStore.list().get("competitions", []):
		var comp: Dictionary = (raw as Dictionary).get("competition", {})
		var id := str(comp.get("id", ""))
		if id != "":
			out[id] = comp
	return out


static func refs(raw: Variant) -> Array:
	var out: Array = []
	if raw is Array:
		for entry in raw:
			var ref := ref_for(str(entry))
			if not out.has(ref):
				out.append(ref)
	return out


static func title(doc: Dictionary) -> String:
	var identity: Dictionary = doc.get("identity", {}) if doc.get("identity") is Dictionary \
		else {}
	var short := str(identity.get("short", "")).strip_edges()
	if short == "":
		short = str(identity.get("name", ""))
	return short


static func _country_of_tier(tier: String) -> String:
	for country in LeaguePyramidLinks.BUILT_IN:
		if (LeaguePyramidLinks.BUILT_IN[country] as Array).has(tier):
			return str(country)
	return ""


static func _origin(id: String, docs: Dictionary, seen: Dictionary = {}) -> Dictionary:
	if id == "" or seen.has(id):
		return {}
	var doc: Variant = docs.get(id, null)
	if not doc is Dictionary:
		return {}
	var held: Dictionary = doc
	var seen_next := seen.duplicate()
	seen_next[id] = true
	var kind := str(held.get("kind", ""))
	var link: Dictionary = held.get("link", {}) if held.get("link") is Dictionary else {}
	var mode := str(link.get("mode", ""))
	if kind != "league" or mode == "standalone":
		return {"mode": mode, "root": "standalone", "country": "", "anchor": -1, "target": "",
			"chain": [id]}
	if mode == "replace_tier":
		var target := str(link.get("replaces", ""))
		var country := _country_of_tier(target)
		if country == "":
			return {}
		var anchor := (LeaguePyramidLinks.BUILT_IN[country] as Array).find(target)
		if anchor < 0:
			return {}
		return {"mode": mode, "root": "replace", "country": country, "anchor": anchor,
			"target": target, "chain": [id]}
	if mode != "attach_below":
		return {}
	var parent := str(link.get("parent", ""))
	var own := CustomCompetitionSchema.custom_id(parent)
	if own != "":
		var base := _origin(own, docs, seen_next)
		if base.is_empty():
			return {}
		var chain: Array = (base.get("chain", []) as Array).duplicate()
		chain.append(id)
		if str(base.get("root", "")) == "standalone":
			return {"mode": mode, "root": "standalone", "country": "", "anchor": -1,
				"target": "", "chain": chain}
		var out := base.duplicate()
		out["mode"] = mode
		out["chain"] = chain
		return out
	var country := _country_of_tier(parent)
	if country == "":
		return {}
	var shipped: Array = LeaguePyramidLinks.BUILT_IN[country]
	if shipped.back() != parent:
		return {}
	return {"mode": mode, "root": "shipped", "country": country,
		"anchor": shipped.size() - 1, "target": "", "chain": [id]}


static func offers(lib: Dictionary = {}) -> Dictionary:
	var docs := lib if not lib.is_empty() else library()
	var out := {"attached": {}, "replacements": {}, "custom": [], "info": {}}
	for id in docs:
		var doc: Dictionary = docs[id]
		var info := _origin(str(id), docs)
		if info.is_empty():
			continue
		info["title"] = title(doc)
		info["kind"] = str(doc.get("kind", ""))
		out["info"][str(id)] = info
		var bucket := str(info.get("root", ""))
		if bucket == "standalone":
			out["custom"].append(str(id))
		elif str(info.get("mode", "")) == "replace_tier":
			var country := str(info["country"])
			if not out["replacements"].has(country):
				out["replacements"][country] = []
			(out["replacements"][country] as Array).append(str(id))
		elif bucket == "replace" or bucket == "shipped":
			var country2 := str(info["country"])
			if not out["attached"].has(country2):
				out["attached"][country2] = []
			(out["attached"][country2] as Array).append(str(id))
	_sort_offers(out)
	return out


static func _sort_offers(data: Dictionary) -> void:
	for country in data["attached"]:
		(data["attached"][country] as Array).sort_custom(func(a, b):
			var ia: Dictionary = data["info"][str(a)]
			var ib: Dictionary = data["info"][str(b)]
			var ca := _count(ia)
			var cb := _count(ib)
			if ca != cb:
				return ca < cb
			return str(ia["title"]).naturalnocasecmp_to(str(ib["title"])) < 0)
	for country in data["replacements"]:
		(data["replacements"][country] as Array).sort_custom(func(a, b):
			var ia: Dictionary = data["info"][str(a)]
			var ib: Dictionary = data["info"][str(b)]
			if int(ia["anchor"]) != int(ib["anchor"]):
				return int(ia["anchor"]) < int(ib["anchor"])
			return str(ia["title"]).naturalnocasecmp_to(str(ib["title"])) < 0)
	var kinds := ["league", "cup", "supercup"]
	(data["custom"] as Array).sort_custom(func(a, b):
		var ia: Dictionary = data["info"][str(a)]
		var ib: Dictionary = data["info"][str(b)]
		var ka := kinds.find(str(ia["kind"]))
		var kb := kinds.find(str(ib["kind"]))
		if ka != kb:
			return ka < kb
		return str(ia["title"]).naturalnocasecmp_to(str(ib["title"])) < 0)


static func _count(info: Dictionary) -> int:
	var root := str(info.get("root", ""))
	var anchor := int(info.get("anchor", -1))
	var chain: Array = info.get("chain", []) if info.get("chain") is Array else []
	if root == "shipped":
		return anchor + 1 + chain.size()
	if root == "replace":
		return anchor + 1 + maxi(chain.size() - 1, 0)
	return chain.size()


static func floor_options(country: String, lib: Dictionary = {},
		offers_in: Dictionary = {}) -> Array:
	var docs := lib if not lib.is_empty() else library()
	var data := offers_in if not offers_in.is_empty() else offers(docs)
	var out := LeagueFloors.floor_choices(country).duplicate(true)
	for raw in (data["attached"].get(country, []) as Array):
		var info: Dictionary = data["info"][str(raw)]
		var count := _count(info)
		var label := "%s · %d %s" % [str(info["title"]).to_upper(), count,
			"LEAGUE" if count == 1 else "LEAGUES"]
		var ref := ref_for(str(raw))
		out.append({"id": ref, "label": label, "competition": ref})
	return out


static func floor_options_map(lib: Dictionary = {}, offers_in: Dictionary = {}) -> Dictionary:
	var docs := lib if not lib.is_empty() else library()
	var data := offers_in if not offers_in.is_empty() else offers(docs)
	var out := {}
	for country in LeagueTiers.countries():
		out[str(country)] = floor_options(str(country), docs, data)
	return out


static func floor_known(country: String, floor_id: String, lib: Dictionary = {},
		offers_in: Dictionary = {}) -> bool:
	if floor_id == "":
		return true
	var docs := lib if not lib.is_empty() else library()
	var data := offers_in if not offers_in.is_empty() else offers(docs)
	if CustomCompetitionSchema.custom_id(floor_id) != "":
		for raw in (data["attached"].get(country, []) as Array):
			if ref_for(str(raw)) == floor_id:
				return true
		return false
	return (LeaguePyramidLinks.BUILT_IN.get(country, []) as Array).has(floor_id)


static func effective_chain(country: String, floor_id: String, replacements: Array,
		offers_in: Dictionary = {}) -> Array:
	var base: Array = LeaguePyramidLinks.BUILT_IN.get(country, [])
	if floor_id == "" or base.is_empty():
		return []
	if CustomCompetitionSchema.custom_id(floor_id) != "":
		var info: Dictionary = offers_in.get("info", {}).get(raw_id(floor_id), {})
		if info.is_empty() or str(info.get("country", "")) != country:
			return []
		var anchor := int(info.get("anchor", -1))
		var chain: Array = info.get("chain", []) as Array
		if anchor < 0 or chain.is_empty():
			return []
		var out := base.slice(0, anchor + 1)
		if str(info.get("root", "")) == "replace":
			out[out.size() - 1] = ref_for(str(chain[0]))
			for i in range(1, chain.size()):
				out.append(ref_for(str(chain[i])))
		else:
			for raw in chain:
				out.append(ref_for(str(raw)))
		return out
	var index := base.find(floor_id)
	if index < 0:
		return []
	var out2 := base.slice(0, index + 1)
	for ref in refs(replacements):
		var info2: Dictionary = offers_in.get("info", {}).get(raw_id(str(ref)), {})
		if str(info2.get("mode", "")) != "replace_tier" \
				or str(info2.get("country", "")) != country:
			continue
		var at := int(info2.get("anchor", -1))
		if at >= 0 and at < out2.size() and str(out2[at]) == str(info2.get("target", "")):
			out2[at] = str(ref)
	return out2


static func dependencies(doc: Dictionary) -> Array:
	var out: Array = []
	var link: Dictionary = doc.get("link", {}) if doc.get("link") is Dictionary else {}
	var parent := CustomCompetitionSchema.custom_id(str(link.get("parent", "")))
	if parent != "":
		out.append(ref_for(parent))
	for raw in doc.get("entrant_sources", []):
		if not raw is Dictionary:
			continue
		var source: Dictionary = raw
		var kind := str(source.get("kind", ""))
		var refs_in: Array = []
		if kind == "all_of_league":
			for ref in source.get("competitions", []):
				refs_in.append(str(ref))
		elif kind == "top_n_of_league":
			refs_in.append(str(source.get("competition", "")))
		elif kind == "cup_winner":
			refs_in.append(str(source.get("competition", "")))
			var fb: Variant = source.get("fallback", {})
			if fb is Dictionary:
				refs_in.append(str((fb as Dictionary).get("competition", "")))
		for ref2 in refs_in:
			if CustomCompetitionSchema.custom_id(str(ref2)) != "":
				var own := ref_for(str(ref2))
				if not out.has(own):
					out.append(own)
	return out


static func closure(start: Array, lib: Dictionary) -> Array:
	var out: Array = []
	var queue: Array = refs(start)
	var seen := {}
	while not queue.is_empty():
		var ref := str(queue.pop_front())
		if seen.has(ref):
			continue
		seen[ref] = true
		out.append(ref)
		var doc: Variant = lib.get(raw_id(ref), null)
		if doc is Dictionary:
			for dep in dependencies(doc):
				if not seen.has(dep):
					queue.append(dep)
	return out


static func selected_refs(floors: Dictionary, replacements: Array, customs: Array,
		lib: Dictionary = {}, offers_in: Dictionary = {}) -> Array:
	var docs := lib if not lib.is_empty() else library()
	var data := offers_in if not offers_in.is_empty() else offers(docs)
	var start: Array = []
	for country in floors:
		for cid in effective_chain(str(country), str(floors[country]), refs(replacements), data):
			if CustomCompetitionSchema.custom_id(str(cid)) != "":
				start.append(str(cid))
	start.append_array(refs(replacements))
	start.append_array(refs(customs))
	return closure(start, docs)


static func build_competitions(floors: Dictionary, replacements: Array, customs: Array,
		lib: Dictionary = {}, offers_in: Dictionary = {}) -> Array:
	var docs := lib if not lib.is_empty() else library()
	var data := offers_in if not offers_in.is_empty() else offers(docs)
	var has_custom := not refs(replacements).is_empty() or not refs(customs).is_empty()
	if not has_custom:
		for country in floors:
			if CustomCompetitionSchema.custom_id(str(floors[country])) != "":
				has_custom = true
				break
	if not has_custom:
		return LeagueFloors.floor_set(floors)
	var active_builtin := {}
	var active_custom := {}
	for country2 in floors:
		for cid in effective_chain(str(country2), str(floors[country2]),
				refs(replacements), data):
			if CustomCompetitionSchema.custom_id(str(cid)) == "":
				active_builtin[str(cid)] = true
			else:
				active_custom[str(cid)] = true
	var out: Array = []
	for country3 in LeaguePyramidLinks.BUILT_IN:
		for cid2 in LeaguePyramidLinks.BUILT_IN[country3]:
			if active_builtin.has(str(cid2)):
				out.append(str(cid2))
	for ref in selected_refs(floors, replacements, customs, docs, data):
		if active_custom.has(ref) or not out.has(ref):
			out.append(ref)
	return out


static func first_cup_date(docs: Array) -> String:
	var first := ""
	for raw in docs:
		var doc: Dictionary = (raw as Dictionary).get("doc", {}) if raw is Dictionary else {}
		if str(doc.get("kind", "")) == "league":
			continue
		var rules: Dictionary = doc.get("rules", {}) if doc.get("rules") is Dictionary else {}
		for row in (rules.get("rounds", []) as Array):
			var day := str((row as Dictionary).get("date", "")) if row is Dictionary else ""
			if day != "" and (first == "" or day < first):
				first = day
	return first


static func review(floors: Dictionary, replacements: Array, customs: Array,
		lib: Dictionary = {}, offers_in: Dictionary = {}) -> Dictionary:
	var docs := lib if not lib.is_empty() else library()
	var data := offers_in if not offers_in.is_empty() else offers(docs)
	var selected := selected_refs(floors, replacements, customs, docs, data)
	if selected.is_empty():
		return {"ok": true, "errors": [], "warnings": [], "docs": [], "leagues": [], "cups": []}
	var built: Array = []
	for cid in build_competitions(floors, replacements, customs, docs, data):
		if CustomCompetitionSchema.custom_id(str(cid)) == "":
			built.append(str(cid))
	return CustomCompetitionSelection.prepare(selected, built)
