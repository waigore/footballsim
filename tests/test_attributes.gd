extends GdToolsTest


class Stub:
	var attr := {}
	var gk := {}
	func _init(a: Dictionary, g: Dictionary = {}) -> void:
		attr = a
		gk = g

func _p(pac: int, sho: int, pas: int, dri: int, def: int, phy: int, height: int = 180) -> Stub:
	return Stub.new({"ovr": 70, "pac": pac, "sho": sho, "pas": pas, "dri": dri,
		"def": def, "phy": phy, "height": height})

func _keeper(div: int, han: int, kic: int, ref: int, spd: int) -> Stub:
	return Stub.new({"ovr": 70, "pac": 50, "sho": 20, "pas": 50, "dri": 40, "def": 20,
		"phy": 60, "height": 190}, {"div": div, "han": han, "kic": kic, "ref": ref, "spd": spd})

func test_pace_drives_speed_and_acceleration() -> void:
	var slow := _p(40, 50, 50, 50, 50, 50)
	var fast := _p(95, 50, 50, 50, 50, 50)
	assert_lt(Attrs.max_speed(slow), Attrs.max_speed(fast), "pace does not raise top speed")
	assert_lt(Attrs.accel(slow), Attrs.accel(fast), "pace does not raise acceleration")
	assert_almost_eq(Attrs.max_speed(fast), 5.0 + pow(0.95, 2.0) * 4.0, 0.001)
	assert_almost_eq(Attrs.accel(fast), 3.0 + 0.95 * 3.4, 0.001)

func test_physicality_drives_deceleration_and_strength() -> void:
	var light := _p(50, 50, 50, 50, 50, 30)
	var heavy := _p(50, 50, 50, 50, 50, 90)
	assert_lt(Attrs.decel(light), Attrs.decel(heavy), "strength does not slow a body down")
	assert_lt(Attrs.strength(light), Attrs.strength(heavy), "physicality does not raise strength")
	assert_almost_eq(Attrs.decel(heavy), 6.5 + 90.0 * 0.02, 0.001)

func test_dribbling_raises_touch_control_and_carry_speed() -> void:
	var clumsy := _p(60, 50, 50, 30, 50, 50)
	var silky := _p(60, 50, 50, 95, 50, 50)
	assert_lt(Attrs.dribble_speed(clumsy), Attrs.dribble_speed(silky), "dribbling does not raise carry speed")
	assert_lt(Attrs.control_radius(clumsy), Attrs.control_radius(silky), "dribbling does not widen control")
	assert_lt(Attrs.first_touch_quality(clumsy), Attrs.first_touch_quality(silky), "dribbling does not improve the first touch")
	assert_gt(Attrs.dribble_speed(silky), 0.0, "carry speed must be positive")

func test_passing_accuracy_and_pace() -> void:
	var poor := _p(50, 50, 30, 50, 50, 50)
	var elite := _p(50, 50, 95, 50, 50, 50)
	assert_gt(Attrs.pass_sigma_deg(poor, 20.0, 0.0), Attrs.pass_sigma_deg(elite, 20.0, 0.0),
		"a weaker passer is not less accurate")
	assert_gt(Attrs.pass_sigma_deg(elite, 40.0, 0.0), Attrs.pass_sigma_deg(elite, 10.0, 0.0),
		"distance does not widen the pass cone")
	assert_gt(Attrs.pass_sigma_deg(elite, 20.0, 0.8), Attrs.pass_sigma_deg(elite, 20.0, 0.0),
		"pressure does not widen the pass cone")
	assert_gt(Attrs.pass_speed_for(elite, 30.0), Attrs.pass_speed_for(elite, 5.0),
		"a longer pass is not hit harder")

func test_shooting_accuracy_and_power() -> void:
	var blunt := _p(50, 30, 50, 50, 50, 50)
	var lethal := _p(50, 95, 50, 50, 50, 50)
	assert_gt(Attrs.shot_sigma_deg(blunt, 18.0, 0.0), Attrs.shot_sigma_deg(lethal, 18.0, 0.0),
		"a weaker shooter is not less accurate")
	assert_gt(Attrs.shot_sigma_deg(lethal, 18.0, 0.7), Attrs.shot_sigma_deg(lethal, 18.0, 0.0),
		"pressure does not widen the shot cone")
	assert_gt(Attrs.shot_speed(lethal), Attrs.shot_speed(blunt), "shooting does not raise shot speed")
	assert_gt(Attrs.shot_speed(lethal, 1.2), Attrs.shot_speed(lethal, 1.0), "power does not raise shot speed")

func test_defending_and_aerial_duels() -> void:
	var weak := _p(50, 50, 50, 50, 20, 40, 170)
	var tower := _p(50, 50, 50, 50, 90, 90, 195)
	assert_lt(Attrs.tackle_skill(weak), Attrs.tackle_skill(tower), "defending does not raise tackle skill")
	assert_lt(Attrs.aerial(weak), Attrs.aerial(tower), "height and strength do not win headers")
	assert_lte(Attrs.aerial(tower), 1.0, "aerial rating must stay in 0..1")
	assert_gte(Attrs.aerial(weak), 0.0, "aerial rating must stay in 0..1")

func test_stamina_drain_follows_effort_and_physicality() -> void:
	var fit := _p(80, 50, 50, 50, 50, 95)
	var tired := _p(80, 50, 50, 50, 50, 30)
	var jog: float = AttrStamina.drain(fit, 2.0, 1.0)
	var sprint: float = AttrStamina.drain(fit, 9.0, 1.0)
	assert_gt(sprint, jog, "sprinting does not cost more than jogging")
	assert_lt(AttrStamina.drain(fit, 9.0, 1.0), AttrStamina.drain(tired, 9.0, 1.0),
		"a stronger player drains as fast as a weak one")

func test_keeper_ratings_map_to_reach_reaction_and_hands() -> void:
	var poor := _keeper(30, 30, 40, 30, 60)
	var elite := _keeper(95, 95, 90, 95, 70)
	assert_lt(AttrKeeper.reach(poor), AttrKeeper.reach(elite), "reflexes do not raise reach")
	assert_lt(AttrKeeper.dive_reach(poor), AttrKeeper.dive_reach(elite), "diving does not raise dive reach")
	assert_gt(AttrKeeper.reaction(poor), AttrKeeper.reaction(elite), "a better keeper does not react sooner")
	assert_lt(AttrKeeper.handling(poor), AttrKeeper.handling(elite), "handling does not raise catch chance")
	assert_gte(AttrKeeper.reaction(elite), 0.10, "reaction time must stay positive")


func test_keeper_rebound_speed_scales_with_handling_and_caps() -> void:
	var weak := _keeper(70, 40, 70, 70, 70)
	var strong := _keeper(70, 92, 70, 70, 70)
	assert_almost_eq(AttrKeeper.rebound_share(0.0), AttrKeeper.REBOUND_SHARE_WEAK, 0.0001)
	assert_almost_eq(AttrKeeper.rebound_share(1.0), AttrKeeper.REBOUND_SHARE_STRONG, 0.0001)
	assert_lt(AttrKeeper.rebound_speed(strong, 20.0, 0.5), AttrKeeper.rebound_speed(weak, 20.0, 0.5),
		"higher handling did not soften the rebound speed")
	assert_lte(AttrKeeper.rebound_speed(weak, 10.0, 1.0), 10.0 * AttrKeeper.REBOUND_SHARE_WEAK + 0.0001,
		"rebound speed exceeded the maximum incoming share")
	assert_almost_eq(AttrKeeper.rebound_speed(weak, 40.0, 1.0), AttrKeeper.REBOUND_SPEED_CAP, 0.0001,
		"hard shot rebound did not cap at REBOUND_SPEED_CAP")
	assert_almost_eq(AttrKeeper.rebound_speed(weak, 0.0, 0.5), 0.0, 0.0001,
		"zero incoming speed should produce zero rebound speed")
	assert_almost_eq(AttrKeeper.rebound_speed(weak, -5.0, 0.5), 0.0, 0.0001,
		"negative incoming speed should produce zero rebound speed")

func test_role_helpers_classify_every_line() -> void:
	for role in ["RB", "LB", "CB", "RCB", "LCB", "RWB", "LWB"]:
		assert_true(AttrRoles.is_defender(role), role + " is not read as a defender")
	for role in ["CDM", "RDM", "LDM", "CM", "RM", "LM", "CAM"]:
		assert_true(AttrRoles.is_mid(role), role + " is not read as a midfielder")
	for role in ["RW", "LW", "ST", "CF"]:
		assert_true(AttrRoles.is_forward(role), role + " is not read as a forward")
	for role in ["RB", "LB", "RWB", "LWB", "RW", "LW", "RM", "LM"]:
		assert_true(AttrRoles.is_wide(role), role + " is not read as a wide player")
	assert_true(AttrRoles.is_gk("GK"), "GK is not read as a keeper")
	assert_false(AttrRoles.is_gk("CB"), "a centre-back is read as a keeper")
	assert_false(AttrRoles.is_forward("CB"), "a centre-back is read as a forward")

func test_role_push_orders_the_attacking_weight() -> void:
	assert_gt(AttrRoles.role_push("ST"), AttrRoles.role_push("CAM"), "a striker does not push higher than a 10")
	assert_gt(AttrRoles.role_push("CAM"), AttrRoles.role_push("CM"), "a 10 does not push higher than a centre-mid")
	assert_gt(AttrRoles.role_push("CM"), AttrRoles.role_push("CB"), "a centre-mid does not push higher than a centre-back")
	assert_almost_eq(AttrRoles.role_push("ST"), 1.0, 0.001)
	assert_almost_eq(AttrRoles.role_push("CB"), 0.05, 0.001)
	assert_almost_eq(AttrRoles.role_push("UNKNOWN"), 0.3, 0.001)


func _rng(seed_in: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = seed_in
	return r


func _player(id_in: int, team_in: int, pos_in: Vector2, is_gk_in: bool = false) -> MatchPlayer:
	var p := MatchPlayer.new()
	p.id = id_in
	p.team = team_in
	p.is_gk = is_gk_in
	p.role = "GK" if is_gk_in else "ST"
	p.pos = pos_in
	p.target = pos_in
	p.vel = Vector2.ZERO
	p.facing = Vector2.RIGHT if team_in == 0 else Vector2.LEFT
	p.attr = {
		"pac": 75, "sho": 75, "pas": 75, "dri": 75, "def": 75, "phy": 75,
		"height": 182, "gk": 78 if is_gk_in else 15,
	}
	p.gk = {"han": 78, "div": 78, "ref": 78, "pos": 78, "kic": 78} if is_gk_in else {}
	p.subs = PL_CARD.duplicate()
	return p


func _ball(pos_in: Vector2, vel_in: Vector2 = Vector2.ZERO) -> MatchBall:
	var b := MatchBall.new()
	b.pos = pos_in
	b.vel = vel_in
	b.owner_id = -1
	return b


func test_loose_ball_at_his_feet_is_taken_cleanly() -> void:
	var p := _player(1, 0, Vector2(60.0, 34.0))
	var b := _ball(p.pos, Vector2(4.0, 0.0))
	var res := MatchKeeperSheet.resolve_control(p, b, 0.0, _rng(21))
	assert_true(bool(res["controlled"]),
		"a slow ball at his feet was not brought under control")


func test_heavy_touch_lets_the_ball_squirt_away() -> void:
	var p := _player(1, 0, Vector2(40.0, 34.0))
	var b := _ball(p.pos)
	b.z = 0.3
	var r := _rng(3)
	var miscontrols := 0
	var bad_touch := 0
	var bad_cooldown := 0
	for _i in range(40):
		b.owner_id = -1
		b.pos = p.pos
		b.vel = Vector2(26.0, 0.0)
		p.cooldown = 0.0
		p.has_ball = false
		var res := MatchKeeperSheet.resolve_control(p, b, 0.5, r)
		if not bool(res["controlled"]):
			miscontrols += 1
			if int(b.last_touch_id) != int(p.id):
				bad_touch += 1
			if not (p.cooldown > 0.0):
				bad_cooldown += 1
	assert_eq(bad_touch, 0, "a heavy touch did not count as the last touch")
	assert_eq(bad_cooldown, 0, "a miscontrol did not cost the player a beat")
	assert_gt(miscontrols, 0, "a ball arriving at speed was never miscontrolled")


func test_carrying_over_the_line_is_no_touch_by_the_keeper() -> void:
	var b := _ball(Vector2(0.0, 34.0))
	var carried := MatchKeeperSheet.goal_line_carrier_scores(b, null, 0)
	assert_false(bool(carried["scored"]),
		"an unowned ball on the line was treated as carried over")
	assert_true(MatchKeeperSheet.keeper_line_hold(0.8, true, false, 0.2),
		"a reachable keeper on the line did not hold the ball out")


func test_keeper_catches_and_it_counts_as_a_save() -> void:
	var held := 0
	var errors: Array = []
	for seed_in in range(40):
		var gk := _player(1, 0, Vector2(1.0, 34.0), true)
		var b := _ball(gk.pos + Vector2(0.6, 0.0), Vector2(16.0, 0.0))
		b.shot_team = 1
		b.shot_time = 10.0
		b.shot_xg = 0.4
		b.shot_saved = false
		var res := MatchKeeperSheet.resolve_claim(gk, b, 1, 10.0, 105.0, 68.0, _rng(seed_in))
		if str(res["outcome"]) == "hold":
			held += 1
			if int(gk.stats["saves"]) < 1:
				errors.append("a held shot was not counted as a save")
			if not bool(b.shot_saved):
				errors.append("a held shot did not close the shot")
			if int(b.shot_team) != -1:
				errors.append("a held ball kept its shooter")
	assert_true(errors.is_empty(), "keeper claim errors: %s" % str(errors))
	assert_gt(held, 0, "the keeper never caught a shot aimed at him")


func test_keeper_parry_pushes_the_ball_wide_and_stays_loose() -> void:
	var parried := 0
	var errors: Array = []
	for seed_in in range(40):
		var gk := _player(1, 0, Vector2(1.0, 34.0), true)
		var b := _ball(gk.pos + Vector2(0.6, 0.0), Vector2(20.0, 0.0))
		b.shot_team = 1
		b.shot_time = 10.0
		b.shot_xg = 0.3
		b.shot_saved = false
		var res := MatchKeeperSheet.resolve_claim(gk, b, 1, 10.0, 105.0, 68.0, _rng(seed_in + 100))
		if str(res["outcome"]) == "parry":
			parried += 1
			if b.vel.length() <= 0.0:
				errors.append("a parried ball stopped dead")
			if int(b.shot_team) != -1:
				errors.append("a parried ball kept its shooter")
			if int(gk.stats["saves"]) != 1:
				errors.append("a parry was not counted as a save")
	assert_true(errors.is_empty(), "keeper parry errors: %s" % str(errors))
	assert_gt(parried, 0, "the keeper never parried a shot")


func test_a_parry_pushes_the_ball_away_from_the_goal_mouth() -> void:
	var above: Vector2 = MatchKeeperSheet.parry_away(1, 10.0, 68.0)
	assert_gt(above.x, 0.0, "the parry did not leave the goal along the attack")
	assert_lt(above.y, 0.0, "a ball above the centre was parried toward the middle")
	var below: Vector2 = MatchKeeperSheet.parry_away(1, 58.0, 68.0)
	assert_gt(below.x, 0.0, "the parry did not leave the goal along the attack")
	assert_gt(below.y, 0.0, "a ball below the centre was parried toward the middle")
	var swapped: Vector2 = MatchKeeperSheet.parry_away(-1, 10.0, 68.0)
	assert_lt(swapped.x, 0.0, "the parry did not follow a swapped attacking direction")
	assert_lt(swapped.y, 0.0, "the swapped parry was not pushed wide")


func test_keeper_smothers_a_carrier_who_broke_through() -> void:
	var smothered := 0
	var errors: Array = []
	for seed_in in range(40):
		var gk := _player(1, 0, Vector2(1.0, 34.0), true)
		var b := _ball(gk.pos + Vector2(1.0, 0.0))
		if MatchKeeperSheet.can_claim_loose(gk, b, false, false):
			var res := MatchKeeperSheet.resolve_claim(gk, b, 1, 10.0, 105.0, 68.0, _rng(seed_in + 200))
			if str(res["outcome"]) == "hold":
				smothered += 1
				if not gk.has_ball:
					errors.append("the keeper smothered the ball but did not hold it")
	assert_true(errors.is_empty(), "keeper smother errors: %s" % str(errors))
	assert_gt(smothered, 0,
		"a keeper never came out to smother a loose ball at a striker's feet")


func test_keeper_challenges_a_carrier_still_in_control() -> void:
	var smothered := 0
	for seed_in in range(40):
		var gk := _player(1, 0, Vector2(2.0, 34.0), true)
		var carrier := _player(2, 1, gk.pos + Vector2(0.8, 0.0))
		var b := _ball(carrier.pos)
		b.owner_id = carrier.id
		carrier.has_ball = true
		if MatchKeeperSheet.can_smother_carrier(gk, carrier, b, 0.0, 16.5, 1.8, false):
			var res := MatchKeeperSheet.resolve_claim(gk, b, 1, 10.0, 105.0, 68.0, _rng(seed_in + 300))
			if str(res["outcome"]) == "hold":
				smothered += 1
	assert_gt(smothered, 0, "a keeper never challenged a carrier in his reach")


func test_a_carried_ball_over_the_line_is_a_goal_once_the_keeper_is_beaten() -> void:
	var carrier := _player(2, 1, Vector2(0.4, 34.0))
	var b := _ball(Vector2(0.0, 34.0))
	b.owner_id = carrier.id
	var carried := MatchKeeperSheet.goal_line_carrier_scores(b, carrier, 0)
	assert_true(bool(carried["scored"]),
		"a carrier the keeper could not reach did not score")
	assert_true(bool(carried["attacker_shot"]),
		"an opposing carrier scoring was not credited as an attacker shot")


func test_line_save_places_keeper_on_the_contact_and_rebounds_inward() -> void:
	var gk := _player(1, 0, Vector2(100.0, 34.0), true)
	var b := _ball(Vector2(105.0, 34.0), Vector2(18.0, 0.0))
	var contact := {"contact": Vector2(103.0, 34.0), "body": Vector2(100.0, 34.0),
		"line": Vector2(105.0, 34.0), "reachable": true, "stretch": 3.5}
	var incoming := Vector2(18.0, 0.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var probe := RandomNumberGenerator.new()
	probe.seed = 7
	MatchContactSheet.place_save(gk, b, contact, incoming, 1, rng)
	assert_eq(gk.pos, Vector2(103.0, 34.0), "the keeper did not snap to the contact point")
	assert_eq(b.pos, Vector2(103.0, 34.0), "the rebound did not start at the contact point")
	assert_gt(b.vel.x, 0.0, "the rebound did not leave the goal along the attack")
	assert_almost_eq(b.z, AttrKeeper.REBOUND_Z, 0.001, "the rebound lost its height")
	assert_almost_eq(b.vz, AttrKeeper.REBOUND_VZ, 0.001, "the rebound lost its lift")
	assert_almost_eq(b.vel.length(),
		AttrKeeper.rebound_speed(gk, incoming.length(), probe.randf()), 0.001,
		"the rebound speed ignored the keeper's handling")


func test_contact_save_audit_logs_only_when_enabled() -> void:
	var contact := {"contact": Vector2(103.0, 34.0), "body": Vector2(100.0, 34.0),
		"line": Vector2(105.0, 34.0), "reachable": false, "stretch": 3.5}
	MatchContactConstraints.enabled = false
	MatchContactConstraints.clear()
	MatchContactSheet.audit_save(contact, true, 18.0, 5.0)
	assert_eq(MatchContactConstraints.breaches().size(), 0,
		"a disabled save audit logged a breach")
	MatchContactConstraints.enabled = true
	MatchContactSheet.audit_save(contact, true, 18.0, 5.0)
	assert_gte(MatchContactConstraints.breaches().size(), 1,
		"an unreachable saved contact was not logged")
	MatchContactConstraints.enabled = false
	MatchContactConstraints.clear()


func test_header_at_goal_is_a_shot() -> void:
	var p := _player(1, 0, Vector2(96.0, 34.0))
	var b := _ball(p.pos)
	b.z = 1.8
	b.last_touch_team = 0
	var res := MatchDuelSheet.resolve_header(p, b, 0, Vector2(105.0, 34.0), 1, 1.0,
		0.35, Vector2(100.0, 34.0), 7.32, 10.0, _rng(7))
	assert_eq(str(res["kind"]), "shot", "a header at goal was not recorded as a shot")
	assert_gt(float(res["xg"]), 0.0, "a header at goal earned no xG")
	assert_gt(float(p.jump_t), 0.0, "the header did not lift the player off the ground")


func test_header_away_from_goal_cushions_to_a_teammate() -> void:
	var p := _player(1, 0, Vector2(52.0, 34.0))
	var b := _ball(p.pos)
	b.z = 1.6
	b.last_touch_team = 0
	var res := MatchDuelSheet.resolve_header(p, b, 0, Vector2(105.0, 34.0), 1, 1.0,
		0.35, Vector2(60.0, 34.0), 7.32, 10.0, _rng(8))
	assert_eq(str(res["kind"]), "outlet", "a midfield header was counted as a shot")
	assert_gt(b.vel.length(), 0.0, "a cushioned header left the ball dead")
	assert_eq(int(b.last_touch_team), 0, "the header did not register as a touch")


func test_defensive_header_clears_the_ball() -> void:
	var p := _player(1, 0, Vector2(20.0, 34.0))
	var b := _ball(p.pos)
	b.z = 1.7
	b.last_touch_team = 1
	var res := MatchDuelSheet.resolve_header(p, b, 1, Vector2(105.0, 34.0), 1, 1.0,
		0.35, Vector2(28.0, 34.0), 7.32, 10.0, _rng(9))
	assert_eq(str(res["kind"]), "clearance",
		"a defender's header was not read as a clearance")
	assert_gte(float(b.vz), 0.0,
		"a defensive header did not get the ball up and away")


func test_high_ball_is_won_by_the_better_header() -> void:
	var tall := _player(1, 0, Vector2(50.0, 34.0))
	var small := _player(2, 1, Vector2(50.4, 34.0))
	tall.attr["height"] = 195
	tall.attr["phy"] = 92
	small.attr["height"] = 168
	small.attr["phy"] = 40
	var b := _ball(Vector2(50.2, 34.0))
	b.z = 1.8
	var winner := MatchDuelSheet.aerial_winner([tall, small], b, -1)
	assert_not_null(winner, "no player won the high ball")
	assert_eq(int(winner.id), int(tall.id),
		"the smaller player won a header against a giant")


func test_tackle_won_turns_the_ball_over() -> void:
	var won := 0
	var errors: Array = []
	for seed_in in range(600):
		var carrier := _player(1, 0, Vector2(70.0, 34.0))
		var d := _player(2, 1, Vector2(71.0, 34.0))
		carrier.attr["dri"] = 30
		d.attr["def"] = 95
		d.facing = Vector2.LEFT
		carrier.has_ball = true
		var b := _ball(carrier.pos)
		b.owner_id = carrier.id
		var chance: float = MatchStatsSheet.tackle_chance(0.95, 0.30, 1.0, 1.0, 0.0,
			false, false, 0.0)
		var r := _rng(seed_in + 300)
		var roll: float = r.randf()
		if MatchStatsSheet.tackle_outcome(chance, roll, false) == "won":
			won += 1
			var res := MatchDuelSheet.resolve_tackle_win(d, carrier, b, chance, roll, 0.95,
				-1, Vector2(105.0, 34.0), false, r)
			if str(res["release"]) == "loose" and int(b.last_touch_id) != int(d.id):
				errors.append("the tackle did not register a touch")
			if carrier.has_ball:
				errors.append("the carrier still thinks he has the ball")
			if carrier.cooldown < MatchContact.CARRIER_RECOVERY_LOCKOUT - 0.001:
				errors.append("the beaten carrier got under the recovery lockout")
	assert_true(errors.is_empty(), "tackle errors: %s" % str(errors))
	assert_gt(won, 0,
		"a strong defender never won a tackle against a weak carrier")


func test_late_challenge_inside_the_box_is_a_penalty() -> void:
	var carrier := _player(1, 0, Vector2(99.0, 34.0))
	var d := _player(2, 1, Vector2(99.8, 34.0))
	var ax_fn := func(_team: int, pos: Vector2) -> float: return pos.x
	var res := MatchDuelSheet.foul_card(d, carrier, [carrier, d], true, 105.0, ax_fn, 0.5)
	assert_eq(str(res["restart"]), "penalty", "a foul in the box did not give a penalty")
	assert_eq(int(res["restart_team"]), 0, "the penalty went to the wrong side")


func test_late_challenge_outside_the_box_is_a_free_kick() -> void:
	var carrier := _player(1, 0, Vector2(60.0, 34.0))
	var d := _player(2, 1, Vector2(60.8, 34.0))
	var ax_fn := func(_team: int, pos: Vector2) -> float: return pos.x
	var res := MatchDuelSheet.foul_card(d, carrier, [carrier, d], false, 105.0, ax_fn, 0.5)
	assert_eq(str(res["restart"]), "free_kick",
		"a foul outside the box did not give a free kick")
	assert_eq(int(res["restart_team"]), 0, "the free kick went to the wrong side")


func test_second_bookable_challenge_sends_a_player_off() -> void:
	var p := _player(1, 0, Vector2(50.0, 34.0))
	p.vel = Vector2(3.0, 0.0)
	var b := _ball(p.pos)
	var tstats := {"red": 0}
	var first_off := MatchDuelSheet.apply_card(p, b, "yellow", tstats)
	assert_false(first_off, "a first yellow card sent the player off")
	assert_false(p.sent_off, "a first yellow card sent the player off")
	assert_false(p.red, "a yellow card was recorded as a red")
	var second_off := MatchDuelSheet.apply_card(p, b, "red_second", tstats)
	assert_true(second_off, "a second yellow did not send the player off")
	assert_true(p.sent_off, "a second yellow did not send the player off")
	assert_true(p.red, "a second yellow was not recorded as a red")
	assert_eq(int(tstats["red"]), 1,
		"the sending off was not recorded in the match stats")
	assert_eq(p.vel, Vector2.ZERO, "a sent-off player kept moving")


func test_awarding_fouls_books_someone() -> void:
	var carrier := _player(1, 0, Vector2(60.0, 34.0))
	var d := _player(2, 1, Vector2(60.8, 34.0))
	var ax_fn := func(_team: int, pos: Vector2) -> float: return pos.x
	var r := _rng(16)
	var cards := 0
	for _i in range(80):
		var res := MatchDuelSheet.foul_card(d, carrier, [carrier, d], false, 105.0, ax_fn, r.randf())
		if str(res["card"]) != "":
			cards += 1
	assert_gte(cards, 1, "eighty fouls produced no card at all")


func test_straight_red_removes_the_body() -> void:
	var p := _player(1, 1, Vector2(50.0, 34.0))
	var b := _ball(p.pos)
	b.owner_id = p.id
	p.has_ball = true
	var tstats := {"red": 0}
	MatchDuelSheet.apply_card(p, b, "red", tstats)
	assert_true(p.sent_off, "a straight red did not send the player off")
	assert_true(p.red, "a straight red was not recorded as a red")
	assert_false(p.has_ball, "a sent-off player still had the ball")
	assert_lt(int(b.owner_id), 0, "the sent-off player kept the ball")


func test_shot_into_the_lane_can_be_blocked() -> void:
	var blocked := 0
	var errors: Array = []
	var dir_fn := func(team: int) -> int: return 1 if team == 0 else -1
	for seed_in in range(40):
		var shooter := _player(1, 0, Vector2(80.0, 34.0))
		var blocker := _player(2, 1, Vector2(84.0, 34.0))
		var b := _ball(blocker.pos - Vector2(0.5, 0.0), Vector2(24.0, 0.0))
		b.z = 0.4
		b.shot_team = 0
		b.shot_time = 10.0
		b.last_touch_id = shooter.id
		b.last_touch_team = 0
		var res := MatchDuelSheet.resolve_shot_block([shooter, blocker], b, 10.0, dir_fn,
			0.02, _rng(seed_in + 400))
		if str(res["outcome"]) == "block":
			blocked += 1
			if int(b.last_touch_team) != 1:
				errors.append("the block did not register the defender's touch")
			if int(b.shot_team) != -1:
				errors.append("a blocked shot stayed a shot")
	assert_true(errors.is_empty(), "shot block errors: %s" % str(errors))
	assert_gt(blocked, 0, "a defender in the shot lane never blocked the ball")


func test_loose_ball_in_a_crowd_squirts_clear() -> void:
	var spot := Vector2(52.0, 34.0)
	var crowd_players: Array = []
	for i in range(4):
		var p := _player(i + 1, i % 2, spot + Vector2(0.25 * i, 0.1 * i))
		p.cooldown = 1.0
		crowd_players.append(p)
	var b := _ball(spot, Vector2(0.5, 0.0))
	b.loose_t = 1.5
	var res := MatchDuelSheet.scatter_loose_crowd(crowd_players, b, 0, false, 1, 105.0, _rng(15))
	assert_eq(int(res["crowd"]), 4, "fixture did not gather a crowd")
	assert_true(bool(res["scattered"]), "a ball stuck in a crowd never squirted clear")
	assert_gt(b.vel.length(), 1.0, "a ball stuck in a crowd never squirted clear")
	assert_gt(float(b.vz), 0.0, "the escaped ball did not leave the ground")


const PL_CARD := {
	"acceleration": 92, "sprint_speed": 95, "agility": 88, "balance": 70, "reactions": 90,
	"ball_control": 88, "dribbling": 90, "composure": 80, "crossing": 78, "curve": 76,
	"fk_accuracy": 62, "finishing": 88, "heading_accuracy": 60, "long_shots": 74,
	"long_passing": 66, "short_passing": 80, "shot_power": 80, "volleys": 72,
	"aggression": 55, "interceptions": 40, "positioning": 90, "vision": 82,
	"penalties": 74, "jumping": 62, "stamina": 78, "strength": 60,
	"marking_awareness": 30, "standing_tackle": 34, "sliding_tackle": 30,
	"gk_diving": 12, "gk_handling": 10, "gk_kicking": 14, "gk_positioning": 8, "gk_reflexes": 16,
}

const CB_CARD := {
	"acceleration": 62, "sprint_speed": 66, "agility": 54, "balance": 60, "reactions": 74,
	"ball_control": 62, "dribbling": 56, "composure": 74, "crossing": 48, "curve": 40,
	"fk_accuracy": 32, "finishing": 30, "heading_accuracy": 80, "long_shots": 40,
	"long_passing": 62, "short_passing": 68, "shot_power": 62, "volleys": 34,
	"aggression": 84, "interceptions": 84, "positioning": 76, "vision": 62,
	"penalties": 40, "jumping": 82, "stamina": 76, "strength": 86,
	"marking_awareness": 86, "standing_tackle": 88, "sliding_tackle": 82,
	"gk_diving": 10, "gk_handling": 12, "gk_kicking": 16, "gk_positioning": 9, "gk_reflexes": 11,
}


func test_the_model_ships_its_source_and_every_sub_stat() -> void:
	var book := FCRatings.model()
	assert_false(book.is_empty(), "the ratings model did not load")
	assert_true(str(book.get("source", "")).length() > 0, "the model carries no source")
	assert_eq(FCRatings.sub_stat_keys().size(), 34, "the sub-stat list is not the 34 FC fields")


func test_pace_is_fifty_five_sprint_and_forty_five_acceleration() -> void:
	var face := FCRatings.face_stats(PL_CARD)
	assert_eq(int(face["pace"]), 94, "pace is not the FC sprint/accel blend")
	var flat := PL_CARD.duplicate()
	flat["sprint_speed"] = 80
	flat["acceleration"] = 80
	assert_eq(int(FCRatings.face_stats(flat)["pace"]), 80, "equal sprint and accel did not derive to that value")


func test_every_face_bar_derives_from_the_pinned_weights() -> void:
	var face := FCRatings.face_stats(CB_CARD)
	for name in ["pace", "shooting", "passing", "dribbling", "defending", "physic"]:
		assert_true(face.has(name), "%s has no derivation" % name)
		assert_between(int(face[name]), 1, 99, "%s fell outside a card range" % name)


func test_overall_reads_the_position_not_the_label() -> void:
	var striker := FCRatings.overall(PL_CARD, "ST", 1)
	var centre_back := FCRatings.overall(CB_CARD, "LCB", 1)
	assert_gt(striker, centre_back, "a striker's sheet scored lower than a centre-back's")
	assert_gt(striker, 80, "an elite forward derived under 80")
	assert_gt(centre_back, 74, "a first-choice centre-back derived under 75")


func test_the_same_sheet_reads_differently_in_a_different_role() -> void:
	var as_keeper := FCRatings.overall(PL_CARD, "GK", 1)
	assert_lt(as_keeper, FCRatings.overall(PL_CARD, "ST", 1), "a keeper read the same as a striker")


func test_international_reputation_adds_one_at_four_and_above() -> void:
	var base := FCRatings.overall(CB_CARD, "CB", 1)
	assert_eq(FCRatings.overall(CB_CARD, "CB", 3), base, "reputation paid out below four")
	assert_eq(FCRatings.overall(CB_CARD, "CB", 4), base + 1, "reputation did not pay at four")
	assert_eq(FCRatings.overall(CB_CARD, "CB", 5), base + 1, "reputation paid more than once")


func test_the_keeper_face_bars_are_the_five_glove_stats_plus_pace() -> void:
	var glove := FCRatings.keeper_stats(CB_CARD)
	for key in ["div", "han", "kic", "ref", "spd"]:
		assert_true(glove.has(key), "the keeper card is missing %s" % key)
	assert_eq(int(glove["div"]), int(CB_CARD["gk_diving"]), "diving is not the glove stat")
	assert_eq(int(glove["ref"]), int(CB_CARD["gk_reflexes"]), "reflexes are not the glove stat")
	assert_eq(int(glove["spd"]), int(FCRatings.face_stats(CB_CARD)["pace"]), "keeper speed is not pace")


func test_synthesis_lands_near_the_club_baseline_and_stays_in_range() -> void:
	var strong := FCRatings.synthesize(82.0, "CM", 0)
	var weak := FCRatings.synthesize(64.0, "CM", 0)
	assert_gt(FCRatings.overall(strong, "CM", 1), FCRatings.overall(weak, "CM", 1),
		"a stronger club baseline did not synthesize a stronger card")
	for key in FCRatings.sub_stat_keys():
		assert_between(int(strong.get(key, 0)), 1, 99, "%s synthesized outside a card range" % key)


func test_synthesis_is_deterministic_for_a_given_name_wobble() -> void:
	var a := FCRatings.synthesize(74.0, "RW", 3)
	var b := FCRatings.synthesize(74.0, "RW", 3)
	assert_eq(a, b, "the same baseline and wobble synthesized two different sheets")


func test_a_keeper_synthesis_keeps_the_outfield_bars_low() -> void:
	var keeper := FCRatings.synthesize(74.0, "GK", 0)
	assert_lt(int(keeper["finishing"]), 45, "a synthesized keeper can finish")
	assert_gt(int(keeper["gk_reflexes"]), 60, "a synthesized keeper cannot save")


func test_the_synthesis_profiles_cover_every_position_the_game_uses() -> void:
	var book := FCRatings.model()
	var roles: Dictionary = (book.get("synthesis", {}) as Dictionary).get("roles", {})
	assert_eq(roles.size(), 12, "the synthesis table lost a position")
	for position in ["GK", "CB", "RB", "LB", "CDM", "CM", "CAM", "RM", "LM", "RW", "LW", "ST"]:
		assert_true(roles.has(position), "%s has no synthesis profile" % position)
		var profile: Dictionary = roles[position]
		assert_eq(profile.size(), 34, "%s does not synthesize all 34 stats" % position)


func test_every_role_maps_to_a_position_with_weights() -> void:
	var book := FCRatings.model()
	var table: Dictionary = book.get("role_position", {})
	assert_gt(table.size(), 12, "the role map lost entries")
	for role in table:
		var position := str(table[role])
		var spec: Dictionary = (book.get("positions", {}) as Dictionary).get(position, {})
		assert_false(spec.is_empty(), "%s maps to %s with no weights" % [role, position])
		var total := 0
		for key in spec.get("weights", {}):
			total += int((spec["weights"] as Dictionary)[key])
		assert_eq(total, 100, "%s does not sum to 100" % position)


func test_a_card_never_leaves_the_printable_range() -> void:
	for goal_base in [40.0, 60.0, 78.0, 95.0]:
		var subs := FCRatings.synthesize(goal_base, "ST", 0)
		var card := FCRatings.card(subs, "ST", 5)
		assert_between(int(card["ovr"]), 1, 99, "an overall escaped the printable range")
		for face in card["face"]:
			assert_between(int((card["face"] as Dictionary)[face]), 1, 99,
				"a face bar escaped the printable range")

var P := TestScratch.file("test_attr_view_issue411.cfg")


func after_each() -> void:
	if FileAccess.file_exists(P):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(P))


func _page(mode: String) -> Dictionary:
	var card := FCRatings.synthesize(78.0, "CM", 0)
	return {"role": "CM", "subs": card, "extras": {"international_reputation": 2},
		"ratings_matched": true, "view": mode}


func test_the_outfield_sheet_holds_every_non_glove_sub_stat() -> void:
	var cells := AttrView.flat("CM", FCRatings.synthesize(78.0, "CM", 0))
	var outfield := (FCRatings.sub_stat_keys() as Array).filter(
		func(k): return not str(k).begins_with("gk_"))
	assert_eq(cells.size(), outfield.size(), "the outfield sheet is not the full field set")
	for cell in cells:
		assert_between(int(cell[1]), 1, 99, "a sheet value fell outside a card range")


func test_the_keeper_sheet_shows_the_five_glove_stats_only() -> void:
	var cells := AttrView.flat("GK", FCRatings.synthesize(78.0, "GK", 0))
	assert_eq(cells.size(), 5, "the keeper sheet is not the glove set")


func test_every_sheet_key_has_a_short_label_and_a_title() -> void:
	for key in FCRatings.sub_stat_keys():
		if str(key).begins_with("gk_") and key != "gk_reflexes":
			continue
		assert_true(AttrView.short(str(key)).length() <= 4, "%s has no short label" % key)
		assert_ne(AttrView.title(str(key)), "", "%s has no title" % key)


func cells_in_sheet() -> int:
	return (FCRatings.sub_stat_keys() as Array).filter(
		func(k): return not str(k).begins_with("gk_")).size()


func test_grouped_rows_cover_the_sheet_in_six_bands() -> void:
	var rows := AttrView.rows("ST", FCRatings.synthesize(78.0, "ST", 0))
	assert_eq(rows.size(), 6, "the sheet is not grouped into six bands")
	var total := 0
	for row in rows:
		total += (row["cells"] as Array).size()
	assert_eq(total, cells_in_sheet(), "the grouped bands lost sub-stats")


func test_the_player_page_offers_both_modes_as_a_door() -> void:
	var page := WikiPlayer.page(TestSquad.id_of("ENG-MUN1", "B. Fernandes"), "SIMPLIFIED")
	var items: Array = []
	for door in _doors(page):
		for item in door.get("items", []):
			if str((item as Dictionary).get("id", "")).begins_with("attrs:"):
				items.append(item)
	assert_false(items.is_empty(), "the player page has no view door")
	var ids := items.map(func(d): return str(d["id"]))
	assert_true(ids.has("attrs:SIMPLIFIED"), "the page cannot go back to Simplified")
	assert_true(ids.has("attrs:FULL"), "the page cannot open the Full sheet")


func test_the_simplified_page_shows_face_bars_and_no_grid() -> void:
	var page := WikiPlayer.page(TestSquad.id_of("ENG-MUN1", "B. Fernandes"), "SIMPLIFIED")
	assert_eq(_kinds(page).count("bars"), 1, "Simplified lost its face bars")
	assert_eq(_kinds(page).count("grid"), 0, "Simplified opened the full sheet")
	assert_true(_bars_of(page) > 0, "the face bars carry no value")


func test_the_full_page_replaces_the_bars_with_the_sub_stat_grid() -> void:
	var page := WikiPlayer.page(TestSquad.id_of("ENG-MUN1", "B. Fernandes"), "FULL")
	assert_eq(_kinds(page).count("bars"), 0, "Full kept the face bars")
	assert_eq(_kinds(page).count("grid"), 1, "Full did not open the sub-stat grid")
	var grid: Dictionary = _first(page, "grid")
	assert_eq((grid.get("groups", []) as Array).size(), 6, "the grid is not the six bands")
	assert_true(int(grid.get("cols", 0)) >= 2, "the grid is not multi-column")


func test_the_simplified_page_reads_the_shared_face_bar_spec() -> void:
	var page := WikiPlayer.page(TestSquad.id_of("ENG-MUN1", "B. Fernandes"), "SIMPLIFIED")
	var bars: Array = _first(page, "bars").get("items", [])
	assert_eq(bars.map(func(b): return str(b[0])), AttrView.FACE_TITLES,
		"the outfield face bars left the shared spec")
	for bar in bars:
		assert_true(float(bar[1]) >= 0.0 and float(bar[1]) <= 1.0,
			"a face bar fell outside its band")


func test_the_keeper_page_shows_the_five_glove_bars() -> void:
	var keeper := _keeper_id("ENG-MUN1")
	assert_ne(keeper, "", "the club squad has no keeper to open")
	var page := WikiPlayer.page(keeper, "SIMPLIFIED")
	var bars: Array = _first(page, "bars").get("items", [])
	assert_eq(bars.map(func(b): return str(b[0])), AttrView.GLOVE_TITLES,
		"the keeper bars left the shared spec")


func test_the_page_bars_and_the_squad_columns_share_one_reading() -> void:
	var p := PLRepositoryPlayers.shared().player(TestSquad.id_of("ENG-MUN1", "B. Fernandes"))
	var values := AttrView.face_values(p)
	var bars := AttrView.face_bars(p)
	assert_eq(bars.size(), values.size(), "the bars and the squad row read different specs")
	for i in range(bars.size()):
		assert_almost_eq(float(bars[i][1]), float(values[i]) / 100.0, 0.0001,
			"the page bar and the squad column disagree")
	assert_eq(WikiTeamRoster.bars(p), values, "the squad row stopped reading the shared spec")


func test_the_squad_table_uses_the_default_columns_without_a_face_door() -> void:
	WikiSquadColumns.reset()
	var simple := _squad_head(WikiTeam.page("ENG-MUN1"), "SIMPLIFIED")
	var full := _squad_head(WikiTeam.page("ENG-MUN1"), "FULL")
	assert_eq(simple, ["#", "PLAYER", "POS", "NAT", "AGE", "OVR", "AVG 5"],
		"the snapshot squad table lost a default column")
	assert_eq(full, simple, "the club squad still swapped columns for a reading mode")


func test_the_keeper_squad_row_does_not_invent_a_face_bar() -> void:
	var page := WikiTeam.page("ENG-MUN1")
	assert_true(page.has("blocks"), "the club page did not build")
	var bars := WikiTeamRoster.bars({"role": "GK", "gk": {"div": 80, "han": 78, "kic": 70, "ref": 84, "spd": 60}})
	assert_eq(int(bars[0]), 80, "the keeper row lost diving")
	assert_eq(int(bars[5]), 0, "a keeper row invented a physical bar")


func _kinds(page: Dictionary) -> Array:
	return (page.get("blocks", []) as Array).map(func(b): return str(b.get("k", "")))


func _doors(page: Dictionary) -> Array:
	return (page.get("blocks", []) as Array).filter(func(b): return str(b.get("k", "")) == "door")


func _first(page: Dictionary, kind: String) -> Dictionary:
	for block in page.get("blocks", []):
		if str(block.get("k", "")) == kind:
			return block
	return {}


func _bars_of(page: Dictionary) -> int:
	var bars := _first(page, "bars")
	return (bars.get("items", []) as Array).size()


func _keeper_id(club_id: String) -> String:
	for p in PLRepositoryPlayers.shared().squad(club_id):
		if str(p.get("role", "")) == "GK":
			return str(p.get("id", ""))
	return ""


func _squad_head(page: Dictionary, _mode: String = "SIMPLIFIED") -> Array:
	for block in page.get("blocks", []):
		if str(block.get("k", "")) != "table":
			continue
		if bool((block as Dictionary).get("squad_table", false)):
			return block["cols"] as Array
	return []


func test_the_match_card_keeps_its_box_in_both_modes() -> void:
	var card := HudPlayerCard.new(Color.BLACK, Color.GOLD, Color.WHITE, Color.GRAY)
	for vp in [Vector2(1600, 900), Vector2(913, 411)]:
		card.mode = "SIMPLIFIED"
		var simple := card.rect_for(vp)
		card.mode = "FULL"
		var full := card.rect_for(vp)
		assert_eq(simple, full, "the card changed size when the reading changed at %s" % vp)
		assert_false(full.intersects(HudStatsPage.rect(vp)), "the card covers the stats at %s" % vp)
		assert_false(full.intersects(HudLayout.commentary_rect(vp)), "the card covers the ticker at %s" % vp)


func test_the_match_card_door_sits_inside_its_own_box() -> void:
	var card := HudPlayerCard.new(Color.BLACK, Color.GOLD, Color.WHITE, Color.GRAY)
	for vp in [Vector2(1600, 900), Vector2(913, 411), Vector2(800, 360)]:
		var box := card.rect_for(vp)
		var door: Rect2 = card.attrs_rect(vp)
		var profile: Rect2 = card.profile_rect(vp)
		if box.size.y <= 0.0:
			assert_eq(door, Rect2(), "a hidden card reported an attribute door at %s" % vp)
			assert_eq(profile, Rect2(), "a hidden card reported a profile door at %s" % vp)
			continue
		assert_true(box.encloses(door), "the attribute door left the card at %s" % vp)
		assert_true(box.encloses(profile), "the profile door left the card at %s" % vp)
		assert_false(door.intersects(profile), "the two doors overlap at %s" % vp)

func _subs(finishing: int, long_shots: int, power: int, short_passing: int = 60,
		vision: int = 60) -> Dictionary:
	var out := {}
	for key in FCRatings.sub_stat_keys():
		out[str(key)] = 55
	out["finishing"] = finishing
	out["long_shots"] = long_shots
	out["shot_power"] = power
	out["short_passing"] = short_passing
	out["vision"] = vision
	return out


func test_the_face_blend_matches_the_pinned_card_weights() -> void:
	var subs := FCRatings.synthesize(78.0, "ST", 0)
	var blended := LiveAttrs.face_blend(subs)
	var card := FCRatings.face_stats(subs)
	assert_eq(int(blended["pac"]), int(card["pace"]), "the live pace blend drifted from the card")
	assert_eq(int(blended["sho"]), int(card["shooting"]), "the live shooting blend drifted")
	assert_eq(int(blended["pas"]), int(card["passing"]), "the live passing blend drifted")
	assert_eq(int(blended["dri"]), int(card["dribbling"]), "the live dribbling blend drifted")
	assert_eq(int(blended["def"]), int(card["defending"]), "the live defending blend drifted")
	assert_eq(int(blended["phy"]), int(card["physic"]), "the live physical blend drifted")


func test_a_player_carries_his_sub_stat_sheet() -> void:
	var p := _player(1, 0, Vector2(50.0, 34.0))
	assert_gt(p.subs.size(), 0, "the watched player lost his sub-stat sheet")
	assert_eq(p.subs.size(), FCRatings.sub_stat_keys().size(),
		"the watched player does not carry all 34 sub-stats")


func test_the_snapshot_round_trips_the_sub_stat_sheet() -> void:
	var p := _player(1, 0, Vector2(50.0, 34.0))
	p.attr = LiveAttrs.face_blend(p.subs)
	var snap := p.snapshot()
	var restored_subs: Dictionary = snap["subs"]
	var restored_attr: Dictionary = snap["attr"]
	assert_eq(restored_subs.size(), p.subs.size(),
		"the restored player lost his sub-stat sheet")
	assert_eq(int(restored_attr["sho"]), int(p.attr["sho"]),
		"the restored face bar drifted from the sub-stat blend")


func test_a_deeper_finisher_reads_higher_shot_quality() -> void:
	var sharp := _subs(90, 70, 85)
	var blunt := _subs(40, 40, 55)
	assert_gt(LiveAttrs.finishing_skill(sharp), LiveAttrs.finishing_skill(blunt),
		"a better finisher did not read a higher shooting blend")
	assert_gt(LiveAttrs.long_shot_skill(_subs(50, 92, 88)),
		LiveAttrs.long_shot_skill(_subs(85, 40, 60)),
		"the long-shot blend does not reward long shots")


func test_the_specialist_multiplier_is_team_centered_and_bounded() -> void:
	assert_almost_eq(LiveAttrs.specialist_multiplier(70.0, 70.0), 1.0, 0.0001,
		"a team-average finisher is not priced at par")
	var high := LiveAttrs.specialist_multiplier(100.0, 40.0)
	var low := LiveAttrs.specialist_multiplier(20.0, 80.0)
	assert_lte(high, LiveAttrs.SPECIALIST_MAX + 0.0001, "the specialist ceiling was breached")
	assert_gte(low, LiveAttrs.SPECIALIST_MIN - 0.0001, "the specialist floor was breached")
	assert_gt(high, 1.0, "an elite finisher earned no premium")
	assert_lt(low, 1.0, "a weak finisher earned no discount")


func test_the_specialist_multiplier_prices_a_real_shot() -> void:
	var p := _stub(_subs(90, 70, 85))
	var mean := 65.0
	var factor := MatchPricingSheet.specialist_factor(p, mean)
	var expected := LiveAttrs.specialist_multiplier(Attrs.shooting_skill(p), mean)
	assert_almost_eq(factor, expected,
		0.001, "the shot did not carry the shooter's specialist factor")


func test_the_close_long_gate_switches_the_read_skill() -> void:
	var p := _stub(_subs(92, 35, 60))
	var close: float = MatchAIShots.read_skill(p, 12.0)
	var far: float = MatchAIShots.read_skill(p, 22.0)
	assert_almost_eq(close, Attrs.shooting_skill(p), 0.001,
		"a close chance did not read the finishing skill")
	assert_almost_eq(far, Attrs.long_shot_skill(p), 0.001,
		"a long chance did not read the long-shot skill")


func test_escape_and_pressure_helpers_follow_the_sheet() -> void:
	var sharp := _subs(50, 40, 50, 92, 90)
	var blunt := _subs(50, 40, 50, 30, 25)
	assert_gt(Attrs.escape_pass_skill(_stub(sharp)), Attrs.escape_pass_skill(_stub(blunt)),
		"a composed passer did not read a higher escape skill")
	assert_gt(LiveAttrs.escape_pass_skill(sharp), LiveAttrs.escape_pass_skill(blunt),
		"the escape blend does not reward passing and vision")


class _P:
	var attr := {}
	var subs := {}
	func _init(a: Dictionary, s: Dictionary) -> void:
		attr = a
		subs = s


func _stub(subs: Dictionary) -> _P:
	return _P.new(LiveAttrs.face_blend(subs), subs)


func test_a_blended_shot_sprays_wider_than_a_clean_one() -> void:
	var blunt := _stub(_subs(20, 20, 25))
	var clean := _stub(_subs(95, 90, 92))
	assert_gt(Attrs.shot_sigma_deg(blunt, 18.0, 0.0), Attrs.shot_sigma_deg(clean, 18.0, 0.0),
		"a clean finisher's shot cone is not tighter")

func before_all() -> void:
	PLDatabase.cache_dir = TestScratch.dir("cache_attributes")
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	AttrLiveConstraints.assert_on_breach = false
	AttrLiveConstraints.enabled = true
	AttrLiveConstraints.clear()


func after_all() -> void:
	AttrLiveConstraints.enabled = false
	AttrLiveConstraints.assert_on_breach = false
	AttrLiveConstraints.clear()
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		if not out.has(str(item.get("id", ""))):
			out.append(str(item.get("id", "")))
	return out


func _json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


func _record(subs: Dictionary) -> Dictionary:
	var dist := 12.0
	var shooter := 70.0
	var mean := 63.0
	return {
		"scope": "blend", "subs": subs, "face": LiveAttrs.face_blend(subs),
		"has_subs": true, "shooter": shooter, "mean": mean,
		"mult": LiveAttrs.specialist_multiplier(shooter, mean), "dist": dist,
		"skill": AttrLiveConstraints.gate_skill(subs, dist),
	}


func test_the_registry_reads_four_predicates() -> void:
	var counts := AttrLiveConstraints.registry_counts()
	assert_eq(int(counts["total"]), 4, "the registry should hold four predicates")
	assert_eq(int(counts["checked"]), 4, "all four predicates carry a tier")
	assert_eq(int(counts["deferred"]), 0, "no live-attrs predicate is deferred")
	assert_eq(AttrLiveConstraints.checked_ids().size(), 4, "the oracle check list drifted")


func test_a_clean_record_passes_every_scope() -> void:
	var rec := _record(AttrLiveConstraints.SAMPLE_SUBS)
	for scope in AttrLiveConstraints.SCOPES:
		rec["scope"] = scope
		var report := AttrLiveConstraints.audit_record(rec)
		assert_true(bool(report.get("ok", false)),
			"a clean %s record reported %s" % [scope, JSON.stringify(_ids(report))])


func test_the_gate_splits_at_sixteen_metres() -> void:
	var subs := AttrLiveConstraints.SAMPLE_SUBS
	assert_almost_eq(AttrLiveConstraints.gate_skill(subs, 15.9),
		LiveAttrs.finishing_skill(subs), 0.0001, "a close chance read the long blend")
	assert_almost_eq(AttrLiveConstraints.gate_skill(subs, 16.0),
		LiveAttrs.long_shot_skill(subs), 0.0001, "a 16 m chance read the finishing blend")


func test_the_oracle_flags_each_bad_shape() -> void:
	assert_false(bool(AttrLiveConstraints.audit("moon", {})["ok"]),
		"an unknown scope was accepted")
	var drifted := _record(AttrLiveConstraints.SAMPLE_SUBS)
	drifted["face"] = (drifted["face"] as Dictionary).duplicate()
	drifted["face"]["sho"] = int(drifted["face"]["sho"]) + 6
	assert_false(bool(AttrLiveConstraints.audit("blend", drifted)["ok"]),
		"a drifted face bar was accepted")
	var escaped := _record(AttrLiveConstraints.SAMPLE_SUBS)
	escaped["face"] = (escaped["face"] as Dictionary).duplicate()
	escaped["face"]["phy"] = 99
	assert_false(bool(AttrLiveConstraints.audit("bounds", escaped)["ok"]),
		"a bar outside its envelope was accepted")
	assert_false(bool(AttrLiveConstraints.audit("specialist", {
		"shooter": 70.0, "mean": 70.0, "mult": 1.20})["ok"]),
		"a specialist multiplier out of band was accepted")
	assert_false(bool(AttrLiveConstraints.audit("gate", {
		"subs": AttrLiveConstraints.SAMPLE_SUBS, "dist": 18.0, "skill": 20.0})["ok"]),
		"a long chance reading the wrong blend was accepted")


func test_every_tiered_plant_is_driven_and_caught() -> void:
	for raw in _json("data/live_attrs_plants.json").get("plants", []):
		var plant: Dictionary = raw
		var overrides: Dictionary = TestPlants.overrides(plant).duplicate(true)
		overrides["scope"] = str(plant.get("scope", "blend"))
		var tripped := _ids(AttrLiveConstraints.audit_record(
			AttrLiveConstraints.from_overrides(overrides)))
		if bool(plant.get("miss", false)):
			assert_true(tripped.is_empty(), "the control plant %s was caught: %s"
				% [str(plant.get("name", "")), JSON.stringify(tripped)])
			continue
		for raw_id in TestPlants.expected(plant):
			assert_true(tripped.has(str(raw_id)), "plant %s slipped past %s: %s"
				% [str(plant.get("name", "")), str(raw_id), JSON.stringify(tripped)])


func test_a_seeded_sheet_fuzz_stays_clean() -> void:
	var rng := RandomNumberGenerator.new()
	var keys := FCRatings.sub_stat_keys()
	for i in range(64):
		rng.seed = 4400 + i
		var subs := {}
		for key in keys:
			subs[str(key)] = rng.randi_range(25, 92)
		var rec := _record(subs)
		for scope in AttrLiveConstraints.SCOPES:
			rec["scope"] = scope
			var report := AttrLiveConstraints.audit_record(rec)
			assert_true(bool(report.get("ok", false)),
				"seed %d failed %s: %s" % [4400 + i, scope, JSON.stringify(_ids(report))])



func _radar_seed() -> void:
	PLDatabase.close()
	PLDatabase.invalidate_caches()
	PlayerRoster.forget()
	StatRadar.shared().invalidate()
	PLDatabase.rows("SELECT 1;")


func _radar_open_copy(name: String) -> String:
	var folder := TestScratch.new_dir("wiki_radar_%s" % name)
	var path := folder.path_join("world.sqlite")
	var out := FileAccess.open(path, FileAccess.WRITE)
	out.store_buffer(FileAccess.get_file_as_bytes("res://data/pl_seed.sqlite"))
	out.close()
	assert_true(PLDatabase.open_path(path), "%s did not open" % name)
	PlayerRoster.forget()
	StatRadar.shared().invalidate()
	return path


func _radar_first(page: Dictionary, kind: String) -> Dictionary:
	for raw in page.get("blocks", []):
		var block: Dictionary = raw
		if str(block.get("k", "")) == kind:
			return block
	return {}


func _radar_all(page: Dictionary, kind: String) -> Array:
	var out: Array = []
	for raw in page.get("blocks", []):
		if str((raw as Dictionary).get("k", "")) == kind:
			out.append(raw)
	return out


func _radar_door_ids(page: Dictionary) -> Array:
	var out: Array = []
	for raw in _radar_all(page, "door"):
		for item in (raw as Dictionary).get("items", []):
			out.append(str((item as Dictionary).get("id", "")))
	return out


func _radar_legend(page: Dictionary) -> Array:
	var out: Array = []
	for raw in _radar_first(page, "radar").get("legend", []):
		out.append(str((raw as Dictionary).get("label", "")))
	return out


func _radar_polygon_ids(page: Dictionary) -> Array:
	var out: Array = []
	for raw in _radar_first(page, "radar").get("polygons", []):
		out.append(str((raw as Dictionary).get("id", "")))
	return out


func _radar_assert_close(got: Array, want: Array, label: String) -> void:
	assert_eq(got.size(), want.size(), "%s: axis count drifted" % label)
	for i in range(mini(got.size(), want.size())):
		assert_almost_eq(float(got[i]), float(want[i]), 0.0001,
			"%s: axis %d drifted" % [label, i])




func test_the_radar_block_sits_in_attributes_for_both_roles_and_modes() -> void:
	_radar_seed()
	var outfield := TestSquad.id_of("ENG-MUN1", "B. Fernandes")
	var keeper := TestSquad.id_of("ENG-MUN1", "S. Lammens")
	var state := WikiRadarState.new()
	var page := WikiPlayer.page(outfield, "SIMPLIFIED", state)
	var radar := _radar_first(page, "radar")
	assert_false(radar.is_empty(), "the player page lost its radar block")
	assert_eq(str(radar.get("lane", "")), "radar", "the radar left the radar lane")
	assert_eq(str(radar.get("mode", "")), StatRadar.FACE, "the radar did not open on FACE")
	assert_eq(radar.get("labels", []), AttrDefs.FACE_HEADS, "the outfield face labels drifted")
	assert_eq((radar.get("values", []) as Array).size(), 6, "an outfield radar lost an axis")
	var profile := StatRadar.shared().profile(outfield, StatRadar.FACE)
	_radar_assert_close(radar.get("values", []), profile.get("values", []), "you face")
	assert_eq(_radar_polygon_ids(page), ["you"], "the default radar drew an overlay")
	assert_eq(_radar_legend(page), ["YOU"], "the default legend listed another polygon")
	var kinds := (page.get("blocks", []) as Array).map(func(b): return str(b.get("k", "")))
	var radar_at := kinds.find("radar")
	assert_gt(radar_at, kinds.find("section"), "the radar came before the ATTRIBUTES head")
	assert_lt(radar_at, kinds.find("bars"), "the radar came after the bars")
	state.mode = WikiRadarState.GROUPS
	var grouped := _radar_first(WikiPlayer.page(outfield, "SIMPLIFIED", state), "radar")
	var group_labels: Array = []
	for group in AttrDefs.GROUPS:
		group_labels.append(str((group as Array)[0]))
	assert_eq(grouped.get("labels", []), group_labels, "the outfield group labels drifted")
	assert_eq(str(grouped.get("mode", "")), StatRadar.GROUPS, "the group mode drifted")
	assert_eq((grouped.get("values", []) as Array).size(), 6, "the group radar lost an axis")
	var keeper_page := WikiPlayer.page(keeper, "SIMPLIFIED", WikiRadarState.new())
	var keeper_radar := _radar_first(keeper_page, "radar")
	assert_eq(keeper_radar.get("labels", []), AttrDefs.GLOVE_LABELS,
		"the keeper face labels drifted")
	assert_eq((keeper_radar.get("values", []) as Array).size(), 5,
		"a keeper radar carried six axes")
	state.mode = WikiRadarState.GROUPS
	var keeper_groups := _radar_first(WikiPlayer.page(keeper, "SIMPLIFIED", state), "radar")
	assert_eq(keeper_groups.get("labels", []), AttrDefs.KEEPER_GROUP_LABELS,
		"the keeper group labels drifted")
	assert_eq((keeper_groups.get("values", []) as Array).size(), 5,
		"a keeper group radar carried six axes")
	var full := WikiPlayer.page(outfield, "FULL", WikiRadarState.new())
	assert_false(_radar_first(full, "radar").is_empty(), "the FULL view lost its radar")
	assert_gt((full.get("blocks", []) as Array).map(func(b): return str(b.get("k", ""))).find("radar"),
		(full.get("blocks", []) as Array).map(func(b): return str(b.get("k", ""))).find("section"),
		"the FULL radar came before the attributes head")


func test_radar_axis_math_and_polygon_painting() -> void:
	_radar_seed()
	var outfield := TestSquad.id_of("ENG-MUN1", "B. Fernandes")
	var centre := Vector2(40.0, 60.0)
	var top := WikiRowRadar._vertex(centre, 100.0, 0, 6, 100.0)
	assert_true(top.is_equal_approx(centre + Vector2(0.0, -100.0)), "axis 0 is not at 12 o'clock")
	var right := WikiRowRadar._vertex(Vector2.ZERO, 100.0, 1, 6, 100.0)
	assert_true(right.is_equal_approx(Vector2(86.6025, -50.0)), "axis 1 drifted from the clockwise angle")
	var half := WikiRowRadar._vertex(Vector2.ZERO, 100.0, 0, 6, 50.0)
	assert_true(half.is_equal_approx(Vector2(0.0, -50.0)), "a half value did not halve the radius")
	assert_true(WikiRowRadar._vertex(Vector2.ZERO, 100.0, 0, 5, 0.0).is_equal_approx(Vector2.ZERO),
		"a zero value did not collapse to the centre")
	assert_true(WikiRowRadar._vertex(Vector2.ZERO, 100.0, 0, 5, 140.0).is_equal_approx(
		Vector2(0.0, -100.0)), "an oversized value passed the outer ring")
	var page := WikiPlayer.page(outfield, "SIMPLIFIED", WikiRadarState.new())
	var block := _radar_first(page, "radar")
	var row := WikiRow.new()
	add_child(row)
	row.size = Vector2(360.0, 320.0)
	row.show_row(block, false, page["palette"])
	var fill := row.get_node_or_null("Polyyou") as Polygon2D
	assert_not_null(fill, "the radar painted no viewed polygon")
	assert_eq(fill.polygon.size(), 6, "the viewed polygon lost an edge")
	var radius: float = clampf(minf((360.0 - 128.0) * 0.5, (320.0 - 64.0) * 0.5), 60.0, 120.0)
	var values: Array = block.get("values", [])
	assert_true(fill.polygon[0].is_equal_approx(
		WikiRowRadar._vertex(Vector2(180.0, 160.0), radius, 0, 6, float(values[0]))),
		"the first vertex left the radius formula")
	assert_almost_eq(fill.color.a, 0.28, 0.001, "the viewed fill lost its alpha")
	for i in range(6):
		assert_not_null(row.get_node_or_null("Edgeyou_%d" % i), "a viewed outline edge is missing")
		assert_not_null(row.get_node_or_null("Dotyou_%d" % i), "a viewed vertex marker is missing")
	for ring in range(1, 5):
		assert_not_null(row.get_node_or_null("Ring%d_0" % ring), "a guide ring is missing")
	assert_not_null(row.get_node_or_null("Spoke0"), "a spoke is missing")
	var name_label := row.get_node_or_null("AxisName0") as Label
	var value_label := row.get_node_or_null("AxisValue0") as Label
	assert_not_null(name_label, "the first axis lost its name label")
	assert_not_null(value_label, "the first axis lost its value label")
	var rounded := FCRatings.half_up(float(values[0]))
	assert_eq(value_label.text, str(rounded), "the axis value is not half-up rounded")
	assert_eq(name_label.text, str(AttrDefs.FACE_HEADS[0]), "the axis name drifted")
	assert_true(name_label.get_theme_color("font_color").is_equal_approx(UiTheme.color(&"soft")),
		"the axis name left the soft ink")
	assert_true(value_label.get_theme_color("font_color").is_equal_approx(
		WikiRowPaint.band_colour(rounded)), "the axis value left its rating band")
	row.queue_free()


func test_overlays_layer_and_legend_lists_only_active_polygons() -> void:
	_radar_seed()
	var outfield := TestSquad.id_of("ENG-MUN1", "B. Fernandes")
	var other := TestSquad.id_of("ENG-MUN1", "Casemiro")
	var state := WikiRadarState.new()
	state.squad = true
	state.league = true
	state.compare_id = other
	var page := WikiPlayer.page(outfield, "SIMPLIFIED", state)
	var ids := _radar_polygon_ids(page)
	assert_eq(ids, ["you", "squad", "league", "compare"], "the overlay order drifted")
	var legend := _radar_legend(page)
	assert_eq(legend, ["YOU", "SQUAD AVG", "LEAGUE AVG", "vs CASEMIRO"],
		"the legend did not list the active polygons")
	var radar := _radar_first(page, "radar")
	var polygons: Array = radar.get("polygons", [])
	var by_id := {}
	for raw in polygons:
		by_id[str((raw as Dictionary).get("id", ""))] = (raw as Dictionary).get("values", [])
	_radar_assert_close(by_id["squad"], StatRadar.shared().squad_average("ENG-MUN1", "CM",
		StatRadar.FACE).get("values", []), "squad overlay")
	_radar_assert_close(by_id["league"], StatRadar.shared().league_average("PL", "CM",
		StatRadar.FACE).get("values", []), "league overlay")
	_radar_assert_close(by_id["compare"], StatRadar.shared().profile(other, StatRadar.FACE,
		"CM").get("values", []), "compare overlay")
	var row := WikiRow.new()
	add_child(row)
	row.size = Vector2(360.0, 320.0)
	row.show_row(radar, false, page["palette"])
	for id in ["league", "squad", "compare", "you"]:
		assert_not_null(row.get_node_or_null("Poly" + id), "the %s polygon was not painted" % id)
		assert_not_null(row.get_node_or_null("Edge%s_0" % id), "the %s outline is missing" % id)
		assert_not_null(row.get_node_or_null("Dot%s_0" % id), "the %s vertex marker is missing" % id)
	var children := row.get_children()
	var index_league: int = children.find(row.get_node("Polyleague"))
	var index_squad: int = children.find(row.get_node("Polysquad"))
	var index_compare: int = children.find(row.get_node("Polycompare"))
	var index_you: int = children.find(row.get_node("Polyyou"))
	assert_true(index_league < index_squad and index_squad < index_compare
		and index_compare < index_you, "the polygons did not layer back to front")
	assert_almost_eq((row.get_node("Polyleague") as Polygon2D).color.a, 0.12, 0.001,
		"the league fill lost its alpha")
	assert_almost_eq((row.get_node("Polycompare") as Polygon2D).color.a, 0.16, 0.001,
		"the compare fill lost its alpha")
	row.queue_free()
	var legend_block := _radar_first(page, "radarlegend")
	assert_false(legend_block.is_empty(), "the page lost its legend row")
	var legend_row := WikiRow.new()
	add_child(legend_row)
	legend_row.size = Vector2(300.0, 24.0)
	legend_row.show_row(legend_block, false, page["palette"])
	for id in ["you", "squad", "league", "compare"]:
		assert_not_null(legend_row.get_node_or_null("Swatch" + id),
			"the legend lost its %s swatch" % id)
		assert_not_null(legend_row.get_node_or_null("Legend" + id),
			"the legend lost its %s label" % id)
	var compare_label := legend_row.get_node("Legendcompare") as Label
	assert_eq(compare_label.text, "vs CASEMIRO", "the compare legend label drifted")
	legend_row.queue_free()
	state.compare_id = ""
	var cleared := WikiPlayer.page(outfield, "SIMPLIFIED", state)
	assert_eq(_radar_polygon_ids(cleared), ["you", "squad", "league"],
		"clearing the compare kept its polygon")
	assert_eq(_radar_legend(cleared), ["YOU", "SQUAD AVG", "LEAGUE AVG"],
		"clearing the compare kept its legend entry")


func test_cross_role_compare_keeps_the_viewed_axes() -> void:
	_radar_seed()
	var outfield := TestSquad.id_of("ENG-MUN1", "B. Fernandes")
	var keeper := TestSquad.id_of("ENG-MUN1", "S. Lammens")
	var state := WikiRadarState.new()
	state.compare_id = keeper
	var page := WikiPlayer.page(outfield, "SIMPLIFIED", state)
	var radar := _radar_first(page, "radar")
	assert_eq((radar.get("labels", []) as Array).size(), 6,
		"an outfield viewer lost his six axes")
	for raw in radar.get("polygons", []):
		var polygon: Dictionary = raw
		if str(polygon.get("id", "")) == "compare":
			assert_eq((polygon.get("values", []) as Array).size(), 6,
				"the keeper comparison did not take six outfield values")
	var keeper_state := WikiRadarState.new()
	keeper_state.compare_id = outfield
	var keeper_page := WikiPlayer.page(keeper, "SIMPLIFIED", keeper_state)
	var keeper_radar := _radar_first(keeper_page, "radar")
	assert_eq((keeper_radar.get("labels", []) as Array).size(), 5,
		"a keeper viewer lost his five axes")
	for raw in keeper_radar.get("polygons", []):
		var polygon: Dictionary = raw
		if str(polygon.get("id", "")) == "compare":
			assert_eq((polygon.get("values", []) as Array).size(), 5,
				"the outfield comparison did not take five keeper values")
	assert_eq(_radar_legend(keeper_page), ["YOU", "vs B. FERNANDES"],
		"the cross-role legend drifted")


func test_free_agents_omit_average_toggles_and_keep_compare() -> void:
	_radar_seed()
	var outfield := TestSquad.id_of("ENG-MUN1", "B. Fernandes")
	var other := TestSquad.id_of("ENG-MUN1", "Casemiro")
	_radar_open_copy("free_agent")
	assert_true(PLDatabase.execute(
		"UPDATE player SET club_id = '' WHERE id IN (?, ?);", [outfield, other]),
		"the fixture could not free the agents")
	StatRadar.shared().invalidate()
	var state := WikiRadarState.new()
	state.squad = true
	state.league = true
	state.compare_id = other
	var page := WikiPlayer.page(outfield, "SIMPLIFIED", state)
	var doors := _radar_door_ids(page)
	assert_false(doors.has("radar:SQUAD"), "a free agent kept the squad toggle")
	assert_false(doors.has("radar:LEAGUE"), "a free agent kept the league toggle")
	assert_true(doors.has("radar:COMPARE"), "a free agent lost the compare door")
	assert_eq(_radar_polygon_ids(page), ["you", "compare"],
		"a free agent drew a squad or league overlay")
	assert_eq(_radar_legend(page), ["YOU", "vs CASEMIRO"],
		"a free agent's legend listed an unavailable averaging polygon")

	_radar_seed()


func test_only_one_compare_door_shows_when_a_comparison_is_active() -> void:
	_radar_seed()
	var outfield := TestSquad.id_of("ENG-MUN1", "B. Fernandes")
	var other := TestSquad.id_of("ENG-MUN1", "Casemiro")
	var state := WikiRadarState.new()
	state.compare_id = other
	var page := WikiPlayer.page(outfield, "SIMPLIFIED", state)
	var compare_doors := 0
	var compare_labels := 0
	var action_ids: Array = []
	for raw in _radar_all(page, "door"):
		for raw_item in (raw as Dictionary).get("items", []):
			var item: Dictionary = raw_item
			var id := str(item.get("id", ""))
			if id == "radar:COMPARE":
				compare_doors += 1
			if str(item.get("text", "")) == "COMPARE: CASEMIRO":
				compare_labels += 1
			if id == "radar:SQUAD" or id == "radar:LEAGUE":
				action_ids.append(id)
	assert_eq(compare_doors, 1, "the active comparison showed more than one compare door")
	assert_eq(compare_labels, 1, "the active comparison repeated the compare label")
	assert_eq(action_ids, ["radar:SQUAD", "radar:LEAGUE"],
		"the action row lost its overlay toggles or kept a duplicate compare button")
	state.compare_id = ""
	var cleared := WikiPlayer.page(outfield, "SIMPLIFIED", state)
	var cleared_doors := 0
	var cleared_play_doors := 0
	for raw in _radar_all(cleared, "door"):
		for raw_item in (raw as Dictionary).get("items", []):
			var item: Dictionary = raw_item
			if str(item.get("id", "")) == "radar:COMPARE":
				cleared_doors += 1
			if str(item.get("text", "")) == "COMPARE PLAYER":
				cleared_play_doors += 1
	assert_eq(cleared_doors, 1, "the cleared page did not show one compare door")
	assert_eq(cleared_play_doors, 1, "the cleared page did not show one COMPARE PLAYER label")
	_radar_seed()


func test_layout_splits_lanes_on_wide_screens_and_stacks_narrow() -> void:
	_radar_seed()
	var outfield := TestSquad.id_of("ENG-MUN1", "B. Fernandes")
	var state := WikiRadarState.new()
	state.squad = true
	var page := WikiPlayer.page(outfield, "SIMPLIFIED", state)
	var wide := WikiBodyLayout.build(page["blocks"], 1552.0, false, false)
	var radar_row := _radar_built_row(wide, "radar")
	var bar_row := _radar_built_row(wide, "bar")
	var legend_row := _radar_built_row(wide, "radarlegend")
	assert_false(radar_row.is_empty(), "the wide page lost its radar row")
	var radar_rect: Rect2 = radar_row["rect"]
	assert_almost_eq(radar_rect.size.x, clampf(1552.0 * 0.36, 320.0, 420.0), 0.01,
		"the wide radar lane width drifted")
	assert_almost_eq((radar_row["rect"] as Rect2).size.y, 320.0, 0.01,
		"the wide radar lane height drifted")
	assert_almost_eq((bar_row["rect"] as Rect2).position.x,
		clampf(1552.0 * 0.36, 320.0, 420.0) + 12.0, 0.01,
		"the body lane did not sit beside the radar lane")
	assert_almost_eq((bar_row["rect"] as Rect2).size.x,
		1552.0 - clampf(1552.0 * 0.36, 320.0, 420.0) - 12.0, 0.01,
		"the body lane lost its width")
	assert_almost_eq((legend_row["rect"] as Rect2).position.x, 0.0, 0.01,
		"the legend left the radar lane")
	var medium := WikiBodyLayout.build(page["blocks"], 900.0, false, false)
	var radar_medium := _radar_built_row(medium, "radar")
	var bar_medium := _radar_built_row(medium, "bar")
	assert_almost_eq((radar_medium["rect"] as Rect2).size.x, 324.0, 0.01,
		"the 900-unit radar lane drifted")
	assert_almost_eq((bar_medium["rect"] as Rect2).position.x, 336.0, 0.01,
		"the 900-unit body lane drifted")
	assert_gte((bar_medium["rect"] as Rect2).size.x, 460.0, "the body lane fell under 460 units")
	for width in [899.0, 363.0]:
		var stacked := WikiBodyLayout.build(page["blocks"], width, false, false)
		var radar_stack := _radar_built_row(stacked, "radar")
		var bar_stack := _radar_built_row(stacked, "bar")
		assert_almost_eq((radar_stack["rect"] as Rect2).size.x, width, 0.01,
			"the stacked radar did not fill the width at %s" % width)
		assert_almost_eq((radar_stack["rect"] as Rect2).size.y, 300.0, 0.01,
			"the stacked radar height drifted at %s" % width)
		assert_gt((bar_stack["rect"] as Rect2).position.y,
			(radar_stack["rect"] as Rect2).end.y, "the bars did not stack under the radar")
		assert_almost_eq((bar_stack["rect"] as Rect2).position.x, 0.0, 0.01,
			"the stacked bars left the left edge")
	var full := WikiPlayer.page(outfield, "FULL", WikiRadarState.new())
	var full_wide := WikiBodyLayout.build(full["blocks"], 1552.0, false, false)
	var grid_row := _radar_built_row(full_wide, "gridrow")
	assert_almost_eq((grid_row["rect"] as Rect2).position.x, 432.0, 0.01,
		"the Full grid did not stay in the body lane")


func _radar_built_row(built: Dictionary, kind: String) -> Dictionary:
	for raw in built.get("rows", []):
		var row: Dictionary = raw
		if str(row.get("k", "")) == kind:
			return row
	return {}


func _full_subs(player_id: String) -> Dictionary:
	var row := PLDatabase.row("SELECT subs FROM player WHERE id = ?;", [player_id])
	var parsed: Variant = JSON.parse_string(str(row.get("subs", "{}")))
	return parsed if parsed is Dictionary else {}


func _full_grid_row(groups: Array, cols: int, width: float, height: float,
		row_h: float = 26.0, palette: Dictionary = {}) -> WikiRow:
	var row := WikiRow.new()
	add_child(row)
	row.size = Vector2(width, height)
	row.show_row({"k": "gridrow", "groups": groups, "cols": cols, "row_h": row_h}, false,
		palette if not palette.is_empty() else WikiClubPalette.neutral())
	return row


func _full_bar_row(row: Dictionary, width: float) -> WikiRow:
	var node := WikiRow.new()
	add_child(node)
	node.size = Vector2(width, WikiBodyLayout.BAR_H)
	node.show_row(row, false)
	return node


func _bar_geometry(row: Dictionary, width: float) -> Dictionary:
	var painted := _full_bar_row(row, width)
	var out := {}
	var track := painted.get_node_or_null("Track") as ColorRect
	if track != null:
		out["track_x"] = track.position.x
		out["track_w"] = track.size.x
	for name in ["Val", "Cmp", "Delta", "Cue", "Value"]:
		var label := painted.get_node_or_null(name) as Label
		if label == null:
			continue
		out[name] = true
		out[name + "_x"] = label.position.x
		out[name + "_right"] = label.position.x + label.size.x
		out[name + "_text"] = label.text
	painted.queue_free()
	return out


func test_the_rating_bands_and_delta_formatting_match_the_boundaries() -> void:
	assert_eq(AttrView.band(85), "elite", "85 should be elite")
	assert_eq(AttrView.band(99), "elite", "99 should be elite")
	assert_eq(AttrView.band(84), "strong", "84 should be strong")
	assert_eq(AttrView.band(75), "strong", "75 should be strong")
	assert_eq(AttrView.band(74), "solid", "74 should be solid")
	assert_eq(AttrView.band(60), "solid", "60 should be solid")
	assert_eq(AttrView.band(59), "weak", "59 should be weak")
	assert_eq(AttrView.band(0), "weak", "0 should be weak")
	assert_true(WikiRowPaint.band_colour(85).is_equal_approx(UiTheme.color(&"gold")),
		"elite is not gold")
	assert_true(WikiRowPaint.band_colour(80).is_equal_approx(UiTheme.color(&"live")),
		"strong is not live green")
	assert_true(WikiRowPaint.band_colour(70).is_equal_approx(UiTheme.color(&"text")),
		"solid is not white")
	assert_true(WikiRowPaint.band_colour(50).is_equal_approx(UiTheme.color(&"danger")),
		"weak is not danger red")
	assert_eq(AttrView.delta_text(-7), "-7", "a negative delta lost its minus")
	assert_eq(AttrView.delta_text(0), "0", "a zero delta drifted")
	assert_eq(AttrView.delta_text(4), "+4", "a positive delta lost its plus")
	assert_true(WikiRowPaint.delta_colour(3).is_equal_approx(UiTheme.color(&"live")),
		"a positive delta is not green")
	assert_true(WikiRowPaint.delta_colour(-3).is_equal_approx(UiTheme.color(&"danger")),
		"a negative delta is not red")
	assert_true(WikiRowPaint.delta_colour(0).is_equal_approx(UiTheme.color(&"dim")),
		"a zero delta is not dim")


func test_the_full_grid_sizes_cards_and_configures_columns_by_width() -> void:
	_radar_seed()
	var outfield := TestSquad.id_of("ENG-MUN1", "B. Fernandes")
	var page := WikiPlayer.page(outfield, "FULL", WikiRadarState.new())
	var grid := _radar_first(page, "grid")
	var groups: Array = grid.get("groups", [])
	assert_eq(groups.size(), 6, "the full grid lost a group")
	var expected := [[Vector2(1600, 900), 3], [Vector2(1649, 900), 3], [Vector2(1280, 720), 2],
		[Vector2(1024, 600), 2], [Vector2(913, 411), 1], [Vector2(411, 914), 1]]
	for pair in expected:
		var width: float = ResponsiveGrid.usable_width(pair[0])
		var cols_want := int(pair[1])
		var built := WikiBodyLayout.build([{"k": "grid", "cols": 3, "groups": groups}],
			width, false, false)
		var grid_rows: Array = []
		for raw in built["rows"]:
			if str((raw as Dictionary).get("k", "")) == "gridrow":
				grid_rows.append(raw)
		assert_eq(grid_rows.size(), int(ceil(6.0 / float(cols_want))),
			"the grid lines drifted at %s" % pair[0])
		for li in range(grid_rows.size()):
			var row: Dictionary = grid_rows[li]
			assert_eq(int(row.get("cols", 0)), cols_want,
				"the grid columns drifted at %s" % pair[0])
			var deepest: int = int(row.get("rows", 0))
			var h_want: float = 8.0 + 20.0 + 1.0 + 8.0 + float(deepest) * 26.0
			var rect: Rect2 = row["rect"]
			assert_almost_eq(rect.size.y, h_want, 0.01,
				"a grid card height drifted at %s line %d" % [pair[0], li])
			if li > 0:
				var prev: Rect2 = (grid_rows[li - 1] as Dictionary)["rect"]
				assert_almost_eq(rect.position.y - prev.end.y, 12.0, 0.01,
					"the grid line gap drifted at %s" % pair[0])
	assert_eq(str(grid["groups"][0]["cells"][0][0]), "CRO",
		"the grid cell short label drifted")
	assert_eq(str(grid["groups"][0]["cells"][0][2]), "CROSSING",
		"the grid cell full title drifted")
	var meta: Dictionary = grid["groups"][0]["cells"][0][3]
	var subs: Dictionary = _full_subs(outfield)
	assert_eq(str(meta.get("metric", "")), "crossing", "the grid metric key drifted")
	assert_eq(int(meta.get("value", -1)), int(subs.get("crossing", -2)),
		"the grid cell value drifted")
	assert_eq(str(meta.get("band", "")), AttrView.band(int(subs.get("crossing", 0))),
		"the grid cell band drifted")
	assert_false(meta.has("compared"), "an uncompared grid cell carried a comparison")


func test_the_full_grid_paints_framed_cards_with_bands_and_full_names() -> void:
	_radar_seed()
	var outfield := TestSquad.id_of("ENG-MUN1", "B. Fernandes")
	var page := WikiPlayer.page(outfield, "FULL", WikiRadarState.new())
	var groups: Array = _radar_first(page, "grid").get("groups", [])
	var row := _full_grid_row([groups[0], groups[1], groups[2]], 3, 1552.0, 167.0, 26.0,
		page["palette"])
	var card_w: float = ResponsiveGrid.cell_width(1552.0, 3, ResponsiveGrid.GUTTER)
	var card := row.get_node_or_null("Card0") as Panel
	assert_not_null(card, "the grid painted no group card")
	assert_almost_eq(card.size.x, card_w, 0.01, "the card width drifted")
	assert_almost_eq(card.size.y, 167.0, 0.01, "the card height drifted")
	var style := card.get_theme_stylebox("panel") as StyleBoxFlat
	assert_not_null(style, "the group card lost its stylebox")
	assert_true(style.bg_color.is_equal_approx(Color(1, 1, 1, 0.02)), "the card fill drifted")
	assert_eq(style.corner_radius_top_left, 6, "the card radius drifted")
	assert_eq(style.border_width_left, 1, "the card border width drifted")
	var card1 := row.get_node_or_null("Card1") as Panel
	assert_almost_eq(card1.position.x, card_w + 12.0, 0.01, "the cards lost their gutter")
	assert_eq((row.get_node("Group0") as Label).text, "ATTACKING", "the card title drifted")
	assert_not_null(row.get_node_or_null("Rule0"), "the card lost its header rule")
	assert_not_null(row.get_node_or_null("Stripe0_1"), "an odd row lost its stripe")
	assert_not_null(row.get_node_or_null("Stripe0_3"), "a later odd row lost its stripe")
	assert_null(row.get_node_or_null("Stripe0_0"), "a header row carried a stripe")
	var key_label := row.get_node_or_null("GKey0_0") as Label
	assert_not_null(key_label, "a grid row lost its label")
	assert_eq(key_label.text, "CROSSING", "a full attribute name did not fit")
	assert_true(key_label.get_theme_color("font_color").is_equal_approx(
		UiTheme.color(&"soft")), "the grid label left the soft ink")
	var value_label := row.get_node_or_null("GVal0_0") as Label
	assert_not_null(value_label, "a grid row lost its value")
	var meta: Dictionary = groups[0]["cells"][0][3]
	assert_eq(value_label.text, str(int(meta["value"])), "the painted value drifted")
	assert_true(value_label.get_theme_color("font_color").is_equal_approx(
		WikiRowPaint.band_colour(int(meta["value"]))), "the grid value lost its band")
	assert_gte(value_label.position.x, card.position.x, "a value left its card")
	assert_lte(value_label.position.x + value_label.size.x, card.position.x + card_w + 0.01,
		"a value passed its card edge")
	row.queue_free()
	var cell: Array = groups[5]["cells"][1]
	assert_eq(str(cell[2]), "STANDING TACKLE", "the long-title fixture drifted")
	var value_items := WikiRowPaint.value_items(cell[3], str(cell[1]), &"body")
	var right_w := WikiRowPaint.items_width(value_items)
	var short_w: float = WikiText.width(UiTheme.bold(), str(cell[0]), 10)
	var full_w: float = WikiText.width(UiTheme.bold(), str(cell[2]), 10)
	assert_gt(full_w, short_w + 2.0, "the long-title fixture is not wider than its short code")
	var narrow_w: float = 24.0 + right_w + 8.0 + short_w + 1.0
	var narrow_row := _full_grid_row([groups[5]], 1, narrow_w, 37.0 + 3.0 * 26.0, 26.0,
		page["palette"])
	var narrow_key := narrow_row.get_node_or_null("GKey0_1") as Label
	assert_not_null(narrow_key, "the narrow card lost its label")
	assert_eq(narrow_key.text, str(cell[0]), "a title that did not fit did not fall back to its code")
	var narrow_val := narrow_row.get_node_or_null("GVal0_1") as Label
	assert_not_null(narrow_val, "a narrow card clipped its value")
	assert_eq(narrow_val.text, str(cell[1]), "a narrow card changed its value")
	narrow_row.queue_free()


func test_the_full_grid_adds_inline_comparison_values_and_deltas() -> void:
	_radar_seed()
	var outfield := TestSquad.id_of("ENG-MUN1", "B. Fernandes")
	var other := TestSquad.id_of("ENG-MUN1", "Casemiro")
	var state := WikiRadarState.new()
	state.compare_id = other
	var page := WikiPlayer.page(outfield, "FULL", state)
	var groups: Array = _radar_first(page, "grid").get("groups", [])
	var cell: Array = groups[0]["cells"][0]
	var meta: Dictionary = cell[3]
	var other_subs := _full_subs(other)
	assert_eq(int(meta.get("compared", -1)), int(other_subs.get("crossing", -2)),
		"the compared value drifted")
	assert_eq(int(meta.get("delta", 99)),
		int(meta["value"]) - int(other_subs.get("crossing", 0)), "the delta drifted")
	var custom := [
		{"title": "ONE", "cells": [
			["A", "86", "CARD A", {"metric": "a", "value": 86, "compared": 80, "delta": 6}],
			["B", "79", "CARD B", {"metric": "b", "value": 79, "compared": 86, "delta": -7}],
			["C", "70", "CARD C", {"metric": "c", "value": 70, "compared": 70, "delta": 0}],
		]},
		{"title": "TWO", "cells": [
			["D", "90", "CARD D", {"metric": "d", "value": 90, "compared": 84, "delta": 6,
				"cue": "P94"}],
		]},
	]
	var painted := _full_grid_row(custom, 2, 1040.0, 37.0 + 3.0 * 26.0, 26.0)
	for i in range(3):
		var val := painted.get_node_or_null("GVal0_%d" % i) as Label
		var cmp := painted.get_node_or_null("GCmp0_%d" % i) as Label
		var delta := painted.get_node_or_null("GDelta0_%d" % i) as Label
		assert_not_null(val, "grid row %d lost its viewed value" % i)
		assert_not_null(cmp, "grid row %d lost its compared value" % i)
		assert_not_null(delta, "grid row %d lost its delta" % i)
	var order := [painted.get_node("GVal0_0"), painted.get_node("GCmp0_0"),
		painted.get_node("GDelta0_0")]
	assert_lt((order[0] as Label).position.x, (order[1] as Label).position.x,
		"the viewed value is not left of the comparison")
	assert_lt((order[1] as Label).position.x, (order[2] as Label).position.x,
		"the comparison is not left of the delta")
	assert_eq((painted.get_node("GCmp0_0") as Label).text, "vs 80",
		"the compared value text drifted")
	assert_true((painted.get_node("GCmp0_0") as Label).get_theme_color("font_color")
		.is_equal_approx(UiTheme.color(&"soft")), "the compared value colour drifted")
	assert_eq((painted.get_node("GDelta0_0") as Label).text, "+6",
		"a positive delta lost its sign")
	assert_true((painted.get_node("GDelta0_0") as Label).get_theme_color("font_color")
		.is_equal_approx(UiTheme.color(&"live")), "a positive delta is not green")
	assert_eq((painted.get_node("GDelta0_1") as Label).text, "-7",
		"a negative delta text drifted")
	assert_true((painted.get_node("GDelta0_1") as Label).get_theme_color("font_color")
		.is_equal_approx(UiTheme.color(&"danger")), "a negative delta is not red")
	assert_eq((painted.get_node("GDelta0_2") as Label).text, "0",
		"a zero delta text drifted")
	assert_true((painted.get_node("GDelta0_2") as Label).get_theme_color("font_color")
		.is_equal_approx(UiTheme.color(&"dim")), "a zero delta is not dim")
	assert_true((painted.get_node("GVal0_0") as Label).get_theme_color("font_color")
		.is_equal_approx(UiTheme.color(&"gold")), "an elite grid value is not gold")
	assert_eq((painted.get_node("GVal0_1") as Label).get_theme_color("font_color"),
		UiTheme.color(&"live"), "a strong grid value is not green")
	assert_eq((painted.get_node("GVal0_2") as Label).get_theme_color("font_color"),
		UiTheme.color(&"text"), "a solid grid value is not white")
	assert_null(painted.get_node_or_null("GCue0_0"), "a cue appeared without metadata")
	var cue := painted.get_node_or_null("GCue1_0") as Label
	assert_not_null(cue, "a supplied cue was not painted")
	assert_eq(cue.text, "· P94", "the cue text drifted")
	assert_eq(cue.get_theme_font_size("font_size"), 10, "the cue size drifted")
	assert_true(cue.get_theme_color("font_color").is_equal_approx(UiTheme.color(&"dim")),
		"the cue colour drifted")
	painted.queue_free()
	var plain := _full_grid_row([{"title": "T", "cells": [
		["A", "80", "ROW A"]]}], 1, 500.0, 37.0 + 26.0, 26.0)
	assert_not_null(plain.get_node_or_null("GVal0_0"), "a legacy grid cell lost its value")
	assert_null(plain.get_node_or_null("GCmp0_0"), "a legacy grid cell gained a comparison")
	assert_null(plain.get_node_or_null("GDelta0_0"), "a legacy grid cell gained a delta")
	assert_eq((plain.get_node("GVal0_0") as Label).get_theme_color("font_color"),
		UiTheme.color(&"text"), "a legacy grid value changed colour")
	plain.queue_free()
	var cleared := WikiPlayer.page(outfield, "FULL", WikiRadarState.new())
	for raw in _radar_first(cleared, "grid").get("groups", []):
		for cell_raw in (raw as Dictionary).get("cells", []):
			assert_false((cell_raw as Array)[3].has("compared"),
				"clearing the comparison kept a compared value")


func test_the_simplified_bars_show_banded_values_and_inline_comparisons() -> void:
	_radar_seed()
	var outfield := TestSquad.id_of("ENG-MUN1", "B. Fernandes")
	var other := TestSquad.id_of("ENG-MUN1", "Casemiro")
	var state := WikiRadarState.new()
	state.compare_id = other
	var page := WikiPlayer.page(outfield, "SIMPLIFIED", state)
	var bars := _radar_first(page, "bars").get("items", [])
	assert_eq(bars.size(), 6, "the simplified bars lost an axis")
	var meta: Dictionary = (bars[0] as Array)[2]
	assert_true(meta.has("compared"), "the bar lost its compared value")
	assert_eq(int(meta["delta"]), int(meta["value"]) - int(meta["compared"]),
		"the bar delta drifted")
	var built := WikiBodyLayout.build([_radar_first(page, "bars")], 800.0, false, false)
	var first_row: Dictionary = _radar_built_row(built, "bar")
	var painted := _full_bar_row(first_row, 800.0)
	var val := painted.get_node_or_null("Val") as Label
	var cmp := painted.get_node_or_null("Cmp") as Label
	var delta := painted.get_node_or_null("Delta") as Label
	assert_not_null(val, "the bar lost its viewed value")
	assert_not_null(cmp, "the bar lost its compared value")
	assert_not_null(delta, "the bar lost its delta")
	assert_eq(val.text, str(int(first_row["meta"]["value"])), "the bar value text drifted")
	assert_true(val.get_theme_color("font_color").is_equal_approx(
		WikiRowPaint.band_colour(int(first_row["meta"]["value"]))), "the bar value lost its band")
	assert_eq(val.get_theme_font_size("font_size"), UiTypography.size(&"body"),
		"the bar value size drifted")
	assert_eq(cmp.text, "vs %d" % int(first_row["meta"]["compared"]),
		"the bar comparison text drifted")
	assert_eq(cmp.get_theme_font_size("font_size"), UiTypography.size(&"meta"),
		"the bar comparison size drifted")
	assert_true(cmp.get_theme_color("font_color").is_equal_approx(UiTheme.color(&"soft")),
		"the bar comparison colour drifted")
	assert_eq(delta.text, AttrView.delta_text(int(first_row["meta"]["delta"])),
		"the bar delta text drifted")
	assert_true(delta.get_theme_color("font_color").is_equal_approx(
		WikiRowPaint.delta_colour(int(first_row["meta"]["delta"]))), "the bar delta colour drifted")
	var page_cue := painted.get_node_or_null("Cue") as Label
	assert_not_null(page_cue, "the player bar lost its inline percentile cue")
	assert_eq(page_cue.text, "· " + str(first_row["meta"].get("cue", "")),
		"the player bar cue text drifted")
	assert_eq(page_cue.get_theme_font_size("font_size"), UiTypography.size(&"caption"),
		"the bar cue size drifted")
	assert_true(page_cue.get_theme_color("font_color").is_equal_approx(
		UiTheme.color(&"dim")), "a closed bar cue is not dim")
	var track := painted.get_node("Track") as ColorRect
	assert_almost_eq(track.position.x + track.size.x, val.position.x - 10.0, 0.6,
		"the bar track did not stop 10 units before the value block")
	assert_lt(val.position.x, cmp.position.x, "the bar order drifted")
	assert_lt(cmp.position.x, delta.position.x, "the bar delta order drifted")
	painted.queue_free()
	var no_compare := WikiPlayer.page(outfield, "SIMPLIFIED", WikiRadarState.new())
	for raw in _radar_first(no_compare, "bars").get("items", []):
		assert_false(((raw as Array)[2] as Dictionary).has("compared"),
			"clearing the comparison kept a compared bar value")
	var plain_built := WikiBodyLayout.build([_radar_first(no_compare, "bars")], 800.0, false,
		false)
	var plain_row: Dictionary = _radar_built_row(plain_built, "bar")
	var plain := _full_bar_row(plain_row, 800.0)
	assert_not_null(plain.get_node_or_null("Val"), "an uncompared bar lost its value")
	assert_true((plain.get_node("Val") as Label).get_theme_color("font_color").is_equal_approx(
		WikiRowPaint.band_colour(int(plain_row["meta"]["value"]))),
		"an uncompared bar value lost its band")
	var plain_track := plain.get_node("Track") as ColorRect
	assert_almost_eq(plain_track.position.x + plain_track.size.x,
		(plain.get_node("Val") as Label).position.x - 10.0, 0.6,
		"an uncompared bar track did not stop before its value")
	plain.queue_free()
	var cue_row := {"k": "bar", "label": "PACE", "value": 0.9,
		"meta": {"value": 90, "compared": 80, "delta": 10, "cue": "P94"}}
	var cue_painted := _full_bar_row(cue_row, 800.0)
	var cue := cue_painted.get_node_or_null("Cue") as Label
	assert_not_null(cue, "a bar cue was not painted")
	assert_eq(cue.text, "· P94", "the bar cue text drifted")
	assert_eq(cue.get_theme_font_size("font_size"), 10, "the bar cue size drifted")
	assert_true(cue.get_theme_color("font_color").is_equal_approx(UiTheme.color(&"dim")),
		"the bar cue colour drifted")
	cue_painted.queue_free()
	var legacy := _full_bar_row({"k": "bar", "label": "PRESS", "value": 0.6}, 600.0)
	var legacy_val := legacy.get_node_or_null("Value") as Label
	assert_not_null(legacy_val, "a legacy bar lost its value label")
	assert_eq(legacy_val.text, "60", "a legacy bar value changed")
	assert_true(legacy_val.get_theme_color("font_color").is_equal_approx(
		UiTheme.color(&"text")), "a legacy bar value changed colour")
	assert_null(legacy.get_node_or_null("Cmp"), "a legacy bar gained a comparison")
	assert_almost_eq((legacy.get_node("Track") as ColorRect).size.x,
		600.0 - minf(150.0, 600.0 * 0.30) - 46.0, 0.01, "a legacy bar track changed width")
	legacy.queue_free()


func test_simplified_bar_blocks_share_right_columns_and_open_cue_slots() -> void:
	var closed_bars: Array = [
		["PACE", 0.88, {"value": 88, "compared": 84, "delta": 4, "cue": "P94"}],
		["SHOOTING", 0.76, {"value": 76, "compared": 80, "delta": -4, "cue": "P6"}],
		["PASSING", 0.91, {"value": 91, "compared": 82, "delta": 9, "cue": "P100"}],
		["DRIBBLING", 0.84, {"value": 84, "compared": 84, "delta": 0, "cue": "P85"}],
	]
	var built := WikiBodyLayout.build([{"k": "bars", "items": closed_bars}], 800.0,
		false, false)
	var rows: Array = built["rows"]
	assert_eq(rows.size(), 4, "the simplified block lost a row")
	var track_xs: Array = []
	var track_ws: Array = []
	var val_xs: Array = []
	var cmp_xs: Array = []
	var delta_rights: Array = []
	var cue_xs: Array = []
	for raw in rows:
		var geo := _bar_geometry(raw as Dictionary, 800.0)
		assert_true(geo.has("Val"), "a simplified row lost its value")
		assert_true(geo.has("Cmp"), "a simplified row lost its comparison")
		assert_true(geo.has("Delta"), "a simplified row lost its delta")
		assert_true(geo.has("Cue"), "a simplified row lost its cue")
		track_xs.append(float(geo["track_x"]))
		track_ws.append(float(geo["track_w"]))
		val_xs.append(float(geo["Val_x"]))
		cmp_xs.append(float(geo["Cmp_x"]))
		delta_rights.append(float(geo["Delta_right"]))
		cue_xs.append(float(geo["Cue_x"]))
		assert_almost_eq(float(geo["track_x"]) + float(geo["track_w"]),
			float(geo["Val_x"]) - 10.0, 0.6,
			"the track did not stop 10 units before the shared value column")
	for i in range(1, rows.size()):
		assert_almost_eq(track_xs[i], track_xs[0], 0.01, "simplified track starts drifted")
		assert_almost_eq(track_ws[i], track_ws[0], 0.01, "simplified track widths drifted")
		assert_almost_eq(val_xs[i], val_xs[0], 0.01, "value columns drifted")
		assert_almost_eq(cmp_xs[i], cmp_xs[0], 0.01, "comparison columns drifted")
		assert_almost_eq(delta_rights[i], delta_rights[0], 0.6, "delta columns drifted")
		assert_almost_eq(cue_xs[i], cue_xs[0], 0.01, "cue columns drifted")
	var open_bars: Array = closed_bars.duplicate(true)
	var open_meta: Dictionary = (open_bars[2] as Array)[2]
	open_meta["cue"] = "P100 ▲"
	open_meta["cue_open"] = true
	var open_built := WikiBodyLayout.build([{"k": "bars", "items": open_bars}], 800.0,
		false, false)
	var closed_geo := _bar_geometry(rows[2] as Dictionary, 800.0)
	var open_geo := _bar_geometry(open_built["rows"][2] as Dictionary, 800.0)
	for key in ["track_x", "track_w", "Val_x", "Cmp_x", "Delta_right", "Cue_x"]:
		assert_almost_eq(float(open_geo[key]), float(closed_geo[key]), 0.6,
			"opening a cue shifted the %s column" % key)
	assert_eq(str(closed_geo["Cue_text"]), "· P100", "the closed cue drifted")
	assert_eq(str(open_geo["Cue_text"]), "· P100 ▲", "the open cue drifted")


func test_plain_bar_blocks_mix_shared_columns_and_legacy_rows() -> void:
	var mixed: Array = [
		["PACE", 0.88, {"value": 88, "cue": "P94"}],
		["SHOOTING", 0.70],
	]
	var built := WikiBodyLayout.build([{"k": "bars", "items": mixed}], 800.0, false, false)
	var first := _bar_geometry(built["rows"][0] as Dictionary, 800.0)
	var second := _bar_geometry(built["rows"][1] as Dictionary, 800.0)
	assert_true(first.has("Val"), "the first mixed row lost its value")
	assert_true(second.has("Val"), "the plain mixed row lost its shared value column")
	assert_eq(str(second["Val_text"]), "70", "the plain mixed row value drifted")
	assert_almost_eq(float(second["Val_x"]), float(first["Val_x"]), 0.01,
		"the plain mixed row left the shared value column")
	assert_false(second.has("Cue"), "a non-meta row painted a cue")
	assert_false(second.has("Cmp"), "a non-meta row painted a comparison")
	assert_almost_eq(float(second["track_x"]), float(first["track_x"]), 0.01,
		"the plain mixed row left the shared track start")
	assert_almost_eq(float(second["track_w"]), float(first["track_w"]), 0.01,
		"the plain mixed row left the shared track width")
	assert_almost_eq(float(second["track_x"]) + float(second["track_w"]),
		float(second["Val_x"]) - 10.0, 0.6,
		"the plain mixed row track did not stop before its value")
	var legacy_bars: Array = [["PACE", 0.9], ["SHOOTING", 0.8]]
	var legacy_built := WikiBodyLayout.build([{"k": "bars", "items": legacy_bars}],
		600.0, false, false)
	var legacy := _bar_geometry(legacy_built["rows"][0] as Dictionary, 600.0)
	assert_false(legacy.has("Val"), "a legacy bar gained the shared value column")
	assert_true(legacy.has("Value"), "a legacy bar lost its value label")
	assert_almost_eq(float(legacy["track_w"]),
		600.0 - minf(150.0, 600.0 * 0.30) - 46.0, 0.01,
		"a legacy bar track changed width")


func test_plain_bar_labels_stop_before_the_track_on_narrow_phones() -> void:
	var built := WikiBodyLayout.build(
		[{"k": "bars", "items": [["PACE", 0.9, {"value": 90}]]}], 200.0, false, false)
	var row: Dictionary = built["rows"][0]
	var painted := _full_bar_row(row, 200.0)
	var label := painted.get_node_or_null("Label") as Label
	var track := painted.get_node("Track") as ColorRect
	assert_not_null(label, "a narrow plain bar lost its label")
	var bar_x := minf(150.0, 200.0 * 0.30)
	assert_almost_eq(track.position.x, bar_x, 0.01, "the narrow track start drifted")
	assert_almost_eq(label.size.x, bar_x - 8.0 - WikiBarLayout.plain_inset(), 0.01,
		"the narrow label room drifted")
	assert_lte(label.position.x + label.size.x, track.position.x,
		"the narrow label crossed its track")
	painted.queue_free()


func test_the_simplified_and_full_doors_clip_labels_inside_their_buttons() -> void:
	_radar_seed()
	var outfield := TestSquad.id_of("ENG-MUN1", "B. Fernandes")
	var page := WikiPlayer.page(outfield, "SIMPLIFIED", WikiRadarState.new())
	var door_block := {}
	for raw in page.get("blocks", []):
		var block: Dictionary = raw
		if str(block.get("k", "")) == "door" and str(block.get("id", "")).begins_with("attrs:"):
			door_block = block
			break
	if door_block.is_empty():
		for raw in _radar_all(page, "door"):
			door_block = raw
			break
	assert_false(door_block.is_empty(), "the fixture lost its view door")
	var built := WikiBodyLayout.build([door_block], 400.0, false, false)
	var rows: Array = []
	for raw in built["rows"]:
		if str((raw as Dictionary).get("k", "")) == "door":
			rows.append(raw)
	assert_eq(rows.size(), 2, "the view door row lost a button")
	for density in [1.0, 2.0]:
		TestPanelGrid.sync(density)
		for raw in rows:
			var row: Dictionary = raw
			var rect: Rect2 = row["rect"]
			var node := WikiRow.new()
			add_child(node)
			node.size = rect.size
			node.show_row(row, false)
			var label := node.get_node_or_null("Label") as Label
			assert_not_null(label, "a view door lost its label at %s" % density)
			assert_true(label.clip_text, "a door label stopped clipping at %s" % density)
			assert_eq(label.text_overrun_behavior,
				TextServer.OVERRUN_TRIM_ELLIPSIS, "a door label lost its ellipsis")
			assert_gte(label.position.x, 0.0, "a door label starts left of its button")
			assert_lte(label.position.y, node.size.y - label.size.y + 0.01,
				"a door label runs out of its button")
			assert_lte(label.position.x + label.size.x, node.size.x + 0.01,
				"a door label crossed into its neighbour at %s" % density)
			assert_lte(label.size.x, node.size.x, "a door label is wider than its button")
			node.queue_free()
	TestPanelGrid.sync(1.0)
	var wide := WikiBodyLayout.build(page["blocks"], 1552.0, false, false)
	var checked := 0
	for raw in wide["rows"]:
		var row: Dictionary = raw
		if str(row.get("k", "")) != "door":
			continue
		var node := WikiRow.new()
		add_child(node)
		node.size = (row["rect"] as Rect2).size
		node.show_row(row, false)
		var label := node.get_node_or_null("Label") as Label
		if label != null:
			assert_gte(label.position.x, 0.0, "a page door label left its button")
			assert_lte(label.position.x + label.size.x, node.size.x + 0.01,
				"a page door label crossed its button edge")
			assert_lte(label.position.y + label.size.y, node.size.y + 0.01,
				"a page door label dropped below its button")
		node.queue_free()
		checked += 1
	assert_gte(checked, 4, "the page did not paint enough doors to check")
	var long_row := WikiRow.new()
	add_child(long_row)
	long_row.size = Vector2(60.0, 34.0)
	long_row.show_row({"k": "door", "text": "SIMPLIFIED ATTRIBUTES", "on": true}, false)
	var long_label := long_row.get_node_or_null("Label") as Label
	assert_not_null(long_label, "a crowded door painted no label")
	assert_lte(long_label.position.x + long_label.size.x, long_row.size.x + 0.01,
		"a crowded door label crossed its button edge")
	assert_true(long_label.text.ends_with("…"), "a crowded door label did not ellipsize")
	long_row.queue_free()


func test_the_full_grid_uses_full_names_at_every_supported_width() -> void:
	_radar_seed()
	var outfield := TestSquad.id_of("ENG-MUN1", "B. Fernandes")
	var other := TestSquad.id_of("ENG-MUN1", "Casemiro")
	var state := WikiRadarState.new()
	state.compare_id = other
	var page := WikiPlayer.page(outfield, "FULL", state)
	var grid_block := _radar_first(page, "grid")
	for vp in [Vector2(1600, 900), Vector2(1280, 720), Vector2(913, 411), Vector2(411, 914)]:
		var width: float = ResponsiveGrid.usable_width(vp)
		var built := WikiBodyLayout.build([grid_block], width, false, false)
		for raw in built["rows"]:
			var row: Dictionary = raw
			if str(row.get("k", "")) != "gridrow":
				continue
			var node := WikiRow.new()
			add_child(node)
			node.size = (row["rect"] as Rect2).size
			node.show_row(row, false, page["palette"])
			var groups: Array = row.get("groups", [])
			for gi in range(groups.size()):
				var cells: Array = (groups[gi] as Dictionary).get("cells", [])
				for j in range(cells.size()):
					var cell: Array = cells[j]
					var label := node.get_node_or_null("GKey%d_%d" % [gi, j]) as Label
					assert_not_null(label, "a full grid row lost its label at %s" % vp)
					assert_eq(label.text, str(cell[2]).to_upper(),
						"a full attribute name fell back to its short code at %s" % vp)
					var value := node.get_node_or_null("GVal%d_%d" % [gi, j]) as Label
					var cmp := node.get_node_or_null("GCmp%d_%d" % [gi, j]) as Label
					var delta := node.get_node_or_null("GDelta%d_%d" % [gi, j]) as Label
					assert_not_null(value, "a compared grid row lost its viewed value at %s" % vp)
					assert_not_null(cmp, "a compared grid row lost its compared value at %s" % vp)
					assert_not_null(delta, "a compared grid row lost its delta at %s" % vp)
					assert_eq(value.text, str(int((cell[3] as Dictionary)["value"])),
						"a compared grid value clipped at %s" % vp)
			node.queue_free()


func _bars(page: Dictionary) -> Array:
	for raw in page.get("blocks", []):
		var block: Dictionary = raw
		if str(block.get("k", "")) == "bars":
			return block.get("items", []) as Array
	return []


func test_club_page_bars_carry_tags_ends_and_drawer_copy() -> void:
	var page := WikiTeam.page("ENG-MUN1")
	var bars := _bars(page)
	assert_eq(bars.size(), WikiTeam.STYLE_LABELS.size(), "the club page lost a tactical bar")
	for i in range(bars.size()):
		assert_true(bars[i] is Dictionary, "a tactical bar is not a scale bar item")
		var item: Dictionary = bars[i]
		var pair: Array = WikiTeam.STYLE_LABELS[i]
		var key := str(pair[0])
		var full := "style_" + key
		var value := float(item["value"])
		assert_between(float(item["value"]), 0.0, 1.0, "the %s value left 0..1" % key)
		assert_eq(str(item["label"]), str(pair[1]), "the %s label drifted" % key)
		assert_eq(str(item["tag"]), StyleProfileCopy.tag(full, value).to_upper(),
			"the %s tag drifted" % key)
		assert_eq(str(item["slot_key"]), "club:" + full, "the %s slot key drifted" % key)
		var ends := StyleProfileCopy.slider_ends(full)
		assert_eq(str(item["low"]), str(ends[0]), "the %s low end drifted" % key)
		assert_eq(str(item["high"]), str(ends[1]), "the %s high end drifted" % key)
		assert_eq(str(item["header"]), "%s · %s · %d" % [str(pair[1]),
			str(item["tag"]), roundi(value * 100.0)], "the %s header drifted" % key)
		assert_true(str(item["detail"]).begins_with(str(StyleProfileCopy.CLUB_EXPLAIN[full])),
			"the %s detail lost its explanation" % key)
	var persona := ManagerData.profile("ENG-BOU1")
	var persona_bars := _bars(WikiTeam.page("ENG-BOU1"))
	assert_true(str((persona_bars[2] as Dictionary)["detail"]).contains(
		"Manager (%s) starts matches on high press trigger." % str(persona["name"])),
		"the snapshot persona did not drive the press note")
	assert_true(str((persona_bars[7] as Dictionary)["detail"]).contains(
		"Manager (%s) starts matches on man marking." % str(persona["name"])),
		"the snapshot persona did not drive the marking note")
	var no_persona := _bars(WikiTeam.page("ESP-BAR1"))
	assert_false(str((no_persona[2] as Dictionary)["detail"]).contains("Manager ("),
		"a club without a persona claimed a manager press trigger")
	assert_false(str((no_persona[7] as Dictionary)["detail"]).contains("Manager ("),
		"a club without a persona claimed a manager marking trigger")


func test_club_manager_profile_branches_stay_clean() -> void:
	var vacant := WikiTeam._club_manager_profile({"id": "ENG-MUN1", "manager_id": "",
		"seat_state": "vacant", "caretaker_id": ""})
	assert_true(vacant.is_empty(), "a vacant seat borrowed a manager profile")
	var snapshot := WikiTeam._club_manager_profile({"id": "ENG-BOU1", "manager_id": "",
		"seat_state": "seated", "caretaker_id": ""})
	assert_true(snapshot.has("name") and snapshot.has("press_trigger")
		and snapshot.has("marking"), "the snapshot persona was not extracted")
	var bare := WikiTeam._club_manager_profile({"id": "ESP-BAR1", "manager_id": "",
		"seat_state": "seated", "caretaker_id": ""})
	assert_true(bare.is_empty(), "a club without a persona borrowed a manager profile")
	var row := WikiTeam._manager_dict({"name": "Pep", "press_trigger": "high",
		"marking": "man", "status": "employed"})
	assert_true(row == {"name": "Pep", "press_trigger": "high", "marking": "man"},
		"the manager dict kept unexpected keys")
	assert_true(WikiTeam._manager_dict({"press_trigger": "high"}) \
		== {"press_trigger": "high"}, "the manager dict invented a name")
	assert_true(WikiTeam._manager_dict({}).is_empty(),
		"an empty manager row should stay empty")


func test_manager_page_bars_carry_tags_ends_and_drawer_copy() -> void:
	var page := WikiManager.page("ENG-MUN1")
	var bars := _bars(page)
	assert_eq(bars.size(), WikiManager.CHARACTER_LABELS.size(),
		"the manager page lost a temperament bar")
	var profile := ManagerData.profile("ENG-MUN1")
	for i in range(bars.size()):
		assert_true(bars[i] is Dictionary, "a temperament bar is not a scale bar item")
		var item: Dictionary = bars[i]
		var pair: Array = WikiManager.CHARACTER_LABELS[i]
		var key := str(pair[0])
		var value := float(profile.get(key, 0.5))
		assert_eq(str(item["label"]), str(pair[1]), "the %s label drifted" % key)
		assert_almost_eq(float(item["value"]), value, 0.0001,
			"the %s value drifted" % key)
		assert_eq(str(item["tag"]), ManagerProfileCopy.tag(key, value).to_upper(),
			"the %s tag drifted" % key)
		assert_eq(str(item["slot_key"]), "manager:" + key,
			"the %s slot key drifted" % key)
		var ends := ManagerProfileCopy.slider_ends(key)
		assert_eq(str(item["low"]), str(ends[0]), "the %s low end drifted" % key)
		assert_eq(str(item["high"]), str(ends[1]), "the %s high end drifted" % key)
		assert_eq(str(item["header"]), "%s · %s · %d" % [str(pair[1]),
			str(item["tag"]), roundi(value * 100.0)], "the %s header drifted" % key)
		assert_eq(str(item["detail"]), ManagerProfileCopy.encyclopedia_note(key, profile),
			"the %s detail drifted" % key)
	assert_true(str((bars[3] as Dictionary)["detail"]).contains(
		"Shortest wait between tactical changes:"),
		"the patience bar lost its live minutes")
