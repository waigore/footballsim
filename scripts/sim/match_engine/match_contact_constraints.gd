class_name MatchContactConstraints
extends ConstraintDomain


const DEFERRED := []
const SCOPES := ["save", "block", "price", "tackle", "duel"]
const DOMAIN := "contact"
const SLUG := "match_contact"

const ID_UNREACHABLE_SAVE := "C-CONTACT-01"
const ID_UNREACHABLE_BLOCK := "C-CONTACT-02"
const ID_ORIGIN_STRETCH := "C-CONTACT-03"
const ID_ORIGIN_NEAR := "C-CONTACT-04"
const ID_PRICE_BOUNDARY := "C-CONTACT-05"
const ID_REBOUND_SPEED := "C-CONTACT-06"
const ID_TACKLE_RELEASE := "C-CONTACT-07"
const ID_DUEL_CAP := "C-CONTACT-08"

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
		"tackle":
			found = _tackle(record)
		"duel":
			found = _duel(record)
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


static func _tackle(record: Dictionary) -> Array:
	var found: Array = []
	if not bool(record.get("won", false)) or not bool(record.get("stripped", false)):
		return found
	var carrier_lock := float(record.get("carrier_lockout", 0.0))
	var tackler_lock := float(record.get("tackler_lockout", 0.0))
	var release := str(record.get("release", ""))
	if carrier_lock < MatchContact.CARRIER_RECOVERY_LOCKOUT - EPS:
		found.append(breach(ID_TACKLE_RELEASE,
			"the beaten carrier's recovery lockout fell below 0.95 s"))
	if carrier_lock <= tackler_lock + EPS:
		found.append(breach(ID_TACKLE_RELEASE,
			"the beaten carrier's recovery lockout did not exceed the tackler's"))
	if bool(record.get("carrier_touched", false)):
		found.append(breach(ID_TACKLE_RELEASE,
			"the beaten carrier touched the ball inside the recovery window"))
	if release == "clean":
		if absf(tackler_lock - MatchContact.CLEAN_TACKLE_LOCKOUT) > EPS:
			found.append(breach(ID_TACKLE_RELEASE,
				"a clean win did not give the tackler a zero lockout"))
	elif release == "loose":
		if absf(tackler_lock - MatchContact.KNOCK_LOOSE_LOCKOUT) > EPS:
			found.append(breach(ID_TACKLE_RELEASE,
				"a knock-loose did not give the tackler a 0.28 s lockout"))
		var speed := float(record.get("knock_speed", 0.0))
		if speed < MatchContact.KNOCK_SPEED_MIN - EPS \
				or speed > MatchContact.KNOCK_SPEED_MAX + EPS:
			found.append(breach(ID_TACKLE_RELEASE,
				"a knock-loose left at a speed outside 4.5 to 7.0 m/s"))
		if absf(float(record.get("knock_z", 0.0))) > EPS \
				or absf(float(record.get("knock_vz", 0.0))) > EPS:
			found.append(breach(ID_TACKLE_RELEASE,
				"a knock-loose left the ground"))
		if float(record.get("knock_away_dot", 0.0)) < -EPS:
			found.append(breach(ID_TACKLE_RELEASE,
				"a knock-loose was sent back through the beaten carrier"))
		if float(record.get("knock_start_dot", 0.0)) <= EPS \
				or float(record.get("knock_start_offset", 0.0)) \
				< MatchContact.KNOCK_START_OFFSET - EPS:
			found.append(breach(ID_TACKLE_RELEASE,
				"a knock-loose did not start on the tackler's side"))
		if bool(record.get("in_own_box", false)) \
				and float(record.get("own_goal_dot", 0.0)) < -EPS:
			found.append(breach(ID_TACKLE_RELEASE,
				"a knock-loose inside the defending box went back toward goal"))
	else:
		found.append(breach(ID_TACKLE_RELEASE,
			"a won tackle recorded no clean-win or knock-loose release"))
	return found


static func _duel(record: Dictionary) -> Array:
	var found: Array = []
	if not bool(record.get("active", true)):
		return found
	var elapsed := float(record.get("elapsed", 0.0))
	var transfers := int(record.get("transfers", 0))
	if elapsed > MatchContact.DUEL_CEILING + EPS:
		found.append(breach(ID_DUEL_CAP,
			"an active two-player duel ran past the 3.5 s ceiling"))
	if transfers >= MatchContact.DUEL_TRANSFER_MIN \
			and elapsed > MatchContact.DUEL_BACKSTOP + EPS \
			and not bool(record.get("resolved", false)) \
			and str(record.get("reason", "")) != "separation":
		found.append(breach(ID_DUEL_CAP,
			"a two-player back-and-forth was not resolved by the 3.0 s backstop"))
	return found


static func checked_ids() -> Array:
	return [ID_UNREACHABLE_SAVE, ID_UNREACHABLE_BLOCK, ID_ORIGIN_STRETCH,
		ID_ORIGIN_NEAR, ID_PRICE_BOUNDARY, ID_REBOUND_SPEED, ID_TACKLE_RELEASE,
		ID_DUEL_CAP]


static func registry_counts() -> Dictionary:
	return ConstraintRegistry.counts(SLUG)


static func breaches() -> Array:
	return log_of(DOMAIN)


static func clear() -> void:
	clear_log(DOMAIN)
