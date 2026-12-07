extends GdToolsTest


const FOUL_DOMAIN := "fouls"
const HANDBALL_DOMAIN := "handball"


func before_all() -> void:
	FoulConstraints.assert_on_breach = false
	HandballConstraints.assert_on_breach = false
	AddedTimeConstraints.assert_on_breach = false
	AttrLiveConstraints.assert_on_breach = false
	MatchMovementConstraints.assert_on_breach = false
	MatchShapeConstraints.assert_on_breach = false
	MatchKeeperChecks.assert_on_breach = false
	_clear_domains()


func after_all() -> void:
	FoulConstraints.assert_on_breach = false
	HandballConstraints.assert_on_breach = false
	AddedTimeConstraints.assert_on_breach = false
	AttrLiveConstraints.assert_on_breach = false
	MatchMovementConstraints.assert_on_breach = false
	MatchShapeConstraints.assert_on_breach = false
	MatchKeeperChecks.assert_on_breach = false
	_clear_domains()


func _clear_domains() -> void:
	FoulConstraints.clear()
	HandballConstraints.clear()
	AddedTimeConstraints.clear()
	AttrLiveConstraints.clear()
	MatchMovementConstraints.clear()
	MatchShapeConstraints.clear()
	MatchKeeperChecks.clear()
	ConstraintDomain.clear_log("test_log")


func _foul_breach() -> void:
	FoulConstraints.audit("foul", {
		"advanced": true, "cover": 1, "in_box": false,
		"restart": "penalty", "card": "yellow",
	})


func _handball_breach() -> void:
	HandballConstraints.audit("handball", {
		"keeper": false, "in_box": true, "awarded": true, "restart": "free_kick",
		"pos_x": 0.0, "pos_y": 0.0, "card": "yellow",
		"already_booked": false, "sent_off": false, "defending_dir": 1,
	})


func test_each_domain_keeps_its_own_log() -> void:
	_clear_domains()
	_foul_breach()
	assert_true(not FoulConstraints.breaches().is_empty(), "the foul breach was not logged")
	assert_true(HandballConstraints.breaches().is_empty(), "a foul leaked into the handball log")


func test_clearing_one_domain_keeps_the_other() -> void:
	_clear_domains()
	_foul_breach()
	_handball_breach()
	FoulConstraints.clear()
	assert_true(FoulConstraints.breaches().is_empty(), "the foul log did not clear")
	assert_true(not HandballConstraints.breaches().is_empty(),
		"clearing fouls wiped the handball log")


func test_repeating_a_record_does_not_duplicate() -> void:
	_clear_domains()
	_foul_breach()
	var once := FoulConstraints.breaches().size()
	_foul_breach()
	assert_eq(FoulConstraints.breaches().size(), once, "the same breach was logged twice")


func test_the_log_stays_under_the_cap() -> void:
	_clear_domains()
	var found: Array = []
	for i in range(ConstraintDomain.CAP + 5):
		found.append({"id": "C-TEST-%02d" % i, "detail": "entry %d" % i})
	ConstraintDomain.log_record("test_log", found)
	assert_eq(ConstraintDomain.log_of("test_log").size(), ConstraintDomain.CAP,
		"the shared log exceeded its cap")


func test_the_log_door_serves_and_clears_every_oracle() -> void:
	_clear_domains()
	ConstraintDomain.log_record("test_log", [])
	assert_true(ConstraintDomain.log_of("test_log").is_empty(),
		"an empty batch was logged")
	for oracle in [AddedTimeConstraints, AttrLiveConstraints, MatchMovementConstraints,
			MatchShapeConstraints, MatchKeeperChecks]:
		oracle.clear()
		assert_true(oracle.breaches().is_empty(), "a stale log survived the clear")


func test_unknown_scope_reports_without_logging() -> void:
	_clear_domains()
	var report := FoulConstraints.audit("not_a_scope", {})
	assert_eq(str(report.get("reason", "")), "unknown_scope", "the scope guard did not fire")
	assert_true(FoulConstraints.breaches().is_empty(), "a bad scope still logged a breach")


func test_empty_log_record_is_a_no_op() -> void:
	_clear_domains()
	ConstraintDomain.log_record("test_log", [])
	assert_true(ConstraintDomain.log_of("test_log").is_empty(),
		"an empty record still wrote into the shared log")


func test_finish_log_keeps_clean_findings_off_the_log() -> void:
	_clear_domains()
	var report := ConstraintDomain.finish_log("test_log", "open", [], false)
	assert_true(bool(report.get("ok", false)), "a clean finish_log did not report ok")
	assert_true(ConstraintDomain.log_of("test_log").is_empty(),
		"a clean finish_log still wrote a breach")


func test_oracle_doors_expose_breaches_and_clear() -> void:
	_clear_domains()
	assert_true(AddedTimeConstraints.breaches().is_empty(), "added-time door was not empty")
	assert_true(AttrLiveConstraints.breaches().is_empty(), "live-attrs door was not empty")
	assert_true(MatchMovementConstraints.breaches().is_empty(), "movement door was not empty")
	assert_true(MatchShapeConstraints.breaches().is_empty(), "shape door was not empty")
	assert_true(MatchKeeperChecks.breaches().is_empty(), "keeper door was not empty")
	AddedTimeConstraints.clear()
	AttrLiveConstraints.clear()
	MatchMovementConstraints.clear()
	MatchShapeConstraints.clear()
	MatchKeeperChecks.clear()
	assert_true(AddedTimeConstraints.breaches().is_empty(), "added-time clear left a residue")
	assert_true(AttrLiveConstraints.breaches().is_empty(), "live-attrs clear left a residue")
	assert_true(MatchMovementConstraints.breaches().is_empty(), "movement clear left a residue")
	assert_true(MatchShapeConstraints.breaches().is_empty(), "shape clear left a residue")
	assert_true(MatchKeeperChecks.breaches().is_empty(), "keeper clear left a residue")


func test_keeper_fault_paths_still_write_through_the_log_door() -> void:
	_clear_domains()
	var ban := MatchKeeperChecks.audit("claim", {
		"hands_used": true, "in_box": true, "saved": true, "restart": "",
		"indirect": false, "last_team": 0, "keeper_team": 0, "last_kind": "kick",
		"last_id": 3, "keeper_id": 0,
	})
	assert_eq(str((ban.get("breaches", []) as Array)[0]["id"]), MatchKeeperChecks.ID_BAN,
		"a teammate kick save did not fault under the ban rule")
	var rehandle := MatchKeeperChecks.audit("claim", {
		"hands_used": true, "in_box": true, "saved": true, "restart": "",
		"indirect": false, "last_team": 0, "keeper_team": 0, "last_kind": "parry",
		"last_id": 0, "keeper_id": 0,
	})
	assert_eq(str((rehandle.get("breaches", []) as Array)[0]["id"]), MatchKeeperChecks.ID_REHANDLE,
		"a re-handle save did not fault under the rehandle rule")
	var eight := MatchKeeperChecks.audit("eight", {
		"hands_used": true, "hand_seconds": 9.0, "restart": "", "corner_side_ok": false,
	})
	assert_eq(str((eight.get("breaches", []) as Array)[0]["id"]), MatchKeeperChecks.ID_EIGHT,
		"an overtime hold without a corner did not fault")
	var hold := MatchKeeperChecks.audit("hold", {"holding": true, "stripped": true})
	assert_eq(str((hold.get("breaches", []) as Array)[0]["id"]), MatchKeeperChecks.ID_HOLD,
		"a stripped hold did not fault")
	var short := MatchKeeperChecks.audit("release", {
		"short": true, "possession": 0.5, "pressure": 0.5, "roll": true, "mate_near": true,
	})
	assert_eq(str((short.get("breaches", []) as Array)[0]["id"]), MatchKeeperChecks.ID_SHORT,
		"an under-gated short kick did not fault")
	assert_true(not MatchKeeperChecks.breaches().is_empty(),
		"keeper faults never reached the shared log door")
