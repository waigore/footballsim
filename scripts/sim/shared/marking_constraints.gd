class_name MarkingConstraints
extends ConstraintDomain


const DEFERRED := []
const SCOPES := ["band", "press", "contract", "wiring"]
const DOMAIN := "marking"

const ID_BAND := "C-MARK-01"
const ID_PRESS := "C-MARK-02"
const ID_CONTRACT := "C-MARK-03"
const ID_WIRING := "C-MARK-04"

const PRESS_VALUES := ["standard", "high"]
const MARK_VALUES := ["zonal", "man"]
const DEFENDING_LABELS := ["standard press", "high press trigger", "zonal marking", "man marking"]

const ZONAL_BAND := 26.0
const MAN_BAND := 30.0
const PRESS_TRAVEL_BASE := 5.0
const PRESS_TRAVEL_PER := 13.0
const PRESS_TRIGGER_BONUS := 4.0
const LOW_PRESS := 0.35
const HIGH_PRESS := 0.65
const DEEP_ZONE := 35.0
const SHADE_DEPTH := 60.0
const CHANGE_CAP := 3
const EPSILON := 0.001

static var enabled := false
static var assert_on_breach := false


static func audit(scope: String, record: Dictionary) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	var found: Array = []
	match scope:
		"band":
			found.append_array(_band(record))
		"press":
			found.append_array(_press(record))
		"contract":
			found.append_array(_contract(record))
		"wiring":
			found.append_array(_wiring(record))
	return finish_log(DOMAIN, scope, found, assert_on_breach)


static func expected_band(marking: Variant) -> float:
	return MAN_BAND if str(marking) == "man" else ZONAL_BAND


static func expected_travel(style: Dictionary) -> float:
	var travel := PRESS_TRAVEL_BASE + PRESS_TRAVEL_PER * float(style.get("press", 0.5))
	if str(style.get("press_trigger", "standard")) == "high":
		travel += PRESS_TRIGGER_BONUS
	return travel


static func expected_budget(style: Dictionary, ball_depth: float, triggered: bool) -> int:
	var press := float(style.get("press", 0.5))
	var trig := str(style.get("press_trigger", "standard"))
	if press < LOW_PRESS and trig != "high":
		return 1
	if press > HIGH_PRESS or trig == "high":
		return 2 if ball_depth >= DEEP_ZONE else 1
	return 2 if triggered else 1


static func expected_shading(style: Dictionary, ball_depth: float) -> bool:
	var press := float(style.get("press", 0.5))
	var trig := str(style.get("press_trigger", "standard"))
	return (press > HIGH_PRESS or trig == "high") and ball_depth > SHADE_DEPTH


static func _band(record: Dictionary) -> Array:
	var marking := record.get("marking", "")
	if not record.has("band"):
		return []
	var expected := expected_band(marking)
	if absf(float(record["band"]) - expected) > EPSILON:
		return [breach(ID_BAND, "%s marking picked up at %.1f m, not %.1f"
			% [str(marking), float(record["band"]), expected])]
	return []


static func _press(record: Dictionary) -> Array:
	var style: Dictionary = record.get("style", {})
	var depth := float(record.get("ball_depth", 0.0))
	var found: Array = []
	if record.has("travel"):
		var expected := expected_travel(style)
		if absf(float(record["travel"]) - expected) > EPSILON:
			found.append(breach(ID_PRESS, "press travel read %.2f m, formula %.2f"
				% [float(record["travel"]), expected]))
	if record.has("budget"):
		var budget := expected_budget(style, depth, bool(record.get("triggered", false)))
		if int(record["budget"]) != budget:
			found.append(breach(ID_PRESS, "the press budget read %d at %.1f m, formula %d"
				% [int(record["budget"]), depth, budget]))
	if record.has("shading"):
		var shade := expected_shading(style, depth)
		if bool(record["shading"]) != shade:
			found.append(breach(ID_PRESS, "cover shading read %s at %.1f m, formula %s"
				% [str(record["shading"]), depth, str(shade)]))
	return found


static func _contract(record: Dictionary) -> Array:
	var found: Array = []
	if not PRESS_VALUES.has(str(record.get("press_trigger", ""))):
		found.append(breach(ID_CONTRACT, "press trigger exposed %s"
			% str(record.get("press_trigger", ""))))
	if not MARK_VALUES.has(str(record.get("marking", ""))):
		found.append(breach(ID_CONTRACT, "marking exposed %s"
			% str(record.get("marking", ""))))
	if record.has("before") and record.has("after") \
			and str(record["before"]) != str(record["after"]):
		found.append(breach(ID_CONTRACT, "the board lost %s across a round trip"
			% str(record["before"])))
	var labels: Array = record.get("labels", [])
	for raw in labels:
		if str(raw).begins_with("opposition"):
			found.append(breach(ID_CONTRACT, "apply emitted the raw key %s" % str(raw)))
	return found


static func _wiring(record: Dictionary) -> Array:
	var found: Array = []
	for raw in record.get("teams", []):
		if not raw is Dictionary:
			continue
		var team: Dictionary = raw
		if not PRESS_VALUES.has(str(team.get("press_trigger", ""))):
			found.append(breach(ID_WIRING, "a board used press trigger %s"
				% str(team.get("press_trigger", ""))))
		if not MARK_VALUES.has(str(team.get("marking", ""))):
			found.append(breach(ID_WIRING, "a board used marking %s"
				% str(team.get("marking", ""))))
		if int(team.get("changes", 0)) > CHANGE_CAP:
			found.append(breach(ID_WIRING, "a dugout used %d changes"
				% int(team.get("changes", 0))))
	return found


static func checked_ids() -> Array:
	return [ID_BAND, ID_PRESS, ID_CONTRACT, ID_WIRING]


static func registry_counts() -> Dictionary:
	return ConstraintRegistry.counts("marking")


static func breaches() -> Array:
	return log_of(DOMAIN)


static func clear() -> void:
	clear_log(DOMAIN)
