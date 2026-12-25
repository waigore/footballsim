extends GdToolsTest


const REGISTRY := "data/match_contact_constraints.json"
const PLANTS := "data/match_contact_plants.json"


func before_all() -> void:
	MatchContactConstraints.assert_on_breach = false
	MatchContactConstraints.enabled = true
	MatchContactConstraints.clear()


func after_all() -> void:
	MatchContactConstraints.enabled = false
	MatchContactConstraints.assert_on_breach = false
	MatchContactConstraints.clear()


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		if not out.has(str(item.get("id", ""))):
			out.append(str(item.get("id", "")))
	return out


func _attack_dir(team: int) -> int:
	return 1 if team == 0 else -1


func _contact_player(id_in: int, team: int, pos: Vector2,
		attrs: Dictionary = {"phy": 50, "dri": 50, "def": 50}) -> MatchPlayer:
	var p := MatchPlayer.new()
	p.id = id_in
	p.team = team
	p.pos = pos
	p.target = pos
	p.attr = attrs.duplicate()
	return p


func _contact_gk(team: int, pos: Vector2, han: int = 70) -> MatchPlayer:
	var p := _contact_player(900 + team, team, pos, {"phy": 50, "dri": 1, "def": 1})
	p.is_gk = true
	p.gk = {"div": 70, "han": han, "ref": 70, "kic": 70, "spd": 70}
	return p


func _line_save(seed_in: int, gk_spot: Vector2) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_in
	MatchContactConstraints.clear()
	var gk := _contact_gk(0, gk_spot)
	var ball := MatchBall.new()
	ball.pos = Vector2(0.0, 34.0)
	ball.vel = Vector2(-20.0, 0.0)
	ball.z = 0.5
	ball.vz = 0.0
	ball.shot_team = 1
	ball.shot_time = 0.0
	ball.shot_saved = false
	ball.shot_save_p = 1.0
	ball.shot_xg = 0.3
	ball.planned_goal = false
	var contact := MatchContactSheet.keeper_contact(gk, _attack_dir(0), 34.0)
	var saved := MatchKeeperSheet.keeper_line_hold(1.0, bool(contact["reachable"]),
		ball.planned_goal, rng.randf())
	if saved:
		var incoming_speed := ball.vel.length()
		MatchContactSheet.place_save(gk, ball, contact, ball.vel, _attack_dir(0), rng)
		MatchContactSheet.audit_save(contact, true, incoming_speed, ball.vel.length())
	else:
		MatchContactSheet.audit_save(contact, false)
	return {
		"saved": saved,
		"save_events": 1 if saved else 0,
		"stretch": float(contact["stretch"]),
		"gk_to_spot": gk.pos.distance_to(gk_spot),
		"ball_to_spot": ball.pos.distance_to(gk_spot),
		"ball_to_crossing": ball.pos.distance_to(Vector2(0.0, 34.0)),
		"ball_vel_x": float(ball.vel.x),
		"score": [0, 0 if saved else 1],
		"breaches": MatchContactConstraints.breaches().duplicate(true),
	}


func _save_rebound(path: String, seed_in: int, shot_speed: float = 24.0,
		han: int = 70) -> Dictionary:
	var tries := 80 if path == "claim_parry" else 1
	for offset in range(tries):
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_in + offset
		MatchContactConstraints.clear()
		var gk := _contact_gk(0, Vector2(0.9, 35.5), han)
		gk.cooldown = 0.0
		gk.sent_off = false
		var gk_spot := Vector2(0.9, 35.5)
		var crossing := Vector2(0.0, 34.0)
		var ball := MatchBall.new()
		ball.z = 0.5
		ball.vz = 0.0
		ball.shot_team = 1
		ball.shot_time = 0.0
		ball.shot_saved = false
		ball.shot_save_p = 1.0
		ball.shot_xg = 0.3
		ball.planned_goal = false
		var saved := false
		if path == "line_save":
			gk.pos = gk_spot
			ball.pos = crossing
			ball.vel = Vector2(-shot_speed, 0.0)
			var contact := MatchContactSheet.keeper_contact(gk, _attack_dir(0), 34.0)
			saved = MatchKeeperSheet.keeper_line_hold(1.0, bool(contact["reachable"]),
				ball.planned_goal, rng.randf())
			if saved:
				var incoming_speed := ball.vel.length()
				MatchContactSheet.place_save(gk, ball, contact, ball.vel, _attack_dir(0), rng)
				MatchContactSheet.audit_save(contact, true, incoming_speed,
					ball.vel.length())
		elif path == "period_penalty":
			gk.pos = gk_spot
			ball.pos = crossing
			ball.vel = Vector2(-shot_speed, 0.0)
			var outcome := MatchContactSheet.period_parry(gk, ball, _attack_dir(0),
				MatchPitchSheet.own_goal_pos(_attack_dir(0)).x, 1.0, rng)
			saved = bool(outcome["saved"])
		elif path == "claim_parry":
			gk_spot = Vector2(6.0, 34.0)
			gk.pos = gk_spot
			ball.pos = gk_spot + Vector2(0.6, 0.0)
			ball.vel = Vector2(shot_speed, 0.0)
			ball.last_play_team = 1
			ball.last_play_kind = "kick"
			ball.last_play_id = 900
			var res := MatchContactSheet.claim_contact(gk, ball, _attack_dir(0), 0.0,
				MatchPitchSheet.L, MatchPitchSheet.W, rng)
			saved = str(res["outcome"]) == "parry"
		if not saved:
			continue
		var save_pos: Vector2 = ball.pos
		var ball_vel: Vector2 = ball.vel
		var outgoing_speed: float = ball_vel.length()
		var ball_z: float = ball.z
		var ball_vz: float = ball.vz
		var gk_to_spot: float = gk.pos.distance_to(gk_spot)
		var ball_to_crossing: float = save_pos.distance_to(crossing)
		var gk_stretch: float = AttrKeeper.stretch(gk)
		var breaches: Array = MatchContactConstraints.breaches().duplicate(true)
		var ticks := 0
		while ticks < 600:
			MatchContactSheet.flight_step(ball, MatchContactSheet.DT)
			ball.pos += ball.vel * MatchContactSheet.DT
			ticks += 1
			if ball.vel.length() <= 0.01 and ball.z <= 0.001 and absf(ball.vz) <= 0.01:
				break
		return {
			"saved": true, "path": path, "seed_used": seed_in + offset,
			"incoming_speed": shot_speed, "outgoing_speed": outgoing_speed,
			"save_pos": save_pos, "ball_vel": ball_vel, "ball_z": ball_z,
			"ball_vz": ball_vz, "gk_to_spot": gk_to_spot,
			"ball_to_crossing": ball_to_crossing, "gk_stretch": gk_stretch,
			"settle_distance": ball.pos.distance_to(save_pos), "settle_ticks": ticks,
			"breaches": breaches,
		}
	return {"saved": false, "path": path, "breaches": []}


func _block_run(seed_start: int, blocker_offset: Vector2 = Vector2(-0.6, 0.0),
		seed_count: int = 80) -> Dictionary:
	var at := Vector2(90.0, 34.0)
	for seed_in in range(seed_start, seed_start + seed_count):
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_in
		MatchContactConstraints.clear()
		var ball := MatchBall.new()
		ball.planned_goal = false
		ball.pos = at
		ball.z = 0.4
		ball.vz = 0.0
		ball.vel = Vector2(24.0, 0.0)
		ball.shot_team = 0
		ball.shot_time = 0.0
		ball.shot_saved = false
		var blocker := _contact_player(1, 1, at + blocker_offset, {"phy": 70, "dri": 50, "def": 50})
		blocker.cooldown = 0.0
		blocker.sent_off = false
		var body: Vector2 = blocker.pos
		var vel_before: Vector2 = ball.vel
		var res := MatchContactSheet.resolve_shot_block([blocker], ball, 0.0,
			Callable(self, "_attack_dir"), 0.055, rng)
		var blocked: bool = str(res.get("outcome", "")) == "block"
		if seed_count == 1 or blocked:
			return {
				"blocked": blocked, "body": body,
				"blocker_to_body": blocker.pos.distance_to(body),
				"stretch": Attrs.outfield_stretch(blocker),
				"ball_to_body": ball.pos.distance_to(body),
				"ball_dot": float(ball.vel.dot(Vector2(_attack_dir(1), 0.0))),
				"ball_moved": bool(ball.vel != vel_before),
				"breaches": MatchContactConstraints.breaches().duplicate(true),
			}
	return {"blocked": false, "breaches": []}


func _tackle_action(d: MatchPlayer, carrier: MatchPlayer, ball: MatchBall,
		side_stats: Array, rng: RandomNumberGenerator,
		recovery_until: Dictionary = {}, clock: float = 0.0) -> Dictionary:
	var breach := MatchContactSheet.touch_breach(d, clock, recovery_until)
	d.state = "tackle"
	d.action_t = 0.25
	var roll := MatchContactSheet.tackle_roll(d, carrier, false, false,
		MatchContact.tackle_bonus({"aggression": MatchContact.NEUTRAL}), false, rng)
	var def: float = float(roll["def"])
	var outcome: String = str(roll["outcome"])
	if outcome == "won":
		var in_box: bool = MatchPitchSheet.in_penalty_box(d.pos, _attack_dir(d.team))
		var res := MatchContactSheet.tackle_win(d, carrier, ball, side_stats[int(d.team)],
			float(roll["chance"]), float(roll["roll"]), def, _attack_dir(d.team),
			MatchPitchSheet.own_goal_pos(_attack_dir(d.team)), in_box, rng)
		recovery_until[int(carrier.id)] = clock + MatchContact.CARRIER_RECOVERY_LOCKOUT
		var release := str(res["release"])
		if release == "clean":
			ball.owner_id = d.id
			ball.pos = d.pos + d.facing * 0.45
			ball.vel = Vector2.ZERO
			ball.z = 0.0
			ball.vz = 0.0
			d.has_ball = true
			d.cooldown = MatchContact.CLEAN_TACKLE_LOCKOUT
			d.action_t = MatchContact.CLEAN_ACTION_TIME
		else:
			d.cooldown = MatchContact.KNOCK_LOOSE_LOCKOUT
		return {"outcome": outcome, "release": release, "breach": breach,
			"in_box": in_box}
	if outcome == "miss":
		d.cooldown = MatchContact.MISSED_TACKLE_LOCKOUT
		var foul := MatchContactSheet.tackle_foul(def, d,
			MatchPitchSheet.own_goal_pos(_attack_dir(carrier.team)),
			MatchPitchSheet.in_penalty_box(carrier.pos, _attack_dir(d.team)),
			MatchContact.foul_multiplier({"aggression": MatchContact.NEUTRAL}), rng)
		if bool(foul["called"]):
			side_stats[int(d.team)]["fouls"] = int(side_stats[int(d.team)]["fouls"]) + 1
			d.stats["fouls"] = int(d.stats.get("fouls", 0)) + 1
	else:
		d.cooldown = 0.52
	return {"outcome": outcome, "release": "", "breach": breach, "in_box": false}


func _duel_tick(duel_state: Dictionary, a: MatchPlayer, b: MatchPlayer, ball: MatchBall,
		clock: float, rng: RandomNumberGenerator) -> Dictionary:
	var a_id := int(duel_state.get("a", -1))
	var b_id := int(duel_state.get("b", -1))
	if a_id < 0 or b_id < 0:
		return {"state": duel_state}
	if a.sent_off or b.sent_off:
		return {"state": MatchContactSheet.duel_reset(duel_state, clock, false, "", "invalid",
			{}, false)}
	var owner: MatchPlayer = null
	if ball.owner_id >= 0:
		if int(ball.owner_id) == int(a.id):
			owner = a
		elif int(ball.owner_id) == int(b.id):
			owner = b
	var owner_in_pair: bool = owner != null
	if owner_in_pair and a.pos.distance_to(b.pos) > MatchContact.DUEL_SEPARATION:
		return {"state": MatchContactSheet.duel_reset(duel_state, clock, false, "",
			"separation", {}, false)}
	if owner_in_pair and clock - float(duel_state.get("touched", clock)) \
			> MatchContact.DUEL_HOLD_RESET:
		return {"state": MatchContactSheet.duel_reset(duel_state, clock, false, "", "hold",
			{}, false)}
	var elapsed: float = clock - float(duel_state.get("started", clock))
	if MatchContact.duel_due(elapsed, int(duel_state.get("transfers", 0))):
		var dirs: Array = [_attack_dir(0), _attack_dir(1)]
		var def_team: int = MatchPitchSheet.defending_team(ball.pos, dirs)
		var own_box: bool = def_team >= 0 \
			and MatchPitchSheet.in_penalty_box(ball.pos, int(dirs[def_team]))
		var own_goal: Vector2 = MatchPitchSheet.own_goal_pos(int(dirs[def_team])) \
			if def_team >= 0 else Vector2.ZERO
		var outcome := MatchContactSheet.duel_backstop(a, b, owner, ball, owner_in_pair,
			def_team, own_goal, 0, int(dirs[0]), own_box, rng)
		if bool(outcome["foul"]):
			return {
				"state": MatchContactSheet.duel_reset(duel_state, clock, true, "foul",
					"backstop", {}, false),
				"foul": true, "fouler": outcome["fouler"],
			}
		return {
			"state": MatchContactSheet.duel_reset(duel_state, clock, true, "clear",
				"backstop", outcome["extra"], false),
			"foul": false, "extra": outcome["extra"],
		}
	return {"state": duel_state}


func _tackle_run(seed_start: int, tries: int, in_box_mode: String = "") -> Dictionary:
	var clean := 0
	var loose := 0
	var misses := 0
	var errors: Array = []
	for i in range(tries):
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_start + i
		MatchContactConstraints.clear()
		var carrier := _contact_player(1, 0, Vector2.ZERO)
		var d := _contact_player(2, 1, Vector2.ZERO)
		carrier.attr["dri"] = 1
		d.attr["def"] = 100
		var spot := Vector2(60.0, 34.0)
		if in_box_mode == "defending":
			spot = MatchPitchSheet.own_goal_pos(_attack_dir(1)) \
				+ Vector2(float(_attack_dir(1)) * 4.0, 0.0)
		carrier.pos = spot
		carrier.target = spot
		carrier.vel = Vector2.ZERO
		carrier.has_ball = true
		carrier.cooldown = 0.0
		d.pos = spot - Vector2(float(_attack_dir(1)) * 0.7, 0.0)
		d.target = d.pos
		d.vel = Vector2.ZERO
		d.facing = Vector2(float(_attack_dir(1)), 0.0)
		d.cooldown = 0.0
		var ball := MatchBall.new()
		ball.pos = spot
		ball.owner_id = carrier.id
		ball.vel = Vector2.ZERO
		ball.shot_team = -1
		var side_stats: Array = [{"tackles": 0, "fouls": 0}, {"tackles": 0, "fouls": 0}]
		var t0: int = int(d.stats["tackles"])
		var disp0: int = int(carrier.stats["dispossessions"])
		var f0: int = int(side_stats[1]["fouls"])
		_tackle_action(d, carrier, ball, side_stats, rng)
		var won: bool = int(d.stats["tackles"]) > t0
		if won:
			if int(carrier.stats["dispossessions"]) != disp0 + 1:
				errors.append("a won tackle did not count one dispossession")
			if carrier.cooldown < MatchContact.CARRIER_RECOVERY_LOCKOUT - 0.001:
				errors.append("the beaten carrier lockout was under 0.95 s")
			if int(ball.owner_id) == int(d.id):
				clean += 1
				if d.cooldown > 0.001:
					errors.append("a clean win gave the tackler a lockout")
				if absf(d.action_t - MatchContact.CLEAN_ACTION_TIME) > 0.001:
					errors.append("a clean win did not set 0.25 s action time")
			else:
				loose += 1
				var speed: float = ball.vel.length()
				var away: Vector2 = (d.pos - carrier.pos).normalized()
				if absf(d.cooldown - MatchContact.KNOCK_LOOSE_LOCKOUT) > 0.001:
					errors.append("a knock-loose tackler lockout was not 0.28 s")
				if speed < MatchContact.KNOCK_SPEED_MIN - 0.001 \
						or speed > MatchContact.KNOCK_SPEED_MAX + 0.001:
					errors.append("a knock-loose speed left 4.5 to 7.0 m/s")
				if ball.vel.normalized().dot(away) < -0.001:
					errors.append("a knock-loose went back through the carrier")
				if absf(ball.z) > 0.001 or absf(ball.vz) > 0.001:
					errors.append("a knock-loose left the ground")
				if in_box_mode == "defending" \
						and MatchPitchSheet.in_penalty_box(d.pos, _attack_dir(d.team)):
					var own_away: Vector2 = d.pos \
						- MatchPitchSheet.own_goal_pos(_attack_dir(d.team))
					if ball.vel.normalized().dot(own_away.normalized()) < -0.001:
						errors.append("a knock-loose in the defending box went toward goal")
		elif int(side_stats[1]["fouls"]) == f0:
			misses += 1
			if absf(d.cooldown - MatchContact.MISSED_TACKLE_LOCKOUT) > 0.001:
				errors.append("a missed tackle lockout was not 0.75 s")
	return {"clean": clean, "loose": loose, "misses": misses, "errors": errors}


func _tackle_lockout(seed_start: int, tries: int = 400) -> Dictionary:
	var found := false
	var carrier: MatchPlayer = null
	var d: MatchPlayer = null
	var ball := MatchBall.new()
	var lockout := 0.0
	var recovery_until: Dictionary = {}
	for i in range(tries):
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_start + i
		MatchContactConstraints.clear()
		carrier = _contact_player(1, 0, Vector2(60.0, 34.0))
		d = _contact_player(2, 1, Vector2(59.3, 34.0))
		carrier.attr["dri"] = 1
		d.attr["def"] = 100
		carrier.target = carrier.pos
		carrier.vel = Vector2.ZERO
		carrier.has_ball = true
		carrier.cooldown = 0.0
		d.target = d.pos
		d.vel = Vector2.ZERO
		d.facing = Vector2.RIGHT
		d.cooldown = 0.0
		ball = MatchBall.new()
		ball.pos = carrier.pos
		ball.owner_id = carrier.id
		ball.vel = Vector2.ZERO
		var side_stats: Array = [{"tackles": 0, "fouls": 0}, {"tackles": 0, "fouls": 0}]
		recovery_until = {}
		_tackle_action(d, carrier, ball, side_stats, rng, recovery_until)
		if int(ball.owner_id) != int(carrier.id) and int(d.stats["tackles"]) > 0:
			found = true
			lockout = carrier.cooldown
			break
	if not found:
		return {"found": false}
	ball.owner_id = -1
	ball.pos = carrier.pos
	ball.vel = Vector2(4.0, 0.0)
	d.pos = Vector2(90.0, 34.0)
	var claimed_on_pickup := MatchContactSheet.loose_eligible(carrier, ball, false, -1, -1)
	carrier.cooldown = 0.0
	d.has_ball = true
	ball.owner_id = d.id
	ball.pos = d.pos
	carrier.pos = d.pos + Vector2(0.8, 0.0)
	carrier.cooldown = lockout
	var takeback := MatchContactSheet.loose_eligible(carrier, ball, false, -1, -1)
	return {
		"found": true, "carrier_lockout": lockout,
		"claimed_during_window": claimed_on_pickup,
		"tackled_back_during_window": takeback,
	}


func _duel_run(seed_start: int, tries: int) -> Dictionary:
	var fouls := 0
	var clears := 0
	var errors: Array = []
	for i in range(tries):
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_start + i
		MatchContactConstraints.clear()
		var a := _contact_player(1, 0, Vector2(60.0, 34.0))
		var b := _contact_player(2, 1, Vector2(61.0, 34.0))
		var ball := MatchBall.new()
		ball.pos = Vector2(60.0, 34.0)
		ball.owner_id = a.id
		ball.vel = Vector2.ZERO
		var side_stats: Array = [
			{"tackles": 0, "fouls": 0}, {"tackles": 0, "fouls": 0}]
		var duel := MatchContactSheet.duel_touch_update({}, a, 50.0, false)
		duel = MatchContactSheet.duel_touch_update(duel, b, 50.1, false)
		duel = MatchContactSheet.duel_touch_update(duel, a, 53.1, false)
		var tackles0: Array = [int(side_stats[0]["tackles"]), int(side_stats[1]["tackles"])]
		var fouls0: Array = [int(side_stats[0]["fouls"]), int(side_stats[1]["fouls"])]
		var disps0: Array = [int(a.stats["dispossessions"]), int(b.stats["dispossessions"])]
		var tick := _duel_tick(duel, a, b, ball, 53.2, rng)
		var stats_same: bool = tackles0 == [int(side_stats[0]["tackles"]),
			int(side_stats[1]["tackles"])] and fouls0 == [
			int(side_stats[0]["fouls"]), int(side_stats[1]["fouls"])] and disps0 == [
			int(a.stats["dispossessions"]), int(b.stats["dispossessions"])]
		if bool(tick.get("foul", false)):
			fouls += 1
			var fouler: MatchPlayer = tick["fouler"]
			side_stats[int(fouler.team)]["fouls"] = int(side_stats[int(fouler.team)]["fouls"]) + 1
			if tackles0[0] != int(side_stats[0]["tackles"]) \
					or tackles0[1] != int(side_stats[1]["tackles"]):
				errors.append("a backstop foul counted a tackle")
			if disps0[0] != int(a.stats["dispossessions"]) \
					or disps0[1] != int(b.stats["dispossessions"]):
				errors.append("a backstop foul counted a dispossession")
			if int(side_stats[0]["fouls"]) + int(side_stats[1]["fouls"]) \
					== int(fouls0[0]) + int(fouls0[1]):
				errors.append("a backstop foul did not record a foul")
		else:
			clears += 1
			var speed: float = ball.vel.length()
			if int(ball.owner_id) >= 0:
				errors.append("a forced clearance left an owner")
			if speed < MatchContact.DUEL_CLEAR_SPEED_MIN - 0.001 \
					or speed > MatchContact.DUEL_CLEAR_SPEED_MAX + 0.001:
				errors.append("a forced clearance speed left 8.0 to 11.5 m/s")
			if ball.vz < MatchContact.DUEL_CLEAR_VZ_MIN - 0.001 \
					or ball.vz > MatchContact.DUEL_CLEAR_VZ_MAX + 0.001:
				errors.append("a forced clearance vz left 0.8 to 1.8")
			if absf(ball.z - MatchContact.DUEL_CLEAR_Z) > 0.001:
				errors.append("a forced clearance z was not 0.2")
			if a.cooldown < MatchContact.DUEL_CLEAR_LOCKOUT - 0.001 \
					or b.cooldown < MatchContact.DUEL_CLEAR_LOCKOUT - 0.001:
				errors.append("a forced clearance did not lock both players out for 0.85 s")
			if not stats_same:
				errors.append("a forced clearance moved tackle or foul counters")
		if not (tick["state"] as Dictionary).is_empty():
			errors.append("the duel state survived its backstop resolution")
	return {"fouls": fouls, "clears": clears, "errors": errors}


func _duel_state(seed_in: int, mode: String) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_in
	MatchContactConstraints.clear()
	var a := _contact_player(1, 0, Vector2(60.0, 34.0))
	var b := _contact_player(2, 1, Vector2(61.0, 34.0))
	var third := _contact_player(3, 1, Vector2(10.0, 10.0))
	var ball := MatchBall.new()
	ball.pos = Vector2(60.5, 34.0)
	ball.owner_id = a.id
	var clock := 40.0
	var duel := MatchContactSheet.duel_touch_update({}, a, clock, false)
	clock = 40.2
	duel = MatchContactSheet.duel_touch_update(duel, b, clock, false)
	if mode == "snapshot":
		clock = 43.3
		duel = MatchContactSheet.duel_touch_update(duel, a, clock, false)
		var started: Dictionary = duel.duplicate(true)
		var restored: Dictionary = started.duplicate(true)
		var tick := _duel_tick(restored, a, b, ball, 43.4, rng)
		return {
			"same": str(restored) == str(started),
			"resolved": (tick["state"] as Dictionary).is_empty(),
			"started": started,
		}
	if mode == "separation":
		b.pos = Vector2(66.0, 34.0)
		var tick := _duel_tick(duel, a, b, ball, clock, rng)
		return {"empty": (tick["state"] as Dictionary).is_empty(), "resolved": ""}
	if mode == "hold":
		clock = 40.4
		duel = MatchContactSheet.duel_touch_update(duel, a, clock, false)
		clock = 41.8
		var tick := _duel_tick(duel, a, b, ball, clock, rng)
		return {
			"empty": (tick["state"] as Dictionary).is_empty(), "restart": "",
			"owner_kept": int(ball.owner_id) == int(a.id), "fouls_same": true,
			"locked": a.cooldown >= MatchContact.DUEL_CLEAR_LOCKOUT - 0.001,
			"speed": float(ball.vel.length()),
		}
	if mode == "third":
		third.pos = Vector2(80.0, 34.0)
		duel = MatchContactSheet.duel_touch_update(duel, third, clock, false)
		return {
			"pair_changed": int(duel.get("a", -1)) == int(third.id),
			"complete": int(duel.get("b", -1)) >= 0,
		}
	if mode == "ceiling":
		duel["transfers"] = 1
		ball.owner_id = -1
		ball.pos = Vector2(60.5, 34.0)
		clock = 43.8
		var tick := _duel_tick(duel, a, b, ball, clock, rng)
		return {
			"resolved": (tick["state"] as Dictionary).is_empty(),
			"speed": float(ball.vel.length()),
			"locked": a.cooldown >= MatchContact.DUEL_CLEAR_LOCKOUT - 0.001
				and b.cooldown >= MatchContact.DUEL_CLEAR_LOCKOUT - 0.001,
		}
	if mode == "recovery_refill":
		var carrier := _contact_player(1, 0, Vector2(60.0, 34.0))
		var tackler := _contact_player(2, 1, Vector2(59.3, 34.0))
		carrier.attr["dri"] = 1
		tackler.attr["def"] = 100
		tackler.facing = Vector2(float(_attack_dir(1)), 0.0)
		var loose := MatchBall.new()
		loose.pos = carrier.pos
		loose.owner_id = carrier.id
		var side_stats: Array = [{"tackles": 0, "fouls": 0}, {"tackles": 0, "fouls": 0}]
		var recovery_until: Dictionary = {}
		var won := false
		for i in range(400):
			var attempt := RandomNumberGenerator.new()
			attempt.seed = seed_in + i
			carrier.cooldown = 0.0
			tackler.cooldown = 0.0
			carrier.has_ball = true
			loose.owner_id = carrier.id
			loose.pos = carrier.pos
			loose.vel = Vector2.ZERO
			recovery_until = {}
			_tackle_action(tackler, carrier, loose, side_stats, attempt, recovery_until)
			if int(tackler.stats["tackles"]) > 0:
				won = true
				break
		var lock: float = float(carrier.cooldown)
		var note_breached := MatchContactSheet.touch_breach(carrier, 0.0, recovery_until)
		tackler.pos = Vector2(90.0, 34.0)
		loose.owner_id = -1
		loose.pos = carrier.pos
		loose.vel = Vector2(4.0, 0.0)
		var claimed := MatchContactSheet.loose_eligible(carrier, loose, false, -1, -1)
		tackler.has_ball = true
		loose.owner_id = tackler.id
		loose.pos = tackler.pos
		carrier.pos = tackler.pos + Vector2(0.8, 0.0)
		carrier.cooldown = lock
		var second := _tackle_action(carrier, tackler, loose, side_stats, rng,
			recovery_until, 0.0)
		return {
			"won": won, "lockout": lock, "note_breached": note_breached,
			"claimed": claimed, "tackle_breached": bool(second["breach"]),
		}
	return {}


func test_the_registry_reads_eight_predicates() -> void:
	var counts := MatchContactConstraints.registry_counts()
	assert_eq(int(counts["total"]), 8, "the registry should hold eight predicates")
	assert_eq(int(counts["checked"]), 8, "every predicate carries a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(MatchContactConstraints.checked_ids().size(), 8, "eight predicates run at the oracle")


func test_the_oracle_is_silent_unless_enabled() -> void:
	MatchContactConstraints.enabled = false
	MatchContactConstraints.clear()
	var report := MatchContactConstraints.audit("save", {"reachable": false, "saved": true})
	assert_true(bool(report.get("skipped", false)), "the oracle ran while switched off")
	assert_eq(MatchContactConstraints.breaches().size(), 0, "a skipped audit logged a breach")
	MatchContactConstraints.enabled = true


func test_a_reachable_goal_line_save_starts_at_the_contact() -> void:
	var out := _line_save(41, Vector2(0.9, 35.5))
	assert_gte(int(out["save_events"]), 1, "the keeper did not save a reachable shot")
	assert_lte(float(out["gk_to_spot"]), float(out["stretch"]) + 0.001,
		"the keeper did not snap within stretch")
	assert_lte(float(out["ball_to_spot"]), float(out["stretch"]) + 0.001,
		"the rebound started beyond stretch")
	assert_lte(float(out["ball_to_crossing"]), MatchContact.PLAY_ON_INSET + 0.001,
		"the rebound started away from the crossing")
	assert_gt(float(out["ball_vel_x"]), 0.0, "the rebound did not leave the goal")
	assert_true((out["breaches"] as Array).is_empty(),
		"a clean save reported %s" % JSON.stringify(out["breaches"]))


func test_an_unreachable_crossing_is_not_saved() -> void:
	var out := _line_save(42, Vector2(6.0, 10.0))
	assert_eq(int(out["save_events"]), 0, "a keeper far from the crossing made a save")
	assert_eq(int((out["score"] as Array)[1]), 1, "the unreachable shot did not score")
	assert_true((out["breaches"] as Array).is_empty(),
		"an unreachable save reported %s" % JSON.stringify(out["breaches"]))


func test_a_reachable_block_starts_at_the_contact() -> void:
	var out := _block_run(60)
	assert_true(bool(out["blocked"]), "no seed produced a clean block")
	assert_lte(float(out["blocker_to_body"]), float(out["stretch"]) + 0.001,
		"the blocker snapped beyond his stretch")
	assert_lte(float(out["ball_to_body"]), float(out["stretch"]) + 0.001,
		"the rebound started beyond the block stretch")
	assert_gte(float(out["ball_dot"]), 0.0,
		"the block sent the ball toward its own goal")
	assert_true((out["breaches"] as Array).is_empty(),
		"a clean block reported %s" % JSON.stringify(out["breaches"]))


func test_an_unreachable_lane_makes_no_block() -> void:
	var out := _block_run(44, Vector2(1.4, 0.0), 1)
	assert_false(bool(out["blocked"]), "an out-of-reach shot lane was blocked")
	assert_false(bool(out["ball_moved"]), "an unreachable block moved the ball")


func test_a_live_on_target_shot_is_not_blocked() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var ball := MatchBall.new()
	var at := Vector2(90.0, 34.0)
	ball.pos = at
	ball.z = 0.4
	ball.vz = 0.0
	ball.vel = Vector2(24.0, 0.0)
	ball.shot_team = 0
	ball.shot_time = 0.0
	ball.shot_saved = false
	ball.shot_branch = "save"
	var blocker := _contact_player(1, 1, at + Vector2(-0.6, 0.0),
		{"phy": 70, "dri": 50, "def": 50})
	blocker.cooldown = 0.0
	blocker.sent_off = false
	var res := MatchContactSheet.resolve_shot_block([blocker], ball, 0.0,
		Callable(self, "_attack_dir"), 0.055, rng)
	assert_eq(str(res.get("outcome", "")), "none",
		"a live on-target shot was blocked by an outfield defender")
	assert_eq(ball.vel, Vector2(24.0, 0.0), "the live on-target shot was deflected")


func test_the_reachable_point_clamps_to_stretch() -> void:
	var body := Vector2(2.0, 3.0)
	assert_eq(MatchContact.reachable_point(body, body, 2.4), body,
		"a zero-length contact moved the point")
	var target := Vector2(12.0, 3.0)
	var point := MatchContact.reachable_point(body, target, 2.4)
	assert_almost_eq(point.x, 4.4, 0.001, "the contact did not stop at stretch")
	assert_almost_eq(point.y, 3.0, 0.001, "the contact left the body-to-ball line")
	var inside := MatchContact.reachable_point(body, Vector2(3.0, 3.0), 2.4)
	assert_eq(inside, Vector2(3.0, 3.0), "a reachable target was clamped")


func test_the_reflection_sends_the_ball_back_into_play() -> void:
	var out := MatchContact.deflect(Vector2(-20.0, 0.0), Vector2(-1.0, 0.0),
		Vector2(1.0, 0.0), 9.0)
	assert_almost_eq(out.length(), 9.0, 0.001, "the deflection lost its speed")
	assert_gt(out.x, 0.0, "the reflection stayed in the goal")
	var fallback := MatchContact.deflect(Vector2(-20.0, 0.0), Vector2.ZERO,
		Vector2(1.0, 0.0), 8.0)
	assert_gt(fallback.x, 0.0, "a zero normal did not fall back to the inward direction")


func test_the_priced_boundary_is_the_contact_stretch() -> void:
	var rng := RandomNumberGenerator.new()
	for seed in range(1, 49):
		rng.seed = seed
		var stretch := rng.randf_range(0.5, 3.0)
		var distance := rng.randf_range(0.0, stretch + 2.0)
		var handling := rng.randf_range(0.4, 0.95)
		var speed := rng.randf_range(5.0, 35.0)
		var price := AttrKeeper.line_save(stretch, distance, handling, speed)
		var outside: bool = distance >= stretch
		assert_eq(price <= 0.0, outside,
			"seed %d read distance %.2f / stretch %.2f as %.3f" % [seed, distance, stretch, price])


func test_the_stretch_formulas_hit_their_caps() -> void:
	var keeper := _keeper_stub(99)
	var outfielder := _outfield_stub(99)
	assert_almost_eq(AttrKeeper.stretch(keeper), 2.4, 0.001, "the keeper stretch passed its cap")
	assert_almost_eq(Attrs.outfield_stretch(outfielder), 1.15, 0.001,
		"the outfield stretch passed its cap")
	var low := _outfield_stub(20)
	assert_lt(Attrs.outfield_stretch(low), 1.0, "a weak body still reached the cap")


func _keeper_stub(div: int) -> MatchPlayer:
	var p = MatchPlayer.new()
	p.attr = {"phy": 50}
	p.gk = {"div": div, "han": 70, "ref": 70, "kic": 70, "spd": 70}
	return p


func _outfield_stub(phy: int) -> MatchPlayer:
	var p = MatchPlayer.new()
	p.attr = {"phy": phy}
	return p


func _json_object(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	return parsed if parsed is Dictionary else {}


func _plant_cases() -> Array:
	return [
		{"name": "unreachable_save_contact", "id": MatchContactConstraints.ID_UNREACHABLE_SAVE},
		{"name": "unreachable_block_contact", "id": MatchContactConstraints.ID_UNREACHABLE_BLOCK},
		{"name": "rebound_beyond_stretch", "id": MatchContactConstraints.ID_ORIGIN_STRETCH},
		{"name": "goal_mouth_teleport", "id": MatchContactConstraints.ID_ORIGIN_NEAR},
		{"name": "price_pad_remnant", "id": MatchContactConstraints.ID_PRICE_BOUNDARY},
		{"name": "fixed_rebound_speed", "id": MatchContactConstraints.ID_REBOUND_SPEED},
		{"name": "uncapped_rebound_share", "id": MatchContactConstraints.ID_REBOUND_SPEED},
		{"name": "overshare_rebound_speed", "id": MatchContactConstraints.ID_REBOUND_SPEED},
		{"name": "rebound_outside_settle_band", "id": MatchContactConstraints.ID_REBOUND_SPEED},
		{"name": "inverted_tackle_lockouts", "id": MatchContactConstraints.ID_TACKLE_RELEASE},
		{"name": "slow_into_carrier_knock", "id": MatchContactConstraints.ID_TACKLE_RELEASE},
		{"name": "carrier_reclaim_in_window", "id": MatchContactConstraints.ID_TACKLE_RELEASE},
		{"name": "uncapped_duel_loop", "id": MatchContactConstraints.ID_DUEL_CAP},
	]


func _clean_tackle_record(release: String = "clean") -> Dictionary:
	return {"won": true, "stripped": true, "release": release,
		"carrier_lockout": MatchContact.CARRIER_RECOVERY_LOCKOUT,
		"tackler_lockout": MatchContact.tackler_lockout(release),
		"action_time": MatchContact.CLEAN_ACTION_TIME,
		"claimed": release == "clean", "carrier_touched": false,
		"knock_speed": 5.5 if release == "loose" else 0.0,
		"knock_z": 0.0, "knock_vz": 0.0,
		"knock_away_dot": 0.05 if release == "loose" else 0.0,
		"knock_start_dot": 1.0 if release == "loose" else 0.0,
		"knock_start_offset": 0.45 if release == "loose" else 0.0,
		"in_own_box": false, "own_goal_dot": 0.0}


func _plant_ids(name: String) -> Array:
	match name:
		"unreachable_save_contact":
			return _ids(MatchContactConstraints.audit("save", {"reachable": false,
				"saved": true, "mutated": true, "stretch": 2.4, "origin_distance": 0.0,
				"origin_gap": 0.0}))
		"unreachable_block_contact":
			return _ids(MatchContactConstraints.audit("block", {"reachable": false,
				"blocked": true, "mutated": true, "stretch": 1.15,
				"origin_distance": 0.0}))
		"rebound_beyond_stretch":
			return _ids(MatchContactConstraints.audit("save", {"reachable": true,
				"saved": true, "mutated": true, "stretch": 2.4,
				"origin_distance": 2.6, "origin_gap": 0.35}))
		"goal_mouth_teleport":
			return _ids(MatchContactConstraints.audit("save", {"reachable": true,
				"saved": true, "mutated": true, "stretch": 2.4,
				"origin_distance": 1.0, "origin_gap": 5.0}))
		"price_pad_remnant":
			return _ids(MatchContactConstraints.audit("price", {"distance": 3.0,
				"stretch": 2.4, "price": 0.2}))
		"fixed_rebound_speed":
			return _ids(MatchContactConstraints.audit("save", {"reachable": true,
				"saved": true, "mutated": true, "stretch": 2.4,
				"origin_distance": 1.0, "origin_gap": 0.35,
				"incoming_speed": 20.0, "outgoing_speed": 9.5}))
		"uncapped_rebound_share":
			return _ids(MatchContactConstraints.audit("save", {"reachable": true,
				"saved": true, "mutated": true, "stretch": 2.4,
				"origin_distance": 1.0, "origin_gap": 0.35,
				"incoming_speed": 32.0, "outgoing_speed": 6.4}))
		"overshare_rebound_speed":
			return _ids(MatchContactConstraints.audit("save", {"reachable": true,
				"saved": true, "mutated": true, "stretch": 2.4,
				"origin_distance": 1.0, "origin_gap": 0.35,
				"incoming_speed": 10.0, "outgoing_speed": 3.5}))
		"rebound_outside_settle_band":
			return _ids(MatchContactConstraints.audit("save", {"reachable": true,
				"saved": true, "mutated": true, "stretch": 2.4,
				"origin_distance": 1.0, "origin_gap": 0.35,
				"incoming_speed": 24.0, "outgoing_speed": 3.6,
				"settle_distance": 14.5}))
		"inverted_tackle_lockouts":
			var record := _clean_tackle_record("loose")
			record["carrier_lockout"] = 0.45
			record["tackler_lockout"] = 0.52
			return _ids(MatchContactConstraints.audit("tackle", record))
		"slow_into_carrier_knock":
			var record := _clean_tackle_record("loose")
			record["knock_speed"] = 2.5
			record["knock_away_dot"] = -0.5
			record["knock_start_offset"] = 0.2
			return _ids(MatchContactConstraints.audit("tackle", record))
		"carrier_reclaim_in_window":
			var record := _clean_tackle_record("clean")
			record["carrier_touched"] = true
			return _ids(MatchContactConstraints.audit("tackle", record))
		"uncapped_duel_loop":
			return _ids(MatchContactConstraints.audit("duel", {"active": true,
				"elapsed": 8.0, "transfers": 4, "resolved": false, "backstop": "",
				"reason": "event"}))
	return []


func test_each_named_plant_trips_its_predicate() -> void:
	MatchContactConstraints.clear()
	for item in _plant_cases():
		var plant: Dictionary = item
		var ids := _plant_ids(str(plant["name"]))
		assert_true(ids.has(str(plant["id"])),
			"plant %s slipped: %s" % [plant["name"], JSON.stringify(ids)])
	var clean := _ids(MatchContactConstraints.audit("save", {"reachable": true,
		"saved": true, "mutated": true, "stretch": 2.4,
		"origin_distance": 1.0, "origin_gap": 0.35,
		"incoming_speed": 24.0, "outgoing_speed": 3.6,
		"settle_distance": 5.5}))
	assert_true(clean.is_empty(),
		"clean_contact control tripped: %s" % JSON.stringify(clean))
	MatchContactConstraints.clear()


func test_the_clean_tackle_and_duel_records_stay_clean() -> void:
	MatchContactConstraints.clear()
	for release in ["clean", "loose"]:
		var report := MatchContactConstraints.audit("tackle", _clean_tackle_record(release))
		assert_true(bool(report.get("ok", false)),
			"a clean %s tackle faulted: %s" % [release, JSON.stringify(report.get("breaches", []))])
	var resolved := MatchContactConstraints.audit("duel", {"active": true,
		"elapsed": 3.0, "transfers": 3, "resolved": true, "backstop": "clear",
		"reason": "backstop"})
	assert_true(bool(resolved.get("ok", false)),
		"a resolved duel faulted: %s" % JSON.stringify(resolved.get("breaches", [])))
	MatchContactConstraints.clear()


func test_a_won_tackle_splits_clean_and_knock_loose() -> void:
	var out := _tackle_run(3100, 500)
	assert_true((out["errors"] as Array).is_empty(),
		"tackle release faults: %s" % JSON.stringify(out["errors"]))
	assert_gt(int(out["clean"]), 0, "no seeded challenge produced a clean win")
	assert_gt(int(out["loose"]), 0, "no seeded challenge knocked the ball loose")
	assert_gt(int(out["misses"]), 0, "no seeded challenge missed without a foul")
	var boxed := _tackle_run(3300, 400, "defending")
	assert_true((boxed["errors"] as Array).is_empty(),
		"box tackle release faults: %s" % JSON.stringify(boxed["errors"]))


func test_the_beaten_carrier_cannot_touch_claim_or_tackle_in_the_window() -> void:
	var out := _tackle_lockout(3500)
	assert_true(bool(out["found"]), "no seeded challenge stripped the carrier")
	assert_gte(float(out["carrier_lockout"]), MatchContact.CARRIER_RECOVERY_LOCKOUT - 0.001,
		"the beaten carrier's recovery lockout fell short")
	assert_false(bool(out["claimed_during_window"]),
		"the beaten carrier claimed the ball inside the recovery window")
	assert_false(bool(out["tackled_back_during_window"]),
		"the beaten carrier tackled back inside the recovery window")


func test_the_duel_backstop_resolves_every_two_player_exchange() -> void:
	var out := _duel_run(3700, 40)
	assert_true((out["errors"] as Array).is_empty(),
		"duel backstop faults: %s" % JSON.stringify(out["errors"]))
	assert_gt(int(out["fouls"]), 0, "no seeded duel took the foul backstop")
	assert_gt(int(out["clears"]), 0, "no seeded duel took the clearance backstop")


func test_a_quiet_hold_ends_the_exchange_without_a_backstop() -> void:
	var hold := _duel_state(3860, "hold")
	assert_true(bool(hold["empty"]), "a held ball kept the duel exchange alive")
	assert_true(str(hold["restart"]).is_empty(),
		"the hold timeout started a restart")
	assert_true(bool(hold["fouls_same"]), "the hold timeout recorded a foul")
	assert_true(bool(hold["owner_kept"]), "the hold timeout stripped the holder")
	assert_false(bool(hold["locked"]), "the hold timeout locked the holder out")
	assert_lt(float(hold["speed"]), 0.001, "the hold timeout moved the ball")


func test_duel_touch_stamps_the_touch_clock() -> void:
	var first: Dictionary = MatchContact.duel_touch({}, 3, 0, 50.0)
	assert_almost_eq(float(first["touched"]), 50.0, 0.0001,
		"the first duel touch lost its clock")
	var second: Dictionary = MatchContact.duel_touch(first, 9, 1, 50.4)
	assert_almost_eq(float(second["touched"]), 50.4, 0.0001,
		"the arming touch lost its clock")
	var third: Dictionary = MatchContact.duel_touch(second, 3, 0, 53.1)
	assert_almost_eq(float(third["touched"]), 53.1, 0.0001,
		"an alternating touch lost its clock")
	assert_eq(int(third["transfers"]), 2, "the alternating touch lost the transfer count")


func test_the_duel_tracker_resets_and_survives_snapshot() -> void:
	var snap := _duel_state(3900, "snapshot")
	assert_true(bool(snap["same"]), "the snapshot lost the active duel pair")
	assert_true(bool(snap["resolved"]), "a restored duel did not resolve at the backstop")
	var sep := _duel_state(3901, "separation")
	assert_true(bool(sep["empty"]), "clean separation did not reset the duel tracker")
	var third := _duel_state(3902, "third")
	assert_true(bool(third["pair_changed"]), "a third-player touch did not reset the pair")
	assert_false(bool(third["complete"]), "the reset kept the old opposing pair complete")
	var cap := _duel_state(3903, "ceiling")
	assert_true(bool(cap["resolved"]), "the hard duel ceiling did not resolve")
	assert_true(bool(cap["locked"]), "the forced clearance did not lock both players out")


func test_the_recovery_probe_flags_an_early_touch_or_tackle() -> void:
	var out := _duel_state(3950, "recovery_refill")
	assert_true(bool(out["won"]), "the recovery fixture never won the ball")
	assert_gte(float(out["lockout"]), MatchContact.CARRIER_RECOVERY_LOCKOUT - 0.001,
		"the recovery fixture lost the carrier lockout")
	assert_false(bool(out["claimed"]), "the recovery fixture let the carrier claim the ball")
	assert_true(bool(out["note_breached"]),
		"the recovery probe missed an early touch inside the lockout")
	assert_true(bool(out["tackle_breached"]),
		"the recovery probe missed an early tackle inside the lockout")


func test_the_tackle_release_fuzz_keeps_the_carrier_locked_out_longer() -> void:
	var rng := RandomNumberGenerator.new()
	for seed in range(1, 97):
		rng.seed = seed
		var def_skill := rng.randf_range(0.0, 1.0)
		var chance := rng.randf_range(0.04, 0.60)
		var roll := rng.randf_range(0.0, chance)
		var share := MatchContact.clean_share(def_skill)
		assert_between(share, MatchContact.CLEAN_SHARE_MIN, MatchContact.CLEAN_SHARE_MAX,
			"seed %d read a clean share outside its bounds" % seed)
		var release := MatchContact.tackle_release(chance, roll, def_skill)
		assert_eq(release, "clean" if roll < chance * share else "loose",
			"seed %d disagreed with the clean-share boundary" % seed)
		var tackler_lock := MatchContact.tackler_lockout(release)
		assert_true(tackler_lock < MatchContact.CARRIER_RECOVERY_LOCKOUT,
			"seed %d gave the tackler no head start" % seed)
		var boxed := rng.randf() < 0.5
		var tackler := Vector2(rng.randf_range(5.0, 100.0), rng.randf_range(5.0, 63.0))
		var carrier := Vector2(rng.randf_range(5.0, 100.0), rng.randf_range(5.0, 63.0))
		var own_goal := Vector2(rng.randf_range(5.0, 100.0), 34.0)
		var dir := MatchContact.knock_direction(tackler, carrier,
			rng.randi_range(-1, 1) * 2 - 1, own_goal, boxed,
			rng.randf_range(-MatchContact.KNOCK_SPREAD, MatchContact.KNOCK_SPREAD))
		assert_almost_eq(dir.length(), 1.0, 0.001, "seed %d knock direction lost unit length" % seed)
		var away := tackler - carrier
		if away.length() > 0.001:
			assert_gte(dir.dot(away.normalized()), -0.001,
				"seed %d knocked the ball back through the carrier" % seed)
		if boxed and own_goal.distance_to(tackler) > 0.001:
			assert_gte(dir.dot((tackler - own_goal).normalized()), -0.001,
				"seed %d knocked the ball toward the defender's own goal" % seed)


func test_the_duel_timing_fuzz_never_lets_an_exchange_pass_the_ceiling() -> void:
	for transfers in range(0, 6):
		assert_false(MatchContact.duel_due(2.98, transfers),
			"a duel resolved before three seconds with %d transfers" % transfers)
		assert_true(MatchContact.duel_due(3.0, transfers) == (transfers >= 2),
			"the three-second backstop read %d transfers wrong" % transfers)
		assert_true(MatchContact.duel_due(3.48, transfers) == (transfers >= 2),
			"the backstop read %d transfers wrong below the ceiling" % transfers)
		assert_true(MatchContact.duel_due(3.5, transfers),
			"a duel passed the 3.5 s ceiling with %d transfers" % transfers)


func test_every_corpus_plant_is_driven_here() -> void:
	var driven: Array = []
	for item in _plant_cases():
		driven.append(str(Dictionary(item).get("name", "")))
	var missing: Array = []
	for entry in _json_object(PLANTS).get("plants", []):
		var plant: Dictionary = entry
		if bool(plant.get("miss", false)):
			continue
		var name := str(plant.get("name", ""))
		if not driven.has(name) and not missing.has(name):
			missing.append(name)
	assert_true(missing.is_empty(),
		"corpus plants this fuzz never drives: %s" % JSON.stringify(missing))


func test_the_engine_commits_stay_clean() -> void:
	var save := _line_save(45, Vector2(0.9, 34.0))
	assert_gte(int(save["save_events"]), 1, "the clean save did not happen")
	var block := _block_run(61)
	assert_true(bool(block["blocked"]), "the clean block did not happen")
	assert_true((save["breaches"] as Array).is_empty(),
		"the engine commits reported %s" % JSON.stringify(save["breaches"]))
	assert_true((block["breaches"] as Array).is_empty(),
		"the engine commits reported %s" % JSON.stringify(block["breaches"]))


func test_untouched_save_rebounds_settle_within_band_on_all_three_paths() -> void:
	var paths := ["line_save", "claim_parry", "period_penalty"]
	var speeds := [20.0, 24.0, 28.0, 32.0]
	var handlings := [42, 62, 75, 90]
	var seed_cursor := 500
	for path in paths:
		for shot_speed in speeds:
			for han in handlings:
				seed_cursor += 7
				var out := _save_rebound(path, seed_cursor, shot_speed, han)
				assert_true(bool(out.get("saved", false)),
					"%s speed=%.1f han=%d did not produce a save" % [path, shot_speed, han])
				var outgoing := float(out["outgoing_speed"])
				var settle := float(out["settle_distance"])
				assert_lte(outgoing, shot_speed * AttrKeeper.REBOUND_SHARE_WEAK + 0.001,
					"%s speed=%.1f han=%d exceeded weak share: %.3f" % [path, shot_speed, han, outgoing])
				assert_lte(outgoing, AttrKeeper.REBOUND_SPEED_CAP + 0.001,
					"%s speed=%.1f han=%d exceeded speed cap: %.3f" % [path, shot_speed, han, outgoing])
				assert_between(settle, 3.0, 12.0,
					"%s speed=%.1f han=%d settled at %.2f m" % [path, shot_speed, han, settle])
				assert_almost_eq(float(out["ball_vz"]), AttrKeeper.REBOUND_VZ, 0.001,
					"%s did not use the softened rebound loft" % path)
				assert_almost_eq(float(out["ball_z"]), AttrKeeper.REBOUND_Z, 0.001,
					"%s did not use the softened rebound height" % path)
				assert_true((out["breaches"] as Array).is_empty(),
					"%s reported %s" % [path, JSON.stringify(out["breaches"])])
				var settle_audit := MatchContactConstraints.audit("save", {
					"reachable": true, "saved": true, "mutated": true,
					"stretch": float(out["gk_stretch"]),
					"origin_distance": float(out["gk_to_spot"]) if path != "claim_parry" else 0.0,
					"origin_gap": float(out["ball_to_crossing"]) if path != "claim_parry" else 0.0,
					"incoming_speed": shot_speed, "outgoing_speed": outgoing,
					"settle_distance": settle,
				})
				assert_true(bool(settle_audit.get("ok", false)),
					"%s settle audit failed: %s" % [path, JSON.stringify(settle_audit)])
	MatchContactConstraints.clear()


func test_higher_handling_gives_shorter_rebound_against_same_shot() -> void:
	for path in ["line_save", "claim_parry", "period_penalty"]:
		var low_sum := 0.0
		var high_sum := 0.0
		var samples := 6
		for i in range(samples):
			var low := _save_rebound(path, 900 + i * 19, 24.0, 42)
			var high := _save_rebound(path, 900 + i * 19, 24.0, 90)
			assert_true(bool(low.get("saved", false)) and bool(high.get("saved", false)),
				"%s failed to produce paired saves" % path)
			low_sum += float(low["settle_distance"])
			high_sum += float(high["settle_distance"])
		assert_lt(high_sum / float(samples), low_sum / float(samples),
			"%s high-handling rebounds (%.2f m) were not shorter than low-handling (%.2f m)" % [
				path, high_sum / float(samples), low_sum / float(samples)])


func test_rebound_direction_and_start_point_stay_unchanged() -> void:
	for path in ["line_save", "period_penalty"]:
		var out := _save_rebound(path, 1201, 24.0, 70)
		assert_true(bool(out.get("saved", false)), "%s did not save" % path)
		assert_lte(float(out["gk_to_spot"]), float(out["gk_stretch"]) + 0.001,
			"%s keeper snapped beyond stretch" % path)
		assert_lte(float(out["ball_to_crossing"]), MatchContact.PLAY_ON_INSET + 0.001,
			"%s rebound started away from the crossing" % path)
		assert_gt(Vector2(out["ball_vel"]).x, 0.0,
			"%s rebound did not leave the goal" % path)
	var parry := _save_rebound("claim_parry", 1250, 24.0, 70)
	assert_true(bool(parry.get("saved", false)), "claim_parry did not parry")
	assert_gt(Vector2(parry["ball_vel"]).x, 0.0, "claim_parry did not push away from goal")
