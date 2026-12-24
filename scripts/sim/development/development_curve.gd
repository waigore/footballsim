class_name DevelopmentCurve
extends RefCounted


const BASE_UP := 0.55
const BASE_DOWN := 0.35
const GROW_WINDOW := 1.0
const PEAK_WINDOW := 1.5
const GROW_SPAN := 8.0
const DECLINE_SPAN := 6.0
const GROW_FLOOR := 0.15
const DECLINE_FLOOR := 0.08
const DECLINE_CEIL := 1.25
const ENV_UP_BASE := 0.70
const ENV_UP_STEP := 0.075
const ENV_DOWN_BASE := 1.15
const ENV_DOWN_STEP := 0.0375
const MENTOR_BASE := 1.0
const MENTOR_STEP := 0.04
const NOISE_LOW := 0.85
const NOISE_HIGH := 1.15
const FREE_AGENT_DOWN := 1.15
const MIN_SUB := 1.0
const MAX_SUB := 99.0
const BOUNDS_PAD := 3
const BOUNDS_MIN_SPAN := 6


static func bounds(values: Array) -> Dictionary:
	var low := 999
	var high := -999
	for raw in values:
		var value := int(raw)
		low = mini(low, value)
		high = maxi(high, value)
	if low > high:
		low = 0
		high = 100
	var y_min := maxi(1, low - BOUNDS_PAD)
	var y_max := mini(99, high + BOUNDS_PAD)
	if y_max - y_min < BOUNDS_MIN_SPAN:
		y_max = mini(99, y_min + BOUNDS_MIN_SPAN)
		if y_max - y_min < BOUNDS_MIN_SPAN:
			y_min = maxi(1, y_max - BOUNDS_MIN_SPAN)
	return {"y_min": y_min, "y_max": y_max}


static func family_peak(peak_age: float, family: String) -> float:
	return clampf(peak_age + DevelopmentFamilies.offset(family), 20.0, 38.0)


static func phase(age: float, f_peak: float) -> float:
	if age < f_peak - GROW_WINDOW:
		return clampf((f_peak - GROW_WINDOW - age) / GROW_SPAN, GROW_FLOOR, 1.0)
	if age <= f_peak + PEAK_WINDOW:
		return 0.0
	return -clampf((age - (f_peak + PEAK_WINDOW)) / DECLINE_SPAN, DECLINE_FLOOR, DECLINE_CEIL)


static func band(age: float, peak_age: float) -> String:
	if age < peak_age - GROW_WINDOW:
		return "GROWING"
	if age <= peak_age + PEAK_WINDOW:
		return "PEAK"
	return "DECLINING"


static func env_up(facilities: int, coaching: int) -> float:
	return ENV_UP_BASE + ENV_UP_STEP * float(facilities - 1) + ENV_UP_STEP * float(coaching - 1)


static func env_down(facilities: int, coaching: int) -> float:
	return ENV_DOWN_BASE - ENV_DOWN_STEP * float(facilities - 1) \
		- ENV_DOWN_STEP * float(coaching - 1)


static func mentor(mentoring: int, has_mentor: bool) -> float:
	return MENTOR_BASE + MENTOR_STEP * float(mentoring) if has_mentor else MENTOR_BASE


static func noise(curve_seed: int, player_id: String, month_key: String, family: String,
		save_seed: int, live: bool = true) -> float:
	if not live:
		return 1.0
	var key := "%s|%s|%s" % [player_id, month_key, family]
	return NOISE_LOW + (NOISE_HIGH - NOISE_LOW) * MarketSeed.unit(save_seed, key, curve_seed)


static func delta_up(cur: float, ceiling: float, phase_value: float, env: float,
		mentor_value: float, noise_value: float) -> float:
	var gap := maxf(0.0, ceiling - cur)
	var damper := 1.0 / (1.0 + exp(-0.25 * (gap - 2.0)))
	return minf(gap, BASE_UP * phase_value * env * mentor_value * noise_value * damper)


static func delta_down(cur: float, floor_value: float, phase_value: float, env: float,
		noise_value: float) -> float:
	var floor_d := clampf((cur - floor_value) / 25.0, 0.0, 1.0)
	return maxf(-(cur - MIN_SUB), BASE_DOWN * phase_value * env * noise_value * floor_d)


static func step_sub(cur: float, ceiling: float, floor_value: float, phase_value: float,
		env: float, mentor_value: float, noise_value: float) -> float:
	var delta := 0.0
	if phase_value > 0.0:
		delta = delta_up(cur, ceiling, phase_value, env, mentor_value, noise_value)
	elif phase_value < 0.0:
		delta = delta_down(cur, floor_value, phase_value, env, noise_value)
	return clampf(cur + delta, MIN_SUB, MAX_SUB)


static func project(subs: Dictionary, ceiling: Dictionary, floor_map: Dictionary,
		peak_age: float, role: String, grades: Dictionary, has_mentor: bool,
		from_age: float, to_age: float, curve_seed: int = 0,
		player_id: String = "", save_seed: int = 0) -> Array:
	var facilities := int(grades.get("facilities", 3))
	var coaching := int(grades.get("coaching", 3))
	var mentoring := int(grades.get("mentoring", 3))
	var up := env_up(facilities, coaching)
	var down := env_down(facilities, coaching)
	var mentor_value := mentor(mentoring, has_mentor)
	var current := {}
	for key in subs:
		current[str(key)] = float(subs[key])
	var out: Array = []
	var age := from_age
	while age <= to_age:
		var total := 0
		for key in current:
			var family := DevelopmentFamilies.family_of(str(key))
			if DevelopmentFamilies.frozen(str(key), role):
				total += int(round(current[key]))
				continue
			var f_peak := family_peak(peak_age, family)
			var value := phase(age, f_peak)
			var cell := step_sub(float(current[key]), float(ceiling.get(key, MAX_SUB)),
				float(floor_map.get(key, MIN_SUB)), value, up if value > 0.0 else down,
				mentor_value, noise(curve_seed, player_id, "%.2f" % age, family, save_seed, false))
			current[key] = cell
			total += int(round(cell))
		out.append({"age": age, "subs": current.duplicate()})
		age += 1.0
	return out
