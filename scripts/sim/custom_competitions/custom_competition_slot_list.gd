class_name CustomCompetitionSlotList
extends RefCounted


static func participant_custom_clubs(refs: Array, lib_in: Dictionary = {}) -> Dictionary:
	var lib := lib_in if not lib_in.is_empty() else CustomCompetitionSetup.library()
	var out := {}
	for ref in CustomCompetitionSetup.refs(refs):
		for dep in CustomCompetitionSetup.closure([ref], lib):
			var doc: Variant = lib.get(CustomCompetitionSetup.raw_id(dep), null)
			if not doc is Dictionary:
				continue
			for raw in ((doc as Dictionary).get("participants", []) as Array):
				if raw is Dictionary and str((raw as Dictionary).get("kind", "")) == "custom_club":
					var cid := str((raw as Dictionary).get("custom_club_id", ""))
					if cid != "":
						out[cid] = true
	return out


static func _existing_rows(refs: Array, lib: Dictionary) -> Dictionary:
	var ids: Array = []
	for ref in CustomCompetitionSetup.refs(refs):
		var doc: Variant = lib.get(CustomCompetitionSetup.raw_id(ref), null)
		if not doc is Dictionary or str((doc as Dictionary).get("kind", "")) != "league":
			continue
		for raw in ((doc as Dictionary).get("participants", []) as Array):
			if raw is Dictionary and str((raw as Dictionary).get("kind", "")) == "existing_club":
				var id := str((raw as Dictionary).get("club_id", ""))
				if id != "" and not ids.has(id):
					ids.append(id)
	var out := {}
	for row in PLDatabase.select_in(
			"SELECT id, name, short, abbr, competition_id, country, stub FROM club WHERE",
			"id", ids):
		out[str(row["id"])] = row
	return out


static func placement_slots(refs: Array, builtins: Array, lib_in: Dictionary = {}) -> Array:
	var lib := lib_in if not lib_in.is_empty() else CustomCompetitionSetup.library()
	var existing := _existing_rows(refs, lib)
	var out: Array = []
	var seen := {}
	var by_id := {}
	var wanted := {}
	for cid in builtins:
		if CustomCompetitionSchema.custom_id(str(cid)) == "":
			wanted[str(cid)] = true
	for raw in PLDatabase.rows(
			"SELECT id, name, short, abbr, competition_id, country, stub FROM club "
			+ "WHERE stub = 0 ORDER BY competition_id, name;"):
		var row: Dictionary = raw
		if not wanted.has(str(row.get("competition_id", ""))):
			continue
		var id := str(row.get("id", ""))
		if not seen.has(id):
			seen[id] = true
			by_id[id] = out.size()
			out.append(row)
	for ref in CustomCompetitionSetup.refs(refs):
		var doc: Variant = lib.get(CustomCompetitionSetup.raw_id(ref), null)
		if not doc is Dictionary or str((doc as Dictionary).get("kind", "")) != "league":
			continue
		var held: Dictionary = doc
		var link: Dictionary = held.get("link", {}) if held.get("link") is Dictionary else {}
		for raw2 in (held.get("participants", []) as Array):
			if not raw2 is Dictionary:
				continue
			var slot: Dictionary = raw2
			var kind := str(slot.get("kind", ""))
			if kind == "inline_club":
				var club: Variant = slot.get("club")
				if not club is Dictionary:
					continue
				var cid2 := str((club as Dictionary).get("id", ""))
				if cid2 == "" or seen.has(cid2):
					continue
				var identity: Dictionary = (club as Dictionary).get("identity", {}) \
					if (club as Dictionary).get("identity") is Dictionary else {}
				seen[cid2] = true
				by_id[cid2] = out.size()
				out.append({"id": cid2, "name": str(identity.get("name", "")),
					"short": str(identity.get("short", "")),
					"abbr": str(identity.get("abbr", "")),
					"competition_id": ref,
					"competition_name": str(identity.get("code", "")),
					"country": str(identity.get("nation", "")), "stub": 0})
			elif kind == "existing_club":
				var club_id := str(slot.get("club_id", ""))
				var found: Variant = existing.get(club_id, null)
				if not found is Dictionary or seen.has(club_id):
					continue
				var home := str((found as Dictionary).get("competition_id", ""))
				var mode := str(link.get("mode", ""))
				var replaces := str(link.get("replaces", ""))
				var bind := bool(slot.get("claim", false)) \
					or (mode == "replace_tier" and home == replaces)
				if not bind:
					continue
				var row2: Dictionary = (found as Dictionary).duplicate()
				var identity: Dictionary = held.get("identity", {}) \
					if held.get("identity") is Dictionary else {}
				var label := str(identity.get("code", ""))
				if label == "":
					label = str(identity.get("short", identity.get("name", "")))
				row2["competition_id"] = ref
				row2["competition_name"] = label
				seen[club_id] = true
				by_id[club_id] = out.size()
				out.append(row2)
	out.sort_custom(func(a, b):
		var ka := str((a as Dictionary).get("competition_id", ""))
		var kb := str((b as Dictionary).get("competition_id", ""))
		if ka != kb:
			return ka < kb
		return str((a as Dictionary).get("name", "")).naturalnocasecmp_to(str((b as Dictionary).get("name", ""))) < 0)
	return out
