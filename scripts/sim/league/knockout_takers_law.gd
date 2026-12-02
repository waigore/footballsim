class_name KnockoutTakersLaw
extends RefCounted


const ID_TAKERS := "C-KO-04"


static func shootout_state(engine: MatchEngine) -> Dictionary:
	var orders: Array = []
	for side in range(2):
		var ids: Array = []
		if side < engine.shootout_ids.size():
			for raw in (engine.shootout_ids[side] as Array):
				ids.append(int(raw))
		orders.append(ids)
	var kicks: Array = []
	for raw in engine.shootout:
		var kick: Dictionary = raw
		kicks.append({"team": int(kick.get("team", 0)),
			"player_id": int(kick.get("player_id", -1)),
			"scored": bool(kick.get("scored", false))})
	var keepers := [-1, -1]
	var on_pitch: Array = [[], []]
	var strength := {}
	for p in engine.players:
		var pid := int(p.id)
		strength[pid] = ShootoutLaw.strength({"attr": p.attr})
		var team := int(p.team)
		if p.sent_off or team < 0 or team > 1:
			continue
		if p.is_gk:
			if int(keepers[team]) < 0:
				keepers[team] = pid
		else:
			(on_pitch[team] as Array).append(pid)
	return {
		"orders": orders, "kicks": kicks, "limit": int(engine.shootout_limit),
		"keepers": keepers, "on_pitch": on_pitch, "strength": strength,
	}


static func season_findings() -> Array:
	var found: Array = []
	var seen := {}
	for row in PLDatabase.rows(
			"SELECT home_club_id, away_club_id FROM cup_tie WHERE pens_home >= 0 "
			+ "ORDER BY competition_id, round_id, tie_index;"):
		for key in ["home_club_id", "away_club_id"]:
			var club := str(row.get(key, ""))
			if club == "" or seen.has(club):
				continue
			seen[club] = true
			found.append_array(_xi_order_ok(club))
	return found


static func shootout_findings(state: Dictionary) -> Array:
	var orders: Array = state.get("orders", [])
	var keepers: Array = state.get("keepers", [])
	if orders.size() != 2 or keepers.size() != 2:
		return [_breach("the shootout names no two sides of takers")]
	var strength: Dictionary = state.get("strength", {})
	var found: Array = []
	for side in range(2):
		found.append_array(_side_order(side, orders[side] as Array, int(keepers[side]), strength))
	found.append_array(_kicks_law(orders, state.get("kicks", []), int(state.get("limit", -1)),
		state.get("on_pitch", [])))
	return found


static func _side_order(side: int, order: Array, keeper: int, strength: Dictionary) -> Array:
	var found: Array = []
	var seen := {}
	var last := order.size() - 1
	for i in range(order.size()):
		var pid := int(order[i])
		if seen.has(pid):
			found.append(_breach("side %d named taker %d twice" % [side, pid]))
			continue
		seen[pid] = true
		if keeper >= 0 and pid == keeper and i != last:
			found.append(_breach("side %d named its keeper before its last kick" % side))
	if keeper >= 0 and not seen.has(keeper):
		found.append(_breach("side %d left its keeper out of the takers" % side))
	var previous := INF
	for i in range(order.size()):
		var pid := int(order[i])
		if pid == keeper:
			continue
		var score := float(strength.get(pid, 0.0))
		if score > previous:
			found.append(_breach("side %d takes its kicks out of strength order" % side))
			break
		previous = score
	return found


static func _kicks_law(orders: Array, kicks: Array, limit: int, on_pitch: Array) -> Array:
	var found: Array = []
	var sizes := [(orders[0] as Array).size(), (orders[1] as Array).size()]
	if int(sizes[0]) <= 0 or int(sizes[1]) <= 0:
		return found
	var lawful := ShootoutLaw.limit_for(int(sizes[0]), int(sizes[1]))
	if limit != lawful:
		found.append(_breach("the shootout planned %d kicks, the law allows %d"
			% [limit, lawful]))
	var score := [0, 0]
	var taken := [0, 0]
	for raw in kicks:
		var kick: Dictionary = raw
		var side := int(kick.get("team", 0))
		if side < 0 or side > 1:
			found.append(_breach("a kick named no side"))
			break
		if ShootoutLaw.decided(score, taken, limit):
			found.append(_breach("side %d took a kick after the shootout was decided" % side))
			break
		var order: Array = orders[side]
		var want := -1
		if not order.is_empty():
			want = int(order[int(taken[side]) % order.size()])
		var pool: Array = []
		if side < on_pitch.size():
			pool = on_pitch[side] as Array
		var who := int(kick.get("player_id", -1))
		if who != want and pool.has(want):
			found.append(_breach("side %d's kick %d went to %d, not %d"
				% [side, int(taken[side]) + 1, who, want]))
		taken[side] = int(taken[side]) + 1
		if bool(kick.get("scored", false)):
			score[side] = int(score[side]) + 1
	if not kicks.is_empty() and not ShootoutLaw.decided(score, taken, limit):
		found.append(_breach("the shootout stopped at %d-%d without a winner"
			% [int(score[0]), int(score[1])]))
	return found


static func _xi_order_ok(club: String) -> Array:
	var found: Array = []
	var order := LeagueShootout.xi_takers(club)
	if order.is_empty():
		return found
	var previous := INF
	var keeper_at := -1
	var seen := {}
	for i in range(order.size()):
		var entry: Dictionary = order[i]
		var pid := str(entry.get("id", entry.get("key", "")))
		if seen.has(pid):
			found.append(_breach("%s names taker %s twice" % [club, pid]))
			continue
		seen[pid] = true
		if str(entry.get("pos", "")) == "GK" or str(entry.get("role", "")) == "GK":
			if keeper_at >= 0:
				found.append(_breach("%s names two keepers" % club))
			keeper_at = i
			continue
		var score := ShootoutLaw.strength(entry)
		if score > previous:
			found.append(_breach("%s takes its kicks out of strength order" % club))
			break
		previous = score
	if keeper_at >= 0 and keeper_at != order.size() - 1:
		found.append(_breach("%s takes its kicks with the keeper at %d, not last"
			% [club, keeper_at + 1]))
	return found


static func _breach(detail: String) -> Dictionary:
	return ConstraintDomain.breach(ID_TAKERS, detail)
