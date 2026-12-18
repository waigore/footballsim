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


func _eng(seed_in: int = 31) -> RefCounted:
	var eng := TestEngineBoot.match(seed_in)
	eng.phase = "play"
	eng.restart = {}
	eng.ball.owner_id = -1
	return eng


func _events(eng, kind: String) -> int:
	var n := 0
	for e in eng.events:
		if str(e.get("type", "")) == kind:
			n += 1
	return n


func _outfield(eng, t: int):
	for p in eng.players:
		if p.team == t and not p.is_gk:
			return p
	return null


func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		if not out.has(str(item.get("id", ""))):
			out.append(str(item.get("id", "")))
	return out


func _shot_at_the_line(seed_in: int) -> RefCounted:
	MatchContactConstraints.clear()
	var eng := _eng(seed_in)
	eng.ball.pos = Vector2(0.0, 34.0)
	eng.ball.vel = Vector2(-20.0, 0.0)
	eng.ball.z = 0.5
	eng.ball.vz = 0.0
	eng.ball.shot_team = 1
	eng.ball.shot_time = eng.clock
	eng.ball.shot_saved = false
	eng.ball.shot_save_p = 1.0
	eng.ball.shot_xg = 0.3
	eng.ball.planned_goal = false
	return eng


func _arm_block(eng, blocker, at: Vector2) -> void:
	MatchContactConstraints.clear()
	eng.phase = "play"
	eng.restart = {}
	eng.ball.owner_id = -1
	eng.ball.planned_goal = false
	eng.ball.pos = at
	eng.ball.z = 0.4
	eng.ball.vz = 0.0
	eng.ball.vel = Vector2(24.0, 0.0)
	eng.ball.shot_team = 0
	eng.ball.shot_time = eng.clock
	eng.ball.shot_saved = false
	blocker.pos = at - Vector2(0.6, 0.0)
	blocker.cooldown = 0.0
	blocker.sent_off = false


func test_the_registry_reads_five_predicates() -> void:
	var counts := MatchContactConstraints.registry_counts()
	assert_eq(int(counts["total"]), 5, "the registry should hold five predicates")
	assert_eq(int(counts["checked"]), 5, "every predicate carries a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(MatchContactConstraints.checked_ids().size(), 5, "five predicates run at the oracle")


func test_the_oracle_is_silent_unless_enabled() -> void:
	MatchContactConstraints.enabled = false
	MatchContactConstraints.clear()
	var report := MatchContactConstraints.audit("save", {"reachable": false, "saved": true})
	assert_true(bool(report.get("skipped", false)), "the oracle ran while switched off")
	assert_eq(MatchContactConstraints.breaches().size(), 0, "a skipped audit logged a breach")
	MatchContactConstraints.enabled = true


func test_a_reachable_goal_line_save_starts_at_the_contact() -> void:
	var eng := _shot_at_the_line(41)
	var gk = eng._gk_of(0)
	gk.pos = Vector2(0.9, 35.5)
	gk.cooldown = 0.0
	eng._check_rules()
	assert_gte(_events(eng, "save"), 1, "the keeper did not save a reachable shot")
	assert_lte(gk.pos.distance_to(Vector2(0.9, 35.5)),
		AttrKeeper.stretch(gk) + 0.001, "the keeper did not snap within stretch")
	assert_lte(eng.ball.pos.distance_to(Vector2(0.9, 35.5)),
		AttrKeeper.stretch(gk) + 0.001, "the rebound started beyond stretch")
	assert_lte(eng.ball.pos.distance_to(Vector2(0.0, 34.0)),
		MatchContact.PLAY_ON_INSET + 0.001, "the rebound started away from the crossing")
	assert_gt(eng.ball.vel.x, 0.0, "the rebound did not leave the goal")
	assert_eq(MatchContactConstraints.breaches().size(), 0,
		"a clean save reported %s" % JSON.stringify(MatchContactConstraints.breaches()))


func test_an_unreachable_crossing_is_not_saved() -> void:
	var eng := _shot_at_the_line(42)
	var gk = eng._gk_of(0)
	gk.pos = Vector2(6.0, 10.0)
	gk.cooldown = 0.0
	eng._check_rules()
	assert_eq(_events(eng, "save"), 0, "a keeper far from the crossing made a save")
	assert_eq(eng.score[1], 1, "the unreachable shot did not score")
	assert_eq(MatchContactConstraints.breaches().size(), 0,
		"an unreachable save reported %s" % JSON.stringify(MatchContactConstraints.breaches()))


func _first_block(seed_start: int) -> Dictionary:
	for seed_in in range(seed_start, seed_start + 80):
		var eng := _eng(seed_in)
		var blocker = _outfield(eng, 1)
		var at := Vector2(90.0, 34.0)
		_arm_block(eng, blocker, at)
		var body: Vector2 = blocker.pos
		eng._resolve_shot_block()
		if _events(eng, "block") > 0:
			return {"eng": eng, "blocker": blocker, "body": body}
	return {}


func test_a_reachable_block_starts_at_the_contact() -> void:
	var hit := _first_block(60)
	assert_false(hit.is_empty(), "no seed produced a clean block")
	var eng = hit["eng"]
	var blocker = hit["blocker"]
	var body: Vector2 = hit["body"]
	var stretch: float = Attrs.outfield_stretch(blocker)
	assert_lte(blocker.pos.distance_to(body), stretch + 0.001,
		"the blocker snapped beyond his stretch")
	assert_lte(eng.ball.pos.distance_to(body), stretch + 0.001,
		"the rebound started beyond the block stretch")
	assert_gte(eng.ball.vel.dot(Vector2(eng.attacking_dir(1), 0.0)), 0.0,
		"the block sent the ball toward its own goal")
	assert_eq(MatchContactConstraints.breaches().size(), 0,
		"a clean block reported %s" % JSON.stringify(MatchContactConstraints.breaches()))


func test_an_unreachable_lane_makes_no_block() -> void:
	var eng := _eng(44)
	var blocker = _outfield(eng, 1)
	var at := Vector2(90.0, 34.0)
	_arm_block(eng, blocker, at)
	blocker.pos = at + Vector2(1.4, 0.0)
	var before: Vector2 = eng.ball.vel
	eng._resolve_shot_block()
	assert_eq(_events(eng, "block"), 0, "an out-of-reach shot lane was blocked")
	assert_eq(eng.ball.vel, before, "an unreachable block moved the ball")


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
	]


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
	return []


func test_each_named_plant_trips_its_predicate() -> void:
	MatchContactConstraints.clear()
	for item in _plant_cases():
		var plant: Dictionary = item
		var ids := _plant_ids(str(plant["name"]))
		assert_true(ids.has(str(plant["id"])),
			"plant %s slipped: %s" % [plant["name"], JSON.stringify(ids)])
	MatchContactConstraints.clear()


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
	var eng := _shot_at_the_line(45)
	var gk = eng._gk_of(0)
	gk.pos = Vector2(0.9, 34.0)
	gk.cooldown = 0.0
	eng._check_rules()
	assert_gte(_events(eng, "save"), 1, "the clean save did not happen")
	var hit := _first_block(61)
	assert_false(hit.is_empty(), "the clean block did not happen")
	assert_eq(MatchContactConstraints.breaches().size(), 0,
		"the engine commits reported %s" % JSON.stringify(MatchContactConstraints.breaches()))
