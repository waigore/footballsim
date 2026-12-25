class_name LeagueWizardCustom
extends RefCounted


const SECTION := "CUSTOM COMPETITIONS"
const OFF := ""

static var _docs_cache: Dictionary = {}
static var _docs_key := ""
static func listing() -> Dictionary:
	return CustomCompetitionStore.list()

static func docs() -> Dictionary:
	var key := "%s|%s|%d|%d" % [CustomCompetitionStore.dir, CustomClubStore.dir,
		CustomCompetitionStore.epoch, CustomClubStore.epoch]
	if key != _docs_key:
		var out := {}
		for raw in listing().get("competitions", []):
			var comp: Dictionary = (raw as Dictionary).get("competition", {})
			if str(comp.get("id", "")) != "":
				out[str(comp["id"])] = comp
		_docs_cache = out
		_docs_key = key
	return _docs_cache.duplicate(true)

static func context(docs_map: Dictionary) -> Dictionary:
	return CustomCompetitionSchema.context({"library": docs_map})


static func _own(raw: String, docs_map: Dictionary) -> String:
	var own := CustomCompetitionSchema.custom_id(raw)
	if own != "" and docs_map.has(own):
		return own
	return raw if docs_map.has(raw) else ""


static func selected_ids(wizard: Dictionary) -> Array:
	var out: Array = []
	var docs_map := docs()
	var floors: Dictionary = wizard.get("floors", {}) if wizard.get("floors") is Dictionary else {}
	for country in floors:
		var own := CustomCompetitionSchema.custom_id(str(floors[country]))
		if own != "":
			for id in _custom_chain(own, docs_map):
				if not out.has(id):
					out.append(id)
	for raw in wizard.get("custom_selected", []):
		var own := _own(str(raw), docs_map)
		if own == "":
			continue
		for id in _custom_chain(own, docs_map):
			if not out.has(id):
				out.append(id)
	return out


static func selected_refs(wizard: Dictionary) -> Array:
	var out: Array = []
	for id in selected_ids(wizard):
		out.append(CustomCompetitionSchema.ref_for(str(id)))
	return out


static func floor_choices(country: String) -> Array:
	var out: Array = LeagueFloors.floor_choices(country)
	var docs_map := docs()
	var ctx := {"library": docs_map}
	for id in docs_map:
		var doc: Dictionary = docs_map[id]
		var link: Dictionary = doc.get("link", {}) if doc.get("link") is Dictionary else {}
		if str(doc.get("kind", "")) != "league" or str(link.get("mode", "")) != "attach_below":
			continue
		var anchor := CustomCompetitionLinks.anchor(doc, ctx)
		if anchor == "" or LeagueTiers.country_of(anchor) != country:
			continue
		var ref := CustomCompetitionSchema.ref_for(str(id))
		out.append({"id": ref, "label": LeagueWizardCustomUi.floor_label_for(doc, country, docs_map),
			"competition": ref})
	return out


static func floor_label(country: String, floor_id: String) -> String:
	var own := CustomCompetitionSchema.custom_id(floor_id)
	if own == "":
		return LeagueFloors.floor_label(country, floor_id)
	var docs_map := docs()
	if not docs_map.has(own):
		return floor_id.to_upper()
	return LeagueWizardCustomUi.floor_label_for(docs_map[own], country, docs_map)


static func floor_at(screen: Object, index: int) -> String:
	var options: Array = floor_choices(str(screen.state.wizard.get("floor_open", "")))
	if index < 0 or index >= options.size():
		return ""
	return str((options[index] as Dictionary).get("id", ""))


static func toggle_custom(screen: Object, uuid: String) -> void:
	var wizard: Dictionary = screen.state.wizard
	var docs_map := docs()
	var own := _own(uuid, docs_map)
	if own == "":
		return
	var doc: Dictionary = docs_map[own]
	var link: Dictionary = doc.get("link", {}) if doc.get("link") is Dictionary else {}
	var selected: Array = (wizard.get("custom_selected", []) as Array).duplicate()
	if str(link.get("mode", "")) == "replace_tier":
		if selected.has(own):
			selected.erase(own)
		else:
			var target := str(link.get("replaces", ""))
			for other in selected:
				var other_doc: Dictionary = docs_map.get(str(other), {})
				var other_link: Dictionary = other_doc.get("link", {}) \
					if other_doc.get("link") is Dictionary else {}
				if str(other_link.get("mode", "")) == "replace_tier" \
						and str(other_link.get("replaces", "")) == target:
					wizard["custom_notice"] = "%s IS ALREADY REPLACED" % target
					screen.refresh()
					return
			selected.append(own)
			var country := LeagueTiers.country_of(target)
			if country != "":
				var floors: Dictionary = (wizard.get("floors", {}) as Dictionary).duplicate()
				var current := str(floors.get(country, OFF))
				if current == OFF or (CustomCompetitionSchema.custom_id(current) == "" \
						and LeagueTiers.tier_of(current) < LeagueTiers.tier_of(target)):
					floors[country] = target
				wizard["floors"] = floors
	else:
		if selected.has(own):
			selected.erase(own)
		else:
			selected.append(own)
	wizard["custom_selected"] = selected
	wizard["custom_notice"] = ""
	_cascade(wizard, docs_map)
	var floors: Dictionary = wizard.get("floors", {}) if wizard.get("floors") is Dictionary else {}
	wizard["competitions"] = competitions_for(wizard, floors)
	wizard["floor_open"] = ""
	screen.refresh()


static func _cascade(wizard: Dictionary, docs_map: Dictionary) -> void:
	var changed := true
	var guard := 0
	while changed and guard <= docs_map.size() + 2:
		changed = false
		guard += 1
		for own in selected_ids(wizard):
			var doc: Dictionary = docs_map.get(str(own), {})
			if doc.is_empty():
				continue
			for ref in LeagueWizardCustomUi.required_refs(doc):
				var own_ref := CustomCompetitionSchema.custom_id(str(ref))
				if own_ref != "":
					if not docs_map.has(own_ref) or selected_ids(wizard).has(own_ref):
						continue
					var dep: Dictionary = docs_map[own_ref]
					var link: Dictionary = dep.get("link", {}) \
						if dep.get("link") is Dictionary else {}
					if str(dep.get("kind", "")) == "league" \
							and str(link.get("mode", "")) == "attach_below":
						var ctx := context(docs_map)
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

static func _custom_chain(own: String, docs_map: Dictionary) -> Array:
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


static func competitions_for(wizard: Dictionary, floors: Dictionary) -> Array:
	var docs_map := docs()
	var ctx := context(docs_map)
	var shipped_wanted: Array = []
	var custom_refs: Array = []
	for country in floors:
		var fid := str(floors[country])
		if fid == OFF:
			continue
		var own := CustomCompetitionSchema.custom_id(fid)
		if own != "":
			var doc: Dictionary = docs_map.get(own, {})
			var anchor := CustomCompetitionLinks.anchor(doc, ctx) if not doc.is_empty() else ""
			if anchor != "":
				shipped_wanted.append(anchor)
			for id in _custom_chain(own, docs_map):
				var ref := CustomCompetitionSchema.ref_for(str(id))
				if not custom_refs.has(ref):
					custom_refs.append(ref)
		else:
			shipped_wanted.append(fid)
	var replaced: Array = []
	for own in selected_ids(wizard):
		var doc: Dictionary = docs_map.get(str(own), {})
		if doc.is_empty():
			continue
		var link: Dictionary = doc.get("link", {}) if doc.get("link") is Dictionary else {}
		var ref := CustomCompetitionSchema.ref_for(str(own))
		if str(doc.get("kind", "")) == "league" and str(link.get("mode", "")) == "replace_tier":
			var target := str(link.get("replaces", ""))
			shipped_wanted.append(target)
			replaced.append(target)
		elif str(doc.get("kind", "")) == "league" and str(link.get("mode", "")) == "attach_below":
			var anchor := CustomCompetitionLinks.anchor(doc, ctx)
			if anchor != "":
				shipped_wanted.append(anchor)
		if not custom_refs.has(ref):
			custom_refs.append(ref)
		for dep in LeagueWizardCustomUi.required_refs(doc):
			var dep_own := CustomCompetitionSchema.custom_id(str(dep))
			if dep_own != "":
				for id in _custom_chain(dep_own, docs_map):
					var dep_ref := CustomCompetitionSchema.ref_for(str(id))
					if not custom_refs.has(dep_ref):
						custom_refs.append(dep_ref)
			elif str(dep) != "" and not shipped_wanted.has(str(dep)):
				shipped_wanted.append(str(dep))
	var out: Array = LeagueTiers.close_up(shipped_wanted)
	for cid in shipped_wanted:
		if not out.has(cid):
			out.append(cid)
	for target in replaced:
		out.erase(target)
	for ref in custom_refs:
		if not out.has(ref):
			out.append(ref)
	return out


static func rows(view: Dictionary) -> Array:
	var docs_map := docs()
	var ctx := context(docs_map)
	var selected := selected_ids(view)
	var floors: Dictionary = view.get("floors", {}) if view.get("floors") is Dictionary else {}
	var out: Array = []
	for id in docs_map:
		var doc: Dictionary = docs_map[id]
		var link: Dictionary = doc.get("link", {}) if doc.get("link") is Dictionary else {}
		var mode := str(link.get("mode", "standalone"))
		if str(doc.get("kind", "")) == "league" and mode == "attach_below":
			continue
		var identity: Dictionary = doc.get("identity", {}) if doc.get("identity") is Dictionary \
			else {}
		var name := str(identity.get("name", id))
		var code := str(identity.get("code", ""))
		var label := name.to_upper()
		if mode == "replace_tier":
			label = "REPLACE %s · %s" % [LeagueFloors.competition_label(
				str(link.get("replaces", ""))), label]
		else:
			label = "%s · %s" % [label, str(doc.get("kind", "")).to_upper()]
		var disabled := false
		var reason := ""
		if mode == "replace_tier" and not selected.has(id):
			var target := str(link.get("replaces", ""))
			for other in selected:
				var other_doc: Dictionary = docs_map.get(str(other), {})
				var other_link: Dictionary = other_doc.get("link", {}) \
					if other_doc.get("link") is Dictionary else {}
				if str(other_link.get("mode", "")) == "replace_tier" \
						and str(other_link.get("replaces", "")) == target:
					disabled = true
					reason = "TIER ALREADY REPLACED"
		out.append({"id": ("wcustom_replace:" if mode == "replace_tier" else "wcustom:") + id,
			"uuid": id, "kind": "custom", "label": label, "name": name, "code": code,
			"mode": mode, "competition_kind": str(doc.get("kind", "")),
			"selected": selected.has(id), "disabled": disabled, "reason": reason,
			"warning": _warning(doc, mode, selected, floors, docs_map, ctx)})
	return out


static func warnings(view: Dictionary) -> Array:
	var docs_map := docs()
	var ctx := context(docs_map)
	var selected := selected_ids(view)
	var floors: Dictionary = view.get("floors", {}) if view.get("floors") is Dictionary else {}
	var out: Array = []
	for id in selected:
		var doc: Dictionary = docs_map.get(str(id), {})
		if doc.is_empty():
			continue
		var link: Dictionary = doc.get("link", {}) if doc.get("link") is Dictionary else {}
		var text := _warning(doc, str(link.get("mode", "standalone")), selected, floors,
			docs_map, ctx)
		if text != "":
			out.append({"id": str(id), "text": text})
	return out


static func _warning(doc: Dictionary, mode: String, selected: Array, floors: Dictionary,
		docs_map: Dictionary, ctx: Dictionary) -> String:
	if str(doc.get("kind", "")) != "league":
		return ""
	var active := _active_shipped(selected, floors, docs_map, ctx)
	var claims: Array = []
	var duals: Array = []
	for raw in doc.get("participants", []):
		if not raw is Dictionary or str((raw as Dictionary).get("kind", "")) != "existing_club":
			continue
		var slot: Dictionary = raw
		var club_id := str(slot.get("club_id", ""))
		var home := PLRepository.competition_of(club_id)
		if home == "" or not active.has(home):
			continue
		if mode == "standalone":
			duals.append(club_id)
		elif bool(slot.get("claim", false)):
			claims.append(club_id)
	if not claims.is_empty():
		return "CLAIMS AN ACTIVE CLUB — %s" % str(claims[0]).to_upper()
	if not duals.is_empty():
		return "DUAL MEMBERSHIP — FIXTURES MAY PILE UP"
	return ""


static func _active_shipped(selected: Array, floors: Dictionary, docs_map: Dictionary,
		ctx: Dictionary) -> Array:
	var wanted: Array = []
	for country in floors:
		var fid := str(floors[country])
		if fid == OFF:
			continue
		var own := CustomCompetitionSchema.custom_id(fid)
		if own != "":
			var doc: Dictionary = docs_map.get(own, {})
			var anchor := CustomCompetitionLinks.anchor(doc, ctx) if not doc.is_empty() else ""
			if anchor != "":
				wanted.append(anchor)
		else:
			wanted.append(fid)
	var active: Array = LeagueTiers.close_up(wanted)
	for cid in wanted:
		if not active.has(cid):
			active.append(cid)
	for own in selected:
		var doc: Dictionary = docs_map.get(str(own), {})
		var link: Dictionary = doc.get("link", {}) if doc.get("link") is Dictionary else {}
		if str(doc.get("kind", "")) == "league" and str(link.get("mode", "")) == "replace_tier":
			active.erase(str(link.get("replaces", "")))
	return active


static func participant_custom_clubs(wizard: Dictionary) -> Array:
	var out: Array = []
	var docs_map := docs()
	for own in selected_ids(wizard):
		var doc: Dictionary = docs_map.get(str(own), {})
		for raw in doc.get("participants", []):
			if raw is Dictionary and str((raw as Dictionary).get("kind", "")) == "custom_club":
				var id := str((raw as Dictionary).get("custom_club_id", ""))
				if id != "" and not out.has(id):
					out.append(id)
	return out


static func competition_label(competition_id: String) -> String:
	var own := CustomCompetitionSchema.custom_id(competition_id)
	if own == "":
		return LeagueFloors.competition_label(competition_id)
	var docs_map := docs()
	var doc: Dictionary = docs_map.get(own, {})
	if doc.is_empty():
		return competition_id.to_upper()
	var identity: Dictionary = doc.get("identity", {}) if doc.get("identity") is Dictionary \
		else {}
	return str(identity.get("code", identity.get("name", own))).to_upper()
