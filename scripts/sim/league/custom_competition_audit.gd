class_name CustomCompetitionAudit
extends RefCounted


static func dynamic_problems(case: Dictionary) -> Array:
	var problems: Array = []
	problems.append_array(_link_problems(case))
	problems.append_array(_balance_problems(case))
	problems.append_array(_club_problems(case))
	problems.append_array(_rollover_problems(case))
	return problems


static func _link_problems(case: Dictionary) -> Array:
	var problems: Array = []
	var links: Array = case.get("links", []) if case.get("links") is Array else []
	var attach := {}
	var replace := {}
	var parent_of := {}
	for raw in links:
		if not raw is Dictionary:
			continue
		var link: Dictionary = raw
		var cid := str(link.get("competition_id", ""))
		var mode := str(link.get("mode", ""))
		var parent := str(link.get("parent", ""))
		var replaces := str(link.get("replaces", ""))
		if mode == "replace_tier":
			if replace.has(replaces) and str(replace[replaces]) != cid:
				problems.append("%s and %s both replace %s" % [str(replace[replaces]), cid, replaces])
			replace[replaces] = cid
		elif mode == "attach_below":
			if attach.has(parent) and str(attach[parent]) != cid:
				problems.append("%s and %s both attach below %s" % [str(attach[parent]), cid,
					parent])
			attach[parent] = cid
			parent_of[cid] = parent
		elif mode == "standalone":
			parent_of[cid] = ""
		else:
			problems.append("%s has an unknown link mode %s" % [cid, mode])
	for cid in parent_of:
		var seen := {str(cid): true}
		var cursor := str(parent_of[cid])
		var steps := 0
		while cursor != "" and parent_of.has(cursor) and steps <= parent_of.size():
			if seen.has(cursor):
				problems.append("the custom pyramid loops through %s" % cursor)
				break
			seen[cursor] = true
			cursor = str(parent_of[cursor])
			steps += 1
	for parent in attach:
		if replace.has(parent):
			problems.append("%s attaches below %s but %s replaces it" % [str(attach[parent]),
				str(parent), str(replace[parent])])
	return problems


static func _balance_problems(case: Dictionary) -> Array:
	var problems: Array = []
	var rules: Dictionary = case.get("rules", {}) if case.get("rules") is Dictionary else {}
	var links: Array = case.get("links", []) if case.get("links") is Array else []
	var shipped: Array = case.get("shipped", []) if case.get("shipped") is Array else []
	var active := {}
	for id in shipped:
		active[str(id)] = true
	for raw in links:
		if raw is Dictionary:
			active[str((raw as Dictionary).get("competition_id", ""))] = true
	var state := LeaguePyramidLinks.resolve(LeaguePyramidLinks.BUILT_IN, links)
	var chains: Dictionary = state["chains"]
	for key in chains:
		var chain: Array = chains[key]
		for i in range(chain.size() - 1):
			var top := str(chain[i])
			var bottom := str(chain[i + 1])
			if not active.has(top) or not active.has(bottom):
				continue
			if CustomCompetitionSchema.custom_id(top) == "" \
					and CustomCompetitionSchema.custom_id(bottom) == "":
				continue
			var up := int((rules.get(bottom, {}) as Dictionary).get("promotion_places", 0))
			var down := int((rules.get(top, {}) as Dictionary).get("relegation_places", 0))
			if up != down:
				problems.append("%s promotes %d but %s relegates %d" % [bottom, up, top, down])
	return problems


static func _club_problems(case: Dictionary) -> Array:
	var problems: Array = []
	var claims := {}
	var clubs: Array = case.get("clubs", []) if case.get("clubs") is Array else []
	for raw in clubs:
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		if str(row.get("mode", "claim")) != "claim":
			continue
		var club_id := str(row.get("club_id", ""))
		var cid := str(row.get("competition_id", ""))
		if claims.has(club_id):
			problems.append("%s is claimed by %s and %s" % [club_id, str(claims[club_id]), cid])
		claims[club_id] = cid
	var used := {}
	for raw in _uses(case, "custom_clubs"):
		var row: Dictionary = raw
		if str(row.get("mode", "claim")) == "dual" and str(row.get("place", "")) == "remain":
			continue
		var id := str(row.get("custom_club_id", ""))
		if id == "":
			continue
		if used.has(id):
			problems.append("custom club %s is used by %s and %s" % [id, str(used[id]),
				str(row.get("competition_id", row.get("slot_id", "")))])
		used[id] = str(row.get("competition_id", row.get("slot_id", "")))
	for raw in case.get("placements", []):
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		var id := str(row.get("custom_club_id", ""))
		if id == "":
			continue
		if used.has(id):
			problems.append("custom club %s is used by %s and a placement" % [id,
				str(used[id])])
		used[id] = "a placement"
	return problems


static func _uses(case: Dictionary, key: String) -> Array:
	return case.get(key, []) if case.get(key) is Array else []


static func _rollover_problems(case: Dictionary) -> Array:
	var problems: Array = []
	var rollover: Dictionary = case.get("rollover", {}) if case.get("rollover") is Dictionary \
		else {}
	var before: Dictionary = rollover.get("before", {}) if rollover.get("before") is Dictionary \
		else {}
	var after: Dictionary = rollover.get("after", {}) if rollover.get("after") is Dictionary \
		else {}
	for cid in before:
		if not after.has(cid):
			problems.append("%s left the active world at rollover" % str(cid))
		elif int(after[cid]) != int(before[cid]):
			problems.append("%s changed from %d to %d clubs at rollover" % [str(cid),
				int(before[cid]), int(after[cid])])
	for cid in after:
		if not before.has(cid):
			problems.append("%s entered the active world at rollover" % str(cid))
	return problems


static func state_case(save: LeagueSave) -> Dictionary:
	var links: Array = LeaguePyramidLinks.links()
	var shipped: Array = []
	var rules := {}
	var clubs: Array = []
	if save != null:
		for cid in save.actives:
			var id := str(cid)
			var held := save.rules_for(id)
			rules[id] = {"promotion_places": int(held.get("promotion_places", 0)),
				"relegation_places": int(held.get("relegation_places", 0))}
			if CustomCompetitionSchema.custom_id(id) == "":
				shipped.append(id)
			for club_id in LeagueMembership.members(id, "member"):
				var home := PLRepository.competition_of(str(club_id))
				clubs.append({"club_id": str(club_id), "competition_id": id,
					"mode": "claim" if home == id else "dual"})
	var custom_clubs: Array = []
	var parsed: Variant = JSON.parse_string(str(save.meta.get(
		CustomCompetitionInstall.CLUBS_KEY, "[]"))) if save != null else []
	for raw in (parsed as Array) if parsed is Array else []:
		var id := str(raw)
		if id != "":
			custom_clubs.append({"custom_club_id": id, "competition_id": "meta"})
	return {"links": links, "shipped": shipped, "rules": rules, "clubs": clubs,
		"custom_clubs": custom_clubs, "rollover": {}}
