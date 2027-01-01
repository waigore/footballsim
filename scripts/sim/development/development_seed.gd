class_name DevelopmentSeed
extends RefCounted


const OUTFIELD_MEAN := 27.0
const OUTFIELD_SD := 2.5
const OUTFIELD_LOW := 23.0
const OUTFIELD_HIGH := 33.0
const KEEPER_MEAN := 29.5
const KEEPER_SD := 2.5
const KEEPER_LOW := 25.0
const KEEPER_HIGH := 35.0
const SALT_PEAK := 101
const SALT_CURVE := 103
const YOUTH_GAP_BASE := 8.0
const YOUTH_GAP_SPAN := 14.0
const YOUTH_GAP_JITTER := 4.0
const WONDERKID_ODDS := 25
const WONDERKID_BONUS := 6
const YOUTH_CORE_BASE := 7.0
const YOUTH_CORE_SPAN := 6.0
const YOUTH_CORE_JITTER := 4.0
const YOUTH_COMPRESS_ABOVE := 62.0
const YOUTH_COMPRESS_RATE := 0.35
const YOUTH_CORE_MIN_GAP := 3.0
const YOUTH_GRADE_LOW_WEIGHT := 0.30
const YOUTH_GRADE_HIGH_WEIGHT := 0.70
const YOUTH_GENERATIONAL_ROLL := 0.006
const YOUTH_ELITE_ROLL := 0.036
const YOUTH_STANDOUT_ROLL := 0.146
const YOUTH_GENERATIONAL_ADD := 12.0
const YOUTH_GENERATIONAL_FLOOR := 84.0
const YOUTH_GENERATIONAL_GRADE := 11.0
const YOUTH_GENERATIONAL_SPAN := 4.5
const YOUTH_ELITE_ADD := 8.0
const YOUTH_ELITE_FLOOR := 79.0
const YOUTH_ELITE_GRADE := 10.0
const YOUTH_ELITE_SPAN := 5.0
const YOUTH_STANDOUT_ADD := 5.0
const YOUTH_STANDOUT_SPAN := 4.0
const YOUTH_BUCKETS := 10000.0
const SALT_YOUTH_CORE_A := 141
const SALT_YOUTH_CORE_B := 143
const SALT_YOUTH_TAIL_ROLL := 145
const SALT_YOUTH_TAIL_SPAN := 147
const NATION_YOUTH_TILT := {
	"Brazil": {"points": 3, "tail": 1.35},
	"Argentina": {"points": 3, "tail": 1.35},
	"Uruguay": {"points": 2, "tail": 1.20},
	"Colombia": {"points": 2, "tail": 1.20},
	"Ecuador": {"points": 2, "tail": 1.20},
	"Chile": {"points": 2, "tail": 1.20},
	"Paraguay": {"points": 1, "tail": 1.10},
	"Peru": {"points": 1, "tail": 1.10},
	"Bolivia": {"points": 1, "tail": 1.10},
	"Venezuela": {"points": 1, "tail": 1.10},
}


static func peak_age(player_id: String, role: String, seed: int) -> float:
	var normal := _normal(seed, player_id, SALT_PEAK)
	if role == "GK":
		return clampf(KEEPER_MEAN + KEEPER_SD * normal, KEEPER_LOW, KEEPER_HIGH)
	return clampf(OUTFIELD_MEAN + OUTFIELD_SD * normal, OUTFIELD_LOW, OUTFIELD_HIGH)


static func curve_seed(player_id: String, seed: int) -> int:
	return MarketSeed.mix(seed, "development|" + player_id, SALT_CURVE)


static func potential(ovr: int, peak_age: float, age: float, seed: int,
		player_id: String) -> int:
	var room := maxf(0.0, peak_age - age)
	var u := 0.3 + 0.7 * MarketSeed.unit(seed, "potential|" + player_id, 105)
	return clampi(ovr + int(round(room * 1.1 * u)), ovr, FCRatings.MAX)


static func youth_gap_range(facilities: int, coaching: int) -> Dictionary:
	var room := clampf(float(facilities + coaching - 2) / 8.0, 0.0, 1.0)
	var base := YOUTH_GAP_BASE + room * YOUTH_GAP_SPAN
	var low := int(round(base))
	return {"base": base, "low": low, "high": low + int(YOUTH_GAP_JITTER)}


static func mean_peak_age(role: String) -> float:
	return KEEPER_MEAN if role == "GK" else OUTFIELD_MEAN


static func youth_potential(ovr: int, facilities: int, coaching: int, seed: int,
		player_id: String, nationality: String = "") -> int:
	var grade := _youth_grade_norm(facilities, coaching)
	var core := (_unit10000(seed, player_id, SALT_YOUTH_CORE_A)
		+ _unit10000(seed, player_id + "|b", SALT_YOUTH_CORE_B)) / 2.0
	var raw_gap := YOUTH_CORE_BASE + YOUTH_CORE_SPAN * grade + YOUTH_CORE_JITTER * core
	var compress := maxf(0.0, (float(ovr) - YOUTH_COMPRESS_ABOVE) * YOUTH_COMPRESS_RATE)
	var core_pot := float(ovr) + maxf(YOUTH_CORE_MIN_GAP, raw_gap - compress)
	var tilt := youth_nation_tilt(nationality)
	var weight := (YOUTH_GRADE_LOW_WEIGHT + YOUTH_GRADE_HIGH_WEIGHT * grade) * float(tilt["tail"])
	var roll := _unit10000(seed, player_id + "|rr", SALT_YOUTH_TAIL_ROLL)
	var tail_unit := _unit10000(seed, player_id + "|sss", SALT_YOUTH_TAIL_SPAN)
	if roll < YOUTH_GENERATIONAL_ROLL * weight:
		core_pot = maxf(core_pot + YOUTH_GENERATIONAL_ADD,
			YOUTH_GENERATIONAL_FLOOR + YOUTH_GENERATIONAL_GRADE * grade
				+ YOUTH_GENERATIONAL_SPAN * tail_unit)
	elif roll < YOUTH_ELITE_ROLL * weight:
		core_pot = maxf(core_pot + YOUTH_ELITE_ADD,
			YOUTH_ELITE_FLOOR + YOUTH_ELITE_GRADE * grade + YOUTH_ELITE_SPAN * tail_unit)
	elif roll < YOUTH_STANDOUT_ROLL * weight:
		core_pot += YOUTH_STANDOUT_ADD + YOUTH_STANDOUT_SPAN * tail_unit
	var out := roundi(core_pot + float(tilt["points"]))
	return clampi(out, clampi(ovr, 1, FCRatings.MAX), FCRatings.MAX)


static func youth_potential_outlook(facilities: int, coaching: int) -> Dictionary:
	var grade := _youth_grade_norm(facilities, coaching)
	var base := YOUTH_CORE_BASE + YOUTH_CORE_SPAN * grade
	var low := roundi(base)
	var high := low + roundi(YOUTH_CORE_JITTER)
	var elite_pct := YOUTH_ELITE_ROLL * 100.0 * (YOUTH_GRADE_LOW_WEIGHT + YOUTH_GRADE_HIGH_WEIGHT * grade)
	return {"base": base, "low": low, "high": high, "elite_pct": elite_pct}


static func youth_nation_tilt(nationality: String) -> Dictionary:
	if NATION_YOUTH_TILT.has(nationality):
		return NATION_YOUTH_TILT[nationality]
	return {"points": 0, "tail": 1.0}


static func _unit10000(seed: int, key: String, salt: int) -> float:
	return float(MarketSeed.mix(seed, key, salt) % int(YOUTH_BUCKETS)) / YOUTH_BUCKETS


static func _youth_grade_norm(facilities: int, coaching: int) -> float:
	return clampf(float(clampi(facilities, 1, 5) + clampi(coaching, 1, 5) - 2) / 8.0, 0.0, 1.0)


static func fallback_dob(player_id: String, age: int, seed: int, anchor: String,
		fallback_age: int = 24) -> String:
	var years := age if age > 0 else fallback_age
	var month := 1 + MarketSeed.mix(seed, "dob|" + player_id, 107) % 12
	var day := 1 + MarketSeed.mix(seed, "dob|" + player_id, 109) % 28
	var base := FixtureCalendar.days_from(anchor if anchor != "" else "2000-01-01")
	var birth := FixtureCalendar.date_from(base - int(round(float(years) * 365.25)))
	return "%s-%02d-%02d" % [birth.substr(0, 4), month, day]


static func _normal(seed: int, player_id: String, salt: int) -> float:
	var u1 := (float(MarketSeed.mix(seed, "peak|" + player_id, salt) % 9999) + 1.0) / 10000.0
	var u2 := (float(MarketSeed.mix(seed, "peak2|" + player_id, salt + 2) % 9999) + 1.0) / 10000.0
	return sqrt(-2.0 * log(u1)) * cos(2.0 * PI * u2)
