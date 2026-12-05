extends GdToolsTest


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


func _engine(seed_in: int = 121) -> MatchEngine:
	var eng := MatchEngine.new(seed_in, "ENG-MUN1", "ENG-MCI1")
	eng.phase = "play"
	eng.restart = {}
	eng.ball.owner_id = -1
	return eng


func _outfield(eng, t: int):
	for p in eng.players:
		if p.team == t and not p.is_gk and p.role == "ST":
			return p
	for p in eng.players:
		if p.team == t and not p.is_gk:
			return p
	return null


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
	var eng := _engine()
	var p = _outfield(eng, 0)
	assert_false(p.subs.is_empty(), "the watched player lost his sub-stat sheet")
	assert_eq(p.subs.size(), FCRatings.sub_stat_keys().size(),
		"the watched player does not carry all 34 sub-stats")


func test_the_snapshot_round_trips_the_sub_stat_sheet() -> void:
	var eng := _engine(133)
	eng.tick()
	var snap: Dictionary = eng.to_dict()
	var p = _outfield(eng, 0)
	var key: String = str(p.key)
	var other := MatchEngine.new(133, "ENG-MUN1", "ENG-MCI1")
	other.from_dict(snap)
	var restored = null
	for q in other.players:
		if str(q.key) == key:
			restored = q
			break
	assert_not_null(restored, "the snapshot dropped a player")
	assert_eq((restored as Object).subs.size(), p.subs.size(),
		"the restored player lost his sub-stat sheet")
	assert_eq(int((restored as Object).attr["sho"]), int(p.attr["sho"]),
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
	var eng := _engine(144)
	var p = _outfield(eng, 0)
	var goal: Vector2 = eng.target_goal_pos(0)
	var spot: Vector2 = goal + Vector2(-11.0, 0.0)
	p.pos = spot
	var plain: float = eng.expected_goals(spot, 0.0, 0)
	var priced: float = eng.expected_goals(spot, 0.0, 0, p)
	var factor := LiveAttrs.specialist_multiplier(
		Attrs.shooting_skill(p), float(eng.team_finishing_mean[0]))
	assert_almost_eq(priced / plain, factor, 0.001,
		"the shot did not carry the shooter's specialist factor")


func test_the_close_long_gate_switches_the_read_skill() -> void:
	var eng := _engine(155)
	var plan = eng.brain.on_ball
	var p = _outfield(eng, 0)
	p.subs = _subs(92, 35, 60)
	var close: float = plan._shot_skill(p, 12.0)
	var far: float = plan._shot_skill(p, 22.0)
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
