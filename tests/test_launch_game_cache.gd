extends GdToolsTest

const OLD_STAMP := "200001010000"
const NEW_EPOCH := 1000000000


func _q(text: String) -> String:
	return "'" + text.replace("'", "'\\''") + "'"


func _sh(script: String, env: Dictionary = {}) -> Dictionary:
	var tag := "%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var out_path := ProjectSettings.globalize_path("user://launch_game_sh_out_%s.txt" % tag)
	var err_path := ProjectSettings.globalize_path("user://launch_game_sh_err_%s.txt" % tag)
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


func _setup_root(tag: String) -> Dictionary:
	var scratch := TestScratch.new_dir("launch_game_cache_%s" % tag)
	var abs := ProjectSettings.globalize_path(scratch)
	var tmp_dir := abs.path_join("tmp")
	DirAccess.make_dir_recursive_absolute(tmp_dir)
	DirAccess.make_dir_recursive_absolute(abs.path_join("tools/e2e"))
	DirAccess.make_dir_recursive_absolute(abs.path_join("scripts"))
	DirAccess.make_dir_recursive_absolute(abs.path_join(".godot"))
	var launcher_bytes := FileAccess.get_file_as_bytes("res://tools/e2e/launch_game.sh")
	var launcher_path := abs.path_join("tools/e2e/launch_game.sh")
	var writer := FileAccess.open(launcher_path, FileAccess.WRITE)
	writer.store_buffer(launcher_bytes)
	writer.close()
	var project := FileAccess.open(abs.path_join("project.godot"), FileAccess.WRITE)
	project.store_string("[application]\nconfig/name=\"Fake\"\n")
	project.close()
	var sample := FileAccess.open(abs.path_join("scripts/sample.gd"), FileAccess.WRITE)
	sample.store_string("extends RefCounted\n")
	sample.close()
	var log_path := abs.path_join("fake-godot.log")
	var fake_path := abs.path_join("fake_godot.sh")
	var fake := FileAccess.open(fake_path, FileAccess.WRITE)
	fake.store_string("#!/usr/bin/env bash\n"
		+ "printf '%s\\n' \"$*\" >> \"$FAKE_GM_LOG\"\n"
		+ "if [[ \" $* \" == *\" --import \"* ]]; then\n"
		+ "  printf 'import-banner\\n'\n"
		+ "  exit \"${FAKE_IMPORT_EXIT:-0}\"\n"
		+ "fi\n"
		+ "printf 'run-banner\\n'\n"
		+ "sleep \"${FAKE_RUN_SLEEP:-2}\"\n"
		+ "exit \"${FAKE_RUN_EXIT:-0}\"\n")
	fake.close()
	_sh("chmod +x %s %s" % [_q(launcher_path), _q(fake_path)])
	var cache := abs.path_join(".godot/global_script_class_cache.cfg")
	var env := {
		"GODOT_BIN": fake_path,
		"GODOT_APP": abs.path_join("no-such-app"),
		"TMPDIR": tmp_dir,
		"FAKE_GM_LOG": log_path,
		"FAKE_IMPORT_EXIT": "0",
		"FAKE_RUN_EXIT": "0",
	}
	return {
		"scratch": scratch,
		"abs": abs,
		"cache": cache,
		"cache_rel": ".godot/global_script_class_cache.cfg",
		"log": log_path,
		"env": env,
		"pidfile": tmp_dir.path_join("footballsim-launch.pid"),
	}


func _write_cache(path: String, body: String) -> void:
	var writer := FileAccess.open(path, FileAccess.WRITE)
	writer.store_string(body)
	writer.close()


func _launch(root: Dictionary) -> Dictionary:
	var result := _sh("cd %s && tools/e2e/launch_game.sh" % _q(str(root["abs"])),
		root["env"] as Dictionary)
	var pidfile := str(root["pidfile"])
	if FileAccess.file_exists(pidfile):
		var pid := FileAccess.get_file_as_string(pidfile).strip_edges()
		if pid.is_valid_int():
			_sh("kill %s 2>/dev/null || true" % pid)
	return result


func _log_lines(root: Dictionary) -> PackedStringArray:
	var path := str(root["log"])
	if not FileAccess.file_exists(path):
		return PackedStringArray()
	return FileAccess.get_file_as_string(path).strip_edges().split("\n", false)


func _release(root: Dictionary) -> void:
	if FileAccess.file_exists(str(root["pidfile"])):
		DirAccess.remove_absolute(str(root["pidfile"]))
	TestScratch.release(str(root["scratch"]))


func test_stale_script_cache_reimports_and_refreshes_timestamp() -> void:
	var root := _setup_root("stale")
	var abs := str(root["abs"])
	_write_cache(str(root["cache"]),
		"{\"path\": \"res://scripts/sample.gd\"}\n")
	_sh("touch -t %s %s %s" % [OLD_STAMP, _q(abs.path_join("project.godot")),
		_q(str(root["cache"]))])
	var before := FileAccess.get_modified_time(str(root["cache"]))
	var result := _launch(root)
	assert_eq(int(result["exit"]), 0, "launcher failed: %s" % str(result["stderr"]))
	var calls := _log_lines(root)
	assert_eq(calls.size(), 2, "stale script cache should import then run: %s" % str(calls))
	assert_true(str(calls[0]).contains("--import") and str(calls[0]).contains("--quit"),
		str(calls[0]))
	assert_true(str(calls[1]).contains("--path " + abs), str(calls[1]))
	var after := FileAccess.get_modified_time(str(root["cache"]))
	assert_true(after > before and after >= NEW_EPOCH,
		"successful import did not refresh the class cache timestamp")
	_release(root)


func test_fresh_script_cache_skips_import() -> void:
	var root := _setup_root("fresh")
	var abs := str(root["abs"])
	_write_cache(str(root["cache"]),
		"{\"path\": \"res://scripts/sample.gd\"}\n")
	_sh("touch -t %s %s %s" % [OLD_STAMP, _q(abs.path_join("project.godot")),
		_q(abs.path_join("scripts/sample.gd"))])
	_sh("touch %s" % _q(str(root["cache"])))
	var result := _launch(root)
	assert_eq(int(result["exit"]), 0, "launcher failed: %s" % str(result["stderr"]))
	var calls := _log_lines(root)
	assert_eq(calls.size(), 1, "fresh cache should skip import: %s" % str(calls))
	assert_false(str(calls[0]).contains("--import"), str(calls[0]))
	_release(root)


func test_deleted_cache_entry_reimports() -> void:
	var root := _setup_root("deleted")
	var abs := str(root["abs"])
	_write_cache(str(root["cache"]),
		"{\"path\": \"res://scripts/sample.gd\"}\n"
		+ "{\"path\": \"res://scripts/deleted.gd\"}\n")
	_sh("touch -t %s %s %s" % [OLD_STAMP, _q(abs.path_join("project.godot")),
		_q(abs.path_join("scripts/sample.gd"))])
	_sh("touch %s" % _q(str(root["cache"])))
	var result := _launch(root)
	assert_eq(int(result["exit"]), 0, "launcher failed: %s" % str(result["stderr"]))
	var calls := _log_lines(root)
	assert_eq(calls.size(), 2, "deleted cache entry should reimport: %s" % str(calls))
	assert_true(str(calls[0]).contains("--import"), str(calls[0]))
	assert_true(str(calls[1]).contains("--path " + abs), str(calls[1]))
	_release(root)


func test_missing_script_cache_imports() -> void:
	var root := _setup_root("missing")
	var abs := str(root["abs"])
	assert_false(FileAccess.file_exists(str(root["cache"])), "cache should start missing")
	var result := _launch(root)
	assert_eq(int(result["exit"]), 0, "launcher failed: %s" % str(result["stderr"]))
	var calls := _log_lines(root)
	assert_eq(calls.size(), 2, "missing cache should import then run: %s" % str(calls))
	assert_true(str(calls[0]).contains("--import"), str(calls[0]))
	assert_false(FileAccess.file_exists(str(root["cache"])),
		"fake godot did not create cache; fixture assumption broken")
	_release(root)
