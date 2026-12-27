extends RefCounted

const U = preload("res://tools/custom_club/util.gd")
const Preview = preload("res://tools/custom_club/preview.gd")
const REQUIRED_PREDICATES := ["C-SETUP-06", "C-SETUP-07", "C-SETUP-09", "C-SETUP-10"]


static func run(options: Dictionary) -> Dictionary:
	var id := U.option(options, "id", "").strip_edges()
	if id == "":
		var message := "--id <uuid> is required"
		return {"ok": false, "verb": "verify", "error": message, "errors": [message],
			"stages": [], "predicates": {}, "scratch_cleaned": true, "scratch_leftover": []}
	var originals := {"save_dir": LeagueSave.dir, "cache_dir": PLDatabase.cache_dir,
		"club_dir": CustomClubStore.dir}
	var root := "user://custom_club_verify_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var result := _body(root, id, options)
	var save_path := str(result.get("_scratch_save_path", ""))
	result.erase("_scratch_save_path")
	if save_path != "":
		var held := LeagueSave.new()
		held.path = save_path
		CustomClubLoadCheck.dismiss(held)
		CustomCompetitionLoadCheck.dismiss(held)
	var cleanup := _cleanup(root, originals)
	result["verb"] = "verify"
	result["scratch_root"] = root
	result["scratch_cleaned"] = bool(cleanup["clean"])
	result["scratch_leftover"] = cleanup["leftover"]
	return result


static func _body(root: String, id: String, options: Dictionary) -> Dictionary:
	var errors: Array = []
	var stages: Array = []
	var listed := CustomClubStore.list()
	var read_source := CustomClubStore.read(id)
	var club: Dictionary = read_source.get("club", {}) if read_source.get("club") is Dictionary \
		else {}
	var store_errors: Array = []
	var list_hit := false
	var list_fingerprint := ""
	for raw in listed.get("clubs", []):
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == id:
			list_hit = true
			list_fingerprint = str((raw as Dictionary).get("fingerprint", ""))
	if not bool(read_source.get("ok", false)):
		store_errors.append("saved club %s is invalid: %s" % [id,
			"; ".join(PackedStringArray(read_source.get("errors", [])))])
	if not list_hit:
		store_errors.append("saved club %s is not listed by CustomClubStore.list()" % id)
	if list_hit and list_fingerprint != str(read_source.get("fingerprint", "")):
		store_errors.append("store list fingerprint does not match the read fingerprint")
	stages.append({"name": "store", "ok": store_errors.is_empty(), "errors": store_errors,
		"details": {"id": id, "path": str(read_source.get("path", "")),
			"invalid": (listed.get("invalid", []) as Array).size()}})
	errors.append_array(store_errors)
	if not store_errors.is_empty():
		return _finish(id, club, errors, stages, {}, {})
	var cid := U.option(options, "competition", "PL").strip_edges()
	if cid == "":
		cid = "PL"
	var save_dir := root.path_join("saves")
	var cache_dir := root.path_join("cache")
	var club_dir := root.path_join("clubs")
	for folder in [save_dir, cache_dir, club_dir]:
		DirAccess.make_dir_recursive_absolute(folder)
	LeagueSave.close()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	EntitySearch.invalidate()
	LeagueSave.dir = save_dir
	PLDatabase.cache_dir = cache_dir
	CustomClubStore.dir = club_dir
	PLDatabase.invalidate_caches()
	var scratch_errors: Array = []
	var wrote := CustomClubStore.write(club)
	if not bool(wrote.get("ok", false)):
		scratch_errors.append("scratch store copy failed: %s"
			% "; ".join(PackedStringArray(wrote.get("errors", []))))
	elif not FileAccess.file_exists(str(wrote.get("path", ""))):
		scratch_errors.append("scratch store copy file is missing")
	var editor_errors: Array = []
	var draft := CustomClubDraft.new(club, false)
	var row_counts: Array = []
	var danger_rows: Array = []
	for i in range(CustomClubDraft.STEPS.size()):
		draft.step = i
		var rows: Array = CustomClubSteps.rows(draft)
		row_counts.append(rows.size())
		if rows.is_empty():
			editor_errors.append("editor step %d returned no rows" % i)
		for raw_row in rows:
			if raw_row is Dictionary \
					and str((raw_row as Dictionary).get("kind", "")) == "note" \
					and str((raw_row as Dictionary).get("tone", "")) == "danger":
				danger_rows.append("step %d: %s" % [i,
					str((raw_row as Dictionary).get("label", ""))])
	var checked := draft.check()
	if not bool(checked.get("ok", false)):
		for line in checked.get("errors", []):
			danger_rows.append(str(line))
	if not danger_rows.is_empty():
		editor_errors.append("editor rows report %d step error(s): %s" % [danger_rows.size(),
			"; ".join(PackedStringArray(danger_rows))])
	var kit_preview := Preview.kits_for(club)
	var stature_info := {
		"id": str(club.get("stature", "")),
		"label": CustomClubStature.label(str(club.get("stature", ""))),
		"strength": CustomClubStature.strength(str(club.get("stature", ""))),
		"revenue_scale": CustomClubStature.revenue_scale(str(club.get("stature", ""))),
		"academy_defaults": CustomClubStature.academy_defaults(str(club.get("stature", ""))),
	}
	var editor_ok := editor_errors.is_empty()
	stages.append({"name": "editor", "ok": editor_ok and scratch_errors.is_empty(),
		"errors": editor_errors + scratch_errors,
		"details": {"scratch_copy": bool(wrote.get("ok", false)), "rows": row_counts,
			"kits": kit_preview, "stature": stature_info,
			"validation_errors": checked.get("errors", [])}})
	errors.append_array(scratch_errors)
	errors.append_array(editor_errors)
	if not editor_ok or not scratch_errors.is_empty():
		return _finish(id, club, errors, stages, {}, {})
	var seed_errors: Array = []
	var slot := U.option(options, "slot", "").strip_edges()
	var old_name := ""
	var old_players: Array = []
	if PLDatabase.get_db() == null:
		seed_errors.append("the shipped seed could not be opened")
	else:
		if PLDatabase.row("SELECT id FROM competition WHERE id = ?;", [cid]).is_empty():
			seed_errors.append("unknown competition '%s'" % cid)
		if slot == "":
			var slot_row := PLDatabase.row(
				"SELECT id FROM club WHERE competition_id = ? AND stub = 0 ORDER BY id LIMIT 1;",
				[cid])
			slot = str(slot_row.get("id", ""))
		if slot == "":
			seed_errors.append("no seeded club is available to replace in %s" % cid)
		else:
			var seeded_club := PLDatabase.row(
				"SELECT id, name, stub FROM club WHERE id = ?;", [slot])
			if seeded_club.is_empty():
				seed_errors.append("slot '%s' is not a club in the shipped seed" % slot)
			elif int(seeded_club.get("stub", 0)) != 0:
				seed_errors.append("slot '%s' is a cup or continental stub" % slot)
			else:
				old_name = str(seeded_club.get("name", ""))
				for raw in PLDatabase.rows(
						"SELECT id FROM player WHERE club_id = ? ORDER BY id;", [slot]):
					old_players.append(str((raw as Dictionary).get("id", "")))
	stages.append({"name": "seed", "ok": seed_errors.is_empty(), "errors": seed_errors,
		"details": {"competition_id": cid, "slot_id": slot,
			"replaced_club": old_name, "replaced_players": old_players.size()}})
	errors.append_array(seed_errors)
	if not seed_errors.is_empty():
		return _finish(id, club, errors, stages, {}, {})
	var season_errors: Array = []
	var rules := LeagueRules.defaults("generated", "", cid)
	var placements := [{"slot_id": slot, "custom_club_id": id}]
	var save := SeasonBootstrap.create("Custom Club CLI Verify", rules, 1, [cid],
		"in_progress", placements)
	if save == null:
		season_errors.append("scratch season creation failed: %s" % LeagueSave.last_error)
		stages.append({"name": "season", "ok": false, "errors": season_errors,
			"details": {"competition_id": cid, "slot_id": slot}})
		errors.append_array(season_errors)
		return _finish(id, club, errors, stages, {}, {})
	var save_path := save.path
	var season_check := _check_season(save, club, slot, old_name, old_players, cid)
	season_errors.append_array(season_check["errors"])
	stages.append({"name": "season", "ok": season_errors.is_empty(), "errors": season_errors,
		"details": season_check["details"]})
	errors.append_array(season_errors)
	var snapshot_before := _snapshot(slot)
	CustomClubLoadCheck.dismiss(save)
	var reopened: LeagueSave = null
	LeagueSave.close()
	reopened = LeagueSaveBoot.open(save_path)
	var reload_errors: Array = []
	var read_after := CustomClubStore.read(id)
	var entry: Dictionary = season_check["entry"]
	var load_case := {}
	var verdict := CustomClubLoadCheck.BLOCKED
	var mutated := true
	var blocked_message := ""
	if reopened == null:
		reload_errors.append("scratch save did not reopen: %s" % LeagueSave.last_error)
	else:
		var load_check := CustomClubLoadCheck.run(reopened)
		var blocked: Array = load_check.get("blocked", [])
		var drift: Array = load_check.get("drift", [])
		if not blocked.is_empty():
			reload_errors.append("reopened save was blocked: %s"
				% CustomClubLoadCheck.message(blocked))
		if not drift.is_empty():
			reload_errors.append("reopened save raised drift for: %s"
				% ", ".join(PackedStringArray(drift)))
		var snapshot_after := _snapshot(slot)
		mutated = snapshot_before != snapshot_after
		if mutated:
			reload_errors.append("reopening the save changed its club or squad rows")
		CustomClubLoadCheck.dismiss(reopened)
	if not bool(read_after.get("ok", false)):
		reload_errors.append("saved club file failed to read again: %s"
			% "; ".join(PackedStringArray(read_after.get("errors", []))))
	if not entry.is_empty():
		verdict = CustomClubLoadCheck.judge(entry, read_after)
		if verdict != CustomClubLoadCheck.CLEAN:
			reload_errors.append("load check verdict for %s is %s, expected clean"
				% [str(entry.get("club_name", "")), verdict])
		if verdict == CustomClubLoadCheck.BLOCKED:
			var blocked_for_message: Array = [{
				"club_name": str(entry.get("club_name", "")),
				"path": str(read_after.get("path", "")),
				"reason": CustomClubLoadCheck.reason(read_after)}]
			blocked_message = CustomClubLoadCheck.message(blocked_for_message)
		load_case = {"entry": entry, "read": read_after, "verdict": verdict,
			"mutated": mutated, "message": blocked_message}
	else:
		reload_errors.append("the save recorded no custom club entry to reload")
	stages.append({"name": "reload", "ok": reload_errors.is_empty(), "errors": reload_errors,
		"details": {"reopened": reopened != null, "verdict": verdict, "mutated": mutated,
			"drift": []}})
	errors.append_array(reload_errors)
	var constraints := _check_constraints(club, cid, season_check, load_case)
	errors.append_array(constraints["errors"])
	stages.append({"name": "constraints", "ok": constraints["ok"],
		"errors": constraints["errors"], "details": constraints["details"]})
	var out := _finish(id, club, errors, stages, constraints, season_check)
	out["slot_id"] = slot
	out["competition_id"] = cid
	out["save_slug"] = str(save.slug)
	out["_scratch_save_path"] = save_path
	return out


static func _finish(id: String, club: Dictionary, errors: Array, stages: Array,
		constraints: Dictionary, _season_check: Dictionary) -> Dictionary:
	var out := {"ok": errors.is_empty(), "id": id,
		"club": U.club_summary(club) if not club.is_empty() else {},
		"errors": errors, "stages": stages,
		"predicates": constraints.get("predicates", {}),
		"constraints": constraints.get("summary", {})}
	return out


static func _check_season(save: LeagueSave, club: Dictionary, slot: String, old_name: String,
		old_players: Array, cid: String) -> Dictionary:
	var errors: Array = []
	save.ensure_open()
	var identity: Dictionary = club.get("identity", {}) \
		if club.get("identity") is Dictionary else {}
	var manager_block: Dictionary = club.get("manager", {}) \
		if club.get("manager") is Dictionary else {}
	var stadium: Dictionary = club.get("stadium", {}) \
		if club.get("stadium") is Dictionary else {}
	var tactics: Dictionary = club.get("tactics", {}) \
		if club.get("tactics") is Dictionary else {}
	var club_name := str(identity.get("name", ""))
	var row := PLDatabase.row("SELECT * FROM club WHERE id = ?;", [slot])
	var expected_row := {
		"name": club_name,
		"short": str(identity.get("short", "")),
		"abbr": str(identity.get("abbr", "")),
		"nickname": str(identity.get("nickname", "")),
		"city": str(identity.get("city", "")),
		"manager": str(manager_block.get("name", "")),
		"stadium": str(stadium.get("name", "")),
		"formation": str(tactics.get("formation", "")),
		"second_formation": str(tactics.get("second_formation", "")),
		"formation_source": ManagerData.CUSTOM_SOURCE,
	}
	if row.is_empty():
		errors.append("slot %s is missing from the scratch save" % slot)
	else:
		for raw_key in expected_row:
			var key := str(raw_key)
			if str(row.get(key, "")) != str(expected_row[key]):
				errors.append("club row %s is '%s', expected '%s'" % [key,
					str(row.get(key, "")), str(expected_row[key])])
		if int(row.get("capacity", -1)) != int(stadium.get("capacity", 0)):
			errors.append("club row capacity is %s, expected %s" % [str(row.get("capacity", "")),
				str(stadium.get("capacity", ""))])
		var shades := CustomClubRewrite.colours(club["colours"] as Dictionary)
		for raw_key in ["color", "color_dark", "color_light", "shorts", "gk_color",
				"text_color"]:
			var shade_key := str(raw_key)
			if str(row.get(shade_key, "")) != str(shades.get(shade_key, "")):
				errors.append("club row %s is '%s', expected '%s'" % [shade_key,
					str(row.get(shade_key, "")), str(shades.get(shade_key, ""))])
	var custom_players: Array = club.get("players", []) if club.get("players") is Array else []
	var expected_names := _name_counts(custom_players)
	var actual_rows := PLDatabase.rows(
		"SELECT name FROM player WHERE club_id = ? AND roster = 'senior';", [slot])
	var actual_names := _name_counts(actual_rows)
	if actual_rows.size() != custom_players.size():
		errors.append("slot carries %d senior players, expected %d" % [actual_rows.size(),
			custom_players.size()])
	if actual_names != expected_names:
		errors.append("the slot's senior player names do not match the custom squad")
	var manager_id := CustomClubStaff.seated(slot)
	if manager_id == "":
		errors.append("slot %s has no seated manager" % slot)
	else:
		var manager_row := JobPeople.manager(manager_id)
		if manager_row.is_empty():
			errors.append("the seated manager row for %s is missing" % manager_id)
		else:
			if str(manager_row.get("name", "")) != str(manager_block.get("name", "")):
				errors.append("the seated manager is '%s', expected '%s'"
					% [str(manager_row.get("name", "")), str(manager_block.get("name", ""))])
			if str(manager_row.get("formation_source", "")) != ManagerData.CUSTOM_SOURCE:
				errors.append("the seated manager kept a non-custom formation source")
		var contracts := int(PLDatabase.row(
			"SELECT COUNT(*) AS n FROM manager_contract WHERE manager_id = ? AND club_id = ? "
			+ "AND status = 'active';", [manager_id, slot]).get("n", 0))
		if contracts < 1:
			errors.append("the custom manager has no active contract at %s" % slot)
		var spells := int(PLDatabase.row(
			"SELECT COUNT(*) AS n FROM manager_spell WHERE manager_id = ? AND club_id = ?;",
			[manager_id, slot]).get("n", 0))
		if spells < 1:
			errors.append("the custom manager has no spell at %s" % slot)
		for raw_tie in CustomClubStaff.ties(slot):
			if not raw_tie is Array or (raw_tie as Array).size() < 2 \
					or str((raw_tie as Array)[1]) != manager_id:
				errors.append("slot %s still ties another manager" % slot)
				break
	var academy_actual := DevelopmentBootstrap.grades(slot)
	var academy_expected := CustomClubStature.academy(club)
	for raw_key in CustomClubSchema.ACADEMY_KEYS:
		var key := str(raw_key)
		if int(academy_actual.get(key, 0)) != int(academy_expected.get(key, 0)):
			errors.append("academy %s is %d, expected %d" % [key,
				int(academy_actual.get(key, 0)), int(academy_expected.get(key, 0))])
	var clubs_count := int(save.rules_for(cid).get("clubs", 20))
	var finance_expected := CustomClubStature.finances(club, cid, clubs_count, null)
	var finance_row := MarketFinance.club(slot)
	var finance_actual := {}
	if finance_row.is_empty():
		errors.append("the scratch save has no finance row for %s" % slot)
	for raw_key in CustomClubSchema.FINANCE_KEYS:
		var key := str(raw_key)
		var value: Variant = finance_row.get(key, null)
		if value == null:
			errors.append("finance %s is missing for %s" % [key, slot])
			finance_actual[key] = 0
		else:
			finance_actual[key] = int(value)
			if int(value) != int(finance_expected.get(key, 0)):
				errors.append("finance %s is %d, expected %d" % [key, int(value),
					int(finance_expected.get(key, 0))])
	var entries := CustomClubLoadCheck.entries(save)
	var entry := {}
	if entries.size() != 1 or not entries[0] is Dictionary:
		errors.append("save_meta custom_clubs holds %d entries, expected 1" % entries.size())
	else:
		entry = entries[0]
		var scratch_read := CustomClubStore.read(str(club.get("id", "")))
		if str(entry.get("slot_id", "")) != slot:
			errors.append("save_meta custom_clubs recorded slot '%s', expected '%s'"
				% [str(entry.get("slot_id", "")), slot])
		if str(entry.get("custom_club_id", "")) != str(club.get("id", "")):
			errors.append("save_meta custom_clubs recorded the wrong club id")
		if str(entry.get("club_name", "")) != club_name:
			errors.append("save_meta custom_clubs recorded club name '%s', expected '%s'"
				% [str(entry.get("club_name", "")), club_name])
		if str(entry.get("fingerprint", "")) != str(scratch_read.get("fingerprint", "")):
			errors.append("save_meta custom_clubs fingerprint does not match the saved club")
	var meta_text := str(save.meta.get(CustomClubLoadCheck.META_KEY, ""))
	if meta_text.strip_edges() == "":
		errors.append("save_meta is missing the custom_clubs key")
	var search_found := false
	EntitySearch.invalidate()
	for raw in EntitySearch.run(club_name, EntitySearch.CLUB):
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == slot:
			search_found = true
			break
	if not search_found:
		errors.append("EntitySearch does not find %s at %s" % [club_name, slot])
	var old_search_hit := false
	if old_name != "" and old_name != club_name:
		for raw in EntitySearch.run(old_name, EntitySearch.CLUB):
			if raw is Dictionary and str((raw as Dictionary).get("id", "")) == slot:
				old_search_hit = true
				break
		if old_search_hit:
			errors.append("EntitySearch still finds %s under the replaced name %s"
				% [slot, old_name])
	var removal_state := CustomClubRewrite.snapshot(old_players,
		[{"slot_id": slot, "manager_id": manager_id}])
	var present: Array = removal_state.get("present", [])
	if not present.is_empty():
		errors.append("replaced player rows remain in the save: %s"
			% ", ".join(PackedStringArray(present)))
	if old_name != "" and old_name != club_name:
		var old_left := int(PLDatabase.row("SELECT COUNT(*) AS n FROM club WHERE name = ?;",
			[old_name]).get("n", 0))
		if old_left > 0:
			errors.append("the replaced club name %s still appears in the save" % old_name)
	var details := {
		"club_name": club_name,
		"club_row": {"name": str(row.get("name", "")),
			"formation_source": str(row.get("formation_source", "")),
			"manager": str(row.get("manager", "")),
			"stadium": str(row.get("stadium", ""))},
		"squad_count": actual_rows.size(),
		"manager_id": manager_id,
		"academy": academy_actual,
		"finances": finance_actual,
		"clubs_count": clubs_count,
		"entries": entries.size(),
		"search_found": search_found,
		"replaced_players": old_players.size(),
		"replaced_players_remaining": present,
	}
	return {"errors": errors, "details": details, "excision": removal_state,
		"entry": entry, "finance_actual": finance_actual, "academy_actual": academy_actual,
		"clubs_count": clubs_count, "manager_id": manager_id}


static func _name_counts(rows: Array) -> Dictionary:
	var out := {}
	for raw in rows:
		if not raw is Dictionary:
			continue
		var name := str((raw as Dictionary).get("name", ""))
		out[name] = int(out.get(name, 0)) + 1
	return out


static func _snapshot(slot: String) -> String:
	var club_row := PLDatabase.row("SELECT * FROM club WHERE id = ?;", [slot])
	var squad := PLDatabase.rows(
		"SELECT * FROM player WHERE club_id = ? ORDER BY id;", [slot])
	return CustomClubSchema.fingerprint({"club": club_row, "squad": squad})


static func _check_constraints(club: Dictionary, cid: String, season_check: Dictionary,
		load_case: Dictionary) -> Dictionary:
	var ctx := Preview.constraint_ctx(club, cid, int(season_check.get("clubs_count", 20)),
		season_check.get("finance_actual", {}) as Dictionary)
	ctx["excision"] = season_check.get("excision", {})
	var load_cases: Array = []
	if not load_case.is_empty():
		load_cases.append(load_case)
	ctx["load_cases"] = load_cases
	var report := LeagueSetupConstraints.scan("custom_club", ctx)
	var breaches: Array = []
	var predicates := {}
	for raw_id in REQUIRED_PREDICATES:
		predicates[str(raw_id)] = true
	for raw in report.get("breaches", []):
		var breach: Dictionary = raw
		var breach_id := str(breach.get("id", ""))
		breaches.append({"id": breach_id, "detail": str(breach.get("detail", ""))})
		if predicates.has(breach_id):
			predicates[breach_id] = false
	var errors: Array = []
	for raw in breaches:
		var item: Dictionary = raw
		errors.append("%s: %s" % [str(item["id"]), str(item["detail"])])
	var summary := {
		"scope": "custom_club",
		"ok": breaches.is_empty(),
		"count": breaches.size(),
		"breaches": breaches,
		"checked": int(report.get("checked", 0)),
		"total": int(report.get("total", 0)),
		"deferred": int(report.get("deferred", 0)),
		"required": REQUIRED_PREDICATES.duplicate(),
	}
	return {"ok": breaches.is_empty(), "errors": errors, "predicates": predicates,
		"summary": summary, "details": {"predicates": predicates, "breaches": breaches,
			"checked": int(report.get("checked", 0)), "total": int(report.get("total", 0))}}


static func _cleanup(root: String, originals: Dictionary) -> Dictionary:
	LeagueSave.close()
	PLDatabase.reset()
	LeagueSave.dir = str(originals.get("save_dir", LeagueSave.DEFAULT_DIR))
	PLDatabase.cache_dir = str(originals.get("cache_dir", PLDatabase.CACHE_DIR))
	CustomClubStore.dir = str(originals.get("club_dir", CustomClubStore.DEFAULT_DIR))
	PLRepository.shared().invalidate()
	EntitySearch.invalidate()
	PLDatabase.invalidate_caches()
	_remove_tree(root)
	var leftover: Array = []
	_collect_leftovers(root, root, leftover)
	return {"clean": leftover.is_empty(), "leftover": leftover}


static func _remove_tree(path: String) -> void:
	var absolute := ProjectSettings.globalize_path(path)
	if not DirAccess.dir_exists_absolute(absolute):
		return
	for name in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path.path_join(name)))
	for name in DirAccess.get_directories_at(path):
		_remove_tree(path.path_join(name))
	DirAccess.remove_absolute(absolute)


static func _collect_leftovers(root: String, folder: String, out: Array) -> void:
	var absolute := ProjectSettings.globalize_path(folder)
	if not DirAccess.dir_exists_absolute(absolute):
		return
	for name in DirAccess.get_files_at(folder):
		out.append(folder.path_join(name).trim_prefix(root + "/"))
	for name in DirAccess.get_directories_at(folder):
		_collect_leftovers(root, folder.path_join(name), out)
	if out.is_empty() and DirAccess.dir_exists_absolute(absolute):
		out.append(str(folder.path_join("*")))
