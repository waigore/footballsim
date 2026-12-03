class_name ConditionsConstraints
extends ConstraintDomain


const DEFERRED := []
const SCOPES := ["resolver", "price"]
const DOMAIN := "conditions"

const ID_RESOLVER := "C-COND-01"
const ID_PURE := "C-COND-02"
const ID_SAME := "C-COND-03"
const ID_FACTOR := "C-COND-04"
const ID_ENVELOPE := "C-COND-05"
const ID_VARIANCE := "C-COND-06"
const EPSILON := 0.0001

static var enabled := false
static var assert_on_breach := false
static var _log: Array = []


static func audit(scope: String, record: Dictionary) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	var found: Array = _resolver(record) if scope == "resolver" else _price(record)
	return _finish(scope, found)


static func checked_ids() -> Array:
	return [ID_RESOLVER, ID_PURE, ID_SAME, ID_FACTOR, ID_ENVELOPE, ID_VARIANCE]


static func registry_counts() -> Dictionary:
	return ConstraintRegistry.counts("conditions")


static func breaches() -> Array:
	return _log.duplicate(true)


static func clear() -> void:
	_log.clear()


static func _resolver(record: Dictionary) -> Array:
	var found: Array = []
	var cond: Variant = record.get("conditions", {})
	if not cond is Dictionary:
		return [breach(ID_RESOLVER, "conditions are not a dictionary")]
	var weather := str((cond as Dictionary).get("weather", ""))
	var ladder := FixtureConditions.ladder()
	if not ladder.has(weather):
		found.append(breach(ID_RESOLVER, "unknown weather %s" % weather))
	if absf(float((cond as Dictionary).get("total", 1.0)) - 1.0) > EPSILON:
		found.append(breach(ID_RESOLVER, "the season set total to %s" % (cond as Dictionary).get("total")))
	if float((cond as Dictionary).get("home", 1.0)) <= 0.0:
		found.append(breach(ID_RESOLVER, "home modifier is not positive"))
	if float((cond as Dictionary).get("away", 1.0)) <= 0.0:
		found.append(breach(ID_RESOLVER, "away modifier is not positive"))
	if record.has("seed") and record.has("key") and ladder.has(weather):
		var again := FixtureConditions.pick(int(record["seed"]), str(record["key"]),
			str(record.get("kickoff", "")))
		if again != weather:
			found.append(breach(ID_PURE, "the resolver settled %s then %s" % [weather, again]))
	return found


static func _price(record: Dictionary) -> Array:
	var found: Array = []
	var cond: Variant = record.get("conditions", {})
	if not cond is Dictionary:
		return [breach(ID_FACTOR, "the engine priced no conditions value")]
	var weather := str((cond as Dictionary).get("weather", "clear"))
	var factor := FixtureConditions.multiplier(weather)
	var total := float((cond as Dictionary).get("total", 1.0))
	var home_mod := float((cond as Dictionary).get("home", 1.0))
	var away_mod := float((cond as Dictionary).get("away", 1.0))
	if record.has("base_home") and record.has("xg_form_home"):
		var expected := float(record["base_home"]) * factor * home_mod * total
		if absf(float(record["xg_form_home"]) - expected) > EPSILON:
			found.append(breach(ID_FACTOR, "home xG form %.4f is not %.4f" % [
				float(record["xg_form_home"]), expected]))
	if record.has("base_away") and record.has("xg_form_away"):
		var expected := float(record["base_away"]) * factor * away_mod * total
		if absf(float(record["xg_form_away"]) - expected) > EPSILON:
			found.append(breach(ID_FACTOR, "away xG form %.4f is not %.4f" % [
				float(record["xg_form_away"]), expected]))
	if record.has("auto") and record.has("watch"):
		if JSON.stringify(record["auto"]) != JSON.stringify(record["watch"]):
			found.append(breach(ID_SAME, "the watched and auto prices differ"))
	return found


static func _finish(scope: String, found: Array) -> Dictionary:
	var unique := ConstraintBreaches.unique(found)
	if not unique.is_empty():
		_log = ConstraintRegistry.merge(_log, unique)
		if assert_on_breach and OS.is_debug_build():
			assert(false, "conditions constraint breach: %s" % JSON.stringify(unique[0]))
	return ConstraintRegistry.report(scope, unique, registry_counts())
