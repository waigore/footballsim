class_name DugoutConstraints
extends ConstraintDomain


const DEFERRED := []
const SCOPES := ["cap", "noop", "momentum", "poll", "reaction", "snapshot"]
const DOMAIN := "dugout"

const ID_CAP := "C-DUG-01"
const ID_NOOP := "C-DUG-02"
const ID_MOMENTUM := "C-DUG-03"
const ID_POLL := "C-DUG-04"
const ID_REACTION := "C-DUG-05"
const ID_SNAPSHOT := "C-DUG-06"

const TACTICS_CAP := 3
const EARLIEST := 900.0
const MIN_GAP := 420.0
const POLL_TRIGGERS := ["fatigue", "chasing"]
const EVENT_TRIGGERS := ["goal_for", "goal_against", "red_against", "red_for",
	"opponent_change", "half_time", "et_break"]

static var enabled := false
static var assert_on_breach := false


static func audit(scope: String, record: Dictionary) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	var found: Array = []
	match scope:
		"cap":
			found.append_array(_cap(record))
		"noop":
			found.append_array(_noop(record))
		"momentum":
			found.append_array(_momentum(record))
		"poll":
			found.append_array(_poll(record))
		"reaction":
			found.append_array(_reaction(record))
		"snapshot":
			found.append_array(_snapshot(record))
	return finish_log(DOMAIN, scope, found, assert_on_breach)


static func _cap(record: Dictionary) -> Array:
	var found: Array = []
	var changes := int(record.get("changes", 0))
	if changes > TACTICS_CAP:
		found.append(breach(ID_CAP, "a side used %d tactics changes" % changes))
	var clock := float(record.get("clock", 0.0))
	var trigger := str(record.get("trigger", ""))
	if clock < EARLIEST and trigger != "" and trigger != "red_against":
		found.append(breach(ID_CAP, "a %s change fired at %.0fs" % [trigger, clock]))
	if record.has("since_prev") and record.has("gap"):
		var since := float(record["since_prev"])
		var gap := float(record["gap"])
		if since + 0.001 < gap and changes > 0:
			found.append(breach(ID_CAP, "patience floor broken (%.0fs < %.0fs)" % [since, gap]))
	return found


static func _noop(record: Dictionary) -> Array:
	if bool(record.get("mutated", true)):
		return []
	var found: Array = []
	if int(record.get("changes_delta", 0)) != 0:
		found.append(breach(ID_NOOP, "a no-op still spent a tactics change"))
	if bool(record.get("emitted", false)):
		found.append(breach(ID_NOOP, "a no-op still emitted a tactics event"))
	if bool(record.get("reacted", false)):
		found.append(breach(ID_NOOP, "a no-op still triggered react_to"))
	return found


static func _momentum(record: Dictionary) -> Array:
	if bool(record.get("momentum_only", false)) and bool(record.get("decision_changed", false)):
		return [breach(ID_MOMENTUM, "momentum alone changed a dugout decision")]
	return []


static func _poll(record: Dictionary) -> Array:
	var found: Array = []
	var trigger := str(record.get("trigger", ""))
	if trigger == "phase" or trigger == "card":
		found.append(breach(ID_POLL, "a removed %s trigger still fired" % trigger))
	if bool(record.get("reads_momentum", false)):
		found.append(breach(ID_POLL, "the dugout poll read momentum"))
	var inputs: Array = record.get("inputs", [])
	for key in inputs:
		if str(key) == "momentum":
			found.append(breach(ID_POLL, "poll inputs named momentum"))
	if trigger == "fatigue":
		if float(record.get("clock", 0.0)) <= 3300.0 \
				or int(record.get("margin", 0)) < 0 \
				or float(record.get("avg_stamina", 1.0)) >= 0.62:
			found.append(breach(ID_POLL, "fatigue fired outside its score and stamina window"))
	if trigger == "chasing":
		if float(record.get("clock", 0.0)) <= 4200.0 or int(record.get("margin", 0)) >= 0:
			found.append(breach(ID_POLL, "chasing fired outside its late trailing window"))
	if trigger == "goal_for" and bool(record.get("dropped_while_trailing", false)):
		found.append(breach(ID_POLL, "goal_for dropped mentality while still trailing"))
	if trigger == "yellow" or bool(record.get("yellow_tactics", false)):
		found.append(breach(ID_POLL, "a yellow card mutated the tactics board"))
	return found


static func _reaction(record: Dictionary) -> Array:
	if bool(record.get("cascade", false)):
		return [breach(ID_REACTION, "react_to cascaded beyond one hop")]
	if int(record.get("hops", 1)) > 1:
		return [breach(ID_REACTION, "react_to ran %d hops" % int(record.get("hops", 1)))]
	return []


static func _snapshot(record: Dictionary) -> Array:
	var found: Array = []
	if bool(record.get("diverged", false)):
		found.append(breach(ID_SNAPSHOT, "identical seeds produced different boards"))
	var before: Variant = record.get("before", {})
	var after: Variant = record.get("after", {})
	if before is Dictionary and after is Dictionary:
		for key in ["changes", "last_change", "eval_timer", "tactics", "decisions"]:
			if str((before as Dictionary).get(key, null)) != str((after as Dictionary).get(key, null)):
				found.append(breach(ID_SNAPSHOT, "snapshot lost %s" % key))
				break
		var decisions: Array = (after as Dictionary).get("decisions", [])
		for row in decisions:
			if row is Dictionary and not (row as Dictionary).has("reason"):
				found.append(breach(ID_SNAPSHOT, "a decision lost its reason key"))
				break
	return found


static func checked_ids() -> Array:
	return [ID_CAP, ID_NOOP, ID_MOMENTUM, ID_POLL, ID_REACTION, ID_SNAPSHOT]


static func registry_counts() -> Dictionary:
	return ConstraintRegistry.counts("dugout")


static func breaches() -> Array:
	return log_of(DOMAIN)


static func clear() -> void:
	clear_log(DOMAIN)
