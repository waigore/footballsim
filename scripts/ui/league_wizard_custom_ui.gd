class_name LeagueWizardCustomUi
extends RefCounted


const SECTION := "CUSTOM COMPETITIONS"


static func place_slots(docs_map: Dictionary, selected: Array) -> Array:
	var out: Array = []
	var seen := {}
	for own in selected:
		var doc: Dictionary = docs_map.get(str(own), {})
		if str(doc.get("kind", "")) != "league":
			continue
		var ref := CustomCompetitionSchema.ref_for(str(own))
		for raw in doc.get("participants", []):
			if not raw is Dictionary:
				continue
			var slot: Dictionary = raw
			var kind := str(slot.get("kind", ""))
			if kind == "existing_club":
				var club_id := str(slot.get("club_id", ""))
				if seen.has(club_id):
					continue
				var row := CustomClubPlacement.club_slot(club_id)
				if row.is_empty() or int(row.get("stub", 0)) != 0:
					continue
				row["competition_id"] = ref
				row["custom_competition"] = ref
				seen[club_id] = true
				out.append(row)
			elif kind == "inline_club":
				var club: Dictionary = slot.get("club", {}) if slot.get("club") is Dictionary \
					else {}
				var club_id := str(club.get("id", ""))
				if club_id == "" or seen.has(club_id):
					continue
				var identity: Dictionary = club.get("identity", {}) \
					if club.get("identity") is Dictionary else {}
				seen[club_id] = true
				out.append({"id": club_id, "name": str(identity.get("name", club_id)),
					"short": str(identity.get("short", "")),
					"abbr": str(identity.get("abbr", "")), "competition_id": ref,
					"country": str(identity.get("country", "")), "stub": 0,
					"custom_competition": ref})
	return out


static func hidden_note(count: int) -> String:
	if count <= 0:
		return ""
	return "%d CLUB%s HIDDEN — ALREADY IN A CUSTOM COMPETITION" % [count,
		"" if count == 1 else "S"]


static func layout(view: Dictionary, x: float, y: float, room: float, _touch: bool,
		head_h: float, row_h: float) -> Dictionary:
	var rows_in: Array = view.get("custom_rows", [])
	var row_ids := {}
	for raw in rows_in:
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		var rid := str(row.get("id", ""))
		var own := str(row.get("uuid", ""))
		if own == "":
			own = rid.trim_prefix("wcustom_replace:").trim_prefix("wcustom:")
		row_ids[rid] = true
		row_ids[own] = true
	var extra: Array = []
	for raw2 in (view.get("custom_warnings", []) as Array):
		if not raw2 is Dictionary:
			continue
		var warning: Dictionary = raw2
		var wid := str(warning.get("id", ""))
		var text := str(warning.get("text", ""))
		if text != "" and not row_ids.has(wid):
			extra.append(text)
	var notice := str(view.get("custom_notice", ""))
	if rows_in.is_empty() and extra.is_empty() and notice == "":
		return {"items": [], "y": y}
	var items: Array = [{"id": "", "kind": "country", "label": SECTION,
		"rect": Rect2(x, y, room, head_h)}]
	y += head_h + 6.0
	for raw3 in rows_in:
		var row3: Dictionary = raw3
		items.append({"id": str(row3["id"]), "kind": "tick", "label": str(row3["label"]),
			"selected": bool(row3.get("selected", false)),
			"disabled": bool(row3.get("disabled", false)),
			"reason": str(row3.get("reason", "")),
			"rect": Rect2(x, y, room, row_h)})
		y += row_h + 4.0
		var row_warning := str(row3.get("warning", ""))
		if row_warning != "":
			items.append({"id": "", "kind": "caption", "label": "! " + row_warning,
				"rect": Rect2(x, y, room, 16.0)})
			y += 18.0
	for text2 in extra:
		items.append({"id": "", "kind": "caption", "label": "! " + str(text2),
			"rect": Rect2(x, y, room, 16.0)})
		y += 18.0
	if notice != "":
		items.append({"id": "", "kind": "caption", "label": notice,
			"rect": Rect2(x, y, room, 16.0)})
		y += 18.0
	return {"items": items, "y": y + 4.0}


static func floor_label_for(doc: Dictionary, country: String, docs_map: Dictionary) -> String:
	var identity: Dictionary = doc.get("identity", {}) if doc.get("identity") is Dictionary \
		else {}
	var name := str(identity.get("short", identity.get("name", identity.get("code", ""))))
	if name == "":
		name = str(doc.get("id", "")).to_upper()
	var depth := 0
	var cursor := str(doc.get("id", ""))
	var seen := {}
	while cursor != "" and docs_map.has(cursor) and not seen.has(cursor):
		seen[cursor] = true
		depth += 1
		var held: Dictionary = docs_map[cursor]
		var link: Dictionary = held.get("link", {}) if held.get("link") is Dictionary else {}
		cursor = CustomCompetitionSchema.custom_id(str(link.get("parent", "")))
	var tiers := LeagueTiers.chain(country).size() + depth
	var noun := "LEAGUE" if tiers == 1 else "LEAGUES"
	return "%s%s%d %s" % [name.to_upper(), LeagueFloors.SEP, tiers, noun]


static func required_refs(doc: Dictionary) -> Array:
	var out: Array = []
	for raw in doc.get("entrant_sources", []):
		if not raw is Dictionary:
			continue
		var source: Dictionary = raw
		match str(source.get("kind", "")):
			"all_of_league":
				for ref in source.get("competitions", []):
					if not out.has(str(ref)):
						out.append(str(ref))
			"top_n_of_league":
				var ref := str(source.get("competition", ""))
				if ref != "" and not out.has(ref):
					out.append(ref)
			"tier_range":
				var chain: Array = LeagueTiers.chain(str(source.get("country", "")))
				for ref in chain.slice(int(source.get("from", 1)) - 1,
						int(source.get("to", 0))):
					if not out.has(str(ref)):
						out.append(str(ref))
			"cup_winner":
				var ref := str(source.get("competition", ""))
				if ref != "" and not out.has(ref):
					out.append(ref)
				var fallback: Variant = source.get("fallback", {})
				if fallback is Dictionary:
					var fb := str((fallback as Dictionary).get("competition", ""))
					if fb != "" and not out.has(fb):
						out.append(fb)
	return out
