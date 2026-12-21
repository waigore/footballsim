class_name MatchDeciderSheet
extends RefCounted


const SHOOTOUT_START := 2.4
const SHOOTOUT_GAP := 3.0
const SHOOTOUT_ROUND := ShootoutLaw.ROUND

var requires_winner := false
var extra_time_allowed := true
var regulation_score: Array = [0, 0]
var et_grant_done := false
var half := 2
var score: Array = [0, 0]
var winner := -1
var team_ids: Array = ["", ""]
var abandoned := false
var abandon_reason := ""
var players: Array = []
var shootout: Array = []
var shootout_score: Array = [0, 0]
var shootout_timer := 0.0
var shootout_limit := SHOOTOUT_ROUND
var shootout_ids: Array = [[], []]
var shootout_done := false


static func from_decider(decider: String) -> MatchDeciderSheet:
	var sheet := MatchDeciderSheet.new()
	sheet.requires_winner = decider != ""
	sheet.extra_time_allowed = decider == "extra_time"
	return sheet


static func second_half_decision(requires_winner_in: bool, extra_time_allowed_in: bool,
		score_in: Array) -> String:
	if not requires_winner_in or int(score_in[0]) != int(score_in[1]):
		return "end"
	return "extra_time" if extra_time_allowed_in else "shootout"


static func extra_time_decision(score_in: Array) -> String:
	return "shootout" if int(score_in[0]) == int(score_in[1]) else "end"


static func keeper_of(roster: Array, team: int) -> MatchPlayer:
	for p in roster:
		if p.team == team and p.is_gk and not p.sent_off:
			return p
	return null


static func taker_ids(roster: Array, team: int) -> Array:
	var pool: Array = []
	for p in roster:
		if p.team == team and not p.sent_off and not p.is_gk:
			pool.append(p)
	pool.sort_custom(func(a, b) -> bool:
		return ShootoutLaw.strength({"attr": a.attr}) > ShootoutLaw.strength({"attr": b.attr}))
	var ids: Array = []
	for p in pool:
		ids.append(p.id)
	var keeper := keeper_of(roster, team)
	if keeper != null and not keeper.sent_off:
		ids.append(keeper.id)
	return ids


static func shootout_state_of(orders_in: Array, kicks_in: Array, limit: int,
		roster: Array) -> Dictionary:
	var orders: Array = []
	for side in range(2):
		var ids: Array = []
		if side < orders_in.size():
			for raw in (orders_in[side] as Array):
				ids.append(int(raw))
		orders.append(ids)
	var kicks: Array = []
	for raw in kicks_in:
		var kick: Dictionary = raw
		kicks.append({"team": int(kick.get("team", 0)),
			"player_id": int(kick.get("player_id", -1)),
			"scored": bool(kick.get("scored", false))})
	var keepers := [-1, -1]
	var on_pitch: Array = [[], []]
	var strength := {}
	for p in roster:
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
	return {"orders": orders, "kicks": kicks, "limit": limit,
		"keepers": keepers, "on_pitch": on_pitch, "strength": strength}


func begin_shootout(roster: Array = []) -> void:
	if not roster.is_empty():
		players = roster
	shootout = []
	shootout_score = [0, 0]
	shootout_done = false
	shootout_timer = SHOOTOUT_START
	shootout_ids = [[], []]
	for t in range(2):
		shootout_ids[t] = taker_ids(players, t)
	shootout_limit = ShootoutLaw.limit_for(
		(shootout_ids[0] as Array).size(), (shootout_ids[1] as Array).size())


func take_kick(rng: RandomNumberGenerator, roster: Array = []) -> Dictionary:
	var pool: Array = players if roster.is_empty() else roster
	var t: int = shootout.size() % 2
	var p := taker(t, pool)
	var conversion: float = ShootoutLaw.chance(50.0)
	var who := ""
	var pid := -1
	if p != null:
		conversion = ShootoutLaw.chance(float(p.attr["sho"]))
		who = str(p.name)
		pid = int(p.id)
	var scored: bool = rng.randf() <= conversion
	if scored:
		shootout_score[t] = int(shootout_score[t]) + 1
	shootout.append({
		"team": t, "player": who, "player_id": pid,
		"scored": scored, "pens": shootout_score.duplicate(),
	})
	var decided := is_decided()
	if decided:
		shootout_done = true
		winner = 0 if int(shootout_score[0]) > int(shootout_score[1]) else 1
	return {"team": t, "player": p, "player_id": pid, "name": who,
		"scored": scored, "decided": decided, "winner": winner}


func taker(t: int, roster: Array = []) -> MatchPlayer:
	var pool: Array = players if roster.is_empty() else roster
	var ids: Array = shootout_ids[t] if t < shootout_ids.size() else []
	if not ids.is_empty():
		var want := int(ids[kicks_for(t) % ids.size()])
		var found: MatchPlayer = null
		for q in pool:
			if int(q.id) == want:
				found = q
				break
		if found != null and not found.sent_off:
			return found
	var best: MatchPlayer = null
	var bs := -1.0
	for q in pool:
		if q.team == t and not q.sent_off and not q.is_gk:
			var score_q := ShootoutLaw.strength({"attr": q.attr})
			if score_q > bs:
				bs = score_q
				best = q
	if best == null:
		best = keeper_of(pool, t)
	return best


func kicks_for(t: int) -> int:
	var n := 0
	for k in shootout:
		if int((k as Dictionary).get("team", -1)) == t:
			n += 1
	return n


func is_decided() -> bool:
	var taken := [kicks_for(0), kicks_for(1)]
	return ShootoutLaw.decided(shootout_score, taken, shootout_limit)


func shootout_pens() -> Vector2i:
	if shootout.is_empty():
		return Vector2i(-1, -1)
	return Vector2i(int(shootout_score[0]), int(shootout_score[1]))


func extra_time_played(half_in: int = -1) -> bool:
	var h := half if half_in < 0 else half_in
	return et_grant_done or h >= 3


func extra_time_goals(score_in: Array = []) -> Array:
	if not et_grant_done:
		return [0, 0]
	var shown: Array = score if score_in.is_empty() else score_in
	return [maxi(int(shown[0]) - int(regulation_score[0]), 0),
		maxi(int(shown[1]) - int(regulation_score[1]), 0)]


func winner_club() -> String:
	if winner < 0 or winner > 1 or winner >= team_ids.size():
		return ""
	return str(team_ids[winner])


func shootout_state(roster: Array = []) -> Dictionary:
	var pool: Array = players if roster.is_empty() else roster
	return shootout_state_of(shootout_ids, shootout, shootout_limit, pool)


func snapshot() -> Dictionary:
	return {
		"requires_winner": requires_winner,
		"extra_time_allowed": extra_time_allowed,
		"regulation_score": regulation_score.duplicate(),
		"et_grant_done": et_grant_done,
		"winner": winner,
		"shootout": shootout.duplicate(true),
		"shootout_score": shootout_score.duplicate(),
		"shootout_timer": shootout_timer,
		"shootout_ids": shootout_ids.duplicate(true),
		"shootout_limit": shootout_limit,
		"shootout_done": shootout_done,
	}


func restore(d: Dictionary) -> void:
	requires_winner = bool(d.get("requires_winner", false))
	extra_time_allowed = bool(d.get("extra_time_allowed", true))
	regulation_score = d.get("regulation_score", [0, 0]).duplicate()
	et_grant_done = bool(d.get("et_grant_done", false))
	winner = int(d.get("winner", -1))
	shootout = d.get("shootout", []).duplicate(true)
	shootout_score = d.get("shootout_score", [0, 0]).duplicate()
	shootout_timer = float(d.get("shootout_timer", 0.0))
	shootout_ids = d.get("shootout_ids", [[], []]).duplicate(true)
	shootout_limit = int(d.get("shootout_limit", SHOOTOUT_ROUND))
	shootout_done = bool(d.get("shootout_done", false))
