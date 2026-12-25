class_name DevelopmentConstraints
extends ConstraintDomain


const DEFERRED := []
const SCOPES := ["tick", "promote", "world", "archetypes"]
const DOMAIN := "development"

const ID_DETERMINISM := "C-DEV-01"
const ID_BOUNDS := "C-DEV-02"
const ID_CARD := "C-DEV-03"
const ID_SHAPE := "C-DEV-04"
const ID_ISOLATION := "C-DEV-05"
const ID_PROMOTION := "C-DEV-06"
const ID_INTAKE := "C-DEV-07"
const ID_ARCHETYPES := "C-DEV-08"

const SUB_KEYS := [
	"acceleration", "sprint_speed", "agility", "balance", "stamina", "strength", "jumping",
	"finishing", "shot_power", "long_shots", "volleys", "penalties", "dribbling", "ball_control",
	"short_passing", "long_passing", "crossing", "curve", "fk_accuracy", "vision",
	"marking_awareness", "standing_tackle", "sliding_tackle", "interceptions",
	"heading_accuracy", "aggression", "positioning", "reactions", "composure",
	"gk_diving", "gk_handling", "gk_kicking", "gk_positioning", "gk_reflexes",
]
const GLOVES := ["gk_diving", "gk_handling", "gk_kicking", "gk_positioning", "gk_reflexes"]
const FACE := ["pac", "sho", "pas", "dri", "def", "phy"]
const GK_FACE := ["gk_div", "gk_han", "gk_kic", "gk_ref", "gk_spd"]

static var assert_on_breach := false


static func scan(scope: String, ctx: Dictionary = {}) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	if scope == "archetypes":
		return _finish(scope, _archetypes(ctx))
	if not PLDatabase.table_exists("player_development"):
		return _finish(scope, [])
	var found: Array = []
	if scope == "tick":
		found.append_array(_bounds(str(ctx.get("month", ""))))
		found.append_array(_cards(str(ctx.get("month", ""))))
		found.append_array(_tick_determinism(ctx))
	elif scope == "promote":
		found.append_array(_promotions(ctx))
	else:
		found.append_array(_shapes())
		found.append_array(_isolations())
		found.append_array(_intakes())
		found.append_array(_promotion_shapes())
		found.append_array(_archetypes({}))
	return _finish(scope, found)


static func registry_counts() -> Dictionary:
	return ConstraintRegistry.counts(DOMAIN)


static func checked_ids() -> Array:
	return [ID_DETERMINISM, ID_BOUNDS, ID_CARD, ID_SHAPE, ID_ISOLATION, ID_PROMOTION,
		ID_INTAKE, ID_ARCHETYPES]


static func _finish(scope: String, found: Array) -> Dictionary:
	return finish(DOMAIN, scope, found, assert_on_breach)


static func _bounds(month: String = "") -> Array:
	var found: Array = []
	var filter := ""
	var bindings: Array = []
	if month != "":
		filter = " WHERE d.last_tick_month = ?"
		bindings = [month]
	for row in PLDatabase.rows(
			"SELECT p.id, p.role, p.subs, d.sub_ceiling FROM player p "
			+ "JOIN player_development d ON d.player_id = p.id" + filter + ";", bindings):
		var id := str(row.get("id", ""))
		var role := str(row.get("role", ""))
		var subs := _json(row.get("subs"))
		var ceiling := _json(row.get("sub_ceiling"))
		if subs.is_empty():
			found.append(breach(ID_BOUNDS, "%s carries no sub-stats" % id))
			continue
		for key in subs:
			var value := int(subs[key])
			if value < 1 or value > 99:
				found.append(breach(ID_BOUNDS, "%s has %s at %d" % [id, key, value]))
			if role != "GK" and GLOVES.has(str(key)) and value > 0:
				var floor := int(ceiling.get(key, value))
				if value != floor:
					found.append(breach(ID_BOUNDS, "%s moved a frozen glove" % id))
			var cap := int(float(ceiling.get(key, 99.0)))
			if value > cap:
				found.append(breach(ID_BOUNDS, "%s has %s over its ceiling" % [id, key]))
	return found


static func _cards(month: String = "") -> Array:
	var found: Array = []
	var filter := ""
	var bindings: Array = []
	if month != "":
		filter = " WHERE d.last_tick_month = ?"
		bindings = [month]
	for row in PLDatabase.rows(
			"SELECT p.id, p.role, p.subs, p.ovr, p.pac, p.sho, p.pas, p.dri, p.def, p.phy, "
			+ "p.gk_div, p.gk_han, p.gk_kic, p.gk_ref, p.gk_spd, p.extras FROM player p "
			+ "JOIN player_development d ON d.player_id = p.id" + filter + ";", bindings):
		var id := str(row.get("id", ""))
		var subs := _json(row.get("subs"))
		if subs.is_empty():
			continue
		var ints := {}
		for key in subs:
			ints[str(key)] = int(subs[key])
		var extras := _json(row.get("extras"))
		var card := FCRatings.card(ints, str(row.get("role", "")),
			int(extras.get("international_reputation", 1)))
		if int(card["ovr"]) != int(row.get("ovr", 0)):
			found.append(breach(ID_CARD, "%s overall disagrees with the card" % id))
		var face: Dictionary = card["face"]
		var gk: Dictionary = card["gk"]
		if int(face.get("pace", 0)) != int(row.get("pac", 0)) \
				or int(face.get("shooting", 0)) != int(row.get("sho", 0)) \
				or int(face.get("passing", 0)) != int(row.get("pas", 0)) \
				or int(face.get("dribbling", 0)) != int(row.get("dri", 0)) \
				or int(face.get("defending", 0)) != int(row.get("def", 0)) \
				or int(face.get("physic", 0)) != int(row.get("phy", 0)):
			found.append(breach(ID_CARD, "%s face bars disagree with the card" % id))
		if int(gk.get("div", 0)) != int(row.get("gk_div", 0)) \
				or int(gk.get("han", 0)) != int(row.get("gk_han", 0)) \
				or int(gk.get("kic", 0)) != int(row.get("gk_kic", 0)) \
				or int(gk.get("ref", 0)) != int(row.get("gk_ref", 0)) \
				or int(gk.get("spd", 0)) != int(row.get("gk_spd", 0)):
			found.append(breach(ID_CARD, "%s keeper bars disagree with the card" % id))
	return found


static func _tick_determinism(ctx: Dictionary) -> Array:
	var found: Array = []
	var month := str(ctx.get("month", ""))
	if month == "":
		return found
	var save := LeagueSave.current
	if save == null:
		return found
	if str(save.meta.get(DevelopmentTick.LAST_MONTH_KEY, "")) != month:
		found.append(breach(ID_DETERMINISM, "the month key was not recorded"))
		return found
	var before := _fingerprint()
	var report := DevelopmentTick.month(save, month + "-01")
	if not bool(report.get("skipped", false)):
		found.append(breach(ID_DETERMINISM, "a repeat month key was not a no-op"))
		return found
	if before != _fingerprint():
		found.append(breach(ID_DETERMINISM, "a repeat month key moved the cards"))
	return found


static func _fingerprint() -> String:
	var parts := PackedStringArray()
	for row in PLDatabase.rows(
			"SELECT id, ovr, subs FROM player ORDER BY id;"):
		parts.append("%s|%s|%s" % [str(row.get("id", "")), str(row.get("ovr", "")),
			str(row.get("subs", ""))])
	return "%d|%d" % [parts.size(), String("\n").join(parts).hash()]


static func _shapes() -> Array:
	var found: Array = []
	for row in PLDatabase.rows(
			"SELECT d.player_id, d.peak_age, p.role FROM player_development d "
			+ "JOIN player p ON p.id = d.player_id;"):
		var peak := float(row.get("peak_age", 0.0))
		var keeper := str(row.get("role", "")) == "GK"
		var low := 25.0 if keeper else 23.0
		var high := 35.0 if keeper else 33.0
		if peak < low or peak > high:
			found.append(breach(ID_SHAPE, "%s has peak age %f" % [
				str(row.get("player_id", "")), peak]))
	for row in PLDatabase.rows("SELECT club_id, facilities, coaching, mentoring FROM club_academy;"):
		for axis in ["facilities", "coaching", "mentoring"]:
			var grade := int(row.get(axis, 0))
			if grade < 1 or grade > 5:
				found.append(breach(ID_SHAPE, "%s has %s at %d" % [
					str(row.get("club_id", "")), axis, grade]))
	for key in SUB_KEYS:
		if DevelopmentFamilies.family_of(key) == "":
			found.append(breach(ID_SHAPE, "%s maps to no family" % key))
	if DevelopmentFamilies.keys().size() != SUB_KEYS.size():
		found.append(breach(ID_SHAPE, "the family partition is not thirty-four sub-stats"))
	return found


static func _isolations() -> Array:
	var found: Array = []
	for row in PLDatabase.rows(
			"SELECT p.id, p.club_id, p.squad FROM player p WHERE p.roster = 'academy';"):
		var id := str(row.get("id", ""))
		var club_id := str(row.get("club_id", ""))
		if str(row.get("squad", "")) != "academy":
			found.append(breach(ID_ISOLATION, "%s is academy on squad %s" % [
				id, str(row.get("squad", ""))]))
		if not PLDatabase.row(
				"SELECT player_id FROM player_registration WHERE player_id = ? "
				+ "AND state <> 'closed';", [id]).is_empty():
			found.append(breach(ID_ISOLATION, "%s holds a senior registration" % id))
		if not PLDatabase.row(
				"SELECT player_id FROM player_contract WHERE player_id = ? AND status = 'active';",
				[id]).is_empty():
			found.append(breach(ID_ISOLATION, "%s holds a senior contract" % id))
		if not PLDatabase.row(
				"SELECT id FROM player WHERE id = ? AND squad = 'starters';", [id]).is_empty():
			found.append(breach(ID_ISOLATION, "%s sits in the starting XI" % id))
		if club_id == "":
			found.append(breach(ID_ISOLATION, "%s is an unattached academy player" % id))
	for row in PLDatabase.rows(
			"SELECT r.player_id FROM player_registration r JOIN player p ON p.id = r.player_id "
			+ "WHERE p.roster = 'academy' AND r.u21_exempt = 0;"):
		found.append(breach(ID_ISOLATION, "%s counts against the 25" % str(row.get("player_id", ""))))
	return found


static func _intakes() -> Array:
	var found: Array = []
	for row in PLDatabase.rows(
			"SELECT p.id, p.club_id, p.roster, p.homegrown_club_id, d.player_id AS dev "
			+ "FROM player p LEFT JOIN player_development d ON d.player_id = p.id "
			+ "WHERE p.id LIKE 'Y%-%';"):
		var id := str(row.get("id", ""))
		if str(row.get("roster", "")) != "academy":
			continue
		if row.get("dev") == null or str(row.get("dev", "")) == "":
			found.append(breach(ID_INTAKE, "%s carries no development row" % id))
		if str(row.get("homegrown_club_id", "")) != str(row.get("club_id", "")):
			found.append(breach(ID_INTAKE, "%s is not homegrown at his club" % id))
		if not PLDatabase.row(
				"SELECT player_id FROM player_registration WHERE player_id = ?;",
				[id]).is_empty():
			found.append(breach(ID_INTAKE, "%s took a senior registration" % id))
	var samples := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM player WHERE roster = 'academy' "
		+ "AND id NOT LIKE 'Y%-%';").get("n", 0))
	if samples > 0:
		found.append(breach(ID_INTAKE, "%d academy rows did not come from intake" % samples))
	return found


static func _promotions(ctx: Dictionary) -> Array:
	var found: Array = []
	var player_id := str(ctx.get("player_id", ""))
	if player_id == "":
		return found
	var player := PLDatabase.row(
		"SELECT id, club_id, roster, squad, number FROM player WHERE id = ?;", [player_id])
	if player.is_empty():
		found.append(breach(ID_PROMOTION, "%s vanished in the promotion" % player_id))
		return found
	if str(player.get("roster", "")) != "senior":
		found.append(breach(ID_PROMOTION, "%s did not become senior" % player_id))
	if str(player.get("club_id", "")) == "":
		found.append(breach(ID_PROMOTION, "%s has no club after promotion" % player_id))
	var contract := PLDatabase.row(
		"SELECT player_id FROM player_contract WHERE player_id = ? AND status = 'active';",
		[player_id])
	if contract.is_empty():
		found.append(breach(ID_PROMOTION, "%s holds no senior contract" % player_id))
	var registration := PLDatabase.row(
		"SELECT player_id FROM player_registration WHERE player_id = ? "
		+ "AND state <> 'closed';", [player_id])
	if registration.is_empty():
		found.append(breach(ID_PROMOTION, "%s holds no senior registration" % player_id))
	return found


static func _promotion_shapes() -> Array:
	var found: Array = []
	for row in PLDatabase.rows(
			"SELECT p.id, p.club_id FROM player p WHERE p.roster = 'senior';"):
		var id := str(row.get("id", ""))
		if not PLDatabase.row(
				"SELECT player_id FROM player_contract WHERE player_id = ? AND status = 'active';",
				[id]).is_empty():
			continue
		if str(row.get("club_id", "")) == "":
			continue
		if id.begins_with("Y"):
			found.append(breach(ID_INTAKE, "%s is a contracted-less intake youth" % id))
	return found


static func _archetypes(ctx: Dictionary = {}) -> Array:
	var found: Array = []
	var cached := DevelopmentArchetypes.curves()
	var fresh := DevelopmentArchetypes.fresh()
	if JSON.stringify(cached) != JSON.stringify(fresh):
		found.append(breach(ID_ARCHETYPES, "the archetype examples are not deterministic"))
	if cached.size() != DevelopmentArchetypes.KEYS.size():
		found.append(breach(ID_ARCHETYPES, "the archetype examples are incomplete"))
	var only := str(ctx.get("archetype", ""))
	for raw_curve in cached:
		var item: Dictionary = (raw_curve as Dictionary).duplicate(true)
		var key := str(item.get("key", ""))
		if only != "" and key != only:
			continue
		if not DevelopmentArchetypes.KEYS.has(key):
			found.append(breach(ID_ARCHETYPES, "unknown archetype %s" % key))
		var points: Array = item.get("points", [])
		if ctx.has("peak_age"):
			item["peak_age"] = float(ctx["peak_age"])
			item["peak"] = float(ctx["peak_age"])
		if bool(ctx.get("over_ceiling", false)) and not points.is_empty():
			((points[0] as Dictionary).get("subs", {}) as Dictionary)["acceleration"] = 99
		if ctx.has("move_glove") and not points.is_empty():
			((points[0] as Dictionary).get("subs", {}) as Dictionary)["gk_diving"] = int(
				ctx["move_glove"])
		if ctx.has("ovr_offset") and not points.is_empty():
			var first: Dictionary = points[0]
			first["ovr"] = int(first.get("ovr", 0)) + int(ctx["ovr_offset"])
		found.append_array(_check_archetype(item))
	return found


static func _check_archetype(item: Dictionary) -> Array:
	var found: Array = []
	var key := str(item.get("key", "?"))
	var peak := float(item.get("peak_age", 0.0))
	if peak < DevelopmentArchetypes.MIN_PEAK or peak > DevelopmentArchetypes.MAX_PEAK:
		found.append(breach(ID_ARCHETYPES, "%s has peak age %f" % [key, peak]))
	var grades: Dictionary = item.get("grades", {})
	for axis in ["facilities", "coaching", "mentoring"]:
		var grade := int(grades.get(axis, 0))
		if grade < DevelopmentArchetypes.MIN_GRADE or grade > DevelopmentArchetypes.MAX_GRADE:
			found.append(breach(ID_ARCHETYPES, "%s has %s %d" % [key, axis, grade]))
	var start_subs: Dictionary = item.get("subs", {})
	var ceiling: Dictionary = item.get("ceiling", {})
	var points: Array = item.get("points", [])
	if points.is_empty():
		found.append(breach(ID_ARCHETYPES, "%s has no points" % key))
		return found
	for stat in SUB_KEYS:
		if not start_subs.has(stat) or not ceiling.has(stat):
			found.append(breach(ID_ARCHETYPES, "%s misses %s" % [key, stat]))
			continue
		if int(ceiling[stat]) < int(start_subs[stat]):
			found.append(breach(ID_ARCHETYPES, "%s has %s ceiling below start" % [key, stat]))
	for raw_point in points:
		var point: Dictionary = raw_point
		var point_subs: Dictionary = point.get("subs", {})
		if point_subs.size() != SUB_KEYS.size():
			found.append(breach(ID_ARCHETYPES, "%s has %d sub-stats" % [
				key, point_subs.size()]))
		for stat in SUB_KEYS:
			if not point_subs.has(stat):
				found.append(breach(ID_ARCHETYPES, "%s point misses %s" % [key, stat]))
				continue
			var raw_value: Variant = point_subs[stat]
			if typeof(raw_value) != TYPE_INT:
				found.append(breach(ID_ARCHETYPES, "%s has non-integer %s" % [key, stat]))
			var value := int(raw_value)
			if value < 1 or value > 99:
				found.append(breach(ID_ARCHETYPES, "%s has %s at %d" % [key, stat, value]))
			if value > int(ceiling.get(stat, 99)):
				found.append(breach(ID_ARCHETYPES, "%s has %s over its ceiling" % [key, stat]))
			if DevelopmentFamilies.frozen(stat, DevelopmentArchetypes.ROLE) \
					and value != int(start_subs.get(stat, value)):
				found.append(breach(ID_ARCHETYPES, "%s moved a frozen glove" % key))
		var card := FCRatings.card(point_subs, str(item.get("role", DevelopmentArchetypes.ROLE)), 1)
		if int(card["ovr"]) != int(point.get("ovr", -1)):
			found.append(breach(ID_ARCHETYPES, "%s OVR disagrees with the card" % key))
	var current: Array = item.get("current", [])
	if current.size() != 2 or absf(float(current[0]) - float(item.get("now_age", 0.0))) > 0.0001:
		found.append(breach(ID_ARCHETYPES, "%s has the wrong NOW point" % key))
	return found


static func _json(raw: Variant) -> Dictionary:
	if raw is Dictionary:
		return raw
	var parsed: Variant = JSON.parse_string(str(raw)) if str(raw) != "" else null
	return parsed if parsed is Dictionary else {}
