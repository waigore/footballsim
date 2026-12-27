extends GdToolsTest

const Core = preload("res://tools/custom_club/core.gd")
const Preview = preload("res://tools/custom_club/preview.gd")
const SAVE_DIR := "user://custom_club_cli_saves"
const CACHE_DIR := "user://custom_club_cli_cache"
const PREDICATES := ["C-SETUP-06", "C-SETUP-07", "C-SETUP-09", "C-SETUP-10"]

var store_dir := ""
var draft_dir := ""


func before_all() -> void:
	TestCustomClubFixture.use_dir(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SAVE_DIR))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CACHE_DIR))
	store_dir = TestScratch.new_dir("custom_club_cli_store")
	draft_dir = TestScratch.new_dir("custom_club_cli_drafts")
	CustomClubStore.dir = store_dir
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func after_all() -> void:
	TestCustomClubFixture.close_current()
	PLDatabase.reset()
	CustomClubStore.dir = CustomClubStore.DEFAULT_DIR
	TestCustomClubFixture.reset_dir()
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.invalidate_caches()
	TestCustomClubFixture.invalidate_repository()
	EntitySearch.invalidate()
	TestScratch.release(store_dir)
	TestScratch.release(draft_dir)


func before_each() -> void:
	TestCustomClubFixture.close_current()
	PLDatabase.reset()
	CustomClubStore.dir = store_dir
	TestCustomClubFixture.use_dir(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	PLDatabase.invalidate_caches()
	TestCustomClubFixture.invalidate_repository()
	EntitySearch.invalidate()
	TestScratch.clear(store_dir)
	for name in DirAccess.get_files_at(SAVE_DIR):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_DIR.path_join(name)))
	for name in DirAccess.get_files_at(draft_dir):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(draft_dir.path_join(name)))


func _point() -> void:
	CustomClubStore.dir = store_dir
	TestCustomClubFixture.use_dir(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	PLDatabase.invalidate_caches()
	TestCustomClubFixture.invalidate_repository()
	EntitySearch.invalidate()


func _args(verb: String, parts: Dictionary) -> Array:
	var out: Array = [verb]
	for raw_key in parts:
		var key := str(raw_key)
		var value: Variant = parts[raw_key]
		if value is bool:
			if bool(value):
				out.append("--" + key)
		elif value is Array:
			for item in (value as Array):
				out.append("--" + key)
				out.append(str(item))
		else:
			out.append("--" + key)
			out.append(str(value))
	return out


func _run(args: Array) -> Dictionary:
	return Core.execute(PackedStringArray(args))


func _ok(args: Array, label: String = "") -> Dictionary:
	var outcome := _run(args)
	var result: Dictionary = outcome["result"]
	assert_eq(int(outcome.get("exit", -1)), 0, "%s expected exit 0: %s" % [label, str(result)])
	assert_true(bool(result.get("ok", false)), "%s expected ok: %s" % [label, str(result)])
	assert_true(result.get("errors") is Array, "%s missing errors envelope" % label)
	assert_true(result.get("warnings") is Array, "%s missing warnings envelope" % label)
	return result


func _expect(args: Array, code: int, label: String = "") -> Dictionary:
	var outcome := _run(args)
	var result: Dictionary = outcome["result"]
	assert_eq(int(outcome.get("exit", -1)), code, "%s expected exit %d: %s" % [label, code,
		str(result)])
	assert_true(result.has("ok") and result.has("verb") and result.has("errors")
		and result.has("warnings"), "%s envelope keys missing: %s" % [label, str(result)])
	assert_false(bool(result.get("ok", true)), "%s expected ok false: %s" % [label, str(result)])
	assert_true((result.get("errors", []) as Array).size() >= 1,
		"%s expected at least one error: %s" % [label, str(result)])
	return result


func _draft(name: String) -> String:
	return draft_dir.path_join(name + ".json")


func _read_json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	assert_true(parsed is Dictionary, "JSON did not parse: %s" % path)
	return parsed as Dictionary


func _create(name: String, extra: Array = []) -> Dictionary:
	var args: Array = ["init", "--draft", _draft(name), "--name", name, "--stature", "modest",
		"--nation", "ENG", "--seed", "17"]
	args.append_array(extra)
	return _ok(args, "create " + name)


func _save_valid(name: String) -> Dictionary:
	_create(name)
	return _ok(["save", "--draft", _draft(name)], "save " + name)


func _breach_ids(report: Dictionary) -> Array:
	var ids: Array = []
	for raw in report.get("breaches", []):
		if raw is Dictionary:
			ids.append(str((raw as Dictionary).get("id", "")))
	return ids


func _assert_verify_formal(outcome: Dictionary, label: String) -> void:
	var out: Dictionary = outcome["result"]
	assert_eq(int(outcome.get("exit", -1)), 0, "%s verify exit failed: %s"
		% [label, str(out.get("errors", []))])
	assert_true(bool(out.get("ok", false)), "%s verify not ok: %s" % [label, str(out)])
	var stages: Dictionary = out["stages"]
	for key in ["store", "editor", "season", "reload"]:
		assert_true(stages.has(key), "%s missing stage %s" % [label, key])
		assert_true(bool((stages[key] as Dictionary).get("ok", false)),
			"%s stage %s failed: %s" % [label, key, str(stages[key])])
	assert_eq(int(stages["editor"]["steps_checked"]), 9)
	var constraints: Dictionary = out["constraints"]
	for key in ["ok", "scope", "checked", "deferred", "total", "breaches", "count"]:
		assert_true(constraints.has(key), "%s constraints missing %s" % [label, key])
	assert_true(bool(constraints["ok"]), "%s constraints not ok: %s" % [label, str(constraints)])
	assert_eq(int(constraints["count"]), 0, "%s breaches: %s" % [label, str(constraints["breaches"])])
	var ids := _breach_ids(constraints)
	for predicate in PREDICATES:
		assert_false(ids.has(predicate), "%s breached %s: %s" % [label, predicate, str(ids)])
	assert_true(bool(out.get("untouched", false)), "%s real store/saves changed" % label)
	var scratch: Dictionary = out["scratch"]
	assert_false(bool(scratch.get("kept", true)), "%s scratch kept unexpectedly" % label)
	assert_true(bool(scratch.get("removed", false)), "%s scratch not removed" % label)
	assert_false(DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(
		str(scratch.get("path", "")))), "%s scratch folder still exists" % label)
	assert_eq(CustomClubStore.dir, CustomClubStore.DEFAULT_DIR,
		"%s CustomClubStore.dir not restored" % label)
	assert_eq(TestCustomClubFixture.save_dir(), TestCustomClubFixture.default_save_dir(),
		"%s LeagueSave.dir not restored" % label)
	assert_eq(PLDatabase.cache_dir, PLDatabase.CACHE_DIR,
		"%s PLDatabase.cache_dir not restored" % label)
	_point()


func _q(text: String) -> String:
	return "'" + text.replace("'", "'\\''") + "'"


func _sh(script: String, env: Dictionary = {}) -> Dictionary:
	var tag := "%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var out_path := ProjectSettings.globalize_path("user://custom_club_cli_sh_out_%s.txt" % tag)
	var err_path := ProjectSettings.globalize_path("user://custom_club_cli_sh_err_%s.txt" % tag)
	var parts: Array = ["set +e"]
	for raw_key in env:
		parts.append("export %s=%s" % [str(raw_key), _q(str(env[raw_key]))])
	parts.append("%s > %s 2> %s" % [script, _q(out_path), _q(err_path)])
	var code := OS.execute("bash", ["-c", "; ".join(PackedStringArray(parts))])
	var stdout := ""
	var stderr := ""
	if FileAccess.file_exists(out_path):
		stdout = FileAccess.get_file_as_string(out_path)
		DirAccess.remove_absolute(out_path)
	if FileAccess.file_exists(err_path):
		stderr = FileAccess.get_file_as_string(err_path)
		DirAccess.remove_absolute(err_path)
	return {"exit": code, "stdout": stdout, "stderr": stderr}


func test_shell_contract_stdout_exit_codes_and_auto_import() -> void:
	var root := ProjectSettings.globalize_path("res://").trim_suffix("/")
	var real := _sh("cd %s && tools/custom_club/club_tool.sh catalog" % _q(root))
	assert_eq(int(real["exit"]), 0, "catalog launcher failed: %s" % str(real["stderr"]))
	var text := str(real["stdout"]).strip_edges()
	var lines := text.split("\n", false)
	assert_eq(lines.size(), 1, "stdout must be one JSON object: %s" % text)
	var parsed: Variant = JSON.parse_string(text)
	assert_true(parsed is Dictionary, "stdout is not JSON: %s" % text)
	assert_true(bool((parsed as Dictionary).get("ok", false)), str(parsed))
	assert_eq(str((parsed as Dictionary).get("verb", "")), "catalog")
	assert_true((parsed as Dictionary).get("errors") is Array)
	assert_true((parsed as Dictionary).get("warnings") is Array)
	var missing := _sh("cd %s && tools/custom_club/club_tool.sh catalog" % _q(root),
		{"GODOT_BIN": "/nonexistent/godot-club-tool-test"})
	assert_eq(int(missing["exit"]), 127, "missing Godot should exit 127")
	assert_eq(str(missing["stdout"]).strip_edges(), "", "missing Godot must not print JSON")
	assert_true(str(missing["stderr"]).contains("Godot not found"), str(missing["stderr"]))
	var fake_root := TestScratch.new_dir("custom_club_cli_fake_root")
	var fake_abs := ProjectSettings.globalize_path(fake_root)
	DirAccess.make_dir_recursive_absolute(fake_abs.path_join("tools/custom_club"))
	DirAccess.make_dir_recursive_absolute(fake_abs.path_join("scripts"))
	DirAccess.make_dir_recursive_absolute(fake_abs.path_join(".godot"))
	var launcher_bytes := FileAccess.get_file_as_bytes("res://tools/custom_club/club_tool.sh")
	var launcher_path := fake_abs.path_join("tools/custom_club/club_tool.sh")
	var writer := FileAccess.open(launcher_path, FileAccess.WRITE)
	writer.store_buffer(launcher_bytes)
	writer.close()
	var dummy := FileAccess.open(fake_abs.path_join("scripts/sample.gd"), FileAccess.WRITE)
	dummy.store_string("extends RefCounted\n")
	dummy.close()
	var dummy_cli := FileAccess.open(fake_abs.path_join("tools/custom_club/cli.gd"), FileAccess.WRITE)
	dummy_cli.store_string("extends SceneTree\n")
	dummy_cli.close()
	var log_path := fake_abs.path_join("fake-godot.log")
	var fake_script := fake_abs.path_join("fake_godot.sh")
	var fake := FileAccess.open(fake_script, FileAccess.WRITE)
	fake.store_string("#!/usr/bin/env bash\n"
		+ "printf '%s\\n' \"$*\" >> \"$FAKE_GM_LOG\"\n"
		+ "if [[ \" $* \" == *\" --import \"* ]]; then\n"
		+ "  printf 'import-banner\\n'\n"
		+ "  exit \"${FAKE_IMPORT_EXIT:-0}\"\n"
		+ "fi\n"
		+ "printf 'Godot banner\\n'\n"
		+ "if [[ \"${FAKE_SENTINEL:-1}\" == \"1\" ]]; then\n"
		+ "  printf 'CLUB_TOOL_JSON {\"ok\":true,\"verb\":\"catalog\",\"errors\":[],\"warnings\":[],\"data\":{}}\\n'\n"
		+ "fi\n"
		+ "exit \"${FAKE_RUN_EXIT:-0}\"\n")
	fake.close()
	_sh("chmod +x %s %s" % [_q(launcher_path), _q(fake_script)])
	var env := {"GODOT_BIN": fake_script, "FAKE_GM_LOG": log_path, "FAKE_IMPORT_EXIT": "0",
		"FAKE_RUN_EXIT": "0", "FAKE_SENTINEL": "1"}
	var first := _sh("cd %s && tools/custom_club/club_tool.sh catalog" % _q(fake_abs), env)
	assert_eq(int(first["exit"]), 0, str(first))
	assert_eq(str(first["stdout"]).strip_edges(),
		"{\"ok\":true,\"verb\":\"catalog\",\"errors\":[],\"warnings\":[],\"data\":{}}")
	assert_true(str(first["stderr"]).contains("Godot banner"), str(first["stderr"]))
	var log_text := FileAccess.get_file_as_string(log_path)
	var calls := log_text.strip_edges().split("\n", false)
	assert_eq(calls.size(), 2, "expected import then script call: %s" % log_text)
	assert_true(str(calls[0]).contains("--import") and str(calls[0]).contains("--quit"),
		str(calls[0]))
	assert_true(str(calls[1]).contains("--script res://tools/custom_club/cli.gd"), str(calls[1]))
	var cache := fake_abs.path_join(".godot/global_script_class_cache.cfg")
	var cache_writer := FileAccess.open(cache, FileAccess.WRITE)
	cache_writer.store_string("cache\n")
	cache_writer.close()
	var newer := FileAccess.open(fake_abs.path_join("tools/newer.gd"), FileAccess.WRITE)
	newer.store_string("extends RefCounted\n")
	newer.close()
	_sh("touch -t 200001010000 %s" % _q(cache))
	var log_writer := FileAccess.open(log_path, FileAccess.WRITE)
	log_writer.store_string("")
	log_writer.close()
	var stale := _sh("cd %s && tools/custom_club/club_tool.sh catalog" % _q(fake_abs), env)
	assert_eq(int(stale["exit"]), 0, str(stale))
	var stale_log := FileAccess.get_file_as_string(log_path)
	assert_eq(stale_log.strip_edges().split("\n", false).size(), 2,
		"stale cache from tools/ should re-import: %s" % stale_log)
	var fail_env := env.duplicate()
	fail_env["FAKE_IMPORT_EXIT"] = "1"
	var import_failed := _sh("cd %s && tools/custom_club/club_tool.sh catalog" % _q(fake_abs),
		fail_env)
	assert_eq(int(import_failed["exit"]), 1, str(import_failed))
	assert_eq(str(import_failed["stdout"]).strip_edges(), "")
	assert_true(str(import_failed["stderr"]).contains("import-banner"),
		str(import_failed["stderr"]))
	_sh("touch %s" % _q(cache))
	var no_sentinel_env := env.duplicate()
	no_sentinel_env["FAKE_SENTINEL"] = "0"
	var no_sentinel := _sh("cd %s && tools/custom_club/club_tool.sh catalog" % _q(fake_abs),
		no_sentinel_env)
	assert_eq(int(no_sentinel["exit"]), 1, str(no_sentinel))
	var fallback: Variant = JSON.parse_string(str(no_sentinel["stdout"]).strip_edges())
	assert_true(fallback is Dictionary, str(no_sentinel))
	assert_false(bool((fallback as Dictionary).get("ok", true)), str(fallback))
	assert_eq(str((fallback as Dictionary).get("verb", "")), "catalog")
	assert_true(str((fallback as Dictionary).get("errors", [])).contains("produced no result"),
		str(fallback))
	TestScratch.release(fake_root)


func test_catalog_lists_nations_substats_and_enums() -> void:
	var out := _ok(["catalog"], "catalog")
	var data: Dictionary = out["data"]
	var stature_ids := {}
	for raw in data["statures"]:
		stature_ids[str((raw as Dictionary)["id"])] = true
	assert_true(stature_ids.has("minnow") and stature_ids.has("giant") and stature_ids.has(
		"established"), str(stature_ids))
	var found_433 := false
	for raw in data["formations"]:
		var row: Dictionary = raw
		if str(row["id"]) == "4-3-3":
			found_433 = true
			assert_eq((row["roles"] as Array).size(), 11)
			assert_true((row["roles"] as Array).has("GK") and (row["roles"] as Array).has("ST"))
	assert_true(found_433, "4-3-3 missing")
	assert_eq(str(data["canonical_roles"]), str(Formations.CANONICAL_ROLES))
	assert_eq(str(data["default_formation"]), Formations.DEFAULT_FORMATION)
	assert_eq(str(data["default_preset"]), CustomClubPresets.DEFAULT_PRESET)
	var preset_ids: Array = []
	for raw in data["presets"]:
		var row: Dictionary = raw
		preset_ids.append(str(row["id"]))
		assert_true(row.has("label") and row.has("formation") and row.has("style"))
		assert_eq(str(row["style"]), str(CustomClubPresets.style(str(row["id"]))))
	assert_eq(str(preset_ids), str(CustomClubPresets.ORDER))
	assert_eq(str(data["patterns"]), str(CustomClubSchema.PATTERNS))
	assert_eq(str(data["mentalities"]), str(CustomClubSchema.MENTALITIES))
	assert_eq(str(data["levers"]), str(CustomClubSchema.LEVERS))
	assert_eq(str(data["press_triggers"]), str(CustomClubSchema.PRESS_TRIGGERS))
	assert_eq(str(data["markings"]), str(CustomClubSchema.MARKINGS))
	assert_eq(str(data["style_keys"]), str(CustomClubSchema.STYLE_KEYS))
	assert_eq(str(data["personality_keys"]), str(CustomClubSchema.PERSONALITY_KEYS))
	assert_eq(str(data["academy_keys"]), str(CustomClubSchema.ACADEMY_KEYS))
	assert_eq(str(data["finance_keys"]), str(CustomClubSchema.FINANCE_KEYS))
	assert_eq((data["sub_stat_keys"] as Array).size(), 34)
	assert_eq(str(data["sub_stat_keys"]), str(FCRatings.sub_stat_keys()))
	var limits: Dictionary = data["limits"]
	assert_eq(int(limits["min_capacity"]), 400)
	assert_eq(int(limits["max_capacity"]), 120000)
	assert_eq(int(limits["min_players"]), 18)
	assert_eq(int(limits["max_players"]), 35)
	assert_eq(int(limits["min_keepers"]), 2)
	assert_eq(int(limits["min_age"]), 16)
	assert_eq(int(limits["max_age"]), 42)
	assert_eq(int(limits["min_height"]), 160)
	assert_eq(int(limits["max_height"]), 210)
	assert_eq(int(limits["max_away_kits"]), 3)
	assert_eq(str(limits["abbr_pattern"]), CustomClubSchema.ABBR_PATTERN)
	assert_eq(str(limits["uuid_pattern"]), CustomClubSchema.UUID_PATTERN)
	assert_eq((data["coded_codes"] as Array).size(), 169)
	var stateless := 0
	for raw in data["nations"]:
		var row: Dictionary = raw
		assert_true(row.has("code") and row.has("name") and row.has("display"))
		if str(row["code"]) == "":
			stateless += 1
			assert_eq(str(row["name"]), "Stateless")
	assert_eq(stateless, 1)
	assert_true((data["coded_codes"] as Array).has("ENG"))
	assert_true((data["coded_codes"] as Array).has("BRA"))
	var competition_ids: Array = []
	for raw in data["competitions"]:
		var row: Dictionary = raw
		competition_ids.append(str(row["id"]))
		assert_true(row.has("name") and row.has("short_name") and row.has("country")
			and row.has("clubs"))
		if str(row["id"]) == "PL":
			assert_eq(int(row["clubs"]), 20)
	assert_true(competition_ids.has("PL") and competition_ids.has("LL"))
	assert_true((data["palette_swatches"] as Array).size() >= 16)
	assert_true((data["palette_swatches"] as Array).has("#c8102e"))
	var taken: Dictionary = data["taken"]
	assert_true((taken["names"] as Array).size() > 0)
	assert_true((taken["abbrs"] as Array).size() > 0)
	assert_true((taken["names"] as Array).has("Arsenal"), str(taken["names"].slice(0, 5)))


func test_envelope_and_exit_codes_for_every_verb() -> void:
	var created := _create("Envelope FC")
	assert_true(created.has("draft") and created.has("club_id") and created.has("valid")
		and created.has("summary"), str(created))
	var path := _draft("Envelope FC")
	_ok(["list"], "list")
	_ok(["update", "--draft", path, "--set", "identity.nickname=Env"], "update")
	_ok(["squad", "--draft", path, "--regenerate", "--seed", "3"], "squad")
	_ok(["preview", "--draft", path], "preview")
	_ok(["validate", "--draft", path], "validate")
	_ok(["save", "--draft", path, "--dry-run"], "save dry-run")
	var saved := _ok(["save", "--draft", path], "save")
	var id := str(saved["id"])
	_ok(["verify", "--id", id], "verify")
	_point()
	_expect(["bogus"], 2, "unknown verb")
	_expect([], 2, "missing verb")
	_expect(["catalog", "--nope", "1"], 2, "unknown flag")
	_expect(["preview", "--draft"], 2, "missing flag value")
	_expect(["update", "--draft", _draft("missing.json")], 3, "missing draft")
	_expect(["preview", "--draft", _draft("missing.json")], 3, "preview missing draft")
	_expect(["init", "--edit", "11111111-1111-4111-8111-111111111111", "--clone",
		"22222222-2222-4222-8222-222222222222"], 2, "mutually exclusive init")
	_expect(["init", "--edit", "11111111-1111-4111-8111-111111111111"], 3, "edit missing")
	_expect(["init", "--clone", "11111111-1111-4111-8111-111111111111"], 3, "clone missing")
	_expect(["init", "--draft", _draft("bad_stature.json"), "--stature", "nonsense"], 1,
		"unknown stature")
	_expect(["init", "--draft", _draft("bad_nation.json"), "--nation", "ZZZ"], 1,
		"unknown nation")
	_expect(["init", "--draft", _draft("bad_id.json"), "--id", "not-a-uuid"], 1,
		"invalid id")
	var draft := _create("Codes FC")
	var cpath := _draft("Codes FC")
	_expect(["update", "--draft", cpath], 2, "no update flags")
	_expect(["update", "--draft", cpath, "--json", "{bad"], 2, "bad json")
	_expect(["update", "--draft", cpath, "--json", "[1]"], 2, "json not object")
	_expect(["update", "--draft", cpath, "--set", "bogus.value=1"], 2, "unknown top path")
	_expect(["update", "--draft", cpath, "--set", "identity.name"], 2, "set without equals")
	_expect(["update", "--draft", cpath, "--set", "stadium.capacity=abc"], 2,
		"set bad int")
	_expect(["update", "--draft", cpath, "--style-preset", "nope"], 2, "bad style preset")
	_expect(["update", "--draft", cpath, "--manager-preset", "nope"], 2, "bad manager preset")
	_expect(["update", "--draft", cpath, "--auto-colours", "maybe"], 2, "bad auto colours")
	_expect(["squad", "--draft", cpath], 2, "squad no mode")
	_expect(["squad", "--draft", cpath, "--regenerate", "--add", "--name", "X"], 2,
		"squad two modes")
	_expect(["squad", "--draft", cpath, "--add"], 2, "add missing name")
	_expect(["squad", "--draft", cpath, "--edit", "99", "--name", "Ghost"], 3,
		"edit out of range")
	_expect(["squad", "--draft", cpath, "--edit", "abc", "--name", "Ghost"], 2,
		"edit non int")
	_expect(["squad", "--draft", cpath, "--remove", "99"], 3, "remove out of range")
	_expect(["squad", "--draft", cpath, "--add", "--name", "BadRole", "--role", "NOPE"], 2,
		"add bad role")
	_expect(["squad", "--draft", cpath, "--add", "--name", "BadAge", "--age", "9"], 1,
		"add bad age")
	_expect(["squad", "--draft", cpath, "--add", "--name", "BadJson", "--subs", "{bad"], 2,
		"add bad subs json")
	_expect(["squad", "--draft", cpath, "--add", "--name", "BadSub", "--subs",
		"{\"nope\": 5}"], 1, "add unknown sub")
	_expect(["preview", "--draft", cpath, "--clubs", "0"], 2, "preview zero clubs")
	_expect(["preview", "--draft", cpath, "--clubs", "x"], 2, "preview bad clubs")
	_expect(["preview", "--draft", cpath, "--competition", "NOPE"], 3, "preview bad comp")
	_expect(["validate", "--draft", cpath, "--competition", "NOPE"], 3, "validate bad comp")
	_expect(["validate", "--draft", cpath, "--clubs", "0"], 2, "validate zero clubs")
	_expect(["save", "--draft", cpath, "--dry-run", "--out", _draft("out.json")], 2,
		"save dry out")
	_expect(["save", "--draft", cpath, "--competition", "PL"], 2, "save unknown flag")
	_expect(["verify"], 2, "verify missing id")
	_expect(["verify", "--id", "33333333-3333-4333-8333-333333333333"], 3,
		"verify missing club")
	assert_eq(str(draft["club_id"]), str(JSON.parse_string(FileAccess.get_file_as_string(
		cpath))["id"]), "draft id changed unexpectedly")
	var ll := _ok(["validate", "--draft", cpath, "--competition", "LL", "--clubs", "20"],
		"validate LL")
	assert_true(bool(ll["valid"]))


func test_init_defaults_edit_clone_force_and_legacy_warning() -> void:
	var default_init := _ok(["init"], "default init")
	var default_id := str(default_init["club_id"])
	var default_path := str(default_init["draft"])
	var expected_dir := ProjectSettings.globalize_path("user://custom_club_drafts")
	assert_true(default_path.begins_with(expected_dir), default_path)
	assert_eq(default_path.get_file(), "%s.json" % default_id)
	assert_true(FileAccess.file_exists(default_path), default_path)
	var default_club := _read_json(default_path)
	assert_eq(str(default_club["identity"]["name"]), "New Club")
	assert_eq(str(default_club["stature"]), CustomClubStature.DEFAULT_STATURE)
	assert_eq(str(default_club["identity"]["nation"]), CustomClubDefaults.NATION)
	assert_true(int(default_club["squad_seed"]) >= 0 and int(default_club["squad_seed"]) <= 99999)
	DirAccess.remove_absolute(default_path)
	var id := "9c1d2e3f-4a5b-4c6d-8e7f-0123456789ab"
	var created := _ok(["init", "--draft", _draft("Init FC"), "--name", "Init FC", "--stature",
		"contender", "--nation", "BRA", "--seed", "77", "--id", id], "init explicit")
	assert_eq(str(created["club_id"]), id)
	assert_eq(str(created["draft"]), ProjectSettings.globalize_path(_draft("Init FC")))
	assert_true(bool(created["valid"]))
	var summary: Dictionary = created["summary"]
	for key in ["id", "name", "abbr", "nation", "stature", "stature_label", "stadium",
			"capacity", "formation", "squad_size", "keepers", "average_ovr", "squad_seed",
			"valid"]:
		assert_true(summary.has(key), "summary missing %s" % key)
	assert_eq(str(summary["id"]), id)
	assert_eq(str(summary["name"]), "Init FC")
	assert_eq(str(summary["stature"]), "contender")
	assert_eq(str(summary["nation"]), "BRA")
	assert_eq(int(summary["capacity"]), CustomClubStature.capacity("contender"))
	assert_eq(int(summary["squad_size"]), 24)
	assert_eq(int(summary["squad_seed"]), 77)
	assert_true(bool(summary["valid"]))
	var club := _read_json(_draft("Init FC"))
	assert_eq(str(club["format"]), CustomClubSchema.FORMAT)
	assert_eq(int(club["version"]), CustomClubSchema.VERSION)
	assert_eq((club["players"] as Array).size(), 24)
	for raw_key in FCRatings.sub_stat_keys():
		assert_true((club["players"][0]["subs"] as Dictionary).has(str(raw_key)), str(raw_key))
	_ok(["save", "--draft", _draft("Init FC")], "save init")
	_ok(["init", "--draft", _draft("Force FC"), "--name", "First"], "force seed")
	_expect(["init", "--draft", _draft("Force FC"), "--name", "Again"], 1, "draft exists")
	_ok(["init", "--draft", _draft("Force FC"), "--name", "Again", "--force"], "force draft")
	var saved_club: Dictionary = CustomClubStore.read(id)["club"]
	var edit_path := _draft("Edit FC")
	var edited := _ok(["init", "--edit", id, "--draft", edit_path], "edit init")
	assert_eq(str(edited["club_id"]), id)
	var edit_club := _read_json(edit_path)
	assert_eq(CustomClubSchema.fingerprint(edit_club),
		CustomClubSchema.fingerprint(saved_club))
	assert_eq((edited["warnings"] as Array).size(), 0)
	var clone_path := _draft("Clone FC")
	var cloned := _ok(["init", "--clone", id, "--draft", clone_path], "clone init")
	var clone_id := str(cloned["club_id"])
	assert_true(CustomClubSchema.is_uuid(clone_id))
	assert_ne(clone_id, id)
	var clone_club := _read_json(clone_path)
	assert_eq(str(clone_club["identity"]["name"]), "Init FC (copy)")
	var old_player_ids := {}
	for raw_player in saved_club["players"]:
		old_player_ids[str((raw_player as Dictionary)["id"])] = true
	for raw_player in clone_club["players"]:
		var player: Dictionary = raw_player
		assert_false(old_player_ids.has(str(player["id"])), "clone reused player id")
	var named_clone := _ok(["init", "--clone", id, "--name", "Renamed Copy", "--draft",
		_draft("Named Clone")], "clone name")
	assert_eq(str(named_clone["summary"]["name"]), "Renamed Copy")
	assert_eq((_run(["list"])["result"]["clubs"] as Array).size(), 1)
	_ok(["save", "--draft", clone_path], "save clone")
	assert_eq((_run(["list"])["result"]["clubs"] as Array).size(), 2)
	var legacy_id := "11111111-2222-4333-8444-555555555555"
	var legacy: Dictionary = saved_club.duplicate(true)
	legacy["id"] = legacy_id
	legacy["version"] = 1
	legacy["finance_overrides"] = {"cash": 1000}
	var legacy_path := CustomClubStore.path_for(legacy_id)
	var legacy_writer := FileAccess.open(legacy_path, FileAccess.WRITE)
	legacy_writer.store_string(JSON.stringify(legacy, "  ", true))
	legacy_writer.close()
	var legacy_edit := _ok(["init", "--edit", legacy_id, "--draft", _draft("Legacy FC")],
		"legacy edit")
	var legacy_warnings: Array = legacy_edit["warnings"]
	assert_eq(legacy_warnings.size(), 1, str(legacy_warnings))
	assert_true(str(legacy_warnings[0]).contains("finance overrides were cleared"),
		str(legacy_warnings))
	assert_eq(int(_read_json(_draft("Legacy FC"))["version"]), 1)
	assert_false(_read_json(_draft("Legacy FC")).has("finance_overrides"))
	var legacy_save := _ok(["save", "--draft", _draft("Legacy FC")], "legacy save")
	assert_eq(str(legacy_save["id"]), legacy_id)
	var upgraded := CustomClubStore.read(legacy_id)
	assert_true(bool(upgraded["ok"]), str(upgraded))
	assert_eq(int(upgraded["club"]["version"]), CustomClubSchema.VERSION)
	assert_false(upgraded["club"].has("finance_overrides"))


func test_update_json_set_presets_and_auto_colours() -> void:
	_create("Update FC")
	var path := _draft("Update FC")
	var patch := "{\"identity\":{\"nickname\":\"The Patch\",\"city\":\"Port\"},"
	patch += "\"colours\":{\"away_kits\":[{\"shirt\":\"#f4f4f2\",\"shorts\":\"#141a1f\","
	patch += "\"pattern\":\"solid\"}]},\"manager\":{\"press_trigger\":\"high\"}}"
	var updated := _ok(["update", "--draft", path, "--json", patch, "--set",
		"identity.name=Updated FC", "--set", "colours.primary=#1d428a", "--set",
		"stadium.capacity=19000", "--set", "manager.levers=[\"press\",\"line\"]", "--set",
		"academy.facilities=5", "--set", "colours.dark=#111111"], "update mixed")
	assert_true(bool(updated["valid"]), str(updated))
	var club := _read_json(path)
	assert_eq(str(club["identity"]["name"]), "Updated FC")
	assert_eq(str(club["identity"]["nickname"]), "The Patch")
	assert_eq(str(club["identity"]["city"]), "Port")
	assert_eq(str(club["colours"]["primary"]), "#1d428a")
	assert_eq(int(club["stadium"]["capacity"]), 19000)
	assert_eq(str(club["manager"]["levers"]), str(["press", "line"]))
	assert_eq(int(club["academy"]["facilities"]), 5)
	assert_eq(str(club["colours"]["dark"]), "#111111")
	assert_eq(str(club["manager"]["press_trigger"]), "high")
	assert_eq((club["colours"]["away_kits"] as Array).size(), 1)
	var deleted := _ok(["update", "--draft", path, "--json",
		"{\"manager\":{\"press_trigger\":null},\"colours\":{\"dark\":null}}"], "update null")
	assert_true(bool(deleted["valid"]), str(deleted))
	var after_delete := _read_json(path)
	assert_false(after_delete["manager"].has("press_trigger"))
	assert_false(after_delete["colours"].has("dark"))
	var before_style := _read_json(path)
	var styled := _ok(["update", "--draft", path, "--style-preset", "high_press"], "style")
	assert_true(bool(styled["valid"]))
	var after_style := _read_json(path)
	assert_eq(str(after_style["tactics"]["formation"]), "4-3-3")
	assert_eq(float(after_style["tactics"]["style_press"]), 0.85)
	assert_eq(str(after_style["manager"]), str(before_style["manager"]))
	var managed := _ok(["update", "--draft", path, "--manager-preset", "high_press"],
		"manager")
	assert_true(bool(managed["valid"]))
	var after_manager := _read_json(path)
	assert_eq(str(after_manager["manager"]["mentality"]), "positive")
	assert_eq(str(after_manager["manager"]["press_trigger"]), "high")
	assert_eq(str(after_manager["manager"]["marking"]), "man")
	assert_eq(str(after_manager["tactics"]), str(after_style["tactics"]))
	var auto_off := _ok(["update", "--draft", path, "--auto-colours", "off"], "auto off")
	assert_true(bool(auto_off["valid"]))
	var off_club := _read_json(path)
	assert_true(off_club["colours"].has("dark") and off_club["colours"].has("light")
		and off_club["colours"].has("text"))
	var auto_on := _ok(["update", "--draft", path, "--auto-colours", "on"], "auto on")
	assert_true(bool(auto_on["valid"]))
	var on_club := _read_json(path)
	assert_false(on_club["colours"].has("dark") or on_club["colours"].has("light")
		or on_club["colours"].has("text"))
	var broken := _ok(["update", "--draft", path, "--set", "identity.name="], "update invalid")
	assert_false(bool(broken["valid"]), str(broken))
	assert_true((broken["errors"] as Array).size() >= 1, str(broken))
	assert_eq(int(_run(["validate", "--draft", path])["exit"]), 1, "validate invalid")
	assert_eq(int(_run(["save", "--draft", path])["exit"]), 1, "save invalid")
	var type_bool := _ok(["update", "--draft", path, "--set", "identity.name=Typed",
		"--set", "colours.dark=#222222"], "reset name")
	assert_true(bool(type_bool["valid"]), str(type_bool))
	_expect(["update", "--draft", path, "--set", "stadium.capacity=true"], 2, "bad coercion")


func test_squad_regenerate_add_edit_remove_and_limits() -> void:
	_create("Squad FC")
	var path := _draft("Squad FC")
	var regen := _ok(["squad", "--draft", path, "--regenerate", "--seed", "777"], "regen")
	assert_true(bool(regen["valid"]), str(regen))
	assert_eq(str(regen["action"]), "regenerate")
	var club := _read_json(path)
	assert_eq(int(club["squad_seed"]), 777)
	assert_eq((club["players"] as Array).size(), 24)
	var formation := str(club["tactics"]["formation"])
	for i in range(11):
		assert_eq(str(club["players"][i]["role"]), str(Formations.jobs(formation)[i]))
	var first_seed := int(club["squad_seed"])
	var rolled := _ok(["squad", "--draft", path, "--regenerate"], "regen roll")
	assert_true(bool(rolled["valid"]), str(rolled))
	var rolled_club := _read_json(path)
	var next_seed := int(rolled_club["squad_seed"])
	assert_true(next_seed >= 0 and next_seed <= 99999, str(next_seed))
	assert_ne(next_seed, first_seed, "rerolled seed did not change")
	var added := _ok(["squad", "--draft", path, "--add", "--name", "Ada Striker", "--role",
		"ST", "--age", "24", "--number", "99", "--nationality", "England", "--height", "183",
		"--ovr", "78", "--potential", "86"], "add")
	assert_true(bool(added["valid"]), str(added))
	assert_eq(int(added["index"]), 24)
	var added_club := _read_json(path)
	var added_row: Dictionary = added_club["players"][24]
	assert_eq(str(added_row["name"]), "Ada Striker")
	assert_eq(int(added_row["number"]), 99)
	assert_eq(str(added_row["role"]), "ST")
	assert_eq(str(added_row["pos"]), FCRatings.position_for("ST"))
	assert_eq(int(added_row["age"]), 24)
	assert_eq(str(added_row["date_of_birth"]), CustomClubDraft.birth_for(24, ""))
	assert_eq(int(added_row["ovr"]), 78)
	assert_eq(int(added_row["height"]), 183)
	assert_eq(str(added_row["nationality"]), "England")
	assert_eq(int(added_row["extras"]["potential"]), 86)
	assert_eq((added_row["subs"] as Dictionary).size(), 34)
	var sub_key := str(FCRatings.sub_stat_keys()[0])
	var sub_args: Array = ["squad", "--draft", path, "--add", "--name", "Sub Man",
		"--number", "98", "--role", "CB", "--subs", "{\"%s\": 95}" % sub_key]
	var sub_added := _ok(sub_args, "add subs")
	assert_true(bool(sub_added["valid"]), str(sub_added))
	var sub_row: Dictionary = _read_json(path)["players"][25]
	assert_eq(int(sub_row["subs"][sub_key]), 95)
	assert_eq((sub_row["subs"] as Dictionary).size(), 34)
	_expect(["squad", "--draft", path, "--add", "--name", "Dup", "--number", "99"], 1,
		"duplicate number")
	_expect(["squad", "--draft", path, "--edit", "24", "--age", "9"], 1, "bad age")
	_expect(["squad", "--draft", path, "--edit", "24", "--height", "10"], 1, "bad height")
	_expect(["squad", "--draft", path, "--edit", "24", "--ovr", "300"], 1, "bad ovr")
	_expect(["squad", "--draft", path, "--edit", "24"], 2, "edit no fields")
	_expect(["squad", "--draft", path, "--edit", "24", "--role", "NOPE"], 2, "edit bad role")
	_expect(["squad", "--draft", path, "--edit", "24", "--nationality", "NopeLand"], 1,
		"edit bad nationality")
	_expect(["squad", "--draft", path, "--remove", "99"], 3, "remove unknown")
	var edited := _ok(["squad", "--draft", path, "--edit", "24", "--name", "Ada CAM", "--role",
		"CAM", "--age", "23", "--ovr", "80", "--potential", "88", "--number", "90"], "edit")
	assert_true(bool(edited["valid"]), str(edited))
	var edited_row: Dictionary = _read_json(path)["players"][24]
	assert_eq(str(edited_row["name"]), "Ada CAM")
	assert_eq(str(edited_row["role"]), "CAM")
	assert_eq(str(edited_row["pos"]), FCRatings.position_for("CAM"))
	assert_eq(int(edited_row["age"]), 23)
	assert_eq(str(edited_row["date_of_birth"]), CustomClubDraft.birth_for(23,
		CustomClubDraft.birth_for(24, "")))
	assert_eq(int(edited_row["ovr"]), 80)
	assert_eq(int(edited_row["number"]), 90)
	assert_eq(int(edited_row["extras"]["potential"]), 88)
	var edit_sub_args: Array = ["squad", "--draft", path, "--edit", "25", "--subs",
		"{\"%s\": 91}" % sub_key]
	var edit_sub := _ok(edit_sub_args, "edit subs")
	assert_true(bool(edit_sub["valid"]), str(edit_sub))
	var edit_sub_row: Dictionary = _read_json(path)["players"][25]
	assert_eq(int(edit_sub_row["subs"][sub_key]), 91)
	assert_eq((edit_sub_row["subs"] as Dictionary).size(), 34)
	var removed := _ok(["squad", "--draft", path, "--remove", "25"], "remove")
	assert_true(bool(removed["valid"]), str(removed))
	assert_eq((_read_json(path)["players"] as Array).size(), 25)
	for _i in range(7):
		var last_index := (_read_json(path)["players"] as Array).size() - 1
		_ok(["squad", "--draft", path, "--remove", str(last_index)], "trim to min")
	var min_club := _read_json(path)
	assert_eq((min_club["players"] as Array).size(), CustomClubPlayers.MIN_PLAYERS)
	var before_fail := CustomClubSchema.fingerprint(min_club)
	_expect(["squad", "--draft", path, "--remove", "0"], 1, "remove below min")
	assert_eq(CustomClubSchema.fingerprint(_read_json(path)), before_fail,
		"failed remove changed the draft")
	_ok(["squad", "--draft", path, "--regenerate", "--seed", "8"], "regen after trim")
	while (_read_json(path)["players"] as Array).size() < CustomClubPlayers.MAX_PLAYERS:
		var idx := (_read_json(path)["players"] as Array).size()
		_ok(["squad", "--draft", path, "--add", "--name", "Filler %d" % idx], "fill")
	var full := _read_json(path)
	assert_eq((full["players"] as Array).size(), CustomClubPlayers.MAX_PLAYERS)
	_expect(["squad", "--draft", path, "--add", "--name", "Too Many"], 1, "max players")
	assert_eq(str(full["id"]), str(_read_json(path)["id"]))


func test_preview_numbers_equal_canonical_modules() -> void:
	_create("Preview FC")
	var path := _draft("Preview FC")
	var patch := "{\"colours\":{\"away_kits\":[{\"shirt\":\"#f4f4f2\",\"shorts\":\"#141a1f\","
	patch += "\"pattern\":\"solid\"},{\"shirt\":\"#1d428a\",\"shorts\":\"#ffffff\","
	patch += "\"pattern\":\"solid\"}]}}"
	var updated := _ok(["update", "--draft", path, "--json", patch, "--style-preset",
		"high_press", "--manager-preset", "low_block", "--auto-colours", "off", "--set",
		"colours.primary=#1d428a", "--set", "stadium.capacity=20000", "--set",
		"academy.facilities=4", "--set", "academy.coaching=5", "--set",
		"academy.mentoring=2"], "preview setup")
	assert_true(bool(updated["valid"]), str(updated))
	var club := _read_json(path)
	var preview := _ok(["preview", "--draft", path, "--competition", "PL", "--clubs", "20"],
		"preview")
	assert_true(bool(preview["valid"]))
	assert_true(preview.has("target") and preview.has("finances") and preview.has("colours")
		and preview.has("squad") and preview.has("academy") and preview.has("manager"),
		str(preview.keys()))
	var target: Dictionary = preview["target"]
	assert_eq(str(target["competition_id"]), "PL")
	assert_eq(int(target["clubs"]), 20)
	assert_eq(int(target["capacity_used"]), 20000)
	var span: Array = target["capacity_range"]
	assert_eq(span.size(), 2)
	var expected_span := Preview.capacity_range()
	assert_eq(int(span[0]), int(expected_span[0]))
	assert_eq(int(span[1]), int(expected_span[1]))
	var expected_fin := CustomClubStature.finances(club, "PL", 20)
	var finances: Dictionary = preview["finances"]
	for key in CustomClubSchema.FINANCE_KEYS:
		assert_eq(int(finances["computed"][key]), int(expected_fin[key]), str(key))
		var bounds: Array = CustomClubStature.envelope("PL", 20, int(span[0]), int(span[1]))[key]
		assert_eq(int(finances["envelope"][key][0]), int(bounds[0]), str(key))
		assert_eq(int(finances["envelope"][key][1]), int(bounds[1]), str(key))
		var value := int(expected_fin[key])
		assert_eq(bool(finances["within_envelope"][key]),
			value >= int(bounds[0]) and value <= int(bounds[1]), str(key))
	var derived := CustomClubRewrite.colours(club["colours"])
	var colours: Dictionary = preview["colours"]
	for key in ["color", "color_dark", "color_light", "shorts", "gk_color", "text_color"]:
		assert_eq(str(colours["derived"][key]), str(derived[key]), key)
	var primary := Color.from_string(str(club["colours"]["primary"]), Color("#c8102e"))
	var shorts := Color.from_string(str(club["colours"]["shorts"]), Color.WHITE)
	var clash := Kits.clash(primary, shorts)
	assert_eq(bool(colours["home_clash"]), clash)
	var crest: Color = Kits.ink(primary) if clash else shorts
	assert_eq(str(colours["crest_second"]), "#" + crest.to_html(false))
	assert_eq((colours["away_kits"] as Array).size(), 2)
	assert_false(bool(colours["away_kits"][0]["clashes_with_home"]))
	assert_true(bool(colours["away_kits"][1]["clashes_with_home"]))
	assert_true(str(colours["away_kits"][1]["warning"]).contains("clashes with your home shirt"))
	assert_eq(str(colours["away_kits"][0]["warning"]), "")
	var squad: Dictionary = preview["squad"]
	assert_eq(int(squad["count"]), 24)
	assert_eq(int(squad["keepers"]), CustomClubPlayers.keeper_count(club))
	assert_eq(int(squad["average_ovr"]), CustomClubPlayers.average_ovr(club))
	var groups := {"GK": 0, "DEF": 0, "MID": 0, "ATT": 0}
	var bands := {"GROWING": 0, "PEAK": 0, "DECLINING": 0}
	for raw_player in club["players"]:
		var player: Dictionary = raw_player
		var group := MarketNeeds.group_of(str(player["role"]))
		groups[group] = int(groups[group]) + 1
		var band := DevelopmentCurve.band(float(int(player["age"])),
			DevelopmentSeed.mean_peak_age(str(player["role"])))
		bands[band] = int(bands[band]) + 1
	for key in groups:
		assert_eq(int(squad["groups"][key]), int(groups[key]), key)
	var formation_groups := {"GK": 0, "DEF": 0, "MID": 0, "ATT": 0}
	for job in Formations.jobs(str(club["tactics"]["formation"])):
		var job_group := MarketNeeds.group_of(str(job))
		formation_groups[job_group] = int(formation_groups[job_group]) + 1
	for key in formation_groups:
		assert_eq(int(squad["formation_groups"][key]), int(formation_groups[key]), key)
	for key in bands:
		assert_eq(int(squad["growth_bands"][key]), int(bands[key]), key)
	assert_true(int(squad["age"]["min"]) > 0)
	assert_true(int(squad["age"]["max"]) >= int(squad["age"]["min"]))
	assert_true(float(squad["age"]["average"]) >= float(squad["age"]["min"]))
	var budget := int(expected_fin["wage_budget"])
	var expected_alloc := MarketWages.allocate(club["players"], budget)
	var wages: Dictionary = squad["wages"]
	assert_eq(int(wages["budget"]), budget)
	var weekly_total := 0
	var weekly_min := 0
	var weekly_max := 0
	var seen := false
	for key in expected_alloc:
		var weekly := int(expected_alloc[key])
		weekly_total += weekly
		if not seen or weekly < weekly_min:
			weekly_min = weekly
		if not seen or weekly > weekly_max:
			weekly_max = weekly
		seen = true
	assert_eq(int(wages["weekly_total"]), weekly_total)
	assert_eq(int(wages["weekly_min"]), weekly_min)
	assert_eq(int(wages["weekly_max"]), weekly_max)
	assert_eq((wages["by_player"] as Array).size(), 24)
	var expected_top_name := ""
	var expected_top_weekly := 0
	for raw_row in wages["by_player"]:
		var row: Dictionary = raw_row
		assert_eq(int(row["weekly"]), int(expected_alloc[str(row["id"])]))
		assert_true(row.has("name") and row.has("role") and row.has("ovr"))
		if expected_top_name == "" or int(row["weekly"]) > expected_top_weekly:
			expected_top_name = str(row["name"])
			expected_top_weekly = int(row["weekly"])
	assert_eq(str(wages["top_earner"]["name"]), expected_top_name)
	assert_eq(int(wages["top_earner"]["weekly"]), expected_top_weekly)
	var academy: Dictionary = preview["academy"]
	var grades := CustomClubStature.academy(club)
	assert_eq(str(academy["grades"]), str(grades))
	assert_true(absf(float(academy["growth_multiplier"])
		- DevelopmentCurve.env_up(int(grades["facilities"]), int(grades["coaching"]))) < 0.0001)
	assert_true(absf(float(academy["decline_multiplier"])
		- DevelopmentCurve.env_down(int(grades["facilities"]), int(grades["coaching"]))) < 0.0001)
	assert_true(absf(float(academy["mentor_multiplier"])
		- DevelopmentCurve.mentor(int(grades["mentoring"]), true)) < 0.0001)
	assert_eq(str(academy["growth_speed"]), AcademyGradeEffects.growth_speed(grades))
	assert_eq(str(academy["decline_after_peak"]), AcademyGradeEffects.decline_after_peak(grades))
	assert_eq(str(academy["new_youth_potential"]),
		AcademyGradeEffects.new_youth_potential(grades))
	assert_eq(str(academy["mentor_boost"]), AcademyGradeEffects.mentor_boost(grades))
	assert_eq(str(academy["players_with_mentor"]),
		str(AcademyGradeEffects.players_with_mentor(club["players"], true, "", str(club["id"]))))
	var manager: Dictionary = preview["manager"]
	var profile: Dictionary = club["manager"]
	assert_true(absf(float(manager["cadence_seconds"])
		- MatchCadence.tactics_gap(profile)) < 0.0001)
	assert_true(absf(float(manager["stubbornness_bar"])
		- TestCustomClubFixture.stubbornness_bar(profile)) < 0.0001)
	var press := float(club["tactics"]["style_press"])
	var trigger := str(profile.get("press_trigger", "standard"))
	if trigger == "":
		trigger = "standard"
	var expect_tier := "standard"
	if press < MatchPressBudget.LOW_PRESS and trigger != "high":
		expect_tier = "low"
	elif press > MatchPressBudget.HIGH_PRESS or trigger == "high":
		expect_tier = "high"
	var pressing: Dictionary = manager["pressing"]
	assert_true(absf(float(pressing["press"]) - press) < 0.0001)
	assert_eq(str(pressing["press_trigger"]), trigger)
	assert_eq(str(pressing["tier"]), expect_tier)
	assert_eq(bool(pressing["anti_swarm_at_deep_zone"]),
		MatchPressBudget.of({"press": press, "press_trigger": trigger},
			MatchPressBudget.DEEP_ZONE, true) == MatchPressBudget.ANTI_SWARM)
	var default_preview := _ok(["preview", "--draft", path], "preview defaults")
	assert_eq(int(default_preview["target"]["clubs"]), Preview.competition_clubs("PL"))
	var ll_preview := _ok(["preview", "--draft", path, "--competition", "LL"], "preview LL")
	assert_eq(str(ll_preview["target"]["competition_id"]), "LL")
	_ok(["update", "--draft", path, "--json", "{\"manager\":{\"press_trigger\":null}}"],
		"drop trigger")
	var no_trigger := _ok(["preview", "--draft", path], "preview no trigger")
	assert_eq(str(no_trigger["manager"]["pressing"]["press_trigger"]), "standard")
	_ok(["update", "--draft", path, "--set", "identity.name="], "break for preview")
	_expect(["preview", "--draft", path], 1, "preview invalid")


func test_validate_groups_steps_and_constraints() -> void:
	_create("Validate FC")
	var path := _draft("Validate FC")
	var clean := _ok(["validate", "--draft", path], "validate clean")
	assert_true(bool(clean["valid"]))
	assert_eq((clean["steps"] as Array).size(), 9)
	for i in range(9):
		assert_eq(int(clean["steps"][i]["index"]), i)
		assert_eq(str(clean["steps"][i]["name"]), str(CustomClubDraft.STEPS[i]))
		assert_eq((clean["steps"][i]["errors"] as Array).size(), 0)
	var constraints: Dictionary = clean["constraints"]
	for key in ["ok", "scope", "checked", "deferred", "total", "breaches", "count"]:
		assert_true(constraints.has(key), "constraints missing %s" % key)
	assert_eq(str(constraints["scope"]), "custom_club")
	assert_true(bool(constraints["ok"]))
	assert_eq(int(constraints["count"]), 0)
	assert_true(int(constraints["checked"]) > 0)
	var club := _read_json(path)
	var ctx := {
		"custom_clubs": [{"file": "%s.json" % str(club["id"]), "doc": club}],
		"stature_cases": [{"club": club, "competition_id": "PL", "clubs": 20,
			"result": CustomClubStature.finances(club, "PL", 20),
			"academy": CustomClubStature.academy(club)}],
	}
	var direct := LeagueSetupConstraints.scan("custom_club", ctx)
	assert_eq(int(direct["count"]), int(constraints["count"]))
	assert_eq(int(constraints["checked"]), int(direct["checked"]))
	assert_eq(int(constraints["total"]), int(direct["total"]))
	var broken := _ok(["update", "--draft", path, "--set", "identity.name=", "--set",
		"colours.primary=not-a-colour", "--set", "stadium.capacity=100", "--set",
		"academy.facilities=9", "--set", "tactics.formation=9-9-9"], "break fields")
	assert_false(bool(broken["valid"]))
	var out := _expect(["validate", "--draft", path], 1, "validate broken")
	assert_false(bool(out["valid"]))
	assert_true((out["errors"] as Array).size() >= 5, str(out["errors"]))
	assert_true(str(out["steps"][0]["errors"]).contains("identity.name"), str(out["steps"][0]))
	assert_true(str(out["steps"][1]["errors"]).contains("colours.primary"), str(out["steps"][1]))
	assert_true(str(out["steps"][2]["errors"]).contains("stadium.capacity"), str(out["steps"][2]))
	assert_true(str(out["steps"][5]["errors"]).contains("tactics.formation"), str(out["steps"][5]))
	assert_true(str(out["steps"][7]["errors"]).contains("academy.facilities"), str(out["steps"][7]))
	assert_true((out["steps"][8]["errors"] as Array).size() >= 5, str(out["steps"][8]))
	for line in out["steps"][8]["errors"]:
		assert_true((out["errors"] as Array).has(str(line)), "review step missing %s" % str(line))
	var breach_ids := _breach_ids(out["constraints"])
	assert_true(breach_ids.has("C-SETUP-06"), str(breach_ids))
	assert_false(bool(out["constraints"]["ok"]))
	assert_eq(int(out["constraints"]["count"]), breach_ids.size())
	for raw in out["constraints"]["breaches"]:
		var breach: Dictionary = raw
		assert_true((out["errors"] as Array).has("%s: %s" % [str(breach["id"]),
			str(breach["detail"])]), "breach not copied to errors: %s" % str(breach))
	var broken_club := _read_json(path)
	var broken_direct := LeagueSetupConstraints.scan("custom_club", {
		"custom_clubs": [{"file": "%s.json" % str(broken_club["id"]), "doc": broken_club}],
		"stature_cases": [{"club": broken_club, "competition_id": "PL", "clubs": 20,
			"result": CustomClubStature.finances(broken_club, "PL", 20),
			"academy": CustomClubStature.academy(broken_club)}],
	})
	assert_eq(_breach_ids(broken_direct).size(), breach_ids.size())


func test_save_atomic_dry_run_out_warnings_and_draft_deletion() -> void:
	_create("Save FC")
	var path := _draft("Save FC")
	var club := _read_json(path)
	var id := str(club["id"])
	assert_eq((_run(["list"])["result"]["clubs"] as Array).size(), 0)
	var dry := _ok(["save", "--draft", path, "--dry-run"], "dry run")
	assert_false(bool(dry["written"]))
	assert_false(bool(dry["stored"]))
	assert_eq(str(dry["id"]), id)
	assert_eq(str(dry["path"]), CustomClubStore.path_for(id))
	assert_true(str(dry["fingerprint"]).length() == 64)
	assert_true(FileAccess.file_exists(path), "dry run deleted the draft")
	assert_eq((_run(["list"])["result"]["clubs"] as Array).size(), 0)
	var out_file := draft_dir.path_join("save_export.json")
	var exported := _ok(["save", "--draft", path, "--out", out_file], "out")
	assert_true(bool(exported["written"]))
	assert_false(bool(exported["stored"]))
	assert_eq(str(exported["path"]), out_file)
	assert_true(FileAccess.file_exists(out_file))
	var exported_club := _read_json(out_file)
	assert_eq(CustomClubSchema.fingerprint(exported_club), str(exported["fingerprint"]))
	assert_true(FileAccess.file_exists(path), "out deleted the draft")
	assert_eq((_run(["list"])["result"]["clubs"] as Array).size(), 0)
	var saved := _ok(["save", "--draft", path], "save")
	assert_true(bool(saved["written"]))
	assert_true(bool(saved["stored"]))
	assert_eq(str(saved["id"]), id)
	assert_eq(str(saved["path"]), CustomClubStore.path_for(id))
	assert_false(FileAccess.file_exists(path), "draft was not deleted after store save")
	assert_true(FileAccess.file_exists(CustomClubStore.path_for(id)))
	var read := CustomClubStore.read(id)
	assert_true(bool(read["ok"]), str(read))
	assert_eq(str(saved["fingerprint"]), str(read["fingerprint"]))
	var listing: Dictionary = _run(["list"])["result"]
	assert_eq((listing["clubs"] as Array).size(), 1)
	assert_eq(str(listing["clubs"][0]["id"]), id)
	var holder := TestCustomClubFixture.create("Referencing League", 3, ["PL"])
	assert_not_null(holder)
	var entry := {"slot_id": "ENG-ARS1", "custom_club_id": id,
		"club_name": "Save FC", "fingerprint": str(saved["fingerprint"]),
		"version": CustomClubSchema.VERSION}
	assert_true(holder.put_meta(CustomClubLoadCheck.META_KEY, JSON.stringify([entry])))
	TestCustomClubFixture.close_current()
	var edit_path := _draft("Save Edit")
	_ok(["init", "--edit", id, "--draft", edit_path], "save edit seed")
	_ok(["update", "--draft", edit_path, "--set", "identity.nickname=Edited"], "save edit")
	var dry_edit := _ok(["save", "--draft", edit_path, "--dry-run"], "dry edit")
	assert_false(bool(dry_edit["written"]))
	var expected_warning := "Save \"Referencing League\" uses this club; opening it after the "
	expected_warning += "club file changes shows the \"edited since this save started\" notice "
	expected_warning += "and keeps its saved copy."
	assert_eq(dry_edit["warnings"].size(), 1, str(dry_edit["warnings"]))
	assert_eq(str(dry_edit["warnings"][0]), expected_warning)
	var overwritten := _ok(["save", "--draft", edit_path], "save edit")
	assert_true(bool(overwritten["written"]))
	assert_true(bool(overwritten["stored"]))
	assert_eq(overwritten["warnings"].size(), 1, str(overwritten["warnings"]))
	assert_eq(str(overwritten["warnings"][0]), expected_warning)
	_expect(["save", "--draft", edit_path], 3, "draft deleted after overwrite")
	var invalid_path := _draft("Save Broken")
	_create("Save Broken")
	_ok(["update", "--draft", invalid_path, "--set", "identity.name="], "break save")
	var bad := _expect(["save", "--draft", invalid_path], 1, "save invalid")
	assert_false(bool(bad["written"]))
	assert_false(bool(bad["stored"]))
	assert_true(FileAccess.file_exists(invalid_path), "failed save deleted the draft")
	assert_true(bool(CustomClubStore.read(id)["ok"]))


func test_created_club_passes_c_setup_06_07_09_10() -> void:
	var created := _create("Created Formal FC")
	var path := _draft("Created Formal FC")
	var validated := _ok(["validate", "--draft", path], "created validate")
	assert_true(bool(validated["valid"]))
	var validation_ids := _breach_ids(validated["constraints"])
	assert_false(validation_ids.has("C-SETUP-06"))
	assert_false(validation_ids.has("C-SETUP-07"))
	var saved := _ok(["save", "--draft", path], "created save")
	var verify_out := _run(["verify", "--id", str(saved["id"]), "--competition", "PL"])
	_assert_verify_formal(verify_out, "created")
	assert_true(bool(created["valid"]))


func test_edited_club_passes_c_setup_06_07_09_10() -> void:
	var saved := _save_valid("Edited Formal FC")
	var id := str(saved["id"])
	var edit_path := _draft("Edited Formal FC edit")
	_ok(["init", "--edit", id, "--draft", edit_path], "edited seed")
	_ok(["update", "--draft", edit_path, "--set", "identity.nickname=Edited Formal",
		"--set", "stature=contender", "--set", "stadium.capacity=30000", "--style-preset",
		"wing_overloads", "--manager-preset", "possession_control", "--auto-colours", "off"],
		"edited update")
	var validated := _ok(["validate", "--draft", edit_path], "edited validate")
	assert_true(bool(validated["valid"]))
	var validation_ids := _breach_ids(validated["constraints"])
	assert_false(validation_ids.has("C-SETUP-06"))
	assert_false(validation_ids.has("C-SETUP-07"))
	var resaved := _ok(["save", "--draft", edit_path], "edited save")
	assert_eq(str(resaved["id"]), id)
	var verify_out := _run(["verify", "--id", id, "--competition", "PL"])
	_assert_verify_formal(verify_out, "edited")


func test_cloned_club_passes_c_setup_06_07_09_10() -> void:
	var saved := _save_valid("Cloned Formal FC")
	var id := str(saved["id"])
	var clone_path := _draft("Cloned Formal FC copy")
	var cloned := _ok(["init", "--clone", id, "--draft", clone_path, "--name", "Cloned Formal"],
		"cloned seed")
	var clone_id := str(cloned["club_id"])
	assert_ne(clone_id, id)
	var validated := _ok(["validate", "--draft", clone_path], "cloned validate")
	assert_true(bool(validated["valid"]))
	var validation_ids := _breach_ids(validated["constraints"])
	assert_false(validation_ids.has("C-SETUP-06"))
	assert_false(validation_ids.has("C-SETUP-07"))
	var resaved := _ok(["save", "--draft", clone_path], "cloned save")
	assert_eq(str(resaved["id"]), clone_id)
	var verify_out := _run(["verify", "--id", clone_id, "--competition", "PL"])
	_assert_verify_formal(verify_out, "cloned")


func test_verify_fails_on_broken_club_and_restores_isolation() -> void:
	var saved := _save_valid("Isolation FC")
	var id := str(saved["id"])
	var keep_save := SAVE_DIR.path_join("keep-me.txt")
	var keep_writer := FileAccess.open(keep_save, FileAccess.WRITE)
	keep_writer.store_string("keep")
	keep_writer.close()
	var club_bytes := FileAccess.get_file_as_bytes(CustomClubStore.path_for(id))
	var save_names_before: Array = []
	for name in DirAccess.get_files_at(SAVE_DIR):
		save_names_before.append(str(name))
	save_names_before.sort()
	var ok_verify := _run(["verify", "--id", id])
	_assert_verify_formal(ok_verify, "isolation pass")
	var save_names_after: Array = []
	for name in DirAccess.get_files_at(SAVE_DIR):
		save_names_after.append(str(name))
	save_names_after.sort()
	assert_eq(str(save_names_after), str(save_names_before), "real saves changed")
	assert_eq(str(FileAccess.get_file_as_bytes(CustomClubStore.path_for(id))),
		str(club_bytes), "real club file changed")
	var unknown_slot := _run(["verify", "--id", id, "--slot", "ENG-NOPE"])
	assert_eq(int(unknown_slot["exit"]), 3, str(unknown_slot["result"]))
	assert_false(bool(unknown_slot["result"]["ok"]))
	assert_eq(CustomClubStore.dir, CustomClubStore.DEFAULT_DIR)
	assert_eq(TestCustomClubFixture.save_dir(), TestCustomClubFixture.default_save_dir())
	assert_eq(PLDatabase.cache_dir, PLDatabase.CACHE_DIR)
	var scratch_path := str(unknown_slot["result"]["scratch"]["path"])
	assert_false(DirAccess.dir_exists_absolute(scratch_path), "scratch left after slot fail")
	assert_true(bool(unknown_slot["result"]["untouched"]), str(unknown_slot["result"]))
	_point()
	var broken_writer := FileAccess.open(CustomClubStore.path_for(id), FileAccess.WRITE)
	broken_writer.store_string("{ not json")
	broken_writer.close()
	_expect(["verify", "--id", id], 1, "verify invalid file")
	assert_eq(CustomClubStore.dir, CustomClubStore.DEFAULT_DIR)
	assert_eq(TestCustomClubFixture.save_dir(), TestCustomClubFixture.default_save_dir())
	assert_eq(PLDatabase.cache_dir, PLDatabase.CACHE_DIR)
	_point()
	var edit_path := _draft("Isolation Broken Draft")
	_ok(["init", "--draft", edit_path, "--name", "Break Me", "--seed", "3"], "broken draft")
	_ok(["update", "--draft", edit_path, "--set", "colours.primary=not-a-colour"],
		"break draft")
	var bad_save := _expect(["save", "--draft", edit_path], 1, "broken club save")
	assert_true((bad_save["errors"] as Array).size() >= 1)
	var broken_id := str(_read_json(edit_path)["id"])
	var bad_verify := _expect(["verify", "--id", broken_id], 3, "verify unsaved club")
	assert_true(str(bad_verify["errors"]).contains("not found"), str(bad_verify))
	_point()
	var kept := _run(["verify", "--id", id])
	assert_false(bool(kept["result"]["ok"]))
	assert_true(bool(kept["result"]["untouched"]))
	_point()
	var edit_id_path := _draft("Kept Draft")
	var base := CustomClubDefaults.build("Keep Check", "modest", "ENG", 5, "")
	var fixed_id := str(base["id"])
	var raw_path := CustomClubStore.path_for(fixed_id)
	var raw_writer := FileAccess.open(raw_path, FileAccess.WRITE)
	raw_writer.store_string(JSON.stringify(base, "  ", true))
	raw_writer.close()
	_ok(["init", "--edit", fixed_id, "--draft", edit_id_path], "keep draft")
	var keep_run := _run(["verify", "--id", fixed_id, "--keep"])
	var keep_scratch_info: Dictionary = keep_run["result"]["scratch"]
	assert_true(bool(keep_scratch_info["kept"]), str(keep_run["result"]))
	assert_true(bool(keep_run["result"]["ok"]), str(keep_run["result"]))
	assert_true(DirAccess.dir_exists_absolute(str(keep_scratch_info["path"])))
	var kept_scratch := str(keep_scratch_info["path"])
	for sub in ["clubs", "saves", "cache"]:
		DirAccess.remove_absolute(kept_scratch.path_join(sub))
	DirAccess.remove_absolute(kept_scratch)
	_point()
	assert_true(FileAccess.file_exists(keep_save), "keep file disappeared")
