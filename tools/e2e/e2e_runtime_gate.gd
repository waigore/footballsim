class_name E2ERuntimeGate
extends RefCounted

## Shared zero-error runtime gate for headless E2E runners (#3168).
##   var gate := E2ERuntimeGate.new()
##   gate.attach("my-leg")
##   ...
##   gate.detach()
##   if not gate.check("end"):
##       quit(1)
##
## Fails a leg on any unexpected Godot runtime or script error emitted while
## attached: ERROR_TYPE_ERROR, ERROR_TYPE_SCRIPT and ERROR_TYPE_SHADER cover
## push_error, engine ERR_FAIL_* paths, GDScript exceptions, invalid signal or
## method binds, SQLite and resource/shader errors. Warnings and print output
## are ignored so benign engine notices never cause a false failure.
##
## Intentional negative tests must opt in through allow_next() or expect_error();
## blanket suppression does not exist.

const TAG := "[E2E_RUNTIME_GATE]"
const DEFAULT_FAIL_FILE := ".gd-tools/e2e-failures.json"

class Trap:
	extends Logger
	var records: Array[Dictionary] = []

	func _log_error(
		_function: String,
		file: String,
		line: int,
		code: String,
		rationale: String,
		_editor_notify: bool,
		error_type: int,
		script_backtraces: Array
	) -> void:
		if error_type != Logger.ERROR_TYPE_ERROR \
				and error_type != Logger.ERROR_TYPE_SCRIPT \
				and error_type != Logger.ERROR_TYPE_SHADER:
			return
		var message := str(code)
		if message.is_empty():
			message = str(rationale)
		var frame := ""
		if not script_backtraces.is_empty():
			frame = _first_frame(str(script_backtraces[0]))
		records.append({
			"file": str(file),
			"line": line,
			"message": message,
			"kind": error_type,
			"frame": frame,
		})

	static func _first_frame(trace: String) -> String:
		for line in trace.split("\n"):
			var text := line.strip_edges()
			if text.begins_with("["):
				return text
		return ""

var leg := ""
var fail_file := ""
var _trap: Trap = null
var _allowances: Array[Dictionary] = []
var _consumed: Dictionary = {}
var _expected_missing: Array[Dictionary] = []

func attach(name := "") -> void:
	if _trap != null:
		return
	leg = name
	if leg.is_empty():
		leg = _script_leg()
	_parse_fail_file()
	_trap = Trap.new()
	OS.add_logger(_trap)

func detach() -> void:
	if _trap == null:
		return
	OS.remove_logger(_trap)
	_trap = null

func is_attached() -> bool:
	return _trap != null

## Consume up to max_count matching errors so an intentional negative test does
## not fail the leg. Scoped to one substring per call; blanket suppression is
## not supported.
func allow_next(substring: String, max_count := 1) -> void:
	if substring.is_empty() or max_count < 1:
		return
	_allowances.append({"substring": substring, "max_count": max_count})

## Run an action that must emit a matching error. Fails the leg when the
## expected error never happens.
func expect_error(substring: String, action: Callable) -> bool:
	var before := 0
	if _trap != null:
		before = _trap.records.size()
	action.call()
	if _trap == null:
		_missing(substring, "gate not attached")
		return false
	for idx in range(before, _trap.records.size()):
		if _consumed.has(idx):
			continue
		if str(_trap.records[idx].get("message", "")).contains(substring):
			_consumed[idx] = true
			return true
	_missing(substring, "no matching error was emitted")
	return false

## Print and persist any unexpected errors. Returns true when the leg is clean.
func check(phase := "") -> bool:
	var errors := unexpected()
	if errors.is_empty() and _expected_missing.is_empty():
		return true
	if not errors.is_empty():
		printerr("%s %d unexpected error(s)%s" % [
			TAG, errors.size(), (" at " + phase) if not phase.is_empty() else ""])
		for rec in errors:
			printerr("  %s:%d: %s" % [
				str(rec.get("file", "?")), int(rec.get("line", 0)),
				str(rec.get("message", ""))])
			var frame := str(rec.get("frame", ""))
			if not frame.is_empty():
				printerr("    at " + frame)
	for rec in _expected_missing:
		printerr("%s expected error missing: %s (%s)" % [
			TAG, str(rec.get("message", "")), str(rec.get("file", ""))])
	_write_payload(errors, phase)
	return false

func unexpected() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _trap == null:
		return out
	var budget: Dictionary = {}
	for rule in _allowances:
		var key := str(rule.get("substring", ""))
		budget[key] = int(budget.get(key, 0)) + int(rule.get("max_count", 1))
	for idx in range(_trap.records.size()):
		if _consumed.has(idx):
			continue
		var rec: Dictionary = _trap.records[idx]
		var matched := false
		for rule in _allowances:
			var key := str(rule.get("substring", ""))
			if int(budget.get(key, 0)) <= 0:
				continue
			if str(rec.get("message", "")).contains(key):
				budget[key] = int(budget[key]) - 1
				_consumed[idx] = true
				matched = true
				break
		if not matched:
			out.append(rec)
	return out

func _missing(substring: String, why: String) -> void:
	_expected_missing.append({"message": substring, "file": why})

func _parse_fail_file() -> void:
	for arg in OS.get_cmdline_user_args():
		var raw := str(arg).strip_edges()
		if raw.begins_with("--fail-file="):
			var value := raw.substr(12).strip_edges()
			if not value.is_empty():
				fail_file = value

func _script_leg() -> String:
	for arg in OS.get_cmdline_args():
		var raw := str(arg)
		if raw.contains("res://tools/e2e/"):
			return raw.get_file().get_basename()
	return "e2e"

func _replay_command() -> String:
	var res := _script_res_path()
	if res.is_empty() and not leg.is_empty():
		res = "res://tools/e2e/%s.gd" % leg
	if res.is_empty():
		return "godot --headless --path . --script res://tools/e2e/<leg>.gd"
	return "godot --headless --path . --script %s" % res

func _write_payload(errors: Array[Dictionary], phase: String) -> void:
	if fail_file.is_empty():
		return
	var dir := fail_file.get_base_dir()
	if not dir.is_empty():
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var rows: Array = []
	for rec in errors:
		rows.append({
			"file": str(rec.get("file", "")),
			"line": int(rec.get("line", 0)),
			"message": str(rec.get("message", "")),
			"frame": str(rec.get("frame", "")),
		})
	var missing: Array = []
	for rec in _expected_missing:
		missing.append({
			"expected": str(rec.get("message", "")),
			"reason": str(rec.get("file", "")),
		})
	var summary := ""
	if not rows.is_empty():
		summary = str((rows[0] as Dictionary).get("message", ""))
	elif not missing.is_empty():
		summary = "expected error missing: %s" % str((missing[0] as Dictionary).get("expected", ""))
	var payload := {
		"gate": "e2e_runtime_gate",
		"leg": leg,
		"script": _script_res_path(),
		"phase": phase,
		"summary": summary,
		"replay": _replay_command(),
		"error_count": rows.size(),
		"errors": rows,
		"missing_expected": missing,
	}
	var handle := FileAccess.open(fail_file, FileAccess.WRITE)
	if handle == null:
		printerr("%s could not write fail file %s" % [TAG, fail_file])
		return
	handle.store_string(JSON.stringify(payload, "  "))
	handle.close()

func _script_res_path() -> String:
	for arg in OS.get_cmdline_args():
		var raw := str(arg)
		if raw.contains("res://") and raw.ends_with(".gd"):
			return raw if raw.begins_with("res://") else "res://" + raw
	return ""
