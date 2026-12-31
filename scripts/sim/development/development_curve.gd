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
		from_age: float, to_age: float, _curve_seed: int = 0,
		_player_id: String = "", _save_seed: int = 0, free_agent: bool = false) -> Array:
	if from_age > to_age + 0.0001:
		return []
	var facilities := int(grades.get("facilities", 3))
	var coaching := int(grades.get("coaching", 3))
	var mentoring := int(grades.get("mentoring", 3))
	var up := env_up(facilities, coaching)
	var down_env := FREE_AGENT_DOWN if free_agent else env_down(facilities, coaching)
	var mentor_value := MENTOR_BASE if free_agent else mentor(mentoring, has_mentor)
	var keys := PackedStringArray()
	var current := PackedFloat64Array()
	var caps := PackedFloat64Array()
	var floors := PackedFloat64Array()
	var family_list: Array = []
	var family_peaks := PackedFloat64Array()
	var family_members: Array = []
	for raw_key in subs:
		var key := str(raw_key)
		keys.append(key)
		var index := keys.size() - 1
		current.append(float(subs[raw_key]))
		caps.append(float(ceiling.get(raw_key, MAX_SUB)))
		floors.append(float(floor_map.get(raw_key, MIN_SUB)))
		if DevelopmentFamilies.frozen(key, role):
			continue
		var family := DevelopmentFamilies.family_of(key)
		var fi: int = family_list.find(family)
		if fi < 0:
			fi = family_list.size()
			family_list.append(family)
			family_peaks.append(family_peak(peak_age, family))
			family_members.append(PackedInt32Array())
		var members: PackedInt32Array = family_members[fi]
		members.append(index)
		family_members[fi] = members
	var out: Array = [{"age": from_age, "subs": _snapshot(keys, current)}]
	var year := 0
	while from_age + float(year + 1) <= to_age + 0.0001:
		for month in range(1, 13):
			var step_age := from_age + float(year * 12 + month) / 12.0
			for fi in range(family_list.size()):
				var f_peak := family_peaks[fi]
				var value := 0.0
				if step_age < f_peak - GROW_WINDOW:
					value = (f_peak - GROW_WINDOW - step_age) / GROW_SPAN
					if value < GROW_FLOOR:
						value = GROW_FLOOR
					elif value > 1.0:
						value = 1.0
				elif step_age > f_peak + PEAK_WINDOW:
					value = (step_age - (f_peak + PEAK_WINDOW)) / DECLINE_SPAN
					if value < DECLINE_FLOOR:
						value = DECLINE_FLOOR
					elif value > DECLINE_CEIL:
						value = DECLINE_CEIL
					value = -value
				if value == 0.0 or (free_agent and value > 0.0):
					continue
				var members: PackedInt32Array = family_members[fi]
				if value > 0.0:
					_step_growth(current, caps, members, value, up, mentor_value)
				else:
					_step_decline(current, floors, members, value, down_env)
		out.append({"age": from_age + float(year + 1), "subs": _snapshot(keys, current)})
		year += 1
	return out


static func _step_growth(current: PackedFloat64Array, caps: PackedFloat64Array,
		members: PackedInt32Array, value: float, up: float, mentor_value: float) -> void:
	var growth := BASE_UP * value * up * mentor_value
	for raw_index in members:
		var index: int = raw_index
		var cur := current[index]
		var gap := caps[index] - cur
		if gap < 0.0:
			gap = 0.0
		var damper := 1.0 / (1.0 + exp(-0.25 * (gap - 2.0)))
		var delta := growth * damper
		if delta > gap:
			delta = gap
		cur += delta
		if cur < MIN_SUB:
			cur = MIN_SUB
		elif cur > MAX_SUB:
			cur = MAX_SUB
		current[index] = cur


static func _step_decline(current: PackedFloat64Array, floors: PackedFloat64Array,
		members: PackedInt32Array, value: float, down_env: float) -> void:
	var decline := BASE_DOWN * value * down_env
	for raw_index in members:
		var index: int = raw_index
		var cur := current[index]
		var floor_d := (cur - floors[index]) / 25.0
		if floor_d < 0.0:
			floor_d = 0.0
		elif floor_d > 1.0:
			floor_d = 1.0
		var delta := decline * floor_d
		var lowest := -(cur - MIN_SUB)
		if delta < lowest:
			delta = lowest
		cur += delta
		if cur < MIN_SUB:
			cur = MIN_SUB
		elif cur > MAX_SUB:
			cur = MAX_SUB
		current[index] = cur


static func _snapshot(keys: PackedStringArray, values: PackedFloat64Array) -> Dictionary:
	var out := {}
	for index in range(keys.size()):
		out[keys[index]] = values[index]
	return out


static func round_subs(float_subs: Dictionary) -> Dictionary:
	var out := {}
	for key in float_subs:
		out[str(key)] = clampi(FCRatings.half_up(float(float_subs[key])), 1, FCRatings.MAX)
	return out


static func project_cards(subs: Dictionary, ceiling: Dictionary, floor_map: Dictionary,
		peak_age: float, role: String, grades: Dictionary, has_mentor: bool,
		from_age: float, to_age: float, intl_rep: int = 1, curve_seed: int = 0,
		player_id: String = "", save_seed: int = 0, free_agent: bool = false) -> Array:
	var out: Array = []
	for raw in project(subs, ceiling, floor_map, peak_age, role, grades, has_mentor,
			from_age, to_age, curve_seed, player_id, save_seed, free_agent):
		var point: Dictionary = raw
		var int_subs := round_subs(point.get("subs", {}))
		var card := FCRatings.card(int_subs, role, intl_rep)
		out.append({"age": float(point.get("age", from_age)), "ovr": int(card["ovr"]),
			"subs": int_subs})
	return out
