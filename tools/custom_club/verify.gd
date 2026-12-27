extends RefCounted

const U = preload("res://tools/custom_club/util.gd")
const REQUIRED_PREDICATES := ["C-SETUP-06", "C-SETUP-07", "C-SETUP-09", "C-SETUP-10"]
const STAGE_KEYS := ["store", "editor", "season", "reload"]


static func run(options: Dictionary) -> Dictionary:
	var verb := "verify"
	if not options.has("id") or U.option(options, "id", "").strip_edges() == "":
		return U.fail(verb, "--id <uuid> is required", 2)
	var id := U.option(options, "id", "").strip_edges()
	var cid := U.option(options, "competition", "PL").strip_edges()
	if cid == "":
		cid = "PL"
	var slot := U.option(options, "slot", "").strip_edges()
	var keep := U.flag(options, "keep")
	var originals := {"store_dir": CustomClubStore.dir, "save_dir": LeagueSave.dir}
	var before := _snapshot(str(originals["store_dir"]), str(originals["save_dir"]), id)
	var scratch := "user://custom_club_verify_%d" % OS.get_process_id()
	var state := {
		"id": id,
		"cid": cid,
		"slot": slot,
		"keep": keep,
		"scratch": scratch,
		"originals": originals,
		"before": before,
		"club": {},
		"real_bytes": PackedByteArray(),
		"fingerprint": "",
		"stages": _stages_default(id, slot, cid),
		"errors": [],
		"warnings": [],
		"constraints": {},
		"clubs": 0,
		"capacity_span": [CustomClubSchema.MIN_CAPACITY, CustomClubSchema.MAX_CAPACITY],
		"state_for_constraints": {},
		"load_case": {},
		"entry": {},
		"read": {},
		"save_path": "",
		"manager_id": "",
	}
	var club_path := str(originals["store_dir"]).path_join("%s.json" % id)
	if not CustomClubSchema.is_uuid(id) or not FileAccess.file_exists(club_path):
		_store_error(state, "saved club %s not found" % id, 3)
		return _finish(state, 3)
	var read_real := CustomClubStore.read(id)
	if not bool(read_real.get("ok", false)):
		var errors: Array = (read_real.get("errors", []) as Array).duplicate()
		if errors.is_empty():
			errors.append("saved club %s is invalid" % id)
		_store_error(state, "; ".join(PackedStringArray(errors)), 1, errors)
		return _finish(state, 1)
	state["club"] = read_real["club"]
	state["fingerprint"] = str(read_real.get("fingerprint", ""))
	state["real_bytes"] = FileAccess.get_file_as_bytes(club_path)
	return _body(state)


static func _stages_default(id: String, slot: String, cid: String) -> Dictionary:
	return {
		"store": {"ok": false, "errors": [], "fingerprint": ""},
		"editor": {"ok": false, "errors": [], "steps_checked": 0},
		"season": {"ok": false, "errors": [], "club_id": id, "slot_id": slot,
			"competition_id": cid, "players": 0, "manager_id": "", "search_found": false},
		"reload": {"ok": false, "errors": [], "blocked": [], "drift": []},
	}


static func _store_error(state: Dictionary, message: String, code: int,
		errors: Array = []) -> void:
	var list_errors := errors.duplicate()
	if list_errors.is_empty():
		list_errors.append(message)
	var stages: Dictionary = state["stages"]
	stages["store"] = {"ok": false, "errors": list_errors, "fingerprint": ""}
	state["stages"] = stages
	(state["errors"] as Array).append_array(list_errors)


static func _body(state: Dictionary) -> Dictionary:
	var id := str(state["id"])
	var scratch := str(state["scratch"])
	_remove_tree(scratch)
	for sub in ["clubs", "saves", "cache"]:
		DirAccess.make_dir_recursive_absolute(U.globalize(scratch.path_join(sub)))
	CustomClubStore.dir = scratch.path_join("clubs")
	LeagueSave.dir = scratch.path_join("saves")
	PLDatabase.cache_dir = scratch.path_join("cache")
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	EntitySearch.invalidate()
	PLDatabase.invalidate_caches()
	var copy_path := CustomClubStore.dir.path_join("%s.json" % id)
	var out := FileAccess.open(copy_path, FileAccess.WRITE)
	if out == null:
		_store_error(state, "could not copy the saved club into the scratch store: %s"
			% U.globalize(copy_path), 1)
		return _finish(state, 1)
	out.store_buffer(state["real_bytes"] as PackedByteArray)
	out.close()
	if not _store_stage(state):
		return _finish(state, 1)
	if not _editor_stage(state):
		return _finish(state, 1)
	var season_code := _season_stage(state)
	if season_code >= 0:
		return _finish(state, season_code)
	var reload_code := _reload_stage(state)
	if reload_code >= 0:
		return _finish(state, reload_code)
	_constraints(state)
	return _finish(state)


static func _store_stage(state: Dictionary) -> bool:
	var id := str(state["id"])
	var errors: Array = []
	var listed := CustomClubStore.list()
	var hit := false
	for raw in listed.get("clubs", []):
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == id:
			hit = true
			break
	if not hit:
		errors.append("saved club %s is not listed by CustomClubStore.list()" % id)
	var read := CustomClubStore.read(id)
	if not bool(read.get("ok", false)):
		errors.append("saved club %s is invalid: %s" % [id,
			"; ".join(PackedStringArray(read.get("errors", [])))])
	var checked := CustomClubSchema.validate(read.get("club", {}), id)
	if not bool(checked.get("ok", false)):
		errors.append("saved club %s failed schema validation" % id)
	var stages: Dictionary = state["stages"]
	stages["store"] = {"ok": errors.is_empty(), "errors": errors,
		"fingerprint": str(read.get("fingerprint", ""))}
	state["stages"] = stages
	(state["errors"] as Array).append_array(errors)
	return errors.is_empty()


static func _editor_stage(state: Dictionary) -> bool:
	var club: Dictionary = state["club"]
	var errors: Array = []
	var draft := CustomClubDraft.new(club, false)
	for i in range(CustomClubDraft.STEPS.size()):
		draft.step = i
		var rows: Array = CustomClubSteps.rows(draft)
		if rows.is_empty():
			errors.append("editor step %d returned no rows" % i)
		for line in draft.errors_for(i):
			errors.append("editor step %d: %s" % [i, str(line)])
	var checked := draft.check()
	if not bool(checked.get("ok", false)):
		for line in checked.get("errors", []):
			errors.append("editor check: %s" % str(line))
	var colours: Dictionary = club.get("colours", {}) if club.get("colours") is Dictionary \
		else {}
	var derived := CustomClubRewrite.colours(colours)
	for key in ["color", "color_dark", "color_light", "shorts", "gk_color", "text_color"]:
		if not derived.has(key):
			errors.append("derived colours are missing %s" % key)
	var stages: Dictionary = state["stages"]
	stages["editor"] = {"ok": errors.is_empty(), "errors": errors, "steps_checked": 9}
	state["stages"] = stages
	(state["errors"] as Array).append_array(errors)
	return errors.is_empty()


static func _season_stage(state: Dictionary) -> int:
	var id := str(state["id"])
	var cid := str(state["cid"])
	var slot := str(state["slot"])
	var season_errors: Array = []
	var finish_code := -1
	var clubs := 0
	var capacity_span: Array = [CustomClubSchema.MIN_CAPACITY, CustomClubSchema.MAX_CAPACITY]
	var old_name := ""
	if PLDatabase.get_db() == null:
		season_errors.append("the shipped seed could not be opened")
		finish_code = 1
	elif PLDatabase.row("SELECT id FROM competition WHERE id = ?;", [cid]).is_empty():
		season_errors.append("competition '%s' not found" % cid)
		finish_code = 3
	else:
		var count_row := PLDatabase.row(
			"SELECT COUNT(*) AS n FROM club WHERE competition_id = ? AND stub = 0;", [cid])
		clubs = int(count_row.get("n", 0))
		var cap_row := PLDatabase.row(
			"SELECT MIN(capacity) AS lo, MAX(capacity) AS hi FROM club WHERE stub = 0;")
		capacity_span = [int(cap_row.get("lo", CustomClubSchema.MIN_CAPACITY)),
			int(cap_row.get("hi", CustomClubSchema.MAX_CAPACITY))]
		if slot == "":
			slot = str(PLDatabase.row("SELECT id FROM club WHERE competition_id = ? AND stub = 0 "
				+ "ORDER BY id LIMIT 1;", [cid]).get("id", ""))
			state["slot"] = slot
			if slot == "":
				season_errors.append("no seeded club is available to replace in %s" % cid)
				finish_code = 3
		if slot != "" and finish_code < 0:
			var slot_row := PLDatabase.row(
				"SELECT id, name, stub, competition_id FROM club WHERE id = ?;", [slot])
			if slot_row.is_empty():
				season_errors.append("slot '%s' not found in the shipped seed" % slot)
				finish_code = 3
			elif int(slot_row.get("stub", 0)) != 0:
				season_errors.append("slot '%s' is a cup or continental stub" % slot)
				finish_code = 1
			elif str(slot_row.get("competition_id", "")) != cid:
				season_errors.append("slot '%s' does not play in %s" % [slot, cid])
				finish_code = 1
			else:
				old_name = str(slot_row.get("name", ""))
	state["clubs"] = clubs
	state["capacity_span"] = capacity_span
	var stages: Dictionary = state["stages"]
	var season_stage: Dictionary = stages["season"]
	season_stage["slot_id"] = slot
	season_stage["competition_id"] = cid
	if finish_code >= 0:
		season_stage["ok"] = false
		season_stage["errors"] = season_errors
		stages["season"] = season_stage
		state["stages"] = stages
		(state["errors"] as Array).append_array(season_errors)
		return finish_code
	var save: LeagueSave = LeagueSaveBoot.create("Verify Club", LeagueRules.defaults(), 1, [cid])
	if save == null:
		season_errors.append("scratch save creation failed: %s" % LeagueSave.last_error)
		season_stage["ok"] = false
		season_stage["errors"] = season_errors
		stages["season"] = season_stage
		state["stages"] = stages
		(state["errors"] as Array).append_array(season_errors)
		return 1
	LeagueSave.current = save
	state["save_path"] = save.path
	var placed := CustomClubRewrite.apply(save, [{"slot_id": slot, "custom_club_id": id}])
	if not bool(placed.get("ok", false)):
		season_errors.append("custom club placement failed: %s" % str(placed.get("error", "")))
	else:
		var removed: Array = (placed.get("removed", []) as Array).duplicate()
		var plan: Array = (placed.get("plan", []) as Array).duplicate()
		if plan.is_empty():
			season_errors.append("custom club placement produced no plan entry")
		var plan_item: Dictionary = plan[0] if (not plan.is_empty() and plan[0] is Dictionary) \
			else {}
		var manager_id := str(plan_item.get("manager_id", ""))
		state["manager_id"] = manager_id
		var seeded := SeasonBootstrap.seed_save(save, plan)
		if not bool(seeded.get("ok", false)):
			season_errors.append("season seeding failed: %s" % str(seeded.get("error", "")))
		var checks := _season_checks(save, state, slot, old_name, id, cid, clubs, plan_item,
			manager_id, removed, plan)
		season_errors.append_array(checks["errors"])
		state["state_for_constraints"] = checks["excision"]
		state["entry"] = checks["entry"]
		state["read"] = checks["read"]
		season_stage["players"] = int(checks["players"])
		season_stage["manager_id"] = manager_id
		season_stage["search_found"] = bool(checks["search_found"])
	season_stage["club_id"] = id
	season_stage["ok"] = season_errors.is_empty()
	season_stage["errors"] = season_errors
	stages["season"] = season_stage
	state["stages"] = stages
	(state["errors"] as Array).append_array(season_errors)
	return -1


static func _season_checks(save: LeagueSave, state: Dictionary, slot: String, old_name: String,
		id: String, cid: String, clubs: int, plan_item: Dictionary, manager_id: String,
		removed: Array, plan: Array) -> Dictionary:
	var errors: Array = []
	var club: Dictionary = state["club"]
	var identity: Dictionary = club.get("identity", {}) \
		if club.get("identity") is Dictionary else {}
	var tactics: Dictionary = club.get("tactics", {}) \
		if club.get("tactics") is Dictionary else {}
	var club_name := str(identity.get("name", ""))
	save.ensure_open()
	var row := PLDatabase.row("SELECT * FROM club WHERE id = ?;", [slot])
	if row.is_empty():
		errors.append("slot %s is missing from the scratch save" % slot)
	else:
		var expected := {
			"name": club_name,
			"short": str(identity.get("short", "")),
			"abbr": str(identity.get("abbr", "")),
			"formation": str(tactics.get("formation", "")),
			"formation_source": ManagerData.CUSTOM_SOURCE,
		}
		for raw_key in expected:
			var key := str(raw_key)
			if str(row.get(key, "")) != str(expected[key]):
				errors.append("club row %s is '%s', expected '%s'" % [key,
					str(row.get(key, "")), str(expected[key])])
		var colours: Dictionary = club.get("colours", {}) \
			if club.get("colours") is Dictionary else {}
		var shades := CustomClubRewrite.colours(colours)
		for raw_key in ["color", "color_dark", "color_light", "shorts", "gk_color",
				"text_color"]:
			var shade_key := str(raw_key)
			if str(row.get(shade_key, "")) != str(shades.get(shade_key, "")):
				errors.append("club row %s is '%s', expected '%s'" % [shade_key,
					str(row.get(shade_key, "")), str(shades.get(shade_key, ""))])
		var expected_kits := CustomClubRewrite.away_kits_json(colours)
		if str(row.get("away_kits", "")) != expected_kits:
			errors.append("club row away_kits is '%s', expected '%s'"
				% [str(row.get("away_kits", "")), expected_kits])
	var custom_players: Array = club.get("players", []) if club.get("players") is Array else []
	var expected_names := _name_counts(custom_players)
	var actual_rows := PLDatabase.rows(
		"SELECT name FROM player WHERE club_id = ? AND roster = 'senior';", [slot])
	var actual_names := _name_counts(actual_rows)
	if actual_rows.size() != custom_players.size():
		errors.append("slot carries %d senior players, expected %d" % [actual_rows.size(),
			custom_players.size()])
	elif actual_names != expected_names:
		errors.append("the slot's senior player names do not match the custom squad")
	var excision := CustomClubRewrite.snapshot(removed, plan)
	var present: Array = (excision.get("present", []) as Array).duplicate()
	if not present.is_empty():
		errors.append("replaced player rows remain in the save: %s"
			% ", ".join(PackedStringArray(present)))
	var seated := CustomClubStaff.seated(slot)
	if seated == "":
		errors.append("slot %s has no seated manager" % slot)
	elif seated != manager_id:
		errors.append("slot %s is seated by manager %s, expected %s"
			% [slot, seated, manager_id])
	for raw_tie in CustomClubStaff.ties(slot):
		if not raw_tie is Array or (raw_tie as Array).size() < 2 \
				or str((raw_tie as Array)[1]) != manager_id:
			errors.append("slot %s still ties another manager" % slot)
			break
	var finance_expected := CustomClubStature.finances(club, cid, clubs)
	var finance_actual := MarketFinance.club(slot)
	if finance_actual.is_empty():
		errors.append("the scratch save has no finance row for %s" % slot)
	for raw_key in ["cash", "revenue_base", "wage_budget", "reputation"]:
		var key := str(raw_key)
		var actual_value: Variant = finance_actual.get(key)
		if actual_value == null:
			errors.append("finance %s is missing for %s" % [key, slot])
		elif int(actual_value) != int(finance_expected.get(key, 0)):
			errors.append("finance %s is %d, expected %d" % [key, int(actual_value),
				int(finance_expected.get(key, 0))])
	var entry := {}
	var read_after := CustomClubStore.read(id)
	var entries := CustomClubLoadCheck.entries(save)
	if entries.size() != 1 or not entries[0] is Dictionary:
		errors.append("save_meta custom_clubs holds %d entries, expected 1" % entries.size())
	else:
		entry = entries[0]
		if str(entry.get("slot_id", "")) != slot:
			errors.append("save_meta custom_clubs recorded slot '%s', expected '%s'"
				% [str(entry.get("slot_id", "")), slot])
		if str(entry.get("custom_club_id", "")) != id:
			errors.append("save_meta custom_clubs recorded the wrong club id")
		if str(entry.get("club_name", "")) != club_name:
			errors.append("save_meta custom_clubs recorded club name '%s', expected '%s'"
				% [str(entry.get("club_name", "")), club_name])
		if str(entry.get("fingerprint", "")) != str(read_after.get("fingerprint", "")):
			errors.append("save_meta custom_clubs fingerprint does not match the saved club")
	var search_found := false
	EntitySearch.invalidate()
	for raw in EntitySearch.clubs(club_name):
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == slot:
			search_found = true
			break
	if not search_found:
		errors.append("EntitySearch does not find %s at %s" % [club_name, slot])
	if old_name != "" and old_name != club_name:
		for raw in EntitySearch.clubs(old_name):
			if raw is Dictionary and str((raw as Dictionary).get("id", "")) == slot:
				errors.append("EntitySearch still finds %s under the replaced name %s"
					% [slot, old_name])
				break
	return {"errors": errors, "entry": entry, "read": read_after,
		"search_found": search_found, "players": actual_rows.size(),
		"excision": excision}


static func _name_counts(rows: Array) -> Dictionary:
	var out := {}
	for raw in rows:
		var name := ""
		if raw is Dictionary:
			name = str((raw as Dictionary).get("name", ""))
		else:
			name = str(raw)
		out[name] = int(out.get(name, 0)) + 1
	return out


static func _reload_stage(state: Dictionary) -> int:
	var save_path := str(state["save_path"])
	if save_path == "":
		return 1
	var before := _slot_fingerprint(str(state["slot"]))
	var reload_errors: Array = []
	var blocked: Array = []
	var drift: Array = []
	var mutated := false
	LeagueSave.close()
	var reopened: LeagueSave = LeagueSave.open(save_path)
	if reopened == null:
		reload_errors.append("scratch save did not reopen: %s" % LeagueSave.last_error)
	else:
		var checked := CustomClubLoadCheck.run(reopened)
		blocked = (checked.get("blocked", []) as Array).duplicate()
		drift = (checked.get("drift", []) as Array).duplicate()
		if not blocked.is_empty():
			reload_errors.append("reopened save was blocked: %s"
				% CustomClubLoadCheck.message(blocked))
		if not drift.is_empty():
			reload_errors.append("reopened save raised drift for: %s"
				% ", ".join(PackedStringArray(drift)))
		var drift_for := CustomClubLoadCheck.drift_for(reopened)
		if not drift_for.is_empty():
			reload_errors.append("drift_for reported: %s"
				% ", ".join(PackedStringArray(drift_for)))
		var after := _slot_fingerprint(str(state["slot"]))
		mutated = before != after
		if mutated:
			reload_errors.append("reopening the save changed its club or squad rows")
		CustomClubLoadCheck.dismiss(reopened)
	var entry: Dictionary = state["entry"] if state["entry"] is Dictionary else {}
	var read_final := CustomClubStore.read(str(state["id"]))
	var verdict := CustomClubLoadCheck.BLOCKED
	var message := ""
	if entry.is_empty():
		reload_errors.append("the save recorded no custom club entry to reload")
	else:
		verdict = CustomClubLoadCheck.judge(entry, read_final)
		if verdict != CustomClubLoadCheck.CLEAN:
			reload_errors.append("load check verdict is %s, expected clean" % verdict)
		if verdict == CustomClubLoadCheck.BLOCKED:
			var blocked_for := [{
				"club_name": str(entry.get("club_name", "")),
				"path": str(read_final.get("path", "")),
				"reason": CustomClubLoadCheck.reason(read_final),
			}]
			message = CustomClubLoadCheck.message(blocked_for)
	var stages: Dictionary = state["stages"]
	stages["reload"] = {"ok": reload_errors.is_empty(), "errors": reload_errors,
		"blocked": blocked, "drift": drift}
	state["stages"] = stages
	(state["errors"] as Array).append_array(reload_errors)
	if not entry.is_empty():
		state["load_case"] = {"entry": entry, "read": read_final, "verdict": verdict,
			"mutated": mutated, "message": message}
	if blocked.is_empty() and drift.is_empty() and reload_errors.is_empty():
		return -1
	return -1


static func _constraints(state: Dictionary) -> void:
	var id := str(state["id"])
	var cid := str(state["cid"])
	var clubs := int(state["clubs"])
	var club: Dictionary = state["club"]
	var span: Array = state["capacity_span"] if state["capacity_span"] is Array else \
		[CustomClubSchema.MIN_CAPACITY, CustomClubSchema.MAX_CAPACITY]
	var ctx := {
		"custom_clubs": [{"file": "%s.json" % id, "doc": club}],
		"stature_cases": [{
			"club": club,
			"competition_id": cid,
			"clubs": clubs,
			"result": CustomClubStature.finances(club, cid, clubs),
			"academy": CustomClubStature.academy(club),
		}],
		"excision": state.get("state_for_constraints", {}),
		"capacity_range": span,
		"load_cases": [],
	}
	var load_case: Variant = state.get("load_case", {})
	if load_case is Dictionary and not (load_case as Dictionary).is_empty():
		ctx["load_cases"] = [load_case]
	var report := LeagueSetupConstraints.scan("custom_club", ctx)
	state["constraints"] = report
	for raw in report.get("breaches", []):
		var breach: Dictionary = raw
		(state["errors"] as Array).append("%s: %s" % [str(breach.get("id", "")),
			str(breach.get("detail", ""))])


static func _snapshot(store_dir: String, save_dir: String, club_id: String) -> Dictionary:
	var club_path := store_dir.path_join("%s.json" % club_id)
	return {
		"store_files": _file_names(store_dir),
		"save_files": _file_names(save_dir),
		"club_hash": _hash_file(club_path),
	}


static func _snapshots_equal(a: Dictionary, b: Dictionary) -> bool:
	if str(a.get("store_files", [])) != str(b.get("store_files", [])):
		return false
	if str(a.get("save_files", [])) != str(b.get("save_files", [])):
		return false
	return str(a.get("club_hash", "")) == str(b.get("club_hash", ""))


static func _file_names(folder: String) -> Array:
	var absolute := U.globalize(folder)
	var names: Array = []
	if not DirAccess.dir_exists_absolute(absolute):
		return names
	for name in DirAccess.get_files_at(absolute):
		names.append(str(name))
	names.sort()
	return names


static func _hash_file(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return "empty"
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(bytes)
	return context.finish().hex_encode()


static func _slot_fingerprint(slot: String) -> String:
	var club_row := PLDatabase.row("SELECT * FROM club WHERE id = ?;", [slot])
	var rows := PLDatabase.rows("SELECT * FROM player WHERE club_id = ? ORDER BY id;", [slot])
	return CustomClubSchema.fingerprint({"club": club_row, "players": rows})


static func _finish(state: Dictionary, code: int = -1) -> Dictionary:
	var originals: Dictionary = state["originals"]
	LeagueSave.close()
	PLDatabase.reset()
	CustomClubStore.dir = CustomClubStore.DEFAULT_DIR
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLRepository.shared().invalidate()
	EntitySearch.invalidate()
	PLDatabase.invalidate_caches()
	var scratch := str(state["scratch"])
	var keep := bool(state["keep"])
	var removed := false
	if not keep:
		_remove_tree(scratch)
		removed = not DirAccess.dir_exists_absolute(U.globalize(scratch))
	var after := _snapshot(str(originals["store_dir"]), str(originals["save_dir"]),
		str(state["id"]))
	var untouched := _snapshots_equal(state["before"] as Dictionary, after)
	var stages: Dictionary = state["stages"]
	var constraints: Dictionary = state["constraints"] if state["constraints"] is Dictionary \
		else {}
	var all_stages := true
	for key in STAGE_KEYS:
		var stage: Dictionary = stages.get(key, {}) if stages.get(key) is Dictionary else {}
		if not bool(stage.get("ok", false)):
			all_stages = false
	var breaches := int(constraints.get("count", -1)) if not constraints.is_empty() else -1
	var ok := all_stages and breaches == 0 and untouched
	var fields := {
		"stages": stages,
		"constraints": constraints,
		"scratch": {"path": U.globalize(scratch), "removed": removed, "kept": keep},
		"untouched": untouched,
	}
	var errors: Array = (state["errors"] as Array).duplicate()
	var warnings: Array = (state["warnings"] as Array).duplicate()
	var exit_code := code
	if exit_code < 0:
		exit_code = 0 if ok else 1
	return U.reply("verify", ok, fields, errors, warnings, exit_code)


static func _remove_tree(path: String) -> void:
	_remove_tree_abs(U.globalize(path))


static func _remove_tree_abs(absolute: String) -> void:
	if not DirAccess.dir_exists_absolute(absolute):
		return
	for name in DirAccess.get_files_at(absolute):
		DirAccess.remove_absolute(absolute.path_join(str(name)))
	for name in DirAccess.get_directories_at(absolute):
		_remove_tree_abs(absolute.path_join(str(name)))
	DirAccess.remove_absolute(absolute)
