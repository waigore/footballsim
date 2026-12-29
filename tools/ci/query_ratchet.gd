extends SceneTree

const SEED := 1200
const COMPETITIONS := ["PL", "LL", "BSA"]
const STORE := "tools/arch/query_ratchet.json"
const PINNED := "pinned"
const MAX := "max"
const MAX_JULY := "max_july"
const MAX_JANUARY := "max_january"
const CATCHUP_QUERY_CAP := 500

var save_dir := "user://query_ratchet_saves_%d" % OS.get_process_id()
var cache_dir := "user://query_ratchet_cache_%d" % OS.get_process_id()
var out_path := ""
var store_path := STORE
var write_candidate := ""
var trace_path := ""
var cases: Array = []


func _initialize() -> void:
	_parse_args()
	_dir(save_dir)
	_dir(cache_dir)
	LeagueSave.dir = save_dir
	PLDatabase.cache_dir = cache_dir
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	var measured := {}
	for name in [PINNED, MAX, MAX_JULY, MAX_JANUARY]:
		measured[name] = _measure(name)
	var doc := {"cases": measured}
	_write(out_path, doc)
	for name in [PINNED, MAX, MAX_JULY, MAX_JANUARY]:
		_report(name, measured[name])
	var ok := _check(doc)
	if write_candidate != "":
		_write(write_candidate, _candidate(measured))
	_teardown()
	quit(0 if ok else 1)


func _parse_args() -> void:
	for arg in OS.get_cmdline_user_args():
		var text := str(arg)
		if text.begins_with("--out="):
			out_path = text.substr(6)
		elif text.begins_with("--store="):
			store_path = text.substr(8)
		elif text.begins_with("--write-candidate="):
			write_candidate = text.substr(18)
		elif text.begins_with("--trace="):
			trace_path = text.substr(8)
	if out_path == "":
		out_path = ".gd-tools/query_ratchet_measured.json"


func _measure(case_name: String) -> Dictionary:
	var wanted: Array = COMPETITIONS.duplicate()
	var full := case_name in [MAX, MAX_JULY, MAX_JANUARY]
	if full:
		wanted = ActiveCompetitions.active_ids()
	var epoch := ""
	if case_name == MAX_JULY:
		epoch = "europe"
	elif case_name == MAX_JANUARY:
		epoch = "south_america"
	var countries: Array = LeagueCup.countries()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	PLDatabase.trace_log.clear()
	PLDatabase.query_count = 0
	PLDatabase.trace_enabled = true
	FixtureScheduler.apply_calls = 0
	FixturesConstraints.scan_calls = 0
	LeagueInterest.resync_calls = 0
	var started := Time.get_ticks_msec()
	var job := LeagueSeasonBoot.begin_create("Query Ratchet %s" % case_name, "generated", "",
		SEED, wanted, not countries.is_empty(), countries, true, true, epoch)
	while not job.finished():
		job.step(LeagueBusyJob.BUDGET_USEC)
	var catch_queries := int(SeasonMidseasonCatchup.last_summary.get("queries", 0))
	var season: LeagueSeason = job.result if not job.failed else null
	var wall := Time.get_ticks_msec() - started
	var out := {
		"seed": SEED, "competitions": wanted.size() if full else wanted,
		"queries": PLDatabase.query_count, "wall_ms": float(wall),
		"apply_calls": FixtureScheduler.apply_calls,
		"scan_calls": FixturesConstraints.scan_calls,
		"resync_calls": LeagueInterest.resync_calls,
	}
	if epoch != "":
		out["catchup_queries"] = catch_queries
	if season == null:
		out["failed"] = true
		return out
	if trace_path != "":
		_write("%s.%s.json" % [trace_path.get_basename(), case_name], _trace_counts())
	var clubs := int(PLDatabase.row("SELECT COUNT(*) AS n FROM club;").get("n", 0))
	out["clubs"] = clubs
	out["players"] = int(PLDatabase.row("SELECT COUNT(*) AS n FROM player;").get("n", 0))
	out["queries_per_club"] = _density(int(out["queries"]), clubs)
	out["queries_per_competition"] = _density(int(out["queries"]),
		int((season.save.actives as Array).size()))
	season.close()
	return out


func _trace_counts() -> Dictionary:
	var out := {}
	for sql in PLDatabase.trace_log:
		var key := _normalize(str(sql))
		out[key] = int(out.get(key, 0)) + 1
	var pairs: Array = []
	for key in out:
		pairs.append({"sql": key, "n": int(out[key])})
	pairs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["n"]) > int(b["n"]))
	return {"total": PLDatabase.trace_log.size(), "queries": pairs}


func _normalize(sql: String) -> String:
	var text := sql.strip_edges().replace("\n", " ").replace("\t", " ")
	while text.find("  ") >= 0:
		text = text.replace("  ", " ")
	return text.substr(0, 110)


func _density(queries: int, units: int) -> float:
	if units <= 0:
		return 0.0
	return snappedf(float(queries) / float(units), 0.01)


func _report(case_name: String, doc: Dictionary) -> void:
	print(("%s queries=%d per_club=%.2f per_competition=%.2f wall=%.0fms clubs=%d "
		+ "competitions=%s apply=%d scan=%d resync=%d catchup=%d") % [
			case_name, int(doc.get("queries", 0)), float(doc.get("queries_per_club", 0.0)),
			float(doc.get("queries_per_competition", 0.0)), float(doc.get("wall_ms", 0.0)),
			int(doc.get("clubs", 0)), str(doc.get("competitions", "")),
			int(doc.get("apply_calls", 0)), int(doc.get("scan_calls", 0)),
			int(doc.get("resync_calls", 0)), int(doc.get("catchup_queries", 0))])


func _check(doc: Dictionary) -> bool:
	var stored := _load_store()
	var failures: Array = []
	var measured: Dictionary = doc["cases"]
	if stored.is_empty():
		print("RATCHET no store at %s; run with --write-candidate" % store_path)
		return _all_created(measured, failures)
	for case_name in measured:
		if bool((measured[case_name] as Dictionary).get("failed", false)):
			failures.append("%s did not create the pinned season" % case_name)
			continue
		var ceiling: Dictionary = stored.get(case_name, {})
		if measured[case_name].has("catchup_queries"):
			var catch_got := int(measured[case_name]["catchup_queries"])
			if catch_got > CATCHUP_QUERY_CAP:
				failures.append("%s catch-up ran %d queries over the %d cap" % [
					case_name, catch_got, CATCHUP_QUERY_CAP])
			if ceiling.has("catchup_queries") and catch_got > int(ceiling["catchup_queries"]):
				failures.append("%s catchup_queries measured %d over the %d ceiling" % [
					case_name, catch_got, int(ceiling["catchup_queries"])])
		for key in ["queries_per_club", "queries_per_competition"]:
			if not ceiling.has(key):
				continue
			var got := float(measured[case_name][key])
			var max_allowed := float(ceiling[key])
			if got > max_allowed:
				failures.append("%s %s measured %.2f over the %.2f ceiling" % [
					case_name, key, got, max_allowed])
	if not failures.is_empty():
		for line in failures:
			printerr("RATCHET FAIL " + str(line))
		return false
	print("RATCHET OK within the stored density ceilings")
	return true


func _all_created(measured: Dictionary, failures: Array) -> bool:
	for case_name in measured:
		if bool((measured[case_name] as Dictionary).get("failed", false)):
			failures.append("%s did not create the pinned season" % case_name)
	if not failures.is_empty():
		for line in failures:
			printerr("RATCHET FAIL " + str(line))
		return false
	return true


func _candidate(measured: Dictionary) -> Dictionary:
	var cases_out := {}
	for case_name in measured:
		var doc: Dictionary = measured[case_name]
		if bool(doc.get("failed", false)):
			continue
		cases_out[case_name] = {
			"seed": SEED,
			"competitions": doc.get("competitions", 0),
			"queries": int(ceilf(_headroom(float(doc["queries"])))),
			"queries_per_club": snappedf(_headroom(float(doc["queries_per_club"])), 0.01),
			"queries_per_competition": snappedf(
				_headroom(float(doc["queries_per_competition"])), 0.01),
		}
		if doc.has("catchup_queries"):
			cases_out[case_name]["catchup_queries"] = mini(
				CATCHUP_QUERY_CAP, int(ceilf(_headroom(float(doc["catchup_queries"])))))
	return {
		"_note": "Season-create query density per club and per competition. Ratchet only "
			+ "falls; a raise needs a cited Design Record.",
		"cases": cases_out,
	}


func _headroom(value: float) -> float:
	return maxf(value + 10.0, value * 1.05)


func _load_store() -> Dictionary:
	if not FileAccess.file_exists(store_path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(store_path))
	return parsed if parsed is Dictionary else {}


func _write(path: String, doc: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var out := FileAccess.open(path, FileAccess.WRITE)
	if out == null:
		printerr("RATCHET cannot write %s" % path)
		return
	out.store_string(JSON.stringify(doc, "  ", true) + "\n")
	out.close()


func _dir(path: String) -> void:
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(path)):
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path))


func _teardown() -> void:
	LeagueSave.close()
	PLDatabase.reset()
	PLDatabase.trace_enabled = false
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	for folder in [save_dir, cache_dir]:
		if not DirAccess.dir_exists_absolute(folder):
			continue
		for name in DirAccess.get_files_at(folder):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(folder.path_join(name)))
