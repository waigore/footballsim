class_name AddedTimeConstraints
extends ConstraintDomain


const DEFERRED := []
const SCOPES := ["credit", "board"]
const DOMAIN := "added_time"

const CATALOG := ["goal", "injury", "card", "substitution", "significant_restart"]
const ROUTINE_RESTARTS := ["throw_in", "corner", "free_kick", "goal_kick", "kickoff"]
const HOLD_KINDS := ["throw_in", "goal_kick", "corner", "free_kick"]
const SIGNIFICANT_WAIT := 2.4

const ID_CATALOG := "C-ADDED-01"
const ID_BOOKED := "C-ADDED-02"
const ID_INJURY := "C-ADDED-03"
const ID_GOAL := "C-ADDED-04"
const ID_SUB := "C-ADDED-05"
const ID_BOARD := "C-ADDED-06"
const ID_SIGNIFICANT := "C-ADDED-07"

const FIRST_BASE := 20.0
const FIRST_RAND := 50.0
const FIRST_PER := 4.0
const FIRST_CAP := 100.0
const SECOND_BASE := 90.0
const SECOND_RAND := 90.0
const SECOND_PER := 8.0
const SECOND_CAP := 120.0
const EPSILON := 0.001

static var enabled := false
static var assert_on_breach := false


static func audit(scope: String, record: Dictionary) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	var found: Array = []
	if scope == "board":
		found.append_array(_board(record))
	else:
		found.append_array(_catalog(record))
		found.append_array(_booked(record))
		found.append_array(_injury(record))
		found.append_array(_goal(record))
		found.append_array(_substitution(record))
		found.append_array(_significant_restart(record))
	return finish_log(DOMAIN, scope, found, assert_on_breach)


static func catalog_has(cause: String) -> bool:
	return CATALOG.has(cause)


static func board_of(half: int, count: int, jitter: float) -> float:
	if half == 1:
		return FIRST_BASE + jitter + minf(FIRST_CAP, float(count) * FIRST_PER)
	return SECOND_BASE + jitter + minf(SECOND_CAP, float(count) * SECOND_PER)


static func _catalog(record: Dictionary) -> Array:
	var cause := str(record.get("cause", ""))
	if bool(record.get("credited", false)) and not CATALOG.has(cause):
		return [breach(ID_CATALOG, "a %s credited the board" % cause)]
	return []


static func _booked(record: Dictionary) -> Array:
	if str(record.get("cause", "")) != "card":
		return []
	var kind := str(record.get("restart", ""))
	if kind != "free_kick" and kind != "penalty":
		return []
	if bool(record.get("credited", false)):
		return []
	return [breach(ID_BOOKED, "a booked foul earned no credit")]


static func _injury(record: Dictionary) -> Array:
	if str(record.get("cause", "")) != "injury":
		return []
	if bool(record.get("credited", false)):
		return []
	return [breach(ID_INJURY, "an injury earned no credit")]


static func _goal(record: Dictionary) -> Array:
	var cause := str(record.get("cause", ""))
	if cause == "goal" and not bool(record.get("credited", false)):
		return [breach(ID_GOAL, "a goal earned no credit")]
	if cause == "kickoff" and bool(record.get("credited", false)):
		return [breach(ID_GOAL, "a kickoff credited the board")]
	return []


static func _substitution(record: Dictionary) -> Array:
	if str(record.get("cause", "")) != "substitution":
		return []
	if bool(record.get("credited", false)):
		return []
	if bool(record.get("injury", false)):
		return []
	return [breach(ID_SUB, "a substitution earned no credit")]


static func _significant_restart(record: Dictionary) -> Array:
	if str(record.get("cause", "")) != "significant_restart":
		return []
	var kind := str(record.get("restart", ""))
	var wait := float(record.get("wait", -1.0))
	var half := int(record.get("half", 0))
	var board_open := bool(record.get("board_open", false))
	var already := bool(record.get("already_credited", false))
	var credited := bool(record.get("credited", false))
	var eligible := HOLD_KINDS.has(kind) and (half == 1 or half == 2) and board_open \
		and wait >= SIGNIFICANT_WAIT - EPSILON and not already
	if credited and not eligible:
		return [breach(ID_SIGNIFICANT, "a held %s credited outside the significant-restart rule" % kind)]
	if not credited and eligible:
		return [breach(ID_SIGNIFICANT, "a qualifying %s hold earned no credit" % kind)]
	return []


static func _board(record: Dictionary) -> Array:
	var half := int(record.get("half", 0))
	if half != 1 and half != 2:
		return [breach(ID_BOARD, "a regulation board used half %d" % half)]
	var count := int(record.get("count", 0))
	if count < 0:
		return [breach(ID_BOARD, "a board carried %d credits" % count)]
	var rand_max := FIRST_RAND if half == 1 else SECOND_RAND
	var jitter := float(record.get("random", 0.0))
	var found: Array = []
	if jitter < 0.0 or jitter > rand_max:
		found.append(breach(ID_BOARD, "the random band %.2f sits outside 0..%.2f" % [jitter, rand_max]))
	var expected := board_of(half, count, jitter)
	if absf(float(record.get("added", 0.0)) - expected) > EPSILON:
		found.append(breach(ID_BOARD, "the board read %.2f, formula %.2f" % [
			float(record.get("added", 0.0)), expected]))
	return found


static func checked_ids() -> Array:
	return [ID_CATALOG, ID_BOOKED, ID_INJURY, ID_GOAL, ID_SUB, ID_BOARD, ID_SIGNIFICANT]


static func registry_counts() -> Dictionary:
	return ConstraintRegistry.counts("added_time")


static func breaches() -> Array:
	return log_of(DOMAIN)


static func clear() -> void:
	clear_log(DOMAIN)
