class_name LeagueWizardCustomWarnings
extends RefCounted


const OFF := ""


static func warnings(view: Dictionary, docs_map: Dictionary) -> Array:
	var ctx := CustomCompetitionSchema.context({"library": docs_map})
	var selected := LeagueWizardCustomSelection.selected_ids(view, docs_map)
	var floors: Dictionary = view.get("floors", {}) if view.get("floors") is Dictionary else {}
	var out: Array = []
	for id in selected:
		var doc: Dictionary = docs_map.get(str(id), {})
		if doc.is_empty():
			continue
		var link: Dictionary = doc.get("link", {}) if doc.get("link") is Dictionary else {}
		var text := warning(doc, str(link.get("mode", "standalone")), selected, floors,
			docs_map, ctx)
		if text != "":
			out.append({"id": str(id), "text": text})
	return out


static func warning(doc: Dictionary, mode: String, selected: Array, floors: Dictionary,
		docs_map: Dictionary, ctx: Dictionary) -> String:
	if str(doc.get("kind", "")) != "league":
		return ""
	var active := active_shipped(selected, floors, docs_map, ctx)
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


static func active_shipped(selected: Array, floors: Dictionary, docs_map: Dictionary,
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
