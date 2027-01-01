class_name ConstraintValuation
extends RefCounted


const SAMPLE := 400


static func ids() -> Array:
	return ["C-VAL-01"]


static func check(ctx: Dictionary) -> Array:
	if str(ctx.get("scope", "")) != "world":
		return []
	var out: Array = []
	if ctx.has("valuation_probe"):
		out.append_array(_probe_breaches(ctx["valuation_probe"]))
	if ctx.has("valuation_wage_probe"):
		out.append_array(_wage_probe_breaches(ctx["valuation_wage_probe"]))
	out.append_array(_sample())
	return out


static func _probe_breaches(raw: Variant) -> Array:
	if not raw is Dictionary:
		return []
	var row: Dictionary = raw
	return _breakdown_breaches(int(row.get("age", 0)), int(row.get("ovr", 0)),
		int(row.get("potential", 0)), int(row.get("base_value", 0)),
		int(row.get("value", 0)), float(row.get("potential_mult", 1.0)), "probe")


static func _wage_probe_breaches(raw: Variant) -> Array:
	if not raw is Dictionary:
		return []
	var row: Dictionary = raw
	var base := int(row.get("base_value", 0))
	var wage := int(row.get("weekly_wage", 0))
	var current := int(row.get("current_wage", 0))
	var expected := MarketValuation.weekly_wage(base, current)
	if wage != expected:
		return [ConstraintCommon.breach("C-VAL-01",
			"a weekly wage of %d ignores the %d base value that anchors %d" % [
				wage, base, expected])]
	return []


static func _sample() -> Array:
	var out: Array = []
	if not DevelopmentView.available():
		return out
	var date := ""
	if LeagueSave.current != null:
		date = LeagueSave.current.current_date()
	var rows := PLDatabase.rows(
		"SELECT p.id, p.age, p.ovr, p.pos, d.potential FROM player p "
		+ "JOIN player_development d ON d.player_id = p.id ORDER BY p.id LIMIT ?;", [SAMPLE])
	if rows.is_empty():
		return out
	var ends := _end_dates(rows)
	for raw in rows:
		var row: Dictionary = raw
		var age := int(row.get("age", 0))
		var ovr := int(row.get("ovr", 0))
		var pot := int(row.get("potential", 0))
		var player := {"ovr": ovr, "age": age, "pos": str(row.get("pos", ""))}
		var contract := {"end_date": str(ends.get(str(row.get("id", "")), ""))}
		var base := MarketValuation.base_value(player, contract, date)
		var worth := MarketValuation.value(player, contract, date, pot)
		var mult := MarketValuation.potential_mult(age, ovr, pot)
		out.append_array(_breakdown_breaches(age, ovr, pot, base, worth, mult,
			str(row.get("id", ""))))
	return out


static func _end_dates(rows: Array) -> Dictionary:
	var out := {}
	if not PLDatabase.table_exists("player_contract"):
		return out
	var ids: Array = []
	for raw in rows:
		ids.append(str((raw as Dictionary).get("id", "")))
	for raw in PLDatabase.select_in(
			"SELECT player_id, end_date FROM player_contract WHERE status = 'active' AND",
			"player_id", ids, " ORDER BY player_id, start_date DESC;"):
		var row: Dictionary = raw
		var pid := str(row.get("player_id", ""))
		if pid != "" and not out.has(pid):
			out[pid] = str(row.get("end_date", ""))
	return out


static func _breakdown_breaches(age: int, ovr: int, potential: int, base: int, worth: int,
		mult: float, target: String) -> Array:
	var out: Array = []
	if worth < base:
		out.append(ConstraintCommon.breach("C-VAL-01",
			"%s is worth %d below its %d base value" % [target, worth, base]))
	if base <= 0:
		return out
	var spec: Dictionary = _spec()
	var max_age := int(spec.get("max_age", 23))
	var min_gap := int(spec.get("min_gap", 3))
	var cap := maxf(float(spec.get("cap", 1.65)), 1.0)
	var gap := potential - ovr
	var expected := MarketValuation.potential_mult(age, ovr, potential)
	var eligible := age > 0 and age <= max_age and ovr > 0 and gap >= min_gap and expected > 1.0
	if eligible:
		if worth <= base:
			out.append(ConstraintCommon.breach("C-VAL-01",
				"%s ignores a %d potential gap at age %d" % [target, gap, age]))
		if worth > int(round(float(base) * cap)):
			out.append(ConstraintCommon.breach("C-VAL-01",
				"%s is worth %d above the %d cap" % [target, worth,
					int(round(float(base) * cap))]))
		if absf(mult - expected) > 0.0001:
			out.append(ConstraintCommon.breach("C-VAL-01",
				"%s applies a %s multiplier against %s" % [target, str(mult),
					str(expected)]))
	else:
		if worth != base:
			out.append(ConstraintCommon.breach("C-VAL-01",
				"%s is worth %d away from its %d base value" % [target, worth, base]))
	return out


static func _spec() -> Dictionary:
	var raw: Variant = MarketRules.section("valuation").get("potential", {})
	if raw is Dictionary:
		return raw
	return {}
