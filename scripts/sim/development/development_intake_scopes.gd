class_name DevelopmentIntakeScopes
extends RefCounted


const ID_INTAKE_CALIBRATION := "C-DEV-10"
const COHORT_SEED := 3114
const LEAGUE_REPS := [92, 88, 86, 84, 82, 80, 78, 75, 72, 68, 64, 60, 56, 52, 48, 44, 40, 36, 32, 28]
const LEAGUE_SEASONS := 5
const LEAGUE_PER_CLUB := 6
const ELITE_CLUBS := 200
const ELITE_SEASONS := 1
const ELITE_PER_CLUB := 10
const ELITE_REP := 90
const ELITE_GRADE := 5
const TILT_CLUBS := 40
const TILT_SEASONS := 2
const TILT_PER_CLUB := 10
const TILT_REP := 80
const TILT_GRADE := 4
const LOW_CLUBS := 20
const LOW_SEASONS := 1
const LOW_PER_CLUB := 10
const LOW_REP := 30
const LOW_GRADE := 1
const SOUTH_NATION := "Brazil"
const REP_FLOOR := 0
const REP_CEILING := 100
const MAX_LEAGUE_85 := 0.10
const MAX_LEAGUE_90 := 0.05
const MAX_LEAGUE_95 := 0.015
const MAX_LEAGUE_99 := 0.006
const MAX_ELITE_85 := 0.22
const MAX_ELITE_90 := 0.09
const MAX_ELITE_95 := 0.02
const MAX_ELITE_99 := 0.006
const MIN_TILT_MEAN_GAIN := 1.0
const MAX_TILT_MEAN_GAIN := 6.0
const MIN_TILT_85_GAIN := 0.01
const FLOOD_ADD := 20
const HARD_FLOOR := 80
const SYNTH_MIN := 40
const SYNTH_MAX := 80
const SEASON_SALT_SPAN := 101
const SHARE_KEYS := ["85+", "90+", "95+", "99"]

static var _synthesis_ready := false
static var _synthesis_cache: Array = []
static var _cohort_ready := false
static var _cohort_cache: Array = []


static func intake(ctx: Dictionary = {}) -> Array:
	var found: Array = []
	found.append_array(_academy_grades())
	found.append_array(_players())
	found.append_array(_synthesis())
	found.append_array(_cohorts(ctx))
	return found


static func clear_cache() -> void:
	_synthesis_ready = false
	_synthesis_cache = []
	_cohort_ready = false
	_cohort_cache = []


static func _academy_grades() -> Array:
	var found: Array = []
	for row in PLDatabase.rows(
			"SELECT c.id, a.club_id AS academy, a.facilities, a.coaching FROM club c "
			+ "JOIN save_competition sc ON sc.competition_id = c.competition_id "
			+ "LEFT JOIN club_academy a ON a.club_id = c.id "
			+ "WHERE c.stub = 0 AND sc.active = 1 AND sc.detail = 'full' "
			+ "AND EXISTS (SELECT 1 FROM player p WHERE p.club_id = c.id "
			+ "AND p.roster = 'academy' AND p.id LIKE 'Y%-%') ORDER BY c.id;"):
		var club_id := str(row.get("id", ""))
		if row.get("academy", null) == null:
			found.append(DevelopmentConstraints.breach(ID_INTAKE_CALIBRATION,
				"%s has academy intake players without club_academy grades" % club_id))
			continue
		var facilities := _as_int(row.get("facilities", null), 0)
		var coaching := _as_int(row.get("coaching", null), 0)
		if facilities < 1 or facilities > 5 or coaching < 1 or coaching > 5:
			found.append(DevelopmentConstraints.breach(ID_INTAKE_CALIBRATION,
				"%s academy grades sit outside 1..5" % club_id))
	return found


static func _players() -> Array:
	var found: Array = []
	var seed := _save_seed()
	for row in PLDatabase.rows(
			"SELECT p.id, p.role, p.subs, p.ovr, p.extras, p.nationality, p.homegrown_club_id, "
			+ "p.club_id, d.base_ovr, d.potential, a.facilities, a.coaching "
			+ "FROM player p JOIN player_development d ON d.player_id = p.id "
			+ "JOIN club g ON g.id = COALESCE(NULLIF(p.homegrown_club_id, ''), p.club_id) "
			+ "LEFT JOIN club_academy a ON a.club_id = g.id "
			+ "WHERE p.id LIKE 'Y%-%' AND g.stub = 0 ORDER BY p.id;"):
		var pid := str(row.get("id", ""))
		var role := str(row.get("role", ""))
		var subs := _subs(row.get("subs", ""))
		var extras := _subs(row.get("extras", ""))
		var intl_rep := int(extras.get("international_reputation", 1))
		var card := FCRatings.card(subs, role, intl_rep)
		if int(card["ovr"]) != _as_int(row.get("ovr", null), 0):
			found.append(DevelopmentConstraints.breach(ID_INTAKE_CALIBRATION,
				"%s stored card overall does not match its derived sub-stats" % pid))
		var facilities := _as_int(row.get("facilities", null), 3)
		var coaching := _as_int(row.get("coaching", null), 3)
		var base_ovr := _as_int(row.get("base_ovr", null), 0)
		if not _band_holds(base_ovr, facilities, coaching):
			found.append(DevelopmentConstraints.breach(ID_INTAKE_CALIBRATION,
				"%s starting overall %d sits outside its calibrated band" % [pid, base_ovr]))
		var potential := _as_int(row.get("potential", null), 0)
		if potential < base_ovr or potential > FCRatings.MAX:
			found.append(DevelopmentConstraints.breach(ID_INTAKE_CALIBRATION,
				"%s potential %d sits outside %d..%d" % [pid, potential, base_ovr, FCRatings.MAX]))
			continue
		var expected := DevelopmentSeed.youth_potential(base_ovr, facilities, coaching, seed,
			pid, str(row.get("nationality", "")))
		if potential != expected:
			found.append(DevelopmentConstraints.breach(ID_INTAKE_CALIBRATION,
				"%s potential %d does not match the skewed curve (%d)" % [pid, potential, expected]))
	return found


static func _band_holds(base_ovr: int, facilities: int, coaching: int) -> bool:
	var low_band := YouthIntake.starting_band(REP_FLOOR, facilities, coaching,
		YouthIntake.START_AGE_MIN)
	var high_band := YouthIntake.starting_band(REP_CEILING, facilities, coaching,
		YouthIntake.START_AGE_MAX)
	return base_ovr >= int(low_band[0]) and base_ovr <= int(high_band[1])


static func _synthesis() -> Array:
	if _synthesis_ready:
		return _synthesis_cache.duplicate(true)
	var found: Array = []
	for role in YouthIntake.ROLES:
		for target in range(SYNTH_MIN, SYNTH_MAX + 1):
			var subs := FCRatings.synthesize_for(target, str(role), 0)
			var ovr := int(FCRatings.card(subs, str(role), 1)["ovr"])
			if ovr != target:
				found.append(DevelopmentConstraints.breach(ID_INTAKE_CALIBRATION,
					"youth role %s target %d synthesized to overall %d" % [str(role), target, ovr]))
				break
	_synthesis_ready = true
	_synthesis_cache = found
	return found.duplicate(true)


static func _cohorts(ctx: Dictionary) -> Array:
	if ctx.is_empty():
		if not _cohort_ready:
			_cohort_cache = _envelope({})
			_cohort_ready = true
		return _cohort_cache.duplicate(true)
	return _envelope(ctx)


static func _envelope(ctx: Dictionary) -> Array:
	var found: Array = []
	var league := _cohort(LEAGUE_REPS, LEAGUE_SEASONS, LEAGUE_PER_CLUB, 0, 0, "", ctx)
	_collect_band(found, league)
	_cap_cohort(found, "league", league, MAX_LEAGUE_85, MAX_LEAGUE_90, MAX_LEAGUE_95, MAX_LEAGUE_99)
	var elite := _cohort(_filled(ELITE_REP, ELITE_CLUBS), ELITE_SEASONS, ELITE_PER_CLUB,
		ELITE_GRADE, ELITE_GRADE, "", ctx)
	_collect_band(found, elite)
	_cap_cohort(found, "elite", elite, MAX_ELITE_85, MAX_ELITE_90, MAX_ELITE_95, MAX_ELITE_99)
	if int(elite["c90"]) < 1 or int(elite["c95"]) < 1:
		found.append(DevelopmentConstraints.breach(ID_INTAKE_CALIBRATION,
			"elite cohort did not reach generational potential"))
	var neutral := _cohort(_filled(TILT_REP, TILT_CLUBS), TILT_SEASONS, TILT_PER_CLUB,
		TILT_GRADE, TILT_GRADE, "", ctx)
	_collect_band(found, neutral)
	var south := _cohort(_filled(TILT_REP, TILT_CLUBS), TILT_SEASONS, TILT_PER_CLUB,
		TILT_GRADE, TILT_GRADE, SOUTH_NATION, ctx)
	_collect_band(found, south)
	var low := _cohort(_filled(LOW_REP, LOW_CLUBS), LOW_SEASONS, LOW_PER_CLUB,
		LOW_GRADE, LOW_GRADE, SOUTH_NATION, ctx)
	_collect_band(found, low)
	_tilt(found, neutral, south, low)
	return found


static func _cohort(reps: Array, seasons: int, per: int, facilities: int, coaching: int,
		nationality: String, ctx: Dictionary) -> Dictionary:
	var total := 0
	var sum := 0
	var c85 := 0
	var c90 := 0
	var c95 := 0
	var c99 := 0
	var peak := 0
	var low := FCRatings.MAX
	var below := 0
	var band: Array = []
	for season in range(seasons):
		for club_index in range(reps.size()):
			var rep := int(reps[club_index])
			var fac := facilities if facilities > 0 else DevelopmentBootstrap.base_grade(rep)
			var coa := coaching if coaching > 0 else DevelopmentBootstrap.base_grade(rep)
			for slot in range(per):
				var player_id := "Y%d-C%03d-%02d" % [season, club_index, slot]
				var salt := season * SEASON_SALT_SPAN + slot
				var age := YouthIntake.START_AGE_MIN + MarketSeed.mix(COHORT_SEED, player_id, salt) % 3
				var ovr := YouthIntake.starting_ovr(COHORT_SEED, player_id, salt, rep, fac, coa, age)
				var bounds := YouthIntake.starting_band(rep, fac, coa, age)
				if ovr < int(bounds[0]) or ovr > int(bounds[1]):
					band.append("%s starting overall %d sits outside %d..%d" % [player_id, ovr, int(bounds[0]), int(bounds[1])])
				var potential := _potential(ovr, fac, coa, player_id, nationality, ctx)
				total += 1
				sum += potential
				if potential >= 85:
					c85 += 1
				if potential >= 90:
					c90 += 1
				if potential >= 95:
					c95 += 1
				if potential >= FCRatings.MAX:
					c99 += 1
				if potential > peak:
					peak = potential
				if potential < low:
					low = potential
				if potential < HARD_FLOOR:
					below += 1
	return {"n": total, "sum": sum, "c85": c85, "c90": c90, "c95": c95, "c99": c99,
		"max": peak, "min": low, "below80": below, "band": band}


static func _potential(ovr: int, facilities: int, coaching: int, player_id: String,
		nationality: String, ctx: Dictionary) -> int:
	var value := DevelopmentSeed.youth_potential(ovr, facilities, coaching, COHORT_SEED,
		player_id, nationality)
	if bool(ctx.get("elite_flood", false)):
		value = mini(FCRatings.MAX, value + FLOOD_ADD)
	if bool(ctx.get("hard_floor", false)) and DevelopmentSeed.NATION_YOUTH_TILT.has(nationality):
		value = maxi(value, HARD_FLOOR)
	return value


static func _tilt(found: Array, neutral: Dictionary, south: Dictionary, low: Dictionary) -> void:
	var neutral_n := float(maxi(int(neutral["n"]), 1))
	var south_n := float(maxi(int(south["n"]), 1))
	var gain := float(int(south["sum"])) / south_n - float(int(neutral["sum"])) / neutral_n
	if gain < MIN_TILT_MEAN_GAIN or gain > MAX_TILT_MEAN_GAIN:
		found.append(DevelopmentConstraints.breach(ID_INTAKE_CALIBRATION,
			"south american potential mean lift %.2f sits outside %.2f..%.2f" % [gain,
			MIN_TILT_MEAN_GAIN, MAX_TILT_MEAN_GAIN]))
	var south85 := float(int(south["c85"])) / south_n
	var neutral85 := float(int(neutral["c85"])) / neutral_n
	if south85 < neutral85 + MIN_TILT_85_GAIN:
		found.append(DevelopmentConstraints.breach(ID_INTAKE_CALIBRATION,
			"south american 85+ share %.3f lacks a modest lift over %.3f" % [south85, neutral85]))
	var south90 := float(int(south["c90"])) / south_n
	var neutral90 := float(int(neutral["c90"])) / neutral_n
	if south90 <= neutral90:
		found.append(DevelopmentConstraints.breach(ID_INTAKE_CALIBRATION,
			"south american 90+ share %.3f does not exceed %.3f" % [south90, neutral90]))
	if int(south["below80"]) == 0 or int(low["below80"]) == 0:
		found.append(DevelopmentConstraints.breach(ID_INTAKE_CALIBRATION,
			"south american youth hit an 80+ hard floor"))


static func _collect_band(found: Array, stats: Dictionary) -> void:
	for raw in (stats["band"] as Array):
		found.append(DevelopmentConstraints.breach(ID_INTAKE_CALIBRATION, str(raw)))


static func _cap_cohort(found: Array, label: String, stats: Dictionary, cap85: float,
		cap90: float, cap95: float, cap99: float) -> void:
	var count := float(maxi(int(stats["n"]), 1))
	var shares := {
		"85+": float(int(stats["c85"])) / count,
		"90+": float(int(stats["c90"])) / count,
		"95+": float(int(stats["c95"])) / count,
		"99": float(int(stats["c99"])) / count,
	}
	var caps := {"85+": cap85, "90+": cap90, "95+": cap95, "99": cap99}
	for key in SHARE_KEYS:
		if float(shares[key]) > float(caps[key]):
			found.append(DevelopmentConstraints.breach(ID_INTAKE_CALIBRATION,
				"%s cohort %s potential share %.3f exceeds %.3f" % [label, key,
				float(shares[key]), float(caps[key])]))


static func _filled(value: int, count: int) -> Array:
	var out: Array = []
	for _index in range(count):
		out.append(value)
	return out


static func _save_seed() -> int:
	if not PLDatabase.table_exists("save_meta"):
		return 0
	var row := PLDatabase.row("SELECT value FROM save_meta WHERE key = 'seed';")
	return int(str(row.get("value", "0")))


static func _subs(raw: Variant) -> Dictionary:
	if raw is Dictionary:
		return raw
	var text := str(raw)
	if text == "":
		return {}
	var parsed: Variant = JSON.parse_string(text)
	return parsed if parsed is Dictionary else {}


static func _as_int(value: Variant, fallback: int) -> int:
	if value == null:
		return fallback
	return int(str(value))
