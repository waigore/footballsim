class_name TestAttrEnvelope
extends RefCounted


static func _match(seed_in: int = 21, home: String = "ENG-MUN1",
		away: String = "ENG-MCI1") -> MatchEngine:
	var eng := MatchEngine.new(seed_in, home, away, Callable(), {})
	eng.verbose = false
	return eng


static func _engine(seed_in: int = 21) -> MatchEngine:
	var eng := _match(seed_in)
	eng.phase = "play"
	eng.restart = {}
	eng.ball.owner_id = -1
	return eng


static func _outfield(eng: MatchEngine, t: int) -> MatchPlayer:
	for p in eng.players:
		if p.team == t and not p.is_gk:
			return p
	return null


static func _events(eng: MatchEngine, kind: String) -> int:
	var n := 0
	for e in eng.events:
		if str((e as Dictionary).get("type", "")) == kind:
			n += 1
	return n


static func _put_on_the_spot(p: MatchPlayer, pos: Vector2) -> void:
	p.pos = pos
	p.target = pos
	p.vel = Vector2.ZERO
	p.cooldown = 0.0


static func _live_outfield(eng: MatchEngine, t: int) -> MatchPlayer:
	for p in eng.players:
		if p.team == t and not p.is_gk and p.role == "ST":
			return p
	for p in eng.players:
		if p.team == t and not p.is_gk:
			return p
	return null


static func loose_ball_control(seed_in: int = 21) -> Dictionary:
	var eng := _engine(seed_in)
	var p := _outfield(eng, 0)
	_put_on_the_spot(p, Vector2(60.0, 34.0))
	eng.ball.pos = p.pos
	eng.ball.vel = Vector2(4.0, 0.0)
	eng._try_control(p, 0.4)
	return {
		"has_ball": bool(p.has_ball),
		"owner_id": int(eng.ball.owner_id),
		"player_id": int(p.id),
	}


static func heavy_touch_run(seed_in: int = 3, tries: int = 40) -> Dictionary:
	var eng := _engine(seed_in)
	var p := _outfield(eng, 0)
	_put_on_the_spot(p, Vector2(40.0, 34.0))
	eng.ball.z = 0.3
	var miscontrols := 0
	var bad_touch := 0
	var bad_cooldown := 0
	for _i in range(tries):
		eng.ball.owner_id = -1
		eng.ball.pos = p.pos
		eng.ball.vel = Vector2(26.0, 0.0)
		p.cooldown = 0.0
		p.has_ball = false
		eng._try_control(p, 0.3)
		if eng.ball.owner_id < 0:
			miscontrols += 1
			if int(eng.ball.last_touch_id) != int(p.id):
				bad_touch += 1
			if not (p.cooldown > 0.0):
				bad_cooldown += 1
	return {
		"miscontrols": miscontrols,
		"bad_touch": bad_touch,
		"bad_cooldown": bad_cooldown,
	}


static func keeper_carry_line(seed_in: int = 5) -> Dictionary:
	var eng := _engine(seed_in)
	var gk: MatchPlayer = eng._gk_of(0)
	_put_on_the_spot(gk, Vector2(0.3, 34.0))
	eng.ball.pos = Vector2(0.0, 34.0)
	eng._check_rules()
	return {"away_score": int(eng.score[1])}


static func keeper_claim_run(tries: int = 40) -> Dictionary:
	var held := 0
	var errors: Array = []
	for seed_in in range(tries):
		var eng := _engine(seed_in)
		var gk: MatchPlayer = eng._gk_of(0)
		_put_on_the_spot(gk, eng.own_goal_pos(0))
		eng.ball.pos = gk.pos + Vector2(0.6, 0.0)
		eng.ball.vel = Vector2(16.0, 0.0)
		eng.ball.shot_team = 1
		eng.ball.shot_time = eng.clock
		eng.ball.shot_xg = 0.4
		eng.ball.shot_saved = false
		eng._gk_claim(gk, 0.4)
		if eng.ball.owner_id == gk.id:
			held += 1
			if int(eng.stats[0]["saves"]) < 1:
				errors.append("a held shot was not counted as a save")
			if not bool(eng.ball.shot_saved):
				errors.append("a held shot did not close the shot")
			if _events(eng, "save") < 1:
				errors.append("a save produced no commentary")
			if int(eng.ball.shot_team) != -1:
				errors.append("a held ball kept its shooter")
	return {"held": held, "errors": errors}


static func keeper_parry_run(tries: int = 40) -> Dictionary:
	var parried := 0
	var errors: Array = []
	for seed_in in range(tries):
		var eng := _engine(seed_in + 100)
		var gk: MatchPlayer = eng._gk_of(0)
		_put_on_the_spot(gk, eng.own_goal_pos(0))
		eng.ball.pos = gk.pos + Vector2(0.6, 0.0)
		eng.ball.vel = Vector2(20.0, 0.0)
		eng.ball.shot_team = 1
		eng.ball.shot_time = eng.clock
		eng.ball.shot_xg = 0.3
		eng.ball.shot_saved = false
		eng._gk_claim(gk, 0.4)
		if eng.ball.owner_id < 0:
			parried += 1
			if eng.ball.vel.length() <= 0.0:
				errors.append("a parried ball stopped dead")
			if int(eng.ball.shot_team) != -1:
				errors.append("a parried ball kept its shooter")
			if int(gk.stats["saves"]) != 1:
				errors.append("a parry was not counted as a save")
	return {"parried": parried, "errors": errors}


static func parry_away(attack_dir: int, ball_y: float, field_width: float) -> Vector2:
	return MatchEngine.parry_away(attack_dir, ball_y, field_width)


static func keeper_smother_run(tries: int = 40) -> Dictionary:
	var smothered := 0
	var errors: Array = []
	for seed_in in range(tries):
		var eng := _engine(seed_in + 200)
		var gk: MatchPlayer = eng._gk_of(0)
		_put_on_the_spot(gk, eng.own_goal_pos(0))
		var carrier := _outfield(eng, 1)
		_put_on_the_spot(carrier, gk.pos + Vector2(1.0, 0.0))
		eng.ball.owner_id = -1
		eng.ball.pos = carrier.pos
		eng.ball.vel = Vector2.ZERO
		eng.ball.last_touch_team = 1
		eng._ball_interactions(1.0 / 60.0)
		if eng.ball.owner_id == gk.id:
			smothered += 1
			if not gk.has_ball:
				errors.append("the keeper smothered the ball but did not hold it")
	return {"smothered": smothered, "errors": errors}


static func keeper_challenge_run(tries: int = 40) -> Dictionary:
	var smothered := 0
	for seed_in in range(tries):
		var eng := _engine(seed_in + 300)
		var gk: MatchPlayer = eng._gk_of(0)
		_put_on_the_spot(gk, eng.own_goal_pos(0) + Vector2(1.0, 0.0))
		var carrier := _outfield(eng, 1)
		_put_on_the_spot(carrier, gk.pos + Vector2(0.8, 0.0))
		eng.ball.owner_id = carrier.id
		eng.ball.pos = carrier.pos
		eng.ball.vel = Vector2.ZERO
		eng.ball.last_touch_team = 1
		carrier.has_ball = true
		eng._ball_interactions(1.0 / 60.0)
		if eng.ball.owner_id == gk.id:
			smothered += 1
	return {"smothered": smothered}


static func carried_ball_over_line(seed_in: int = 77) -> Dictionary:
	var eng := _engine(seed_in)
	eng.teams[0]["dir"] = 1
	eng.teams[1]["dir"] = -1
	var gk: MatchPlayer = eng._gk_of(0)
	_put_on_the_spot(gk, eng.own_goal_pos(0) + Vector2(4.5, 0.0))
	var carrier := _outfield(eng, 1)
	_put_on_the_spot(carrier, eng.own_goal_pos(0) + Vector2(0.4, 0.0))
	eng.ball.owner_id = carrier.id
	eng.ball.pos = Vector2(0.0, 34.0)
	eng.ball.last_touch_id = carrier.id
	eng.ball.last_touch_team = 1
	eng._check_rules()
	return {"away_score": int(eng.score[1])}


static func header_at_goal(seed_in: int = 7) -> Dictionary:
	var eng := _engine(seed_in)
	var p := _outfield(eng, 0)
	var goal: Vector2 = eng.target_goal_pos(0)
	_put_on_the_spot(p, Vector2(goal.x - 9.0, 34.0))
	eng.ball.pos = p.pos
	eng.ball.z = 1.8
	eng.ball.last_touch_team = 0
	eng.possession_team = 0
	var shots: int = int(eng.stats[0]["shots"])
	eng._header(p)
	return {
		"shots_before": shots,
		"shots_after": int(eng.stats[0]["shots"]),
		"xg": float(eng.stats[0]["xg"]),
		"jump_t": float(p.jump_t),
		"header_events": _events(eng, "header"),
	}


static func header_away_from_goal(seed_in: int = 8) -> Dictionary:
	var eng := _engine(seed_in)
	var p := _outfield(eng, 0)
	_put_on_the_spot(p, Vector2(52.0, 34.0))
	eng.ball.pos = p.pos
	eng.ball.z = 1.6
	eng.ball.last_touch_team = 0
	eng.possession_team = 0
	var shots: int = int(eng.stats[0]["shots"])
	eng._header(p)
	return {
		"shots_before": shots,
		"shots_after": int(eng.stats[0]["shots"]),
		"ball_speed": float(eng.ball.vel.length()),
		"last_touch_team": int(eng.ball.last_touch_team),
	}


static func defensive_header(seed_in: int = 9) -> Dictionary:
	var eng := _engine(seed_in)
	var p := _outfield(eng, 0)
	_put_on_the_spot(p, Vector2(20.0, 34.0))
	eng.ball.pos = p.pos
	eng.ball.z = 1.7
	eng.ball.last_touch_team = 1
	eng.possession_team = 1
	eng._header(p)
	return {
		"clearance_events": _events(eng, "clearance"),
		"ball_vz": float(eng.ball.vz),
	}


static func high_ball_header(seed_in: int = 10) -> Dictionary:
	var eng := _engine(seed_in)
	var tall := _outfield(eng, 0)
	var small := _outfield(eng, 1)
	tall.attr["height"] = 195
	tall.attr["phy"] = 92
	small.attr["height"] = 168
	small.attr["phy"] = 40
	_put_on_the_spot(tall, Vector2(50.0, 34.0))
	_put_on_the_spot(small, Vector2(50.4, 34.0))
	eng.ball.pos = Vector2(50.2, 34.0)
	eng.ball.z = 1.8
	eng.ball.vz = 0.5
	eng.ball.owner_id = -1
	eng._ball_interactions(1.0 / 60.0)
	return {
		"last_touch_id": int(eng.ball.last_touch_id),
		"tall_id": int(tall.id),
	}


static func tackle_run(tries: int = 300) -> Dictionary:
	var won := 0
	var errors: Array = []
	for seed_in in range(tries):
		var eng := _engine(seed_in + 300)
		var carrier := _outfield(eng, 0)
		var d := _outfield(eng, 1)
		carrier.attr["dri"] = 30
		d.attr["def"] = 95
		_put_on_the_spot(carrier, Vector2(70.0, 34.0))
		_put_on_the_spot(d, Vector2(71.0, 34.0))
		d.facing = Vector2.LEFT
		carrier.has_ball = true
		eng.ball.owner_id = carrier.id
		eng.ball.pos = carrier.pos
		eng._attempt_tackle(d, carrier)
		if int(d.stats["tackles"]) > 0:
			won += 1
			if eng.ball.owner_id >= 0 and int(eng.ball.owner_id) != int(d.id):
				errors.append("the tackled carrier kept the ball")
			if int(eng.ball.last_touch_id) != int(d.id):
				errors.append("the tackle did not register a touch")
			if int(eng.possession_team) != 1:
				errors.append("winning the ball did not turn possession over")
			if carrier.has_ball:
				errors.append("the carrier still thinks he has the ball")
			if carrier.cooldown < MatchContact.CARRIER_RECOVERY_LOCKOUT - 0.001:
				errors.append("the beaten carrier got under the recovery lockout")
	return {"won": won, "errors": errors}


static func late_challenge(seed_in: int, spot_from_goal: bool) -> Dictionary:
	var eng := _engine(seed_in)
	var carrier := _outfield(eng, 0)
	var d := _outfield(eng, 1)
	var their_goal: Vector2 = eng.own_goal_pos(1)
	var spot := their_goal + Vector2(6.0, 0.0) if spot_from_goal else Vector2(60.0, 34.0)
	_put_on_the_spot(carrier, spot)
	_put_on_the_spot(d, carrier.pos + Vector2(0.8, 0.0))
	eng.possession_team = 0
	var in_box := bool(eng.in_penalty_box(carrier.pos, 1))
	eng._award_foul(d, carrier)
	return {
		"in_penalty_box": in_box,
		"restart_type": str(eng.restart["type"]),
		"restart_team": int(eng.restart["team"]),
		"defender_fouls": int(eng.stats[1]["fouls"]),
	}


static func second_bookable(seed_in: int = 13) -> Dictionary:
	var eng := _engine(seed_in)
	var p := _outfield(eng, 0)
	eng._send_off_or_book(p, "yellow")
	var first := {
		"sent_off": bool(p.sent_off),
		"red": bool(p.red),
		"card_events": _events(eng, "card"),
	}
	eng._send_off_or_book(p, "red_second")
	return {
		"first": first,
		"sent_off": bool(p.sent_off),
		"red": bool(p.red),
		"red_stat": int(eng.stats[0]["red"]),
		"vel_zero": p.vel == Vector2.ZERO,
	}


static func fouls_book(seed_in: int = 16) -> Dictionary:
	var eng := _engine(seed_in)
	var carrier := _outfield(eng, 0)
	var d := _outfield(eng, 1)
	_put_on_the_spot(carrier, Vector2(60.0, 34.0))
	_put_on_the_spot(d, carrier.pos + Vector2(0.8, 0.0))
	for _i in range(80):
		eng.phase = "play"
		eng._award_foul(d, carrier)
	return {
		"card_events": _events(eng, "card"),
		"defender_fouls": int(eng.stats[1]["fouls"]),
	}


static func straight_red(seed_in: int = 14) -> Dictionary:
	var eng := _engine(seed_in)
	var p := _outfield(eng, 1)
	eng.ball.owner_id = p.id
	eng.ball.last_touch_id = p.id
	p.has_ball = true
	eng._send_off_or_book(p, "red")
	return {
		"sent_off": bool(p.sent_off),
		"red": bool(p.red),
		"has_ball": bool(p.has_ball),
		"owner_id": int(eng.ball.owner_id),
	}


static func shot_block_run(tries: int = 40) -> Dictionary:
	var blocked := 0
	var errors: Array = []
	for seed_in in range(tries):
		var eng := _engine(seed_in + 400)
		var shooter := _outfield(eng, 0)
		var blocker := _outfield(eng, 1)
		_put_on_the_spot(shooter, Vector2(80.0, 34.0))
		_put_on_the_spot(blocker, Vector2(84.0, 34.0))
		eng.ball.pos = blocker.pos - Vector2(0.5, 0.0)
		eng.ball.vel = Vector2(24.0, 0.0)
		eng.ball.z = 0.4
		eng.ball.owner_id = -1
		eng.ball.shot_team = 0
		eng.ball.shot_time = eng.clock
		eng.ball.last_touch_id = shooter.id
		eng.ball.last_touch_team = 0
		eng._ball_interactions(1.0 / 60.0)
		if _events(eng, "block") > 0:
			blocked += 1
			if int(eng.ball.last_touch_team) != 1:
				errors.append("the block did not register the defender's touch")
			if int(eng.ball.shot_team) != -1:
				errors.append("a blocked shot stayed a shot")
	return {"blocked": blocked, "errors": errors}


static func crowd_loose_ball(seed_in: int = 15) -> Dictionary:
	var eng := _engine(seed_in)
	var spot := Vector2(52.0, 34.0)
	var bunch := 0
	for p in eng.players:
		if bunch == 4:
			break
		_put_on_the_spot(p, spot + Vector2(0.25 * bunch, 0.1 * bunch))
		p.cooldown = 1.0
		bunch += 1
	for q in eng.players:
		q.cooldown = 1.0
	eng.ball.owner_id = -1
	eng.ball.pos = spot
	eng.ball.vel = Vector2(0.5, 0.0)
	eng.ball.z = 0.0
	eng.ball.loose_t = 1.5
	eng._ball_interactions(1.0 / 60.0)
	return {
		"crowd": bunch,
		"ball_speed": float(eng.ball.vel.length()),
		"ball_vz": float(eng.ball.vz),
	}


static func live_player_sheet(seed_in: int = 121) -> Dictionary:
	var eng := _engine(seed_in)
	var p := _live_outfield(eng, 0)
	if p == null:
		return {"found": false}
	return {
		"found": true,
		"subs_size": p.subs.size(),
		"key_count": FCRatings.sub_stat_keys().size(),
	}


static func live_snapshot_sheet(seed_in: int = 133) -> Dictionary:
	var eng := _engine(seed_in)
	eng.tick()
	var snap: Dictionary = eng.to_dict()
	var p := _live_outfield(eng, 0)
	if p == null:
		return {"found": false}
	var key := str(p.key)
	var other := _match(seed_in)
	other.from_dict(snap)
	var restored: MatchPlayer = null
	for q in other.players:
		if str(q.key) == key:
			restored = q
			break
	if restored == null:
		return {"found": false}
	return {
		"found": true,
		"subs_size": restored.subs.size(),
		"original_subs_size": p.subs.size(),
		"restored_sho": int(restored.attr["sho"]),
		"original_sho": int(p.attr["sho"]),
	}


static func specialist_shot_price(seed_in: int = 144) -> Dictionary:
	var eng := _engine(seed_in)
	var p := _live_outfield(eng, 0)
	var goal: Vector2 = eng.target_goal_pos(0)
	var spot: Vector2 = goal + Vector2(-11.0, 0.0)
	p.pos = spot
	var plain: float = eng.expected_goals(spot, 0.0, 0)
	var priced: float = eng.expected_goals(spot, 0.0, 0, p)
	var factor := LiveAttrs.specialist_multiplier(
		Attrs.shooting_skill(p), float(eng.team_finishing_mean[0]))
	return {"plain": plain, "priced": priced, "factor": factor}


static func close_long_gate(seed_in: int, subs: Dictionary) -> Dictionary:
	var eng := _engine(seed_in)
	var plan = eng.brain.on_ball
	var p := _live_outfield(eng, 0)
	p.subs = subs
	var close: float = plan.shots.skill(p, 12.0)
	var far: float = plan.shots.skill(p, 22.0)
	return {
		"close": close,
		"far": far,
		"shooting": Attrs.shooting_skill(p),
		"long_shot": Attrs.long_shot_skill(p),
	}
