class_name LeagueWizardCustomSelection
extends RefCounted


const OFF := ""


static func own_id(raw: String, docs_map: Dictionary) -> String:
	var own := CustomCompetitionSchema.custom_id(raw)
	if own != "" and docs_map.has(own):
		return own
	return raw if docs_map.has(raw) else ""


static func selected_ids(wizard: Dictionary, docs_map: Dictionary) -> Array:
	var out: Array = []
	var floors: Dictionary = wizard.get("floors", {}) if wizard.get("floors") is Dictionary \
		else {}
	for country in floors:
		var own := CustomCompetitionSchema.custom_id(str(floors[country]))
		if own != "":
			for id in custom_chain(own, docs_map):
				if not out.has(id):
					out.append(id)
	for raw in wizard.get("custom_selected", []):
		var own := own_id(str(raw), docs_map)
		if own == "":
			continue
		for id in custom_chain(own, docs_map):
			if not out.has(id):
				out.append(id)
	return out


static func selected_refs(wizard: Dictionary, docs_map: Dictionary) -> Array:
	var out: Array = []
	for id in selected_ids(wizard, docs_map):
		out.append(CustomCompetitionSchema.ref_for(str(id)))
	return out


static func custom_chain(own: String, docs_map: Dictionary) -> Array:
	var chain: Array = []
	var seen := {}
	var cursor := own
	while cursor != "" and docs_map.has(cursor) and not seen.has(cursor):
		seen[cursor] = true
		chain.push_front(cursor)
		var doc: Dictionary = docs_map[cursor]
		var link: Dictionary = doc.get("link", {}) if doc.get("link") is Dictionary else {}
		cursor = CustomCompetitionSchema.custom_id(str(link.get("parent", "")))
	return chain


static func tier_taken(selected: Array, docs_map: Dictionary, target: String) -> bool:
	for other in selected:
		var other_doc: Dictionary = docs_map.get(str(other), {})
		var other_link: Dictionary = other_doc.get("link", {}) \
			if other_doc.get("link") is Dictionary else {}
		if str(other_link.get("mode", "")) == "replace_tier" \
				and str(other_link.get("replaces", "")) == target:
			return true
	return false


static func cascade(wizard: Dictionary, docs_map: Dictionary) -> void:
	var changed := true
	var guard := 0
	while changed and guard <= docs_map.size() + 2:
		changed = false
		guard += 1
		for own in selected_ids(wizard, docs_map):
			var doc: Dictionary = docs_map.get(str(own), {})
			if doc.is_empty():
				continue
			for ref in LeagueWizardCustomUi.required_refs(doc):
				var own_ref := CustomCompetitionSchema.custom_id(str(ref))
				if own_ref != "":
					if not docs_map.has(own_ref) or selected_ids(wizard, docs_map).has(own_ref):
						continue
					var dep: Dictionary = docs_map[own_ref]
					var link: Dictionary = dep.get("link", {}) \
						if dep.get("link") is Dictionary else {}
					if str(dep.get("kind", "")) == "league" \
							and str(link.get("mode", "")) == "attach_below":
						var ctx := CustomCompetitionSchema.context({"library": docs_map})
						var anchor := CustomCompetitionLinks.anchor(dep, ctx)
						var country := CustomCompetitionCatalogue.country_of_tier(
							ctx["catalogue"], anchor) if anchor != "" else ""
						if country != "":
							var floors: Dictionary = (wizard.get("floors", {}) \
								as Dictionary).duplicate()
							floors[country] = CustomCompetitionSchema.ref_for(own_ref)
							wizard["floors"] = floors
					else:
						var selected: Array = (wizard.get("custom_selected", []) \
							as Array).duplicate()
						selected.append(own_ref)
						wizard["custom_selected"] = selected
					changed = true
				elif str(ref) != "" and LeagueTiers.country_of(str(ref)) != "":
					var country := LeagueTiers.country_of(str(ref))
					var floors: Dictionary = (wizard.get("floors", {}) \
						as Dictionary).duplicate()
					var current := str(floors.get(country, OFF))
					if current == OFF or (CustomCompetitionSchema.custom_id(current) == "" \
							and LeagueTiers.tier_of(current) < LeagueTiers.tier_of(str(ref))):
						floors[country] = str(ref)
						wizard["floors"] = floors
						changed = true
