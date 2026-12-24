class_name CustomCompetitionSources
extends RefCounted


static func build(comp: Dictionary, ctx: Dictionary, seed: int = 0) -> Array:
	var rules: Dictionary = comp["rules"]
	var country := str(comp["identity"]["country"])
	var chain: Array = (ctx["catalogue"]["chains"] as Dictionary).get(country, [])
	if str(comp.get("kind", "")) == "supercup":
		return _supercup(comp, chain, ctx, seed)
	var pool: Array = chain.map(func(ref): return {"ref": str(ref),
		"size": CustomCompetitionSchema.club_count(str(ref), ctx)})
	var tag := CustomCompetitionDefaults.nation_of(country)
	var state := {"pool": pool, "stubs": int((ctx["catalogue"]["stubs"] as Dictionary).get(
		tag, 0)), "tag": tag, "seed": seed}
	var out: Array = []
	var order: Array = (rules.get("rounds", []) as Array).map(
		func(row): return str((row as Dictionary).get("id", "")))
	order.reverse()
	for round in order:
		if (rules.get("entrants", {}) as Dictionary).has(round):
			out.append_array(_round(comp, round, int(rules["entrants"][round]), state))
	return out


static func _round(comp: Dictionary, round: String, need: int, state: Dictionary) -> Array:
	var out: Array = []
	var whole: Array = []
	var pool: Array = state["pool"]
	while need > 0 and not pool.is_empty():
		var head: Dictionary = pool.pop_front()
		if int(head["size"]) == 0:
			continue
		if int(head["size"]) <= need:
			whole.append(head["ref"])
			need -= int(head["size"])
		else:
			out.append({"round": round, "kind": "top_n_of_league", "competition": head["ref"],
				"n": need})
			need = 0
	if not whole.is_empty():
		out.push_front({"round": round, "kind": "all_of_league", "competitions": whole})
	var stubs := mini(need, int(state["stubs"]))
	if stubs > 0:
		out.append({"round": round, "kind": "stub_pool", "nation": state["tag"], "count": stubs})
		state["stubs"] = int(state["stubs"]) - stubs
		need -= stubs
	if need > 0:
		out.append(_inline(comp, round, need, state))
	return out


static func _inline(comp: Dictionary, round: String, count: int, state: Dictionary) -> Dictionary:
	var refs: Array = []
	var nation := str(state["tag"])
	for i in range(count):
		var index := (comp["participants"] as Array).size() + 1
		var club := CustomCompetitionDefaults.inline_club(CustomCompetitionDefaults.STATURE,
			int(state["seed"]) + index, nation, "%s Club %d" % [comp["identity"]["short"], index])
		(comp["participants"] as Array).append({"kind": "inline_club", "club": club})
		refs.append(str(club["id"]))
	return {"round": round, "kind": "explicit_clubs", "clubs": refs}


static func _supercup(comp: Dictionary, chain: Array, ctx: Dictionary, seed: int) -> Array:
	var rules: Dictionary = comp["rules"]
	var round := str((rules["rounds"] as Array)[0]["id"])
	var need := int((rules["entrants"] as Dictionary).get(round, 0))
	if chain.is_empty():
		return [_inline(comp, round, need, {"tag": CustomCompetitionDefaults.nation_of(
			str(comp["identity"]["country"])), "seed": seed})]
	var top := str(chain[0])
	var out: Array = []
	var cup := _cup_of(str(comp["identity"]["country"]), ctx)
	if cup != "" and need > 1:
		out.append({"round": round, "kind": "cup_winner", "competition": cup,
			"fallback": {"competition": top, "rank": need}})
		need -= 1
	out.push_front({"round": round, "kind": "top_n_of_league", "competition": top, "n": need})
	return out


static func _cup_of(country: String, ctx: Dictionary) -> String:
	var competitions: Dictionary = ctx["catalogue"]["competitions"]
	for cid in competitions:
		var row: Dictionary = competitions[cid]
		if str(row.get("kind", "")) == "cup" and str(row.get("country", "")) == country:
			return str(cid)
	return ""
