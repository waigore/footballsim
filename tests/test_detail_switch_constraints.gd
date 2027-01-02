extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_detail_switch_2888")
var CACHE_DIR := TestScratch.dir("cache_detail_switch_2888")
var save: LeagueSave = null


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestCustomClubFixture.use_dir(SAVE_DIR)
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	save = LeagueSaveBoot.create("Detail Switch", TestCustomClubFixture.rules(), 9,
		["PL", "CH", "L1"], "in_progress", ["PL"])
	LeagueSave.current = save
	assert_not_null(save)
	save.ensure_open()


func after_all() -> void:
	TestCustomClubFixture.close()
	TestCustomClubFixture.reset_dir()
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for raw in report.get("breaches", []):
		out.append(str((raw as Dictionary).get("id", "")))
	return out


func _has(text: Variant, part: String) -> void:
	assert_true(str(text).contains(part), str(text))


func _reset_pending() -> void:
	PLDatabase.execute("UPDATE save_competition SET pending_detail = '';")
	save.reload()


func _details() -> Dictionary:
	var out := {}
	for raw in save.actives:
		out[str(raw)] = save.detail_of(str(raw))
	return out


func _pending() -> Dictionary:
	var out := {}
	for raw in save.actives:
		out[str(raw)] = save.pending_detail_of(str(raw))
	return out


func _record(request: Dictionary, operation: Callable) -> Dictionary:
	var details := _details()
	var pending := _pending()
	var hosts: Dictionary = SimulationDetailReads.hosts_of(save)
	var result: Dictionary = operation.call()
	return {
		"actives": save.actives.duplicate(),
		"details": details,
		"pending": pending,
		"hosts": hosts,
		"request": request,
		"result": {"ok": bool(result.get("ok", false)),
			"code": str(result.get("code", "")), "reason": str(result.get("reason", ""))},
		"after": {"pending": _pending()},
	}


func _scan(case: Dictionary) -> Array:
	return _ids(LeagueSetupConstraints.scan("detail_switch", {"detail_cases": [case]}))


func test_detail_switch_cases_prove_the_interactive_queue_rules() -> void:
	var cases: Array = []
	_reset_pending()
	cases.append(_record({"kind": "competition", "competition_id": "PL", "detail": "full"},
		func() -> Dictionary: return SimulationDetailQueue.queue_competition(save, "PL", "full")))
	_reset_pending()
	cases.append(_record({"kind": "competition", "competition_id": "CH", "detail": "full"},
		func() -> Dictionary: return SimulationDetailQueue.queue_competition(save, "CH", "full")))
	_reset_pending()
	cases.append(_record({"kind": "cancel_competition", "competition_id": "CH"},
		func() -> Dictionary: return SimulationDetailQueue.cancel_competition(save, "CH")))
	_reset_pending()
	cases.append(_record({"kind": "nation_floor", "country": "England", "floor_id": "CH"},
		func() -> Dictionary: return SimulationDetailQueue.queue_nation_floor(save, "England", "CH")))
	_reset_pending()
	cases.append(_record({"kind": "cancel_nation", "country": "England"},
		func() -> Dictionary: return SimulationDetailQueue.cancel_nation(save, "England")))
	_reset_pending()
	cases.append(_record({"kind": "nation_floor", "country": "England", "floor_id": ""},
		func() -> Dictionary: return SimulationDetailQueue.queue_nation_floor(save, "England", "")))
	_reset_pending()
	cases.append(_record({"kind": "cancel_all"},
		func() -> Dictionary: return SimulationDetailQueue.cancel_all(save)))
	_reset_pending()
	cases.append(_record({"kind": "competition", "competition_id": "ZZ", "detail": "full"},
		func() -> Dictionary: return SimulationDetailQueue.queue_competition(save, "ZZ", "full")))
	cases.append(_record({"kind": "competition", "competition_id": "CH", "detail": "medium"},
		func() -> Dictionary: return SimulationDetailQueue.queue_competition(save, "CH", "medium")))
	cases.append(_record({"kind": "nation_floor", "country": "Narnia", "floor_id": ""},
		func() -> Dictionary: return SimulationDetailQueue.queue_nation_floor(save, "Narnia", "")))
	cases.append(_record({"kind": "nation_floor", "country": "England", "floor_id": "L2"},
		func() -> Dictionary: return SimulationDetailQueue.queue_nation_floor(save, "England", "L2")))
	for case in cases:
		assert_eq(_scan(case), [], str(case["request"]))
	_reset_pending()


func test_detail_switch_cases_detect_broken_records() -> void:
	_reset_pending()
	var upgrade := _record({"kind": "competition", "competition_id": "L1", "detail": "full"},
		func() -> Dictionary: return SimulationDetailQueue.queue_competition(save, "L1", "full"))
	assert_eq(_scan(upgrade), [], "the upgrade case should be clean")
	var lost := upgrade.duplicate(true)
	(lost["after"]["pending"] as Dictionary)["CH"] = ""
	assert_true(_scan(lost).has("C-SETUP-19"), "a lost cascade pending was not caught")
	var gap := upgrade.duplicate(true)
	(gap["after"]["pending"] as Dictionary)["CH"] = ""
	(gap["after"]["pending"] as Dictionary)["L1"] = "full"
	assert_true(_scan(gap).has("C-SETUP-19"), "a gap below a Fast tier was not caught")
	var noop := upgrade.duplicate(true)
	(noop["after"]["pending"] as Dictionary)["PL"] = "full"
	assert_true(_scan(noop).has("C-SETUP-19"), "a no-op pending was not caught")
	var fake_ok := upgrade.duplicate(true)
	fake_ok["result"]["ok"] = false
	assert_true(_scan(fake_ok).has("C-SETUP-19"), "a wrong request verdict was not caught")
	var refused := _record({"kind": "competition", "competition_id": "PL", "detail": "fast"},
		func() -> Dictionary: return SimulationDetailQueue.queue_competition(save, "PL", "fast"))
	assert_eq(_scan(refused), [], "the last-Full refusal should be clean")
	var write_through := refused.duplicate(true)
	(write_through["after"]["pending"] as Dictionary)["PL"] = "fast"
	assert_true(_scan(write_through).has("C-SETUP-19"),
		"a refusal that changed pending was not caught")
	var dropped := refused.duplicate(true)
	dropped["result"]["ok"] = true
	dropped["result"]["code"] = ""
	(dropped["after"]["pending"] as Dictionary)["PL"] = ""
	assert_true(_scan(dropped).has("C-SETUP-19"), "a claimed success that empties Full was not caught")
	var host_lock := {"actives": ["PL", "CH"], "details": {"PL": "full", "CH": "full"},
		"pending": {"PL": "", "CH": ""}, "hosts": {"CH": ["Test FC"]},
		"request": {"kind": "competition", "competition_id": "CH", "detail": "fast"},
		"result": {"ok": true, "code": "", "reason": ""},
		"after": {"pending": {"PL": "", "CH": "fast"}}}
	assert_true(_scan(host_lock).has("C-SETUP-19"),
		"a downgrade of a custom-club league was not caught")
	var upper_lock := {"actives": ["PL", "CH", "L1"],
		"details": {"PL": "full", "CH": "full", "L1": "full"},
		"pending": {"PL": "", "CH": "", "L1": ""}, "hosts": {"CH": ["Test FC"]},
		"request": {"kind": "competition", "competition_id": "PL", "detail": "fast"},
		"result": {"ok": true, "code": "", "reason": ""},
		"after": {"pending": {"PL": "fast", "CH": "", "L1": ""}}}
	assert_true(_scan(upper_lock).has("C-SETUP-19"),
		"a downgrade of a tier above a custom-club league was not caught")
	var custom_lock := {"actives": ["PL", "custom:abc"],
		"details": {"PL": "full", "custom:abc": "full"},
		"pending": {"PL": "", "custom:abc": ""}, "hosts": {},
		"request": {"kind": "competition", "competition_id": "custom:abc", "detail": "fast"},
		"result": {"ok": true, "code": "", "reason": ""},
		"after": {"pending": {"PL": "", "custom:abc": "fast"}}}
	assert_true(_scan(custom_lock).has("C-SETUP-19"),
		"a downgrade of a custom competition was not caught")
	_reset_pending()
