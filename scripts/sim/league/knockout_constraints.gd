class_name KnockoutConstraints
extends RefCounted


const DEFERRED := []
const SCOPES := ["knockout", "shootout"]

const ID_ONE := "C-KO-01"
const ID_RULE := "C-KO-02"
const ID_READ := "C-KO-03"
const ID_TAKERS := "C-KO-04"
const ID_DRAW := "C-KO-05"
const ID_VENUE := "C-KO-06"
const ID_NEUTRAL := "C-KO-07"

static var assert_on_breach := false


static func scan(scope: String, ctx: Dictionary = {}) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	if scope == "shootout":
		return _finish(scope, _takers_law(ctx))
	if PLDatabase.get_db() == null:
		return _finish(scope, [])
	var found: Array = []
	for part in [_aggregate_owned(), _rule_respected(), _readings_agree(), _auto_xi_law()]:
		found.append_array(part)
	found.append_array(KnockoutHosting.scan())
	return _finish(scope, found)


static func _knockout_rows() -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT * FROM league_fixture WHERE stage <> '' "
			+ "ORDER BY competition_id, stage, id;"):
		var cid := str(row.get("competition_id", ""))
		if LeagueCup.is_cup(cid) or (LeagueUefa.is_continental(cid)
				and str(row.get("stage", "")) != LeagueUefa.LEAGUE_STAGE):
			out.append(row)
	return out


static func _round(cid: String, stage: String) -> Dictionary:
	var rule := LeagueCup.round_rule(cid, stage)
	if rule.is_empty() and LeagueUefa.is_continental(cid):
		rule = LeagueUefa.round_rule(cid, stage)
	return rule


static func _legs(rule: Dictionary) -> int:
	return maxi(int(rule.get("legs", 1)), 1)


static func _deciding(row: Dictionary, rule: Dictionary) -> bool:
	return int(row.get("leg", 1)) >= _legs(rule)


static func _aggregate(cid: String, stage: String, tie_index: int) -> Vector2i:
	var tie := LeagueCupTie.one(cid, stage, tie_index)
	if tie.is_empty():
		return Vector2i.ZERO
	var home := str(tie.get("home_club_id", ""))
	var goals := [0, 0]
	for row in PLDatabase.rows(
			"SELECT * FROM league_fixture WHERE competition_id = ? AND stage = ? "
			+ "AND status = 'played' ORDER BY id;", [cid, stage]):
		if LeagueCupTie.tie_index_of(str(row.get("id", ""))) != tie_index:
			continue
		if str(row.get("home_club_id", "")) == home:
			goals[0] = int(goals[0]) + int(row.get("home_goals", 0))
			goals[1] = int(goals[1]) + int(row.get("away_goals", 0))
		else:
			goals[0] = int(goals[0]) + int(row.get("away_goals", 0))
			goals[1] = int(goals[1]) + int(row.get("home_goals", 0))
	return Vector2i(int(goals[0]), int(goals[1]))


static func _aggregate_owned() -> Array:
	var found: Array = []
	var seen := {}
	for row in _knockout_rows():
		var cid := str(row.get("competition_id", ""))
		var stage := str(row.get("stage", ""))
		var tie_index := LeagueCupTie.tie_index_of(str(row.get("id", "")))
		var key := "%s|%s|%d" % [cid, stage, tie_index]
		if seen.has(key):
			continue
		seen[key] = true
		var tie := LeagueCupTie.one(cid, stage, tie_index)
		if tie.is_empty():
			continue
		var agg := _aggregate(cid, stage, tie_index)
		if agg.x != int(tie.get("home_goals", 0)) or agg.y != int(tie.get("away_goals", 0)):
			found.append(breach(ID_ONE, "%s %s tie %d holds %d-%d but its legs total %d-%d"
				% [cid, stage, tie_index, int(tie.get("home_goals", 0)),
					int(tie.get("away_goals", 0)), agg.x, agg.y]))
	return found


static func _rule_respected() -> Array:
	var found: Array = []
	for row in _knockout_rows():
		var cid := str(row.get("competition_id", ""))
		var stage := str(row.get("stage", ""))
		var rule := _round(cid, stage)
		if rule.is_empty():
			continue
		var pens := int(row.get("pens_home", -1))
		var played_et := int(row.get("extra_time", 0)) == 1
		var decided := pens >= 0 or played_et
		if not decided:
			continue
		if not _deciding(row, rule):
			found.append(breach(ID_RULE, "%s %s is not a deciding leg but carries a decider"
				% [cid, str(row.get("id", ""))]))
			continue
		if played_et and not bool(rule.get("extra_time", true)):
			found.append(breach(ID_RULE, "%s %s played extra time in a pens-only round"
				% [cid, str(row.get("id", ""))]))
		if pens >= 0 and not played_et and bool(rule.get("extra_time", true)):
			found.append(breach(ID_RULE, "%s %s took kicks without the extra time the round allows"
				% [cid, str(row.get("id", ""))]))
		if pens >= 0 and not _level_before(row, cid, stage, rule):
			found.append(breach(ID_RULE, "%s %s played a decider with an unlevel aggregate"
				% [cid, str(row.get("id", ""))]))
	return found


static func _level_before(row: Dictionary, cid: String, stage: String,
		rule: Dictionary) -> bool:
	if not _deciding(row, rule):
		return false
	var tie_index := LeagueCupTie.tie_index_of(str(row.get("id", "")))
	var tie := LeagueCupTie.one(cid, stage, tie_index)
	if tie.is_empty():
		return true
	var home := str(tie.get("home_club_id", ""))
	var before := [0, 0]
	for leg in PLDatabase.rows(
			"SELECT * FROM league_fixture WHERE competition_id = ? AND stage = ? "
			+ "AND status = 'played' ORDER BY id;", [cid, stage]):
		if str(leg.get("id", "")) == str(row.get("id", "")):
			continue
		if LeagueCupTie.tie_index_of(str(leg.get("id", ""))) != tie_index:
			continue
		if str(leg.get("home_club_id", "")) == home:
			before[0] = int(before[0]) + int(leg.get("home_goals", 0))
			before[1] = int(before[1]) + int(leg.get("away_goals", 0))
		else:
			before[0] = int(before[0]) + int(leg.get("away_goals", 0))
			before[1] = int(before[1]) + int(leg.get("home_goals", 0))
	return int(before[0]) == int(before[1])


static func _readings_agree() -> Array:
	var found: Array = []
	for row in _knockout_rows():
		var cid := str(row.get("competition_id", ""))
		var stage := str(row.get("stage", ""))
		var rule := _round(cid, stage)
		if rule.is_empty() or not _deciding(row, rule):
			continue
		var tie_index := LeagueCupTie.tie_index_of(str(row.get("id", "")))
		var tie := LeagueCupTie.one(cid, stage, tie_index)
		if tie.is_empty():
			continue
		var pens_home := int(row.get("pens_home", -1))
		var pens_away := int(row.get("pens_away", -1))
		if pens_home != int(tie.get("pens_home", -1)) or pens_away != int(tie.get("pens_away", -1)):
			found.append(breach(ID_READ, "%s %s reads pens %d-%d but the tie reads %d-%d"
				% [cid, str(row.get("id", "")), pens_home, pens_away,
					int(tie.get("pens_home", -1)), int(tie.get("pens_away", -1))]))
		var winner := str(tie.get("winner_club_id", ""))
		var read := str(row.get("tie_winner", ""))
		if winner != "" and read != "" and winner != read:
			found.append(breach(ID_READ, "%s %s names %s but the tie names %s"
				% [cid, str(row.get("id", "")), read, winner]))
		var et := 1 if int(row.get("extra_time", 0)) == 1 else 0
		if et != int(tie.get("extra_time", 0)) and winner != "":
			found.append(breach(ID_READ, "%s %s disagrees on extra time"
				% [cid, str(row.get("id", ""))]))
	return found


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


static func _takers_law(state: Dictionary) -> Array:
	var orders: Array = state.get("orders", [])
	var keepers: Array = state.get("keepers", [])
	if orders.size() != 2 or keepers.size() != 2:
		return [breach(ID_TAKERS, "the shootout names no two sides of takers")]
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
			found.append(breach(ID_TAKERS, "side %d named taker %d twice" % [side, pid]))
			continue
		seen[pid] = true
		if keeper >= 0 and pid == keeper and i != last:
			found.append(breach(ID_TAKERS, "side %d named its keeper before its last kick" % side))
	if keeper >= 0 and not seen.has(keeper):
		found.append(breach(ID_TAKERS, "side %d left its keeper out of the takers" % side))
	var previous := INF
	for i in range(order.size()):
		var pid := int(order[i])
		if pid == keeper:
			continue
		var score := float(strength.get(pid, 0.0))
		if score > previous:
			found.append(breach(ID_TAKERS, "side %d takes its kicks out of strength order" % side))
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
		found.append(breach(ID_TAKERS, "the shootout planned %d kicks, the law allows %d"
			% [limit, lawful]))
	var score := [0, 0]
	var taken := [0, 0]
	for raw in kicks:
		var kick: Dictionary = raw
		var side := int(kick.get("team", 0))
		if side < 0 or side > 1:
			found.append(breach(ID_TAKERS, "a kick named no side"))
			break
		if ShootoutLaw.decided(score, taken, limit):
			found.append(breach(ID_TAKERS, "side %d took a kick after the shootout was decided"
				% side))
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
			found.append(breach(ID_TAKERS, "side %d's kick %d went to %d, not %d"
				% [side, int(taken[side]) + 1, who, want]))
		taken[side] = int(taken[side]) + 1
		if bool(kick.get("scored", false)):
			score[side] = int(score[side]) + 1
	if not kicks.is_empty() and not ShootoutLaw.decided(score, taken, limit):
		found.append(breach(ID_TAKERS, "the shootout stopped at %d-%d without a winner"
			% [int(score[0]), int(score[1])]))
	return found


static func _auto_xi_law() -> Array:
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
			found.append(breach(ID_TAKERS, "%s names taker %s twice" % [club, pid]))
			continue
		seen[pid] = true
		if str(entry.get("pos", "")) == "GK" or str(entry.get("role", "")) == "GK":
			if keeper_at >= 0:
				found.append(breach(ID_TAKERS, "%s names two keepers" % club))
			keeper_at = i
			continue
		var score := ShootoutLaw.strength(entry)
		if score > previous:
			found.append(breach(ID_TAKERS, "%s takes its kicks out of strength order" % club))
			break
		previous = score
	if keeper_at >= 0 and keeper_at != order.size() - 1:
		found.append(breach(ID_TAKERS, "%s takes its kicks with the keeper at %d, not last"
			% [club, keeper_at + 1]))
	return found


static func breach(id: String, detail: String) -> Dictionary:
	return {"id": id, "detail": detail}


static func deferred() -> Array:
	return DEFERRED.duplicate()


static func registry_counts() -> Dictionary:
	var out := {"total": 0, "checked": 0, "deferred": 0}
	var parsed: Variant = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/knockout_constraints.json"))
	if parsed is Dictionary:
		for entry in (parsed as Dictionary).get("predicates", []):
			if not entry is Dictionary:
				continue
			out["total"] = int(out["total"]) + 1
			var tiers: Array = (entry as Dictionary).get("tiers", [])
			var ahead := tiers.has("C") and not tiers.has("A") \
				and (entry as Dictionary).get("deferred") is Dictionary
			var key := "deferred" if tiers.is_empty() or ahead else "checked"
			out[key] = int(out[key]) + 1
	return out


static func checked_ids() -> Array:
	return [ID_ONE, ID_RULE, ID_READ, ID_TAKERS, ID_DRAW, ID_VENUE, ID_NEUTRAL]


static func _finish(scope: String, found: Array) -> Dictionary:
	var unique := _unique(found)
	if not unique.is_empty():
		ConstraintBreaches.record("knockout", unique)
		if assert_on_breach and OS.is_debug_build():
			assert(false, "knockout constraint breach: %s" % JSON.stringify(unique[0]))
	var counts := registry_counts()
	return {"ok": unique.is_empty(), "scope": scope, "checked": int(counts["checked"]),
		"deferred": int(counts["deferred"]), "total": int(counts["total"]),
		"breaches": unique, "count": unique.size()}


static func _unique(found: Array) -> Array:
	var out: Array = []
	var seen := {}
	for item in found:
		var key := "%s|%s" % [str(item.get("id", "")), str(item.get("detail", ""))]
		if seen.has(key):
			continue
		seen[key] = true
		out.append(item)
	return out