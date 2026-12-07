extends "res://scripts/sim/match_engine/match_engine_snapshot.gd"


const SHOOTOUT_START := 2.4
const SHOOTOUT_GAP := 3.0


const SHOOTOUT_ROUND := 5


var shootout: Array = []

var shootout_score: Array = [0, 0]
var shootout_timer := 0.0
var shootout_limit := SHOOTOUT_ROUND

var shootout_ids: Array = [[], []]
var shootout_done := false


func _begin_shootout() -> void:
	if _period_holds_open() or abandoned:
		return
	phase = "shootout"
	shootout_timer = SHOOTOUT_START
	shootout = []
	shootout_score = [0, 0]
	shootout_done = false
	_build_shootout_order()
	_emit("shootout_start", _narrate("shootout_start", {"team_short": _short(0)}), -1, null)
	MatchPhaseConstraints.audit("shootout", self)

func _tick_shootout(dt: float) -> void:
	if shootout_done:
		return
	shootout_timer -= dt
	if shootout_timer > 0.0:
		return
	shootout_timer = SHOOTOUT_GAP
	_take_shootout_kick()


func _build_shootout_order() -> void:
	for t in range(2):
		var pool: Array = []
		for p in players:
			if p.team == t and not p.sent_off and not p.is_gk:
				pool.append(p)
		pool.sort_custom(func(a, b) -> bool:
			return _pen_score(a) > _pen_score(b))
		var ids: Array = []
		for p in pool:
			ids.append(p.id)
		var keeper = _gk_of(t)
		if keeper != null and not keeper.sent_off:
			ids.append(keeper.id)
		shootout_ids[t] = ids
	shootout_limit = ShootoutLaw.limit_for(
		(shootout_ids[0] as Array).size(), (shootout_ids[1] as Array).size())

static func _pen_score(p: MatchPlayer) -> float:
	return float(p.attr["sho"]) * 1.4 + float(p.attr["ovr"])


func _take_shootout_kick() -> void:
	var t: int = shootout.size() % 2
	var p = _shootout_taker(t)
	var conversion := ShootoutLaw.chance(50.0)
	var who := ""
	if p != null:
		conversion = ShootoutLaw.chance(float(p.attr["sho"]))
		who = str(p.name)
	var scored: bool = rng.randf() <= conversion
	if scored:
		shootout_score[t] = int(shootout_score[t]) + 1
	shootout.append({
		"team": t, "player": who, "player_id": p.id if p != null else -1,
		"scored": scored, "pens": shootout_score.duplicate(),
	})
	var kind := "penalty_scored" if scored else "penalty_missed"
	_emit(kind, _narrate(kind, {"player": who}), t, p)
	if _shootout_decided():
		_finish_shootout()

func _shootout_taker(t: int):
	var ids: Array = shootout_ids[t] if t < shootout_ids.size() else []
	if not ids.is_empty():
		var index: int = _shootout_kicks_for(t)
		var p = by_id.get(int(ids[index % ids.size()]), null)
		if p != null and not p.sent_off:
			return p
	var best = null
	var bs := -1.0
	for q in players:
		if q.team == t and not q.sent_off and not q.is_gk:
			if _pen_score(q) > bs:
				bs = _pen_score(q)
				best = q
	if best == null:
		best = _gk_of(t)
	return best

func _shootout_kicks_for(t: int) -> int:
	var n := 0
	for k in shootout:
		if int(k.get("team", -1)) == t:
			n += 1
	return n


func _shootout_decided() -> bool:
	var taken := [_shootout_kicks_for(0), _shootout_kicks_for(1)]
	return ShootoutLaw.decided(shootout_score, taken, shootout_limit)

func _finish_shootout() -> void:
	shootout_done = true
	winner = 0 if int(shootout_score[0]) > int(shootout_score[1]) else 1
	var line: String = _narrate("shootout_end", {"team_short": _short(winner),
		"pens_for": int(shootout_score[winner]), "pens_against": int(shootout_score[1 - winner])}, 0)
	_emit("shootout_end", line, winner, null)
	_end_match()


func _short(t: int) -> String:
	return str(teams[t]["data"]["short"])


func shootout_pens() -> Vector2i:
	if shootout.is_empty():
		return Vector2i(-1, -1)
	return Vector2i(int(shootout_score[0]), int(shootout_score[1]))


func to_dict() -> Dictionary:
	var d: Dictionary = super()
	d["shootout"] = shootout.duplicate(true)
	d["shootout_score"] = shootout_score.duplicate()
	d["shootout_timer"] = shootout_timer
	d["shootout_ids"] = shootout_ids.duplicate(true)
	d["shootout_limit"] = shootout_limit
	d["shootout_done"] = shootout_done
	return d

func from_dict(d: Dictionary) -> void:
	super(d)
	shootout = d.get("shootout", []).duplicate(true)
	shootout_score = d.get("shootout_score", [0, 0]).duplicate()
	shootout_timer = float(d.get("shootout_timer", 0.0))
	shootout_ids = d.get("shootout_ids", [[], []]).duplicate(true)
	shootout_limit = int(d.get("shootout_limit", SHOOTOUT_ROUND))
	shootout_done = bool(d.get("shootout_done", false))
