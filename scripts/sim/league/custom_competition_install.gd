class_name CustomCompetitionInstall
extends RefCounted


const CLUBS_KEY := "custom_competition_clubs"
const COUPLINGS_KEY := "custom_competition_couplings"


static func internal_id(ref: String) -> String:
	return CustomCompetitionCatalog.internal_id(ref)


static func participant_custom_clubs(save: LeagueSave) -> Array:
	var out: Array = []
	if save == null:
		return out
	var json := JSON.new()
	if json.parse(str(save.meta.get(CLUBS_KEY, "[]"))) != OK or not json.data is Array:
		return out
	for raw in (json.data as Array):
		if raw is Dictionary:
			out.append(str((raw as Dictionary).get("custom_club_id", "")))
		else:
			out.append(str(raw))
	return out


static func installed_cup_ids(save: LeagueSave) -> Array:
	var out: Array = []
	if save == null:
		return out
	var parsed: Variant = JSON.parse_string(str(save.meta.get(
		CustomCompetitionLoadCheck.META_KEY, "[]")))
	if not parsed is Array:
		return out
	for raw in parsed:
		if not raw is Dictionary:
			continue
		var entry: Dictionary = raw
		if str(entry.get("kind", "")) != "league":
			out.append(str(entry.get("competition_id", "")))
	return out


static func build_league_rules(doc: Dictionary, calendar_mode: String = "generated",
		competition_id: String = "") -> Dictionary:
	var cid := internal_id(competition_id if competition_id != "" \
		else str(doc.get("id", "")))
	var rules := LeagueRules.defaults(calendar_mode, "", cid)
	for key in (doc.get("rules", {}) as Dictionary).keys():
		rules[key] = (doc.get("rules", {}) as Dictionary)[key]
	rules["kind"] = "league"
	rules["link"] = (doc.get("link", {}) as Dictionary).duplicate(true)
	return rules


static func write_rules(cid: String, rules: Dictionary) -> void:
	PLDatabase.execute("UPDATE competition SET rules = ? WHERE id = ?;",
		[JSON.stringify(rules), cid])
	PLDatabase.invalidate_caches()
	PLRepository.shared().invalidate()
	LeagueRulesStore.write(cid, rules)


static func apply(save: LeagueSave, selections: Array, rules_map: Dictionary = {}) -> Dictionary:
	if save == null or not save.ensure_open():
		return {"ok": false, "error": "no save is open"}
	var prepared := CustomCompetitionSelection.prepare(selections, save.full_actives())
	if not prepared.get("ok", false):
		return {"ok": false, "error": str(prepared.get("error", "")),
			"errors": prepared.get("errors", []), "installed": []}
	if (prepared["docs"] as Array).is_empty():
		return {"ok": true, "error": "", "installed": [], "plan": [], "couplings": [],
			"warnings": [], "removed": [], "cup_refills": []}
	return _run_install(save, prepared, rules_map)


static func _run_install(save: LeagueSave, prepared: Dictionary,
		rules_map: Dictionary = {}) -> Dictionary:
	var docs: Array = prepared["docs"]
	var replaced_original := {}
	for raw in docs:
		var held: Dictionary = raw
		var doc: Dictionary = held["doc"]
		var link: Dictionary = doc.get("link", {}) if doc.get("link") is Dictionary else {}
		if str(link.get("mode", "")) == "replace_tier":
			replaced_original[internal_id(str(held["id"]))] = CustomCompetitionRoster.original_clubs(
				save, str(link.get("replaces", "")))
	var eff_by := _effective_rules(docs, rules_map, save)
	_insert_competitions(save, docs, eff_by)
	PLDatabase.invalidate_caches()
	PLRepository.shared().invalidate()
	for cid in eff_by:
		if str((eff_by[cid] as Dictionary).get("kind", "")) == "league":
			LeagueRulesStore.write(str(cid), eff_by[cid])
	_update_actives(save, docs)
	_register_market(docs)
	var taken := {}
	for row in PLDatabase.rows("SELECT id FROM club;"):
		taken[str(row["id"])] = true
	var plan: Array = []
	var custom_entries: Array = []
	var custom_club_ids: Array = []
	var club_ids_by := {}
	var warnings: Array = prepared.get("warnings", []).duplicate()
	for raw in docs:
		var held: Dictionary = raw
		var cid := internal_id(str(held["id"]))
		var doc: Dictionary = held["doc"]
		var made := CustomCompetitionRoster.install(save, doc, cid, eff_by[cid], taken)
		if not bool(made.get("ok", false)):
			return {"ok": false, "error": str(made.get("error", "")), "installed": []}
		plan.append_array(made["plan"])
		custom_entries.append_array(made["custom_entries"])
		custom_club_ids.append_array(made["custom_club_ids"])
		warnings.append_array(made["warnings"])
		club_ids_by[cid] = made["club_ids"]
		_write_zones(doc, cid, eff_by[cid])
	var excised := _excise_docs(save, docs, replaced_original)
	var removed: Array = excised["removed"]
	var cups_out := _write_cups(save, docs, excised["cups"])
	var couplings := _couplings(save)
	var installed := _write_meta(save, docs, custom_entries, custom_club_ids, club_ids_by,
		couplings)
	refresh()
	return {"ok": true, "error": "", "installed": installed, "plan": plan,
		"couplings": couplings, "warnings": warnings, "removed": removed,
		"cup_refills": cups_out["refilled"]}


static func _excise_docs(save: LeagueSave, docs: Array,
		replaced_original: Dictionary) -> Dictionary:
	var removed: Array = []
	var affected: Array = []
	for raw in docs:
		var held: Dictionary = raw
		var doc: Dictionary = held["doc"]
		var link: Dictionary = doc.get("link", {}) if doc.get("link") is Dictionary else {}
		if str(doc.get("kind", "")) != "league" or str(link.get("mode", "")) != "replace_tier":
			continue
		var cid := internal_id(str(held["id"]))
		var retained := {}
		for slot in doc.get("participants", []):
			if slot is Dictionary and str((slot as Dictionary).get("kind", "")) == "existing_club":
				retained[str((slot as Dictionary).get("club_id", ""))] = true
		var excised := CustomCompetitionRoster.excise(save,
			replaced_original.get(cid, []), retained)
		removed.append_array(excised["removed"])
		for cup_id in excised["cups"]:
			if not affected.has(str(cup_id)):
				affected.append(str(cup_id))
	return {"removed": removed, "cups": affected}


static func _write_cups(save: LeagueSave, docs: Array, affected_cups: Array) -> Dictionary:
	PLDatabase.invalidate_caches()
	PLRepository.shared().invalidate()
	var custom_cup_ids: Array = []
	for raw in docs:
		var held: Dictionary = raw
		if str((held["doc"] as Dictionary).get("kind", "")) == "league":
			continue
		var cid := internal_id(str(held["id"]))
		CustomCompetitionCups.write_entrants(save, cid)
		custom_cup_ids.append(cid)
	var refill_ids: Array = []
	for cup_id in affected_cups:
		if not custom_cup_ids.has(cup_id):
			refill_ids.append(cup_id)
	return CustomCompetitionCups.refill(save, refill_ids)


static func _effective_rules(docs: Array, rules_map: Dictionary, save: LeagueSave) -> Dictionary:
	var out := {}
	for raw in docs:
		var held: Dictionary = raw
		var doc: Dictionary = held["doc"]
		var cid := internal_id(str(held["id"]))
		if str(doc.get("kind", "")) == "league":
			var eff: Variant = rules_map.get(cid, {})
			if not eff is Dictionary or (eff as Dictionary).is_empty():
				eff = build_league_rules(doc, str(save.meta.get("calendar_mode", "generated")), cid)
			else:
				eff = (eff as Dictionary).duplicate(true)
			var row: Dictionary = eff
			for key in (doc.get("rules", {}) as Dictionary).keys():
				if not row.has(key) or key == "link":
					row[key] = (doc.get("rules", {}) as Dictionary)[key]
			row["kind"] = "league"
			row["link"] = (doc.get("link", {}) as Dictionary).duplicate(true)
			out[cid] = row
		else:
			var cup := (doc.get("rules", {}) as Dictionary).duplicate(true)
			cup["kind"] = str(doc.get("kind", "cup"))
			cup["entrant_sources"] = doc.get("entrant_sources", [])
			out[cid] = cup
	return out


static func _write_zones(doc: Dictionary, cid: String, rules: Dictionary) -> void:
	var zones := int(rules.get("zones", 0))
	if zones < 2:
		return
	var size := int(rules.get("zone_size", 0))
	var slots: Array = doc.get("participants", []) if doc.get("participants") is Array else []
	if size <= 0:
		size = maxi(1, int(slots.size() / zones))
	var rows: Array = []
	for i in range(slots.size()):
		var club_id := CustomCompetitionParticipants.ref_of(slots[i])
		if club_id == "":
			continue
		var zone := "Group %s" % char(65 + mini(int(i / size), zones - 1))
		rows.append([club_id, cid, zone])
	if not rows.is_empty():
		PLDatabase.insert_many("club_zone", ["club_id", "competition_id", "zone"], rows,
			"REPLACE")


static func _register_market(docs: Array) -> void:
	var rules := MarketRules.rules()
	if rules.is_empty():
		return
	var revenue: Dictionary = rules.get("revenue", {})
	var multipliers: Dictionary = revenue.get("multiplier", {})
	var prices: Dictionary = revenue.get("ticket_price", {})
	var prize: Dictionary = rules.get("prize", {})
	var pools: Dictionary = prize.get("pool", {})
	var cups: Dictionary = prize.get("cup", {})
	var supers: Dictionary = prize.get("supercup", {})
	for raw in docs:
		var held: Dictionary = raw
		var doc: Dictionary = held["doc"]
		var cid := internal_id(str(held["id"]))
		var kind := str(doc.get("kind", "league"))
		multipliers[cid] = revenue.get("default_multiplier", 1.0)
		prices[cid] = revenue.get("default_ticket_price", 14)
		if kind == "league":
			pools[cid] = prize.get("default_pool", 0)
		elif kind == "cup":
			cups[cid] = prize.get("cup_default", 0)
		else:
			supers[cid] = prize.get("supercup_default", 0)


static func _insert_competitions(save: LeagueSave, docs: Array, eff_by: Dictionary) -> void:
	var label := save.season_label()
	var rows: Array = []
	for raw in docs:
		var held: Dictionary = raw
		var doc: Dictionary = held["doc"]
		var cid := internal_id(str(held["id"]))
		var identity: Dictionary = doc.get("identity", {}) if doc.get("identity") is Dictionary \
			else {}
		var code := str(identity.get("code", cid))
		rows.append([cid, str(identity.get("name", cid)), code, label,
			str(identity.get("country", "")), JSON.stringify(eff_by[cid])])
	PLDatabase.insert_many("competition", ["id", "name", "short_name", "season_label",
		"country", "rules"], rows, "REPLACE")


static func _update_actives(save: LeagueSave, docs: Array) -> void:
	var active: Array = save.actives.duplicate()
	var top := -1
	for row in PLDatabase.rows("SELECT position FROM save_competition;"):
		top = maxi(top, int(row.get("position", 0)))
	var deletes: Array = []
	var upserts: Array = []
	for raw in docs:
		var held: Dictionary = raw
		var doc: Dictionary = held["doc"]
		if str(doc.get("kind", "")) != "league":
			continue
		var cid := internal_id(str(held["id"]))
		var link: Dictionary = doc.get("link", {}) if doc.get("link") is Dictionary else {}
		var replaces := str(link.get("replaces", ""))
		if str(link.get("mode", "")) == "replace_tier" and active.has(replaces):
			var at := active.find(replaces)
			active[at] = cid
			deletes.append([replaces])
			upserts.append([cid, at])
		elif not active.has(cid):
			active.append(cid)
			top += 1
			upserts.append([cid, top])
	if not deletes.is_empty():
		PLDatabase.update_many("DELETE FROM save_competition WHERE competition_id = ?;", deletes)
	if not upserts.is_empty():
		PLDatabase.update_many("INSERT OR REPLACE INTO save_competition (competition_id, active, "
			+ "position, detail, pending_detail) VALUES (?, 1, ?, 'full', '');", upserts)
	_order_full_first(save)


static func _order_full_first(save: LeagueSave) -> void:
	var rows: Array = PLDatabase.rows(
		"SELECT competition_id, detail FROM save_competition WHERE active = 1 "
		+ "ORDER BY position, competition_id;")
	var full: Array = []
	var fast: Array = []
	for raw in rows:
		var row: Dictionary = raw
		var cid := str(row["competition_id"])
		if str(row.get("detail", "full")) == "fast":
			fast.append(cid)
		else:
			full.append(cid)
	var ordered: Array = full + fast
	var binds: Array = []
	for i in range(ordered.size()):
		binds.append([i, str(ordered[i])])
	if not binds.is_empty():
		PLDatabase.update_many(
			"UPDATE save_competition SET position = ? WHERE competition_id = ?;", binds)
	save.actives = ordered
	save.put_meta("competitions", ",".join(PackedStringArray(ordered)))


static func _couplings(save: LeagueSave) -> Array:
	PLDatabase.invalidate_caches()
	PLRepository.shared().invalidate()
	LeaguePyramidLinks.reload()
	save.reload()
	var out: Array = []
	for pair in LeagueTiers.pairs(save.actives):
		var top := str((pair as Array)[0])
		var bottom := str((pair as Array)[1])
		if not (CustomCompetitionSchema.custom_id(top) != "" \
				or CustomCompetitionSchema.custom_id(bottom) != ""):
			continue
		var top_rules := save.rules_for(top).duplicate(true)
		var lower_rules := save.rules_for(bottom).duplicate(true)
		var up := int(lower_rules.get("promotion_places", 0))
		var down := int(top_rules.get("relegation_places", 0))
		if up == down:
			continue
		var applied := mini(up, down)
		lower_rules["promotion_places"] = applied
		top_rules["relegation_places"] = applied
		_write_count(top, "relegation_places", applied, top_rules)
		_write_count(bottom, "promotion_places", applied, lower_rules)
		out.append({"top": top, "bottom": bottom, "promotion_places": applied,
			"relegation_places": applied, "was": [up, down]})
	save.reload()
	return out


static func _write_count(cid: String, key: String, value: int, rules: Dictionary) -> void:
	PLDatabase.execute("UPDATE competition SET rules = json_set(rules, ?, ?) WHERE id = ?;",
		["$." + key, value, cid])
	PLDatabase.invalidate_caches()
	PLRepository.shared().invalidate()
	LeagueRulesStore.write(cid, rules)


static func _write_meta(save: LeagueSave, docs: Array, custom_entries: Array,
		custom_club_ids: Array, club_ids_by: Dictionary, couplings: Array) -> Array:
	var entries: Array = []
	for raw in docs:
		var held: Dictionary = raw
		var doc: Dictionary = held["doc"]
		var cid := internal_id(str(held["id"]))
		var identity: Dictionary = doc.get("identity", {}) if doc.get("identity") is Dictionary \
			else {}
		entries.append({
			"custom_competition_id": str(held["id"]), "competition_id": cid,
			"competition_name": str(identity.get("name", str(held["id"]))),
			"competition_code": str(identity.get("code", "")),
			"kind": str(doc.get("kind", "")), "fingerprint": str(held["fingerprint"]),
			"version": int(doc.get("version", 1)), "club_ids": club_ids_by.get(cid, []),
		})
	save.put_meta(CustomCompetitionLoadCheck.META_KEY, JSON.stringify(entries))
	var clubs: Array = []
	for raw in custom_club_ids:
		if str(raw) != "" and not clubs.has(str(raw)):
			clubs.append(str(raw))
	save.put_meta(CLUBS_KEY, JSON.stringify(clubs))
	save.put_meta(COUPLINGS_KEY, JSON.stringify(couplings))
	CustomClubRewrite.add_entries(save, custom_entries)
	return entries


static func refresh() -> void:
	PLDatabase.invalidate_caches()
	PLRepository.shared().invalidate()
	EntitySearch.invalidate()
	LeaguePyramidLinks.reload()
	if LeagueSave.current != null:
		LeagueSave.current.reload()
