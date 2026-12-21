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
	var out := TestMatchEnvelope.contact_tackle_run(3100, 500)
	assert_true((out["errors"] as Array).is_empty(),
		"tackle release faults: %s" % JSON.stringify(out["errors"]))
	assert_gt(int(out["clean"]), 0, "no seeded challenge produced a clean win")
	assert_gt(int(out["loose"]), 0, "no seeded challenge knocked the ball loose")
	assert_gt(int(out["misses"]), 0, "no seeded challenge missed without a foul")
	var boxed := TestMatchEnvelope.contact_tackle_run(3300, 400, "defending")
	assert_true((boxed["errors"] as Array).is_empty(),
		"box tackle release faults: %s" % JSON.stringify(boxed["errors"]))


func test_the_beaten_carrier_cannot_touch_claim_or_tackle_in_the_window() -> void:
	var out := TestMatchEnvelope.contact_tackle_lockout(3500)
	assert_true(bool(out["found"]), "no seeded challenge stripped the carrier")
	assert_gte(float(out["carrier_lockout"]), MatchContact.CARRIER_RECOVERY_LOCKOUT - 0.001,
		"the beaten carrier's recovery lockout fell short")
	assert_false(bool(out["claimed_during_window"]),
		"the beaten carrier claimed the ball inside the recovery window")
	assert_false(bool(out["tackled_back_during_window"]),
		"the beaten carrier tackled back inside the recovery window")


func test_the_duel_backstop_resolves_every_two_player_exchange() -> void:
	var out := TestMatchEnvelope.contact_duel_run(3700, 40)
	assert_true((out["errors"] as Array).is_empty(),
		"duel backstop faults: %s" % JSON.stringify(out["errors"]))
	assert_gt(int(out["fouls"]), 0, "no seeded duel took the foul backstop")
	assert_gt(int(out["clears"]), 0, "no seeded duel took the clearance backstop")


func test_a_quiet_hold_ends_the_exchange_without_a_backstop() -> void:
	var hold := TestMatchEnvelope.contact_duel_state(3860, "hold")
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
	var snap := TestMatchEnvelope.contact_duel_state(3900, "snapshot")
	assert_true(bool(snap["same"]), "the snapshot lost the active duel pair")
	assert_true(bool(snap["resolved"]), "a restored duel did not resolve at the backstop")
	var sep := TestMatchEnvelope.contact_duel_state(3901, "separation")
	assert_true(bool(sep["empty"]), "clean separation did not reset the duel tracker")
	var third := TestMatchEnvelope.contact_duel_state(3902, "third")
	assert_true(bool(third["pair_changed"]), "a third-player touch did not reset the pair")
	assert_false(bool(third["complete"]), "the reset kept the old opposing pair complete")
	var cap := TestMatchEnvelope.contact_duel_state(3903, "ceiling")
	assert_true(bool(cap["resolved"]), "the hard duel ceiling did not resolve")
	assert_true(bool(cap["locked"]), "the forced clearance did not lock both players out")


func test_the_recovery_probe_flags_an_early_touch_or_tackle() -> void:
	var out := TestMatchEnvelope.contact_duel_state(3950, "recovery_refill")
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
	var save := TestMatchEnvelope.contact_line_save(45, Vector2(0.9, 34.0))
	assert_gte(int(save["save_events"]), 1, "the clean save did not happen")
	var block := TestMatchEnvelope.contact_block_run(61)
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
				var out := TestMatchEnvelope.contact_save_rebound(path, seed_cursor, shot_speed, han)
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
			var low := TestMatchEnvelope.contact_save_rebound(path, 900 + i * 19, 24.0, 42)
			var high := TestMatchEnvelope.contact_save_rebound(path, 900 + i * 19, 24.0, 90)
			assert_true(bool(low.get("saved", false)) and bool(high.get("saved", false)),
				"%s failed to produce paired saves" % path)
			low_sum += float(low["settle_distance"])
			high_sum += float(high["settle_distance"])
		assert_lt(high_sum / float(samples), low_sum / float(samples),
			"%s high-handling rebounds (%.2f m) were not shorter than low-handling (%.2f m)" % [
				path, high_sum / float(samples), low_sum / float(samples)])


func test_rebound_direction_and_start_point_stay_unchanged() -> void:
	for path in ["line_save", "period_penalty"]:
		var out := TestMatchEnvelope.contact_save_rebound(path, 1201, 24.0, 70)
		assert_true(bool(out.get("saved", false)), "%s did not save" % path)
		assert_lte(float(out["gk_to_spot"]), float(out["gk_stretch"]) + 0.001,
			"%s keeper snapped beyond stretch" % path)
		assert_lte(float(out["ball_to_crossing"]), MatchContact.PLAY_ON_INSET + 0.001,
			"%s rebound started away from the crossing" % path)
		assert_gt(Vector2(out["ball_vel"]).x, 0.0,
			"%s rebound did not leave the goal" % path)
	var parry := TestMatchEnvelope.contact_save_rebound("claim_parry", 1250, 24.0, 70)
	assert_true(bool(parry.get("saved", false)), "claim_parry did not parry")
	assert_gt(Vector2(parry["ball_vel"]).x, 0.0, "claim_parry did not push away from goal")
