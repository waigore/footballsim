class_name MatchStatsSheet
extends RefCounted


static func claim_ledger(ball_facts: Dictionary, claimer_team: int, claimer_id: int,
		clock: float) -> Dictionary:
	var last_team := int(ball_facts.get("last_touch_team", -1))
	var last_id := int(ball_facts.get("last_touch_id", -1))
	var assist_id := int(ball_facts.get("assist_id", -1))
	var assist_time := float(ball_facts.get("assist_time", -10.0))
	var shot_team := int(ball_facts.get("shot_team", -1))
	var speed := float(ball_facts.get("speed", 0.0))
	var intercepted: bool = claimer_team != last_team and last_team >= 0 \
		and shot_team < 0 and assist_id >= 0 and last_id == assist_id \
		and speed >= MatchStats.INTERCEPTION_SPEED \
		and clock - assist_time <= MatchStats.INTERCEPTION_WINDOW
	var completed: bool = assist_id >= 0 and last_team == claimer_team \
		and claimer_id != assist_id
	return {
		"intercepted": intercepted,
		"completed_pass": completed,
		"passer_id": assist_id if completed else -1,
		"clear_assist": claimer_team != last_team,
	}


static func apply_claim(ledger: Dictionary, side_stats: Dictionary,
		passer_stats: Variant, claimer_stats: Dictionary) -> void:
	if bool(ledger.get("completed_pass", false)) and passer_stats is Dictionary:
		var passer: Dictionary = passer_stats
		passer["passes_ok"] = int(passer.get("passes_ok", 0)) + 1
		side_stats["passes_ok"] = int(side_stats.get("passes_ok", 0)) + 1
	if bool(ledger.get("intercepted", false)):
		claimer_stats["interceptions"] = int(claimer_stats.get("interceptions", 0)) + 1
		side_stats["interceptions"] = int(side_stats.get("interceptions", 0)) + 1


static func tackle_chance(def_skill: float, dri_skill: float, dist: float, align: float,
		speed_adv: float, is_home: bool, neutral_venue: bool, style_bonus: float) -> float:
	var chance: float = 0.10 + def_skill * 0.50 - dri_skill * 0.30 \
		+ (1.0 - dist / 1.9) * 0.22 + align * 0.10 - maxf(0.0, speed_adv) * 0.14
	if not neutral_venue:
		chance += 0.020 if is_home else -0.015
	chance += style_bonus
	return clampf(chance, 0.04, 0.60) * MatchContact.TACKLE_CHANCE_SCALE


static func tackle_outcome(chance: float, roll: float, protected: bool) -> String:
	if roll >= chance:
		return "miss"
	if protected:
		return "protected"
	return "won"


static func record_tackle(outcome: String, side_stats: Dictionary,
		defender_stats: Dictionary, carrier_stats: Dictionary) -> void:
	if outcome != "won":
		return
	defender_stats["tackles"] = int(defender_stats.get("tackles", 0)) + 1
	side_stats["tackles"] = int(side_stats.get("tackles", 0)) + 1
	carrier_stats["dispossessions"] = int(carrier_stats.get("dispossessions", 0)) + 1


static func foul_chance(def_skill: float, own_goal_distance: float, in_box: bool,
		style_multiplier: float) -> float:
	var p: float = 0.0055 + (1.0 - def_skill) * 0.007
	if own_goal_distance < 30.0:
		p += 0.02
	if in_box:
		p *= 0.40
	return p * style_multiplier * MatchContact.FOUL_CHANCE_SCALE


static func foul_called(roll: float, chance: float) -> bool:
	return roll < chance


static func finalize_ratings(player_stats: Array) -> void:
	for raw in player_stats:
		var stats: Dictionary = raw
		stats["rating"] = PLSimStats.rating(stats)


static func report_summary(score: Array, half: int, clock_text: String, possession: Vector2,
		stats: Array, event_count: int, phase: String, pressure: Array) -> Dictionary:
	return {
		"score": score.duplicate(), "half": half, "clock": clock_text,
		"possession": possession, "stats": stats.duplicate(true),
		"events": event_count, "phase": phase,
		"momentum": MatchStats.momentum_level(pressure),
	}


static func shot_commit(team: int, save_p: float) -> Dictionary:
	return {"shot_team": team, "shot_save_p": save_p, "state": "shoot"}
