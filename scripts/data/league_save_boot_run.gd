class_name LeagueSaveBootRun
extends RefCounted


const COPY_CHUNK := 4194304


static func begin(name: String, rules: Dictionary, seed: int = 0,
		competitions: Array = ["PL"], status: String = "in_progress",
		full: Variant = null) -> Dictionary:
	var state := {"name": name, "rules": rules, "seed": seed, "competitions": competitions,
		"status": status, "full": full, "phase": "copy", "ok": true, "error": "",
		"done": false, "error_path": "", "save": null, "offset": 0, "size": 0, "src": null,
		"dst": null, "migrate": null}
	if not FileAccess.file_exists(PLDatabase.SEED_PATH):
		state["ok"] = false
		state["err"] = "the shipped seed is missing"
		state["done"] = true
		state["phase"] = "done"
		return state
	var save := LeagueSave.new()
	save.slug = LeagueSaveCatalog.unique_slug(name)
	save.path = LeagueSave.dir.path_join(save.slug + LeagueSave.EXT)
	state["save"] = save
	DirAccess.make_dir_recursive_absolute(LeagueSave.dir)
	return state


static func step(state: Dictionary, budget_usec: int = 8000) -> bool:
	if bool(state.get("done", false)):
		return true
	var phase := str(state["phase"])
	if phase == "copy":
		if not _copy(state, budget_usec):
			return false
		state["phase"] = "migrate"
		state["migrate"] = LeagueSaveMigrateRun.begin()
		return false
	if phase == "migrate":
		var mig: Dictionary = state["migrate"]
		if not LeagueSaveMigrateRun.step(mig, budget_usec):
			return false
		state["migrate"] = null
		if not bool(mig.get("ok", true)):
			state["ok"] = false
			state["err"] = str(mig.get("error", "the save could not be prepared"))
			state["phase"] = "done"
			state["done"] = true
			return true
		state["phase"] = "meta"
		return false
	if phase == "meta":
		_write_meta(state)
		state["phase"] = "done"
		state["done"] = true
		return true
	state["done"] = true
	return true


static func _copy(state: Dictionary, budget_usec: int) -> bool:
	var save: LeagueSave = state["save"]
	if state["src"] == null:
		var src := FileAccess.open(PLDatabase.SEED_PATH, FileAccess.READ)
		var size := src.get_length() if src != null else 0
		var dst := FileAccess.open(save.path, FileAccess.WRITE)
		if src == null or dst == null or size <= 0:
			if src != null:
				src.close()
			if dst != null:
				dst.close()
			_fail(state, "cannot write %s" % save.path)
			return true
		state["src"] = src
		state["dst"] = dst
		state["size"] = size
		state["offset"] = 0
	var started := Time.get_ticks_usec()
	var offset := int(state["offset"])
	var size := int(state["size"])
	var src: FileAccess = state["src"]
	var dst: FileAccess = state["dst"]
	while offset < size:
		var chunk := mini(COPY_CHUNK, size - offset)
		var buf := src.get_buffer(chunk)
		if buf.is_empty():
			_fail(state, "cannot write %s" % save.path)
			return true
		dst.store_buffer(buf)
		offset += buf.size()
		if budget_usec >= 0 and Time.get_ticks_usec() - started >= budget_usec:
			break
	state["offset"] = offset
	if offset < size:
		return false
	src.close()
	dst.close()
	state["src"] = null
	state["dst"] = null
	if not PLDatabase.open_path(save.path):
		_fail(state, "cannot open %s" % save.path)
		return true
	return true


static func _fail(state: Dictionary, message: String) -> void:
	state["ok"] = false
	state["err"] = message
	state["phase"] = "done"
	state["done"] = true
	var save: Variant = state.get("save")
	if state["src"] != null:
		(state["src"] as FileAccess).close()
		state["src"] = null
	if state["dst"] != null:
		(state["dst"] as FileAccess).close()
		state["dst"] = null
	if save is LeagueSave:
		LeagueSaveBoot.discard((save as LeagueSave).path)


static func _write_meta(state: Dictionary) -> void:
	var save: LeagueSave = state["save"]
	var name := str(state["name"])
	var rules: Dictionary = state["rules"]
	var seed := int(state["seed"])
	var competitions: Array = state["competitions"]
	var status := str(state["status"])
	PLDatabase.transaction("BEGIN TRANSACTION;")
	save.meta = {}
	save.put_meta("name", name.strip_edges() if name.strip_edges() != "" else "New League")
	save.put_meta("created_at", Time.get_datetime_string_from_system(true, true))
	save.put_meta("status", status)
	save.put_meta("seed", str(seed))
	save.put_meta("matchday", "1")
	save.put_meta("db_version", str(LeagueSave.SCHEMA_VERSION))
	save.put_meta("season_index", "0")
	save.actives = LeagueSaveSchema.valid(competitions)
	save.put_meta("competitions", ",".join(PackedStringArray(save.actives)))
	var full_raw: Variant = state.get("full", null)
	var full_set := {}
	if full_raw is Array:
		for raw in (full_raw as Array):
			full_set[str(raw)] = true
	var details: Dictionary = {}
	var comp_rows: Array = []
	for i in range(save.actives.size()):
		var cid := str(save.actives[i])
		var detail := "full"
		if full_raw is Array and not full_set.has(cid):
			detail = "fast"
		details[cid] = detail
		comp_rows.append([cid, 1, i, detail])
	if not comp_rows.is_empty():
		PLDatabase.insert_many("save_competition",
			["competition_id", "active", "position", "detail"], comp_rows, "REPLACE")
	save.load_details({"actives": save.actives.duplicate(), "detail": details, "pending": {}})
	var primary_rules := LeagueSaveBoot._rules_for_input(rules,
		str(save.actives[0]) if not save.actives.is_empty() else "PL")
	save.put_meta("calendar_mode", str(primary_rules["calendar_mode"]))
	for cid in save.actives:
		LeagueRules.write(str(cid), LeagueSaveBoot._rules_for_input(rules, str(cid)))
	save.rules_by = LeagueRules.read_all()
	save.rules = save.rules_by.get(str(save.actives[0]), primary_rules)
	var season := PLDatabase.row("SELECT value FROM metadata WHERE key = 'season_label';")
	save.put_meta("season_label", str(season.get("value", "")))
	PLDatabase.transaction("COMMIT;")
	PLRepository.shared().invalidate()
