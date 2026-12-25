class_name CustomCompetitionSelection
extends RefCounted


const PREFIX := "custom:"


static func prepare(selections: Array, shipped: Array = []) -> Dictionary:
	var out := {"ok": false, "error": "", "errors": [], "warnings": [], "docs": [],
		"leagues": [], "cups": [], "shipped": []}
	var raw_ids: Array = []
	var provided := {}
	for raw in selections:
		var one := _entry_of(raw)
		if one.has("error"):
			out["error"] = str(one["error"])
			out["errors"].append(out["error"])
			return out
		var id := str(one["id"])
		if not raw_ids.has(id):
			raw_ids.append(id)
		if one.get("doc") is Dictionary:
			provided[id] = one["doc"]
	var entries := {}
	for id in raw_ids:
		var loaded := _load_one(str(id), provided)
		if loaded.has("error"):
			out["error"] = str(loaded["error"])
			out["errors"].append(out["error"])
			return out
		entries[str(id)] = loaded
	var cascaded := _cascade(entries, provided)
	if cascaded.has("error"):
		out["error"] = str(cascaded["error"])
		out["errors"].append(out["error"])
		return out
	var errors := _validated(entries, provided)
	if not errors.is_empty():
		out["error"] = str(errors[0])
		out["errors"] = errors
		return out
	var links := _link_conflicts(entries, _shipped_shipped(shipped))
	errors.append_array(links["errors"])
	errors.append_array(_claims(entries, links["shipped"], out["warnings"]))
	if not errors.is_empty():
		out["error"] = str(errors[0])
		out["errors"] = errors
		return out
	var shipped_out: Array = links["shipped"]
	var ordered := _ordered(entries)
	for held in ordered:
		if str((held as Dictionary)["doc"].get("kind", "")) == "league":
			out["leagues"].append(str((held as Dictionary)["id"]))
		else:
			out["cups"].append(str((held as Dictionary)["id"]))
	out["docs"] = ordered
	out["shipped"] = shipped_out
	out["ok"] = true
	return out


static func _validated(entries: Dictionary, provided: Dictionary) -> Array:
	var library := CustomCompetitionStore.library_of(CustomCompetitionStore._parsed())
	for id in entries:
		library[str(id)] = (entries[id] as Dictionary)["doc"]
	for id in provided:
		library[str(id)] = provided[id]
	var ctx := CustomCompetitionSchema.context({"library": library})
	var errors: Array = []
	for id in entries:
		var held: Dictionary = entries[id]
		var doc: Dictionary = held["doc"]
		var checked := CustomCompetitionSchema.validate(doc, str(id), ctx)
		if not bool(checked["ok"]):
			for message in checked["errors"]:
				errors.append("%s: %s" % [str(id), str(message)])
			continue
		held["doc"] = checked["competition"]
		if not held.has("fingerprint") or str(held.get("fingerprint", "")) == "":
			held["fingerprint"] = CustomCompetitionSchema.fingerprint(doc)
	return errors


static func _link_conflicts(entries: Dictionary, shipped: Array) -> Dictionary:
	var errors: Array = []
	var replaced := {}
	for id in entries:
		var doc: Dictionary = (entries[id] as Dictionary)["doc"]
		var link: Dictionary = doc.get("link", {}) if doc.get("link") is Dictionary else {}
		if str(link.get("mode", "")) != "replace_tier":
			continue
		var target := str(link.get("replaces", ""))
		if replaced.has(target):
			errors.append("link.replaces: %s and %s both replace %s" % [str(replaced[target]),
				str(id), target])
		else:
			replaced[target] = str(id)
	var attached := {}
	for id in entries:
		var doc: Dictionary = (entries[id] as Dictionary)["doc"]
		var link: Dictionary = doc.get("link", {}) if doc.get("link") is Dictionary else {}
		if str(link.get("mode", "")) != "attach_below":
			continue
		var parent := str(link.get("parent", ""))
		if attached.has(parent):
			errors.append("link.parent: %s and %s both attach below %s" % [str(attached[parent]),
				str(id), parent])
		else:
			attached[parent] = str(id)
		if replaced.has(parent):
			errors.append("link.parent: %s attaches below %s but %s replaces it" % [str(id),
				parent, str(replaced[parent])])
	var shipped_left: Array = []
	for cid in shipped:
		if not replaced.has(str(cid)):
			shipped_left.append(str(cid))
	return {"errors": errors, "shipped": shipped_left}


static func _entry_of(raw: Variant) -> Dictionary:
	if raw is String:
		var own := CustomCompetitionSchema.custom_id(str(raw))
		return {"id": own if own != "" else str(raw), "doc": null}
	if not raw is Dictionary:
		return {"error": "a custom competition selection must be an id or a document"}
	var row: Dictionary = raw
	if row.has("format") and row.has("id"):
		return {"id": str(row.get("id", "")), "doc": row}
	var held: Variant = row.get("doc", null)
	if held == null:
		held = row.get("competition", null)
	var id := str(row.get("id", ""))
	if id == "" and held is Dictionary:
		id = str((held as Dictionary).get("id", ""))
	var own := CustomCompetitionSchema.custom_id(id)
	return {"id": own if own != "" else id, "doc": held}


static func _load_one(id: String, provided: Dictionary) -> Dictionary:
	var own := CustomCompetitionSchema.custom_id(id)
	if own == "":
		own = id
	if provided.has(own):
		return {"id": own, "doc": (provided[own] as Dictionary).duplicate(true), "fingerprint": ""}
	var read := CustomCompetitionStore.read(own)
	if not bool(read.get("ok", false)):
		return {"error": "custom competition %s: %s" % [own,
			"; ".join(PackedStringArray(read.get("errors", [])))]}
	return {"id": own, "doc": (read["competition"] as Dictionary).duplicate(true),
		"fingerprint": str(read.get("fingerprint", ""))}


static func _dependencies(doc: Dictionary) -> Array:
	var out: Array = []
	var link: Variant = doc.get("link", {})
	if link is Dictionary:
		var parent := str((link as Dictionary).get("parent", ""))
		if CustomCompetitionSchema.custom_id(parent) != "":
			out.append(parent)
	for raw in doc.get("entrant_sources", []):
		if not raw is Dictionary:
			continue
		var source: Dictionary = raw
		var refs: Array = []
		var kind := str(source.get("kind", ""))
		if kind == "all_of_league":
			for ref in source.get("competitions", []):
				refs.append(str(ref))
		elif kind == "top_n_of_league":
			refs.append(str(source.get("competition", "")))
		elif kind == "cup_winner":
			refs.append(str(source.get("competition", "")))
			var fb: Variant = source.get("fallback", {})
			if fb is Dictionary:
				refs.append(str((fb as Dictionary).get("competition", "")))
		for ref in refs:
			var own := CustomCompetitionSchema.custom_id(str(ref))
			if own != "" and not out.has(ref):
				out.append(ref)
	return out


static func _cascade(entries: Dictionary, provided: Dictionary) -> Dictionary:
	var cursor := 0
	var ids: Array = entries.keys()
	while cursor < ids.size():
		var held: Dictionary = entries[str(ids[cursor])]
		var deps := _dependencies(held["doc"])
		for ref in deps:
			var own := CustomCompetitionSchema.custom_id(str(ref))
			if entries.has(own):
				continue
			var loaded := _load_one(own, provided)
			if loaded.has("error"):
				return {"error": "a selected competition needs %s: %s" % [str(ref),
					str(loaded["error"])]}
			entries[own] = loaded
			ids.append(own)
		cursor += 1
	return {"ok": true}


static func _shipped_shipped(shipped: Array) -> Array:
	var out: Array = []
	for raw in shipped:
		var id := str(raw)
		if CustomCompetitionSchema.custom_id(id) != "" or out.has(id):
			continue
		out.append(id)
	return out


static func _claims(entries: Dictionary, shipped: Array, warnings: Array) -> Array:
	var errors: Array = []
	var claimed := {}
	var league_clubs := {}
	var saved_clubs := {}
	var inline_ids := {}
	for id in entries:
		var doc: Dictionary = (entries[id] as Dictionary)["doc"]
		var kind := str(doc.get("kind", ""))
		var link: Dictionary = doc.get("link", {}) if doc.get("link") is Dictionary else {}
		var mode := str(link.get("mode", ""))
		var replaces := str(link.get("replaces", ""))
		for raw in doc.get("participants", []):
			if not raw is Dictionary:
				continue
			var slot: Dictionary = raw
			var slot_kind := str(slot.get("kind", ""))
			if slot_kind == "custom_club":
				var club_id := str(slot.get("custom_club_id", ""))
				if saved_clubs.has(club_id):
					errors.append("%s: custom club %s is already used by %s" % [str(id),
						club_id, str(saved_clubs[club_id])])
				else:
					saved_clubs[club_id] = str(id)
			elif slot_kind == "inline_club":
				var club: Dictionary = slot.get("club", {}) if slot.get("club") is Dictionary \
					else {}
				var club_id := str(club.get("id", ""))
				if inline_ids.has(club_id):
					errors.append("%s: inline club %s is also used by %s" % [str(id), club_id,
						str(inline_ids[club_id])])
				else:
					inline_ids[club_id] = str(id)
			elif slot_kind == "existing_club":
				errors.append_array(_existing_claim(str(id), kind, mode, replaces, slot,
					shipped, claimed, league_clubs, warnings))
	return errors


static func _existing_claim(id: String, kind: String, mode: String, replaces: String,
		slot: Dictionary, shipped: Array, claimed: Dictionary,
		league_clubs: Dictionary, warnings: Array) -> Array:
	var errors: Array = []
	var club_id := str(slot.get("club_id", ""))
	var home := _home_of(club_id)
	var claim := bool(slot.get("claim", false))
	if claim:
		if shipped.has(home):
			errors.append("participants.claim: %s claims %s, but %s is still active in this save"
				% [id, club_id, home])
		if claimed.has(club_id):
			errors.append("participants.claim: %s and %s both claim %s" % [str(claimed[club_id]),
				id, club_id])
		else:
			claimed[club_id] = id
	if kind == "league":
		if league_clubs.has(club_id):
			errors.append("participants: %s is listed by %s and %s" % [club_id,
				str(league_clubs[club_id]), id])
		else:
			league_clubs[club_id] = id
		if not claim and home != "" and shipped.has(home) and not (mode == "replace_tier"
				and home == replaces):
			warnings.append("%s also keeps its place in %s, so its fixtures may pile up"
				% [club_id, home])
	return errors


static func _home_of(club_id: String) -> String:
	return PLRepository.competition_of(club_id)


static func _ordered(entries: Dictionary) -> Array:
	var out: Array = []
	var placed := {}
	var leagues: Array = []
	var cups: Array = []
	for id in entries:
		var kind := str((entries[id] as Dictionary)["doc"].get("kind", ""))
		if kind == "league":
			leagues.append(str(id))
		else:
			cups.append(str(id))
	while leagues.size() > 0:
		var progressed := false
		for id in leagues.duplicate():
			var doc: Dictionary = (entries[id] as Dictionary)["doc"]
			var link: Dictionary = doc.get("link", {}) if doc.get("link") is Dictionary else {}
			var parent := str(link.get("parent", ""))
			var own := CustomCompetitionSchema.custom_id(parent)
			if own != "" and entries.has(own) and not placed.has(own):
				continue
			placed[id] = true
			out.append(entries[id])
			leagues.erase(id)
			progressed = true
		if not progressed:
			for id in leagues:
				placed[str(id)] = true
				out.append(entries[str(id)])
			break
	for id in cups:
		out.append(entries[id])
	return out
