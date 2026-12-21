extends "res://scripts/sim/match_engine/match_engine_snapshot.gd"


const SHOOTOUT_START := MatchDeciderSheet.SHOOTOUT_START
const SHOOTOUT_GAP := MatchDeciderSheet.SHOOTOUT_GAP
const SHOOTOUT_ROUND := MatchDeciderSheet.SHOOTOUT_ROUND


var shootout: Array:
	get:
		return decider.shootout
	set(value):
		decider.shootout = value

var shootout_score: Array:
	get:
		return decider.shootout_score
	set(value):
		decider.shootout_score = value

var shootout_timer: float:
	get:
		return decider.shootout_timer
	set(value):
		decider.shootout_timer = value

var shootout_limit: int:
	get:
		return decider.shootout_limit
	set(value):
		decider.shootout_limit = value

var shootout_ids: Array:
	get:
		return decider.shootout_ids
	set(value):
		decider.shootout_ids = value

var shootout_done: bool:
	get:
		return decider.shootout_done
	set(value):
		decider.shootout_done = value


func _begin_shootout() -> void:
	if _period_holds_open() or abandoned:
		return
	phase = "shootout"
	shootout_timer = SHOOTOUT_START
	decider.begin_shootout(players)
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

func _take_shootout_kick() -> void:
	var kick := decider.take_kick(rng, players)
	var t := int(kick["team"])
	var p = kick.get("player", null)
	var kind := "penalty_scored" if bool(kick["scored"]) else "penalty_missed"
	_emit(kind, _narrate(kind, {"player": str(kick.get("name", ""))}), t, p)
	if bool(kick.get("decided", false)):
		_finish_shootout()

func _shootout_taker(t: int):
	return decider.taker(t, players)

func _shootout_decided() -> bool:
	return decider.is_decided()

func _finish_shootout() -> void:
	shootout_done = true
	winner = int(decider.winner)
	var line: String = _narrate("shootout_end", {"team_short": _short(winner),
		"pens_for": int(shootout_score[winner]), "pens_against": int(shootout_score[1 - winner])}, 0)
	_emit("shootout_end", line, winner, null)
	_end_match()


func _short(t: int) -> String:
	return str(teams[t]["data"]["short"])


func shootout_pens() -> Vector2i:
	return decider.shootout_pens()
