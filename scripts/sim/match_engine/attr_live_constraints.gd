class_name AttrLiveConstraints
extends ConstraintDomain


const DEFERRED := []
const SCOPES := ["blend", "bounds", "specialist", "gate"]
const DOMAIN := "live_attrs"

const ID_BLEND := "C-ATTR-01"
const ID_BOUNDS := "C-ATTR-02"
const ID_SPECIALIST := "C-ATTR-03"
const ID_GATE := "C-ATTR-04"

const TOL := 0.0005

const SAMPLE_SUBS := {
	"acceleration": 62, "sprint_speed": 64, "agility": 60, "balance": 60,
	"reactions": 64, "ball_control": 62, "dribbling": 62, "composure": 60,
	"crossing": 58, "curve": 56, "fk_accuracy": 48, "finishing": 70,
	"heading_accuracy": 52, "long_shots": 58, "long_passing": 60,
	"short_passing": 64, "shot_power": 68, "volleys": 50, "aggression": 54,
	"interceptions": 48, "positioning": 66, "vision": 62, "penalties": 58,
	"jumping": 56, "stamina": 66, "strength": 60, "marking_awareness": 44,
	"standing_tackle": 46, "sliding_tackle": 42, "gk_diving": 12,
	"gk_handling": 10, "gk_kicking": 14, "gk_positioning": 8, "gk_reflexes": 16,
}

static var enabled := false
static var assert_on_breach := false
static var _log: Array = []


static func audit(scope: String, record: Dictionary) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	var found: Array = []
	match scope:
		"blend":
			found.append_array(_blend(record))
		"bounds":
			found.append_array(_bounds(record))
		"specialist":
			found.append_array(_specialist(record))
		"gate":
			found.append_array(_gate(record))
	return _finish(scope, found)


static func audit_record(rec: Dictionary) -> Dictionary:
	return audit(str(rec.get("scope", "blend")), rec)


static func _blend(rec: Dictionary) -> Array:
	var found: Array = []
	var face: Dictionary = rec.get("face", {})
	var has_subs: bool = bool(rec.get("has_subs", not _subs(rec).is_empty()))
	if not has_subs:
		var stored: Dictionary = rec.get("stored", {})
		for key in LiveAttrs.FACES:
			if int(face.get(key, -1)) != int(stored.get(key, -1)):
				found.append(breach(ID_BLEND,
					"the %s face did not fall back to the stored bar" % key))
		return found
	var expected := LiveAttrs.face_blend(_subs(rec))
	for key in LiveAttrs.FACES:
		var value: int = int(face.get(key, -1))
		if value < 1 or value > LiveAttrs.MAX:
			found.append(breach(ID_BLEND, "the %s face %d left the card range" % [key, value]))
		if absi(value - int(expected[key])) > 1:
			found.append(breach(ID_BLEND, "the %s face %d is not the locked blend %d"
				% [key, value, int(expected[key])]))
	return found


static func _bounds(rec: Dictionary) -> Array:
	var found: Array = []
	var subs := _subs(rec)
	var face: Dictionary = rec.get("face", {})
	for key in LiveAttrs.FACES:
		var weights: Dictionary = LiveAttrs.BLEND[key]
		var low := 999.0
		var high := -999.0
		for sub in weights:
			var value := float(subs.get(sub, 0))
			low = minf(low, value)
			high = maxf(high, value)
		var value := float(face.get(key, -1))
		if value < 1.0 or value > float(LiveAttrs.MAX):
			found.append(breach(ID_BOUNDS, "the %s face %d left the card range"
				% [key, int(value)]))
		if value < low - 1.0 or value > high + 1.0:
			found.append(breach(ID_BOUNDS, "the %s face %d left its sub-stat envelope %.0f..%.0f"
				% [key, int(value), low, high]))
	return found


static func _specialist(rec: Dictionary) -> Array:
	var found: Array = []
	var shooter := float(rec.get("shooter", 0.0))
	var mean := float(rec.get("mean", 0.0))
	var mult := float(rec.get("mult", 1.0))
	var expected := LiveAttrs.specialist_multiplier(shooter, mean)
	if absf(mult - expected) > TOL:
		found.append(breach(ID_SPECIALIST, "the multiplier %.4f is not the centred %.4f"
			% [mult, expected]))
	if mult < LiveAttrs.SPECIALIST_MIN - TOL or mult > LiveAttrs.SPECIALIST_MAX + TOL:
		found.append(breach(ID_SPECIALIST, "the multiplier %.4f left 0.88..1.12" % mult))
	if absf(shooter - mean) <= TOL and absf(mult - 1.0) > TOL:
		found.append(breach(ID_SPECIALIST, "a team-average shooter was not priced at par"))
	return found


static func _gate(rec: Dictionary) -> Array:
	var found: Array = []
	var dist := float(rec.get("dist", 0.0))
	var skill := float(rec.get("skill", 0.0))
	var expected := gate_skill(_subs(rec), dist)
	if absf(skill - expected) > TOL:
		found.append(breach(ID_GATE, "a %.1f m chance read %.2f, not the %s blend %.2f"
			% [dist, skill, "finishing" if dist < 16.0 else "long", expected]))
	return found


static func gate_skill(subs: Dictionary, dist: float) -> float:
	if dist < 16.0:
		return LiveAttrs.finishing_skill(subs)
	return LiveAttrs.long_shot_skill(subs)


static func from_overrides(overrides: Dictionary) -> Dictionary:
	var subs: Dictionary = overrides.get("subs", SAMPLE_SUBS).duplicate(true)
	var face := LiveAttrs.face_blend(subs)
	if overrides.has("live_override"):
		face.merge(overrides["live_override"], true)
	var stored := face.duplicate(true)
	if overrides.has("stored"):
		stored = overrides["stored"]
	var shooter := float(overrides.get("shooter", 70.0))
	var mean := float(overrides.get("mean", 70.0))
	var mult := LiveAttrs.specialist_multiplier(shooter, mean)
	if overrides.has("mult"):
		mult = float(overrides["mult"])
	var dist := float(overrides.get("dist", 12.0))
	var skill := gate_skill(subs, dist)
	if overrides.has("skill"):
		skill = float(overrides["skill"])
	return {
		"scope": str(overrides.get("scope", "blend")), "subs": subs, "face": face,
		"stored": stored, "has_subs": bool(overrides.get("has_subs", true)),
		"shooter": shooter, "mean": mean, "mult": mult, "dist": dist, "skill": skill,
	}


static func checked_ids() -> Array:
	return [ID_BLEND, ID_BOUNDS, ID_SPECIALIST, ID_GATE]


static func registry_counts() -> Dictionary:
	return ConstraintRegistry.counts(DOMAIN)


static func breaches() -> Array:
	return _log.duplicate(true)


static func clear() -> void:
	_log.clear()


static func _finish(scope: String, found: Array) -> Dictionary:
	var unique := ConstraintBreaches.unique(found)
	if not unique.is_empty():
		_log = ConstraintRegistry.merge(_log, unique)
		if assert_on_breach and OS.is_debug_build():
			assert(false, "live attrs constraint breach: %s" % JSON.stringify(unique[0]))
	return ConstraintRegistry.report(scope, unique, registry_counts())


static func _subs(rec: Dictionary) -> Dictionary:
	var subs: Variant = rec.get("subs", {})
	return subs if subs is Dictionary else {}
