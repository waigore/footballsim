class_name CustomCompetitionState
extends RefCounted


static func prune_dependents(customs: Array, dropped: Array, lib: Dictionary) -> Array:
	var dropped_refs := CustomCompetitionSetup.refs(dropped)
	if dropped_refs.is_empty():
		return CustomCompetitionSetup.refs(customs)
	var out: Array = []
	for ref in CustomCompetitionSetup.refs(customs):
		var hit := false
		for item in CustomCompetitionSetup.closure([ref], lib):
			if dropped_refs.has(item):
				hit = true
				break
		if not hit:
			out.append(ref)
	return out


static func reconcile(wizard: Dictionary, lib_in: Dictionary = {}) -> void:
	var lib := lib_in if not lib_in.is_empty() else CustomCompetitionSetup.library()
	var data := CustomCompetitionSetup.offers(lib)
	var floors: Dictionary = wizard.get("floors", {}).duplicate()
	var replacements := CustomCompetitionSetup.refs(wizard.get("replacements", []))
	var customs := CustomCompetitionSetup.refs(wizard.get("customs", []))
	for _pass in range(8):
		var changed := false
		for country in floors.keys():
			var fid := str(floors[country])
			if fid != "" and not CustomCompetitionSetup.floor_known(str(country), fid, lib, data):
				floors[country] = ""
				changed = true
		var prepared := _prepare_replacements(floors, replacements, lib, data)
		replacements = prepared["replacements"]
		if bool(prepared["changed"]):
			changed = true
		var dropped_reps: Array = prepared["dropped"]
		if not dropped_reps.is_empty():
			var before := customs.duplicate()
			customs = prune_dependents(customs, dropped_reps, lib)
			if customs != before:
				changed = true
		var allowed := {}
		for raw in (data["custom"] as Array):
			allowed[CustomCompetitionSetup.ref_for(str(raw))] = true
		var filtered := _filter_customs(customs, allowed)
		customs = filtered["customs"]
		if bool(filtered["changed"]):
			changed = true
		var active := {}
		for ref6 in replacements:
			active[ref6] = true
		for country3 in floors.keys():
			for cid in CustomCompetitionSetup.effective_chain(str(country3),
					str(floors[country3]), replacements, data):
				if CustomCompetitionSchema.custom_id(str(cid)) != "":
					active[str(cid)] = true
		if _resolve_deps(floors, replacements, customs, lib, data, active, allowed):
			changed = true
		if not changed:
			break
	wizard["floors"] = floors
	wizard["replacements"] = replacements
	wizard["customs"] = customs
	wizard["competitions"] = CustomCompetitionSetup.build_competitions(
		floors, replacements, customs, lib, data)



static func _prepare_replacements(floors: Dictionary, replacements_in: Array, lib: Dictionary,
		data: Dictionary) -> Dictionary:
	var replacements: Array = []
	for ref in replacements_in:
		var info: Dictionary = data["info"].get(CustomCompetitionSetup.raw_id(ref), {})
		if lib.has(CustomCompetitionSetup.raw_id(ref)) \
				and str(info.get("mode", "")) == "replace_tier":
			replacements.append(ref)
	var changed := replacements != replacements_in
	var dropped: Array = []
	for country in floors.keys():
		var fid := str(floors[country])
		if CustomCompetitionSchema.custom_id(fid) == "":
			continue
		var info2: Dictionary = data["info"].get(CustomCompetitionSetup.raw_id(fid), {})
		var chain: Array = info2.get("chain", []) as Array
		var required := ""
		if str(info2.get("root", "")) == "replace" and not chain.is_empty():
			required = CustomCompetitionSetup.ref_for(str(chain[0]))
			if not replacements.has(required):
				replacements.append(required)
				changed = true
		var kept: Array = []
		for ref2 in replacements:
			var rinfo: Dictionary = data["info"].get(CustomCompetitionSetup.raw_id(ref2), {})
			if str(rinfo.get("country", "")) == str(country) and ref2 != required:
				if not dropped.has(ref2):
					dropped.append(ref2)
				changed = true
			else:
				kept.append(ref2)
		replacements = kept
	var kept2: Array = []
	for ref3 in replacements:
		var info3: Dictionary = data["info"].get(CustomCompetitionSetup.raw_id(ref3), {})
		var country2 := str(info3.get("country", ""))
		var floor_id := str(floors.get(country2, ""))
		var base: Array = LeaguePyramidLinks.BUILT_IN.get(country2, [])
		var fidx := base.find(floor_id) if floor_id != "" else -1
		if CustomCompetitionSchema.custom_id(floor_id) != "" \
				or (fidx >= 0 and int(info3.get("anchor", -1)) <= fidx):
			kept2.append(ref3)
		else:
			if not dropped.has(ref3):
				dropped.append(ref3)
			changed = true
	var final_reps: Array = []
	var seen_slot := {}
	for ref4 in kept2:
		var info4: Dictionary = data["info"].get(CustomCompetitionSetup.raw_id(ref4), {})
		var key := "%s|%s" % [str(info4.get("country", "")), str(info4.get("target", ""))]
		if seen_slot.has(key):
			if not dropped.has(ref4):
				dropped.append(ref4)
			changed = true
			continue
		seen_slot[key] = ref4
		final_reps.append(ref4)
	return {"replacements": final_reps, "dropped": dropped, "changed": changed}


static func _filter_customs(customs: Array, allowed: Dictionary) -> Dictionary:
	var out: Array = []
	var changed := false
	for ref in customs:
		if allowed.has(ref):
			out.append(ref)
		else:
			changed = true
	return {"customs": out, "changed": changed}


static func _resolve_deps(floors: Dictionary, replacements: Array, customs: Array,
		lib: Dictionary, data: Dictionary, active: Dictionary, allowed: Dictionary) -> bool:
	var changed := false
	var roots: Array = customs.duplicate()
	for ref in active:
		roots.append(str(ref))
	for dep in CustomCompetitionSetup.closure(roots, lib):
		if active.has(dep) or customs.has(dep) or not lib.has(
				CustomCompetitionSetup.raw_id(dep)):
			continue
		var info: Dictionary = data["info"].get(CustomCompetitionSetup.raw_id(dep), {})
		var mode := str(info.get("mode", ""))
		if str(info.get("root", "")) == "standalone":
			if allowed.has(dep):
				customs.append(dep)
				changed = true
		elif mode == "replace_tier":
			if not replacements.has(dep):
				replacements.append(dep)
				changed = true
			var country := str(info.get("country", ""))
			var floor_id := str(floors.get(country, ""))
			var base: Array = LeaguePyramidLinks.BUILT_IN.get(country, [])
			var fidx := base.find(floor_id) if floor_id != "" else -1
			if CustomCompetitionSchema.custom_id(floor_id) == "" \
					and fidx < int(info.get("anchor", -1)):
				floors[country] = str(info.get("target", ""))
				changed = true
		else:
			var country2 := str(info.get("country", ""))
			var floor_id2 := str(floors.get(country2, ""))
			if not CustomCompetitionSetup.effective_chain(country2, floor_id2,
					replacements, data).has(dep):
				floors[country2] = dep
				changed = true
	return changed


static func active_external(floors: Dictionary, replacements: Array,
		data: Dictionary) -> Dictionary:
	var out := {}
	for country in floors:
		for cid in CustomCompetitionSetup.effective_chain(str(country),
				str(floors.get(country, "")), replacements, data):
			if CustomCompetitionSchema.custom_id(str(cid)) != "":
				out[str(cid)] = true
	return out


static func set_floor(wizard: Dictionary, country: String, floor_id: String,
		lib: Dictionary = {}) -> bool:
	if country == "":
		return false
	var docs := lib if not lib.is_empty() else CustomCompetitionSetup.library()
	if not CustomCompetitionSetup.floor_known(country, floor_id, docs):
		return false
	var data := CustomCompetitionSetup.offers(docs)
	var replacements := CustomCompetitionSetup.refs(wizard.get("replacements", []))
	var floors: Dictionary = wizard.get("floors", {}).duplicate()
	var before := active_external(floors, replacements, data)
	floors[country] = floor_id
	var after := active_external(floors, replacements, data)
	var dropped: Array = []
	for ref in before:
		if not after.has(str(ref)):
			dropped.append(str(ref))
	wizard["floors"] = floors
	if not dropped.is_empty():
		wizard["customs"] = prune_dependents(wizard.get("customs", []), dropped, docs)
	reconcile(wizard, docs)
	return true


static func toggle_replacement(wizard: Dictionary, raw_ref: String,
		lib_in: Dictionary = {}) -> bool:
	var lib := lib_in if not lib_in.is_empty() else CustomCompetitionSetup.library()
	var ref := CustomCompetitionSetup.ref_for(raw_ref)
	if not lib.has(CustomCompetitionSetup.raw_id(ref)):
		return false
	var data := CustomCompetitionSetup.offers(lib)
	var info: Dictionary = data["info"].get(CustomCompetitionSetup.raw_id(ref), {})
	if str(info.get("mode", "")) != "replace_tier":
		return false
	var replacements := CustomCompetitionSetup.refs(wizard.get("replacements", []))
	var floors: Dictionary = wizard.get("floors", {}).duplicate()
	var customs := CustomCompetitionSetup.refs(wizard.get("customs", []))
	var country := str(info.get("country", ""))
	if replacements.has(ref):
		replacements.erase(ref)
		customs = prune_dependents(customs, [ref], lib)
		wizard["customs"] = customs
	else:
		var kept: Array = []
		for other in replacements:
			var oinfo: Dictionary = data["info"].get(
				CustomCompetitionSetup.raw_id(other), {})
			if str(oinfo.get("country", "")) == country \
					and str(oinfo.get("target", "")) == str(info.get("target", "")):
				customs = prune_dependents(customs, [other], lib)
			else:
				kept.append(other)
		replacements = kept
		replacements.append(ref)
		var floor_id := str(floors.get(country, ""))
		var base: Array = LeaguePyramidLinks.BUILT_IN.get(country, [])
		var fidx := base.find(floor_id) if floor_id != "" else -1
		if CustomCompetitionSchema.custom_id(floor_id) != "" \
				or fidx < int(info.get("anchor", -1)):
			floors[country] = str(info.get("target", ""))
		wizard["customs"] = customs
	wizard["replacements"] = replacements
	wizard["floors"] = floors
	reconcile(wizard, lib)
	return true


static func toggle_custom(wizard: Dictionary, raw_ref: String,
		lib_in: Dictionary = {}) -> bool:
	var lib := lib_in if not lib_in.is_empty() else CustomCompetitionSetup.library()
	var ref := CustomCompetitionSetup.ref_for(raw_ref)
	if not lib.has(CustomCompetitionSetup.raw_id(ref)):
		return false
	var data := CustomCompetitionSetup.offers(lib)
	var allowed := {}
	for raw in (data["custom"] as Array):
		allowed[CustomCompetitionSetup.ref_for(str(raw))] = true
	if not allowed.has(ref):
		return false
	var customs := CustomCompetitionSetup.refs(wizard.get("customs", []))
	if customs.has(ref):
		customs.erase(ref)
		customs = prune_dependents(customs, [ref], lib)
	else:
		customs.append(ref)
	wizard["customs"] = customs
	reconcile(wizard, lib)
	return true
