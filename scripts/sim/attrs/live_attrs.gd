class_name LiveAttrs
extends RefCounted


const MAX := 99

const FACES := ["pac", "sho", "pas", "dri", "def", "phy"]

const BLEND := {
	"pac": {"sprint_speed": 55, "acceleration": 45},
	"sho": {"finishing": 45, "long_shots": 20, "shot_power": 20, "positioning": 5,
		"penalties": 5, "volleys": 5},
	"pas": {"short_passing": 35, "vision": 20, "crossing": 20, "long_passing": 15,
		"fk_accuracy": 5, "curve": 5},
	"dri": {"dribbling": 45, "ball_control": 30, "agility": 10, "balance": 5,
		"reactions": 5, "composure": 5},
	"def": {"marking_awareness": 30, "standing_tackle": 30, "interceptions": 20,
		"heading_accuracy": 10, "sliding_tackle": 10},
	"phy": {"strength": 50, "stamina": 25, "aggression": 20, "jumping": 5},
}

const FINISHING := {"finishing": 60, "shot_power": 20, "long_shots": 20}
const LONG_RANGE := {"long_shots": 55, "shot_power": 30, "finishing": 15}
const ESCAPE_PASS := {"short_passing": 35, "vision": 25, "dribbling": 20, "composure": 20}
const PRESSURE_HOLD := {"ball_control": 35, "strength": 25, "composure": 20, "agility": 20}

const SPECIALIST_GAIN := 0.12
const SPECIALIST_SPAN := 30.0
const SPECIALIST_MIN := 0.88
const SPECIALIST_MAX := 1.12


static func half_up(value: float) -> int:
	return int(floor(value + 0.5))


static func weighted(subs: Dictionary, weights: Dictionary) -> int:
	var total := 0
	for key in weights:
		total += int(subs.get(key, 0)) * int(weights[key])
	return half_up(float(total) / 100.0)


static func blended(subs: Dictionary, weights: Dictionary) -> float:
	var total := 0.0
	for key in weights:
		total += float(subs.get(key, 0)) * float(weights[key])
	return total / 100.0


static func face_blend(subs: Dictionary) -> Dictionary:
	var out := {}
	for face in FACES:
		out[face] = weighted(subs, BLEND[face])
	return out


static func finishing_skill(subs: Dictionary) -> float:
	return blended(subs, FINISHING)


static func long_shot_skill(subs: Dictionary) -> float:
	return blended(subs, LONG_RANGE)


static func escape_pass_skill(subs: Dictionary) -> float:
	return blended(subs, ESCAPE_PASS)


static func pressure_hold_skill(subs: Dictionary) -> float:
	return blended(subs, PRESSURE_HOLD)


static func specialist_multiplier(shooting: float, team_mean: float) -> float:
	var delta := (shooting - team_mean) / SPECIALIST_SPAN
	return clampf(1.0 + SPECIALIST_GAIN * delta, SPECIALIST_MIN, SPECIALIST_MAX)
