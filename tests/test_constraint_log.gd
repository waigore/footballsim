extends GdToolsTest


const FOUL_DOMAIN := "fouls"
const HANDBALL_DOMAIN := "handball"


func before_all() -> void:
	FoulConstraints.assert_on_breach = false
	HandballConstraints.assert_on_breach = false
	_clear_domains()


func after_all() -> void:
	FoulConstraints.assert_on_breach = false
	HandballConstraints.assert_on_breach = false
	_clear_domains()


func _clear_domains() -> void:
	FoulConstraints.clear()
	HandballConstraints.clear()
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


func test_unknown_scope_reports_without_logging() -> void:
	_clear_domains()
	var report := FoulConstraints.audit("not_a_scope", {})
	assert_eq(str(report.get("reason", "")), "unknown_scope", "the scope guard did not fire")
	assert_true(FoulConstraints.breaches().is_empty(), "a bad scope still logged a breach")
