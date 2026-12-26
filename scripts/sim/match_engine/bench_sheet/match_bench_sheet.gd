class_name MatchBenchSheet
extends RefCounted


static func named_bench(club_id: String, data: Dictionary,
		bench_rules: Dictionary) -> Dictionary:
	var blocked := {}
	for id in (bench_rules.get("bench_blocked", {}) as Dictionary).get(club_id, []):
		blocked[str(id)] = true
	var available: Array = []
	for b in data.get("bench", []):
		var bid := str((b as Dictionary).get("id", ""))
		if bid == "" or blocked.has(bid):
			continue
		available.append(b)
	available = _matchday_capped(club_id, data, available, bench_rules)
	var cap := int(bench_rules.get("named", 0))
	var named: Array = available
	if cap > 0 and cap < available.size():
		named = available.slice(0, cap)
	named = _sweden_limited(club_id, data, named, bench_rules)
	return {"named": named, "bench_out": 0}


static func _sweden_limited(club_id: String, data: Dictionary, named: Array,
		bench_rules: Dictionary) -> Array:
	var sheets: Dictionary = bench_rules.get("sweden_matchday", {})
	if not sheets.has(club_id):
		return named
	var spec: Variant = sheets[club_id]
	if not (spec is Dictionary):
		return named
	var non_hg: Dictionary = (spec as Dictionary).get("non_homegrown", {})
	var pct := int((spec as Dictionary).get("min_pct", 50))
	var cap := int((spec as Dictionary).get("cap", 9))
	var blocked := {}
	for id in (bench_rules.get("bench_blocked", {}) as Dictionary).get(club_id, []):
		blocked[str(id)] = true
	var starters: Array = data.get("starters", [])
	var home_fit := 0
	for row in starters + (data.get("bench", []) as Array):
		if row is Dictionary:
			var id := str((row as Dictionary).get("id", ""))
			if id != "" and not blocked.has(id) and not non_hg.has(id):
				home_fit += 1
	var starter_non := 0
	for row in starters:
		if row is Dictionary and non_hg.has(str((row as Dictionary).get("id", ""))):
			starter_non += 1
	var out: Array = named.duplicate()
	while not out.is_empty():
		var count := starters.size() + out.size()
		var min_home := (count * pct + 99) / maxi(pct, 1)
		var allowed := mini(count - min_home, cap)
		allowed = maxi(allowed, MatchFloor.MIN_PLAYERS - home_fit)
		allowed = mini(allowed, cap)
		var bench_non := 0
		var drop_at := -1
		var drop_ovr := 999999
		for index in range(out.size()):
			var row: Dictionary = out[index]
			if non_hg.has(str(row.get("id", ""))):
				bench_non += 1
				var ovr := int(row.get("ovr", 0))
				if ovr < drop_ovr:
					drop_ovr = ovr
					drop_at = index
		if starter_non + bench_non <= allowed or drop_at < 0:
			break
		out.remove_at(drop_at)
	return out


static func _matchday_capped(club_id: String, data: Dictionary, available: Array,
		bench_rules: Dictionary) -> Array:
	var caps: Dictionary = bench_rules.get("matchday_non_eu_caps", {})
	var cap := int(caps.get(club_id, bench_rules.get("matchday_non_eu_cap", -1)))
	if cap < 0:
		return available
	var non_eu: Dictionary = (bench_rules.get("matchday_non_eu", {}) as Dictionary).get(club_id, {})
	if non_eu.is_empty():
		return available
	var used := 0
	for starter in data.get("starters", []):
		if starter is Dictionary and non_eu.has(str((starter as Dictionary).get("id", ""))):
			used += 1
	var allow := maxi(cap - used, 0)
	var foreign: Array = []
	for row in available:
		if row is Dictionary and non_eu.has(str((row as Dictionary).get("id", ""))):
			foreign.append(row)
	if foreign.size() <= allow:
		return available
	var ranked: Array = foreign.duplicate()
	ranked.sort_custom(func(a, b): return int((a as Dictionary).get("ovr", 0)) > int((b as Dictionary).get("ovr", 0)))
	var keep := {}
	for i in range(allow):
		keep[str((ranked[i] as Dictionary).get("id", ""))] = true
	var out: Array = []
	for row in available:
		var id := str((row as Dictionary).get("id", "")) if row is Dictionary else ""
		if not non_eu.has(id) or keep.has(id):
			out.append(row)
	return out


static func turkey_on_pitch_bench(club_id: String, data: Dictionary, bench: Array,
		leaving: Dictionary, bench_rules: Dictionary, on_pitch_keys: Array) -> Array:
	var caps: Dictionary = bench_rules.get("turkey_matchday_cap", {})
	if not caps.has(club_id):
		return bench
	var foreign: Dictionary = (bench_rules.get("turkey_matchday_foreign", {}) as Dictionary).get(
		club_id, {})
	if foreign.is_empty():
		return bench
	var leaving_id := str(leaving.get("id", ""))
	var on_pitch := 0
	for raw in on_pitch_keys:
		var key := str(raw)
		if key != leaving_id and foreign.has(key):
			on_pitch += 1
	var allowed := maxi(int(caps[club_id]),
		MatchFloor.MIN_PLAYERS - _home_selectable(club_id, data, foreign, bench_rules))
	if on_pitch < allowed:
		return bench
	var out: Array = []
	for row in bench:
		if row is Dictionary and not foreign.has(str((row as Dictionary).get("id", ""))):
			out.append(row)
	return out


static func non_eu_on_pitch_bench(club_id: String, data: Dictionary, bench: Array,
		leaving: Dictionary, bench_rules: Dictionary, on_pitch_keys: Array) -> Array:
	var cap := int(bench_rules.get("on_pitch_non_eu_cap", -1))
	if cap < 0:
		return bench
	var non_eu: Dictionary = (bench_rules.get("on_pitch_non_eu", {}) as Dictionary).get(
		club_id, {})
	if non_eu.is_empty():
		return bench
	var leaving_id := str(leaving.get("id", ""))
	var on_pitch := 0
	for raw in on_pitch_keys:
		var key := str(raw)
		if key != leaving_id and non_eu.has(key):
			on_pitch += 1
	var allowed := maxi(cap, MatchFloor.MIN_PLAYERS - _home_selectable(
		club_id, data, non_eu, bench_rules))
	if on_pitch < allowed:
		return bench
	var out: Array = []
	for row in bench:
		if row is Dictionary and not non_eu.has(str((row as Dictionary).get("id", ""))):
			out.append(row)
	return out


static func _home_selectable(club_id: String, data: Dictionary, foreign: Dictionary,
		bench_rules: Dictionary) -> int:
	var blocked := {}
	for id in (bench_rules.get("bench_blocked", {}) as Dictionary).get(club_id, []):
		blocked[str(id)] = true
	var home := 0
	for starter in data.get("starters", []):
		if starter is Dictionary:
			var sid := str((starter as Dictionary).get("id", ""))
			if sid != "" and not foreign.has(sid):
				home += 1
	for row in data.get("bench", []):
		if row is Dictionary:
			var bid := str((row as Dictionary).get("id", ""))
			if bid != "" and not blocked.has(bid) and not foreign.has(bid):
				home += 1
	return home


static func conditions(bench_rules: Dictionary) -> Dictionary:
	var carried: Variant = bench_rules.get("stamina", {})
	return carried if carried is Dictionary else {}


static func pick_info(club_id: String, data: Dictionary, bench_rules: Dictionary,
		on_pitch_keys: Array, appeared: Dictionary, want_role: String, for_gk: bool,
		leaving: Dictionary = {}) -> Dictionary:
	var named: Array = named_bench(club_id, data, bench_rules).get("named", [])
	var bench := turkey_on_pitch_bench(club_id, data, named, leaving, bench_rules,
		on_pitch_keys)
	bench = non_eu_on_pitch_bench(club_id, data, bench, leaving, bench_rules,
		on_pitch_keys)
	return SubstitutionPicker.pick(bench, want_role, for_gk, appeared,
		conditions(bench_rules))


static func unused_outfield(club_id: String, data: Dictionary, bench_rules: Dictionary,
		appeared: Dictionary) -> Array:
	var named: Array = named_bench(club_id, data, bench_rules).get("named", [])
	return SubstitutionPicker.pool(named, false, appeared)


static func plan_substitution(club_id: String, data: Dictionary, bench_rules: Dictionary,
		subs_left: int, window_available: bool, on_pitch_keys: Array,
		appeared: Dictionary, off: Dictionary, for_gk: bool) -> Dictionary:
	if off.is_empty() or subs_left <= 0:
		return {}
	if not for_gk and not window_available:
		return {}
	return pick_info(club_id, data, bench_rules, on_pitch_keys, appeared,
		str(off.get("role", "")), for_gk or bool(off.get("is_gk", false)),
		{"id": str(off.get("id", ""))})


static func injury_reason(subs_left: int, keeper: bool, window_available: bool) -> String:
	if subs_left <= 0:
		return "no_change"
	if not keeper and not window_available:
		return "no_window"
	return "no_bench"


static func injury_outcome(club_id: String, data: Dictionary, bench_rules: Dictionary,
		state: Dictionary, on_pitch_keys: Array, appeared: Dictionary,
		off: Dictionary) -> Dictionary:
	var keeper := bool(off.get("is_gk", false))
	var subs_left := int(state.get("subs_left", 0))
	var window_available := bool(state.get("window_available", false))
	var plan := plan_substitution(club_id, data, bench_rules, subs_left,
		window_available, on_pitch_keys, appeared, off, keeper)
	var replaced := not plan.is_empty()
	var reason := "replaced" if replaced else injury_reason(subs_left, keeper,
		window_available)
	return {"plan": plan, "replaced": replaced, "sent_off": not replaced,
		"reason": reason}
