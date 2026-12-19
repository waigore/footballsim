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
	var out := TestMatchEnvelope.contact_line_save(41, Vector2(0.9, 35.5))
	assert_gte(int(out["save_events"]), 1, "the keeper did not save a reachable shot")
	assert_lte(float(out["gk_to_spot"]), float(out["gk_stretch"]) + 0.001,
		"the keeper did not snap within stretch")
	assert_lte(float(out["ball_to_spot"]), float(out["gk_stretch"]) + 0.001,
		"the rebound started beyond stretch")
	assert_lte(float(out["ball_to_crossing"]), MatchContact.PLAY_ON_INSET + 0.001,
		"the rebound started away from the crossing")
	assert_gt(float(out["ball_vel_x"]), 0.0, "the rebound did not leave the goal")
	assert_true((out["breaches"] as Array).is_empty(),
		"a clean save reported %s" % JSON.stringify(out["breaches"]))


func test_an_unreachable_crossing_is_not_saved() -> void:
	var out := TestMatchEnvelope.contact_line_save(42, Vector2(6.0, 10.0))
	assert_eq(int(out["save_events"]), 0, "a keeper far from the crossing made a save")
	assert_eq(int((out["score"] as Array)[1]), 1, "the unreachable shot did not score")
	assert_true((out["breaches"] as Array).is_empty(),
		"an unreachable save reported %s" % JSON.stringify(out["breaches"]))


func test_a_reachable_block_starts_at_the_contact() -> void:
	var out := TestMatchEnvelope.contact_block_run(60)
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
	var out := TestMatchEnvelope.contact_block_run(44, Vector2(1.4, 0.0), 1)
	assert_false(bool(out["blocked"]), "an out-of-reach shot lane was blocked")
	assert_false(bool(out["ball_moved"]), "an unreachable block moved the ball")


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
	var save := TestMatchEnvelope.contact_line_save(45, Vector2(0.9, 34.0))
	assert_gte(int(save["save_events"]), 1, "the clean save did not happen")
	var block := TestMatchEnvelope.contact_block_run(61)
	assert_true(bool(block["blocked"]), "the clean block did not happen")
	assert_true((save["breaches"] as Array).is_empty(),
		"the engine commits reported %s" % JSON.stringify(save["breaches"]))
	assert_true((block["breaches"] as Array).is_empty(),
		"the engine commits reported %s" % JSON.stringify(block["breaches"]))
