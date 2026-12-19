class_name MatchContactConstraints
extends ConstraintDomain


const DEFERRED := []
const SCOPES := ["save", "block", "price"]
const DOMAIN := "contact"
const SLUG := "match_contact"

const ID_UNREACHABLE_SAVE := "C-CONTACT-01"
const ID_UNREACHABLE_BLOCK := "C-CONTACT-02"
const ID_ORIGIN_STRETCH := "C-CONTACT-03"
const ID_ORIGIN_NEAR := "C-CONTACT-04"
const ID_PRICE_BOUNDARY := "C-CONTACT-05"
const ID_REBOUND_SPEED := "C-CONTACT-06"

const EPS := 0.001
const ORIGIN_NEAR := 0.5
const REBOUND_SETTLE_MIN := 3.0
const REBOUND_SETTLE_MAX := 12.0

static var enabled := false
static var assert_on_breach := false


static func audit(scope: String, record: Dictionary) -> Dictionary:
	if not enabled:
		return {"ok": true, "skipped": true, "scope": scope, "breaches": [], "count": 0,
			"checked": 0, "deferred": 0, "total": 0}
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	var found: Array = []
	match scope:
		"save":
			found = _save(record)
		"block":
			found = _block(record)
		"price":
			found = _price(record)
	return finish_log(DOMAIN, scope, found, assert_on_breach, SLUG)


static func _save(record: Dictionary) -> Array:
	var found: Array = []
	var reachable := bool(record.get("reachable", true))
	var saved := bool(record.get("saved", false))
	var mutated := bool(record.get("mutated", false))
	if not reachable and (saved or mutated):
		found.append(breach(ID_UNREACHABLE_SAVE,
			"an unreachable crossing still made save contact"))
	if saved:
		var stretch := float(record.get("stretch", 0.0))
		if float(record.get("origin_distance", 0.0)) > stretch + EPS:
			found.append(breach(ID_ORIGIN_STRETCH,
				"a save rebound started beyond the pre-contact stretch"))
		if float(record.get("origin_gap", 0.0)) > ORIGIN_NEAR + EPS:
			found.append(breach(ID_ORIGIN_NEAR,
				"a save rebound started away from the goal-plane crossing"))
		if record.has("outgoing_speed"):
			var outgoing := float(record.get("outgoing_speed", 0.0))
			if outgoing > AttrKeeper.REBOUND_SPEED_CAP + EPS \
					or (record.has("incoming_speed") \
					and outgoing > float(record.get("incoming_speed", 0.0)) * AttrKeeper.REBOUND_SHARE_WEAK + EPS):
				found.append(breach(ID_REBOUND_SPEED,
					"a save rebound exceeded the handling share or speed cap"))
		if record.has("settle_distance"):
			var settle := float(record.get("settle_distance", 0.0))
			if settle < REBOUND_SETTLE_MIN - EPS or settle > REBOUND_SETTLE_MAX + EPS:
				found.append(breach(ID_REBOUND_SPEED,
					"an untouched save rebound settled outside the 3-12 m band"))
	return found


static func _block(record: Dictionary) -> Array:
	var found: Array = []
	var reachable := bool(record.get("reachable", true))
	var blocked := bool(record.get("blocked", false))
	var mutated := bool(record.get("mutated", false))
	if not reachable and (blocked or mutated):
		found.append(breach(ID_UNREACHABLE_BLOCK,
			"an unreachable intercept still made block contact"))
	if blocked:
		var stretch := float(record.get("stretch", 0.0))
		if float(record.get("origin_distance", 0.0)) > stretch + EPS:
			found.append(breach(ID_ORIGIN_STRETCH,
				"a block rebound started beyond the pre-contact stretch"))
	return found


static func _price(record: Dictionary) -> Array:
	var distance := float(record.get("distance", 0.0))
	var stretch := float(record.get("stretch", 0.0))
	var price := float(record.get("price", 0.0))
	if distance >= stretch:
		if price > EPS:
			return [breach(ID_PRICE_BOUNDARY,
				"the priced save reached past the contact stretch")]
	else:
		if price <= 0.0:
			return [breach(ID_PRICE_BOUNDARY,
				"the priced save had no chance inside the contact stretch")]
	return []


static func checked_ids() -> Array:
	return [ID_UNREACHABLE_SAVE, ID_UNREACHABLE_BLOCK, ID_ORIGIN_STRETCH,
		ID_ORIGIN_NEAR, ID_PRICE_BOUNDARY, ID_REBOUND_SPEED]


static func registry_counts() -> Dictionary:
	return ConstraintRegistry.counts(SLUG)


static func breaches() -> Array:
	return log_of(DOMAIN)


static func clear() -> void:
	clear_log(DOMAIN)
