class_name FastDevelopment
extends RefCounted


const GUARD_KEY := "fast_dev_season_%s"
const EUROPE_CYCLE := "europe"
const ITERATIONS := 12
const DEFAULT_GRADE := 3
const PLAYER_UPDATE := ("UPDATE player SET subs = ?, pac = ?, sho = ?, pas = ?, dri = ?, "
	+ "def = ?, phy = ?, gk_div = ?, gk_han = ?, gk_kic = ?, gk_ref = ?, gk_spd = ?, "
	+ "ovr = ?, extras = ? WHERE id = ?;")
const DEV_UPDATE := "UPDATE player_development SET sub_exact = ? WHERE player_id = ?;"


static func apply(save: LeagueSave, played_index: int, date: String,
		competitions: Array = [], cycle: String = "", scoped: bool = false) -> Dictionary:
	var out := {"ok": false, "reason": "", "skipped": false, "evaluated": 0, "players": 0}
	var reason := _ready_reason(save)
	if reason != "":
		out["reason"] = reason
		return out
	var key := GUARD_KEY % (cycle if cycle != "" else "single")
	if str(save.meta.get(key, "")) == str(played_index):
		out["ok"] = true
		out["skipped"] = true
		return out
	var fast := _fast_competitions(save, competitions, scoped)
	var europe := cycle == EUROPE_CYCLE
	if fast.is_empty() and not europe:
		out["ok"] = true
		return out
	var rows := _load_rows(save, fast, europe)
	out["evaluated"] = rows.size()
	out["players"] = _build_and_write(save, rows, played_index, date)
	if int(out["players"]) > 0:
		_invalidate()
	save.put_meta(key, str(played_index))
	out["ok"] = true
	return out


static func _ready_reason(save: LeagueSave) -> String:
	if save == null or not save.ensure_open():
		return "no_save"
	if not PLDatabase.table_exists("player") or not PLDatabase.table_exists("club"):
		return "no_tables"
	return ""


static func _fast_competitions(save: LeagueSave, competitions: Array,
		scoped: bool) -> Array:
	var out: Array = []
	var seen := {}
	var source: Array = save.fast_competition_ids() \
		if competitions.is_empty() and not scoped else competitions
	for raw in source:
		var cid := str(raw)
		if seen.has(cid):
			continue
		seen[cid] = true
		if save.is_fast(cid):
			out.append(cid)
	return out


static func _load_rows(save: LeagueSave, fast: Array, europe: bool) -> Array:
	if fast.is_empty() and not europe:
		return []
	var has_dev := PLDatabase.table_exists("player_development")
	var has_fin := PLDatabase.table_exists("club_finance")
	var dev_join: String = ""
	if has_dev:
		dev_join = " LEFT JOIN player_development d ON d.player_id = p.id"
	var fin_join: String = ""
	if has_fin:
		fin_join = " LEFT JOIN club_finance f ON f.club_id = p.club_id"
	var dev_cols := ("NULL AS dev_id, 0 AS potential, 0.0 AS peak_age, 0 AS curve_seed, "
		+ "'{}' AS sub_exact, '{}' AS sub_ceiling, '{}' AS sub_floor, '' AS dob_fallback, ")
	if has_dev:
		dev_cols = ("d.player_id AS dev_id, d.potential, d.peak_age, d.curve_seed, "
			+ "d.sub_exact, d.sub_ceiling, d.sub_floor, d.dob_fallback, ")
	var rep_col: String = "COALESCE(f.reputation, 0)" if has_fin else "0"
	var clauses := PackedStringArray()
	var binds: Array = []
	if not fast.is_empty():
		clauses.append("(c.stub = 0 AND c.competition_id IN ("
			+ ConstraintCommon.marks(fast.size()) + "))")
		for raw in fast:
			binds.append(str(raw))
	if europe:
		clauses.append("p.club_id = ''" + (" AND d.player_id IS NULL" if has_dev else ""))
	var sql: String = ("SELECT p.id, p.club_id, p.role, p.age, p.date_of_birth, p.ovr, p.subs, "
		+ "p.extras, c.capacity, COALESCE(c.competition_id, '') AS competition_id, "
		+ rep_col + " AS reputation, " + dev_cols + "1 AS _one FROM player p "
		+ "LEFT JOIN club c ON c.id = p.club_id" + dev_join + fin_join + " WHERE ("
		+ " OR ".join(clauses) + ")" + PlayerRoster.senior() + " ORDER BY p.id;")
	return PLDatabase.rows(sql, binds)


static func _build_and_write(save: LeagueSave, rows: Array, played_index: int,
		date: String) -> int:
	var seed := int(str(save.meta.get("seed", "0")))
	var grades := _grades(save, rows, seed)
	var player_bindings: Array = []
	var dev_bindings: Array = []
	for raw in rows:
		var result := _develop_row(raw, played_index, date, seed, grades)
		if result.has("player"):
			player_bindings.append(result["player"])
		if result.has("dev"):
			dev_bindings.append(result["dev"])
	if player_bindings.is_empty() and dev_bindings.is_empty():
		return 0
	PLDatabase.transaction("BEGIN TRANSACTION;")
	var wrote_players := PLDatabase.update_many(PLAYER_UPDATE, player_bindings)
	var wrote_dev := wrote_players and PLDatabase.update_many(DEV_UPDATE, dev_bindings)
	if not wrote_players or not wrote_dev:
		PLDatabase.transaction("ROLLBACK;")
		return 0
	PLDatabase.transaction("COMMIT;")
	return player_bindings.size()


static func _grades(save: LeagueSave, rows: Array, seed: int) -> Dictionary:
	var out := {}
	for raw in rows:
		var row: Dictionary = raw
		var club_id := str(row.get("club_id", ""))
		if club_id == "" or out.has(club_id):
			continue
		var cid := str(row.get("competition_id", ""))
		var reputation := _int(row.get("reputation", 0))
		if reputation <= 0:
			var clubs := int(save.rules_for(cid).get("clubs", 20))
			var club := {"capacity": _int(row.get("capacity", 0)), "competition_id": cid}
			reputation = MarketPurse.reputation(MarketWages.revenue_anchor(club), 0, clubs)
		var grades := DevelopmentBootstrap.grades_for(club_id, reputation, seed)
		out[club_id] = {
			"facilities": int(grades.get("facilities", DEFAULT_GRADE)),
			"coaching": int(grades.get("coaching", DEFAULT_GRADE)),
		}
	return out


static func _develop_row(raw: Variant, played_index: int, date: String, seed: int,
		grades: Dictionary) -> Dictionary:
	var row: Dictionary = raw
	var player_id := str(row.get("id", ""))
	var subs := _json(row.get("subs"))
	if player_id == "" or subs.is_empty():
		return {}
	var role := str(row.get("role", ""))
	var club_id := str(row.get("club_id", ""))
	var extras := _json(row.get("extras"))
	var intl := int(extras.get("international_reputation", 1))
	var dev := row.get("dev_id", null) != null and str(row.get("dev_id", "")) != ""
	var peak := _float(row.get("peak_age", 0.0)) if dev else 0.0
	if peak <= 0.0:
		peak = DevelopmentSeed.peak_age(player_id, role, seed)
	var curve := _int(row.get("curve_seed", 0)) if dev else 0
	if curve == 0:
		curve = DevelopmentSeed.curve_seed(player_id, seed)
	var age := _age(row, date)
	var ovr := _int(row.get("ovr", 1), 1)
	var potential := _int(row.get("potential", 0)) if dev else 0
	if potential <= 0:
		potential = int(extras.get("potential", 0))
	if potential <= 0:
		potential = DevelopmentSeed.potential(ovr, peak, age, seed, player_id)
	var extras_changed := int(extras.get("potential", -1)) != potential
	extras["potential"] = potential
	var grade: Dictionary = grades.get(club_id, {"facilities": DEFAULT_GRADE,
		"coaching": DEFAULT_GRADE})
	var facilities := int(grade.get("facilities", DEFAULT_GRADE))
	var coaching := int(grade.get("coaching", DEFAULT_GRADE))
	var context := {
		"role": role, "club_id": club_id, "age": age, "peak": peak,
		"up": DevelopmentCurve.env_up(facilities, coaching),
		"down": DevelopmentCurve.env_down(facilities, coaching),
		"room": maxf(0.0, float(potential - ovr)), "curve": curve,
		"prefix": "fast|%d" % played_index, "seed": seed, "player_id": player_id,
		"ceiling": _json(row.get("sub_ceiling")) if dev else {},
		"floor_map": _json(row.get("sub_floor")) if dev else {},
	}
	if club_id == "":
		context["down"] = DevelopmentCurve.FREE_AGENT_DOWN
	var exact_before := _json(row.get("sub_exact")) if dev else {}
	var exact_src: Dictionary = exact_before if not exact_before.is_empty() else subs
	return _collect(row, subs, exact_src, exact_before, extras, extras_changed, dev, intl,
		context)


static func _is_flat(age: float, peak: float, club_id: String, dev: bool,
		extras_changed: bool) -> bool:
	if dev or extras_changed or club_id == "":
		return false
	for raw_family in DevelopmentFamilies.ORDER:
		if DevelopmentCurve.phase(age,
				DevelopmentCurve.family_peak(peak, str(raw_family))) != 0.0:
			return false
	return true


static func _evolve(phase_value: float, cur: float, ceil_value: float,
		floor_value: float, cached: Dictionary, curve_seed: int, player_id: String,
		prefix: String, family: String, save_seed: int, up_env: float,
		down_env: float) -> float:
	var cell := cur
	if not bool(cached.get("noise_ready", false)):
		cached["noise"] = DevelopmentCurve.noise(curve_seed, player_id, prefix,
			family, save_seed, true)
		cached["noise_ready"] = true
	var noise_value := float(cached["noise"])
	if phase_value > 0.0:
		var up_scale := DevelopmentCurve.BASE_UP * phase_value * up_env \
			* DevelopmentCurve.MENTOR_BASE * noise_value
		for _i in range(ITERATIONS):
			var gap := maxf(0.0, ceil_value - cell)
			var damper := 1.0 / (1.0 + exp(-0.25 * (gap - 2.0)))
			var delta := minf(gap, up_scale * damper)
			cell = clampf(cell + delta, DevelopmentCurve.MIN_SUB,
				DevelopmentCurve.MAX_SUB)
	else:
		var down_scale := DevelopmentCurve.BASE_DOWN * phase_value \
			* down_env * noise_value
		for _i in range(ITERATIONS):
			var floor_d := clampf((cell - floor_value) / 25.0, 0.0, 1.0)
			var delta := maxf(-(cell - DevelopmentCurve.MIN_SUB),
				down_scale * floor_d)
			cell = clampf(cell + delta, DevelopmentCurve.MIN_SUB,
				DevelopmentCurve.MAX_SUB)
	return cell


static func _collect(row: Dictionary, subs: Dictionary, exact_src: Dictionary,
		exact_before: Dictionary, extras: Dictionary, extras_changed: bool, dev: bool,
		intl: int, context: Dictionary) -> Dictionary:
	var next_ints := {}
	var exact := {}
	var player_changed := extras_changed
	var dev_changed := false
	var role := str(context.get("role", ""))
	var club_id := str(context.get("club_id", ""))
	var age := float(context.get("age", 24.0))
	var peak := float(context.get("peak", 27.0))
	var room := float(context.get("room", 0.0))
	var up_env := float(context.get("up", 1.0))
	var down_env := float(context.get("down", 1.0))
	var curve_seed := int(context.get("curve", 0))
	var player_id := str(context.get("player_id", ""))
	var prefix := str(context.get("prefix", ""))
	var save_seed := int(context.get("seed", 0))
	var ceiling: Dictionary = context["ceiling"]
	var floor_map: Dictionary = context["floor_map"]
	if _is_flat(age, peak, club_id, dev, extras_changed):
		return {}
	var cache := {}
	for raw_key in subs.keys():
		var key := str(raw_key)
		var current_int := clampi(int(subs[raw_key]), 1, FCRatings.MAX)
		var cur := float(exact_src.get(raw_key, current_int))
		var family := DevelopmentFamilies.family_of(key)
		var next_int := current_int
		var next_exact := cur
		var key_dev_changed := dev and absf(float(exact_before.get(key, 0.0)) - cur) > 0.000001
		if family != "" and (role == "GK" or family != DevelopmentFamilies.GLOVES):
			var cached: Dictionary = cache.get(family, {})
			var phase_value := 0.0
			if cached.is_empty():
				phase_value = DevelopmentCurve.phase(age,
					DevelopmentCurve.family_peak(peak, family))
				cached = {"phase": phase_value, "noise": 1.0, "noise_ready": false}
				cache[family] = cached
			else:
				phase_value = float(cached["phase"])
			if club_id == "" and phase_value > 0.0:
				next_int = clampi(FCRatings.half_up(cur), 1, FCRatings.MAX)
				next_exact = cur
			else:
				var ceil_value := float(ceiling.get(key,
					clampf(cur + room, cur, DevelopmentCurve.MAX_SUB)))
				var floor_value := float(floor_map.get(key, clampf(0.55 * cur, 20.0, 55.0)))
				var cell := clampf(cur, DevelopmentCurve.MIN_SUB, DevelopmentCurve.MAX_SUB)
				if phase_value != 0.0:
					cell = _evolve(phase_value, cur, ceil_value, floor_value, cached,
						curve_seed, player_id, prefix, family, save_seed, up_env, down_env)
				next_exact = cell
				next_int = clampi(FCRatings.half_up(cell), 1, FCRatings.MAX)
				key_dev_changed = dev and absf(float(exact_before.get(key, 0.0))
					- next_exact) > 0.000001
		next_ints[key] = next_int
		exact[key] = next_exact
		if next_int != current_int:
			player_changed = true
		if key_dev_changed:
			dev_changed = true
	var out := {}
	if player_changed:
		var card := FCRatings.card(next_ints, str(row.get("role", "")), intl)
		var face: Dictionary = card["face"]
		var gk: Dictionary = card["gk"]
		out["player"] = [JSON.stringify(next_ints), int(face.get("pace", 0)),
			int(face.get("shooting", 0)), int(face.get("passing", 0)),
			int(face.get("dribbling", 0)), int(face.get("defending", 0)),
			int(face.get("physic", 0)), int(gk.get("div", 0)), int(gk.get("han", 0)),
			int(gk.get("kic", 0)), int(gk.get("ref", 0)), int(gk.get("spd", 0)),
			int(card["ovr"]), JSON.stringify(extras), str(row.get("id", ""))]
	if dev and dev_changed:
		out["dev"] = [JSON.stringify(exact), str(row.get("id", ""))]
	return out


static func _age(row: Dictionary, day: String) -> float:
	var dob_raw: Variant = row.get("date_of_birth", null)
	var dob := "" if dob_raw == null else str(dob_raw)
	if dob == "":
		var fallback_raw: Variant = row.get("dob_fallback", null)
		dob = "" if fallback_raw == null else str(fallback_raw)
	if dob == "" or day == "":
		return _float(row.get("age", 24), 24)
	return float(FixtureCalendar.days_from(day) - FixtureCalendar.days_from(dob)) / 365.25


static func _int(value: Variant, fallback: int = 0) -> int:
	return fallback if value == null else int(value)


static func _float(value: Variant, fallback: float = 0.0) -> float:
	return fallback if value == null else float(value)


static func _json(raw: Variant) -> Dictionary:
	if raw is Dictionary:
		return raw
	if raw == null:
		return {}
	var parsed: Variant = JSON.parse_string(str(raw)) if str(raw) != "" else null
	return parsed if parsed is Dictionary else {}


static func _invalidate() -> void:
	PLDatabase.execute(
		"INSERT INTO save_meta (key, value) VALUES ('fast_roster_gen', '1') "
		+ "ON CONFLICT(key) DO UPDATE SET value = CAST(CAST(value AS INTEGER) + 1 AS TEXT);")
	PLRepository.shared().invalidate()
	MarketShortlist.reset()
	PoissonModel.reset_means()
