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
const NATION_YOUTH_PROFILES := {
	"Brazil": [80, 92],
	"Argentina": [80, 92],
	"Uruguay": [78, 90],
	"Colombia": [78, 90],
	"Ecuador": [78, 90],
	"Chile": [78, 90],
	"Paraguay": [76, 88],
	"Peru": [76, 88],
	"Bolivia": [76, 88],
	"Venezuela": [76, 88],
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
	var base := float(youth_gap_range(facilities, coaching)["base"])
	var gap := int(round(base + MarketSeed.unit(seed, "youth_potential|" + player_id, 117)
		* YOUTH_GAP_JITTER))
	if MarketSeed.mix(seed, "wonderkid|" + player_id, 119) % WONDERKID_ODDS == 0:
		gap += WONDERKID_BONUS
	var out := clampi(ovr + gap, ovr, FCRatings.MAX)
	if nationality != "" and NATION_YOUTH_PROFILES.has(nationality):
		var band: Array = NATION_YOUTH_PROFILES[nationality]
		var low := int(band[0])
		var high := int(band[1])
		var u := MarketSeed.unit(seed, "nation_potential|" + player_id, 121)
		var target := low + int(round(u * float(high - low)))
		out = maxi(out, clampi(target, ovr, FCRatings.MAX))
	return out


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
