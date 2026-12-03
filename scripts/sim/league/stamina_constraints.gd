class_name StaminaConstraints
extends ConstraintDomain


const DEFERRED := []
const SCOPES := ["tick", "start", "drain", "read", "carry", "select", "law"]
const DOMAIN := "stamina"

const ID_BOUNDS := "C-STAM-01"
const ID_STARTS := "C-STAM-02"
const ID_MONOTONE := "C-STAM-03"
const ID_DRAIN := "C-STAM-04"
const ID_READ := "C-STAM-05"
const ID_CARRY := "C-STAM-06"
const ID_SELECT := "C-STAM-07"
const ID_LAW := "C-STAM-08"

const TOL := 0.0005

static var assert_on_breach := false


static func audit(scope: String, record: Dictionary) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	var found: Array = []
	if scope == "tick":
		found.append_array(_bounds(record))
		found.append_array(_monotone(record))
	elif scope == "start":
		found.append_array(_starts(record))
	elif scope == "drain":
		found.append_array(_drain(record))
	elif scope == "read":
		found.append_array(_reads(record))
	elif scope == "carry":
		found.append_array(_carry(record))
	elif scope == "select":
		found.append_array(_select(record))
	elif scope == "law":
		found.append_array(_law(record))
	return finish(DOMAIN, scope, found, assert_on_breach)


static func _bounds(r: Dictionary) -> Array:
	var found: Array = []
	var stamina := float(r.get("stamina", 0.7))
	if stamina < 0.25 - TOL or stamina > 1.0 + TOL:
		found.append(breach(ID_BOUNDS, "match stamina %.4f left the 0.25-1.0 band" % stamina))
	var condition := float(r.get("condition", 0.8))
	if condition < 0.0 - TOL or condition > 1.0 + TOL:
		found.append(breach(ID_BOUNDS, "season condition %.4f left the 0-1 band" % condition))
	return found


static func _monotone(r: Dictionary) -> Array:
	var before := float(r.get("before", 0.8))
	var after := float(r.get("after", 0.7))
	var phase := str(r.get("phase", "play"))
	var found: Array = []
	if phase == "play":
		if after > before + TOL:
			found.append(breach(ID_MONOTONE,
				"stamina rose from %.4f to %.4f during play" % [before, after]))
	elif phase == "half_time":
		var ceiling := minf(1.0, before + 0.06)
		if after > ceiling + TOL:
			found.append(breach(ID_MONOTONE,
				"half-time top-up %.4f over the %.4f ceiling" % [after, ceiling]))
		if after < before - TOL:
			found.append(breach(ID_MONOTONE, "half-time dropped a body from %.4f to %.4f"
				% [before, after]))
	elif phase == "et_break":
		var et_ceiling := minf(1.0, before + 0.03)
		if after > et_ceiling + TOL:
			found.append(breach(ID_MONOTONE,
				"extra-time top-up %.4f over the %.4f ceiling" % [after, et_ceiling]))
	return found


static func _starts(r: Dictionary) -> Array:
	var carried := float(r.get("carried", 1.0))
	var expected := clampf(carried, 0.25, 1.0)
	var start := float(r.get("start", expected))
	var found: Array = []
	if absf(start - expected) > TOL:
		found.append(breach(ID_STARTS, "an XI start %.4f does not match the carried %.4f"
			% [start, expected]))
	if bool(r.get("is_sub", false)):
		var entered := float(r.get("entered", expected))
		if absf(entered - expected) > TOL:
			found.append(breach(ID_STARTS,
				"a substitute entered at %.4f, not his own %.4f" % [entered, expected]))
	return found


static func _drain(r: Dictionary) -> Array:
	var sta := float(r.get("sta", 70.0))
	var intensity := float(r.get("intensity", 0.5))
	var venue := str(r.get("venue", "neutral"))
	var factor := 1.0
	if venue == "home":
		factor = 0.96
	elif venue == "away":
		factor = 1.02
	var expected: float = (Attrs.STAMINA_BASE + intensity * intensity
		* Attrs.STAMINA_EXERTION) * Attrs.stamina_factor_from(sta) * factor
	var drain := float(r.get("drain", expected))
	var found: Array = []
	if absf(drain - expected) > 0.00001:
		found.append(breach(ID_DRAIN, "a %s drain %.6f ignored the law's %.6f"
			% [venue, drain, expected]))
	return found


static func _reads(r: Dictionary) -> Array:
	var stamina := float(r.get("stamina", 0.6))
	var found: Array = []
	var move := float(r.get("move_scale", Attrs.stamina_move_scale(stamina)))
	if absf(move - Attrs.stamina_move_scale(stamina)) > TOL:
		found.append(breach(ID_READ, "movement scaled to %.4f, not %.4f"
			% [move, Attrs.stamina_move_scale(stamina)]))
	var injury := float(r.get("injury_chance", 0.25 + (1.0 - stamina) * 0.55))
	if absf(injury - (0.25 + (1.0 - stamina) * 0.55)) > TOL:
		found.append(breach(ID_READ, "injury chance read %.4f, not %.4f"
			% [injury, 0.25 + (1.0 - stamina) * 0.55]))
	return found


static func _carry(r: Dictionary) -> Array:
	var found: Array = []
	var end := float(r.get("end_stamina", 0.6))
	var condition := float(r.get("condition", end))
	var raised := float(r.get("day_raised", 0.0))
	if raised <= 0.0 and absf(condition - end) > TOL:
		found.append(breach(ID_CARRY, "condition %.4f does not follow the end stamina %.4f"
			% [condition, end]))
	if raised > 0.0 and condition < end - TOL:
		found.append(breach(ID_CARRY, "a day tick lowered condition from %.4f to %.4f"
			% [end, condition]))
	if bool(r.get("season_reset", false)) and absf(condition - 1.0) > TOL:
		found.append(breach(ID_CARRY, "the season boundary left condition at %.4f" % condition))
	return found


static func _select(r: Dictionary) -> Array:
	var found: Array = []
	var picked_condition := float(r.get("picked_condition", 0.6))
	var passed_condition := float(r.get("passed_condition", 0.6))
	var picked_ovr := float(r.get("picked_ovr", 80.0))
	var passed_ovr := float(r.get("passed_ovr", 80.0))
	if passed_condition > picked_condition + TOL and passed_ovr >= picked_ovr - TOL:
		found.append(breach(ID_SELECT,
			"a fresher equal-ovr body (%.2f) was passed over for %.2f"
			% [passed_condition, picked_condition]))
	if picked_condition < 0.40 - TOL and not bool(r.get("short", false)):
		found.append(breach(ID_SELECT,
			"a %.2f-condition body started with eleven available" % picked_condition))
	return found


static func _law(r: Dictionary) -> Array:
	var start := float(r.get("start", 1.0))
	var sta := float(r.get("sta", 70.0))
	var minutes := float(r.get("minutes", 90.0))
	var expected := start - 0.42 * (minutes / 90.0) * Attrs.stamina_factor_from(sta)
	var auto := float(r.get("auto_condition", expected))
	var found: Array = []
	if absf(auto - expected) > TOL:
		found.append(breach(ID_LAW,
			"the auto path ended at %.4f, not the watched law's %.4f" % [auto, expected]))
	return found


static func checked_ids() -> Array:
	return [ID_BOUNDS, ID_STARTS, ID_MONOTONE, ID_DRAIN, ID_READ, ID_CARRY, ID_SELECT,
		ID_LAW]


static func registry_counts() -> Dictionary:
	return ConstraintRegistry.counts(DOMAIN)


static func breaches() -> Array:
	return ConstraintBreaches.breaches_for(DOMAIN)


static func clear() -> void:
	ConstraintBreaches.clear_domain(DOMAIN)
