class_name DevelopmentTick
extends RefCounted


const LAST_MONTH_KEY := "dev_last_month"
const MENTOR_MIN_AGE := 26
const MENTOR_MIN_OVR := 75
const MENTOR_OVR_GAP := 3


static func advance(save: LeagueSave, from_date: String, to_date: String) -> Dictionary:
	if save == null or from_date == "" or to_date == "" or to_date <= from_date:
		return {"ok": false, "months": 0}
	var months: Array = month_starts(from_date, to_date)
	for day in months:
		month(save, str(day))
	return {"ok": true, "months": months.size()}


static func month_starts(from_date: String, to_date: String) -> Array:
	var out: Array = []
	if from_date == "" or to_date == "":
		return out
	var year := int(from_date.substr(0, 4))
	var month := int(from_date.substr(5, 2)) + 1
	while true:
		if month > 12:
			month = 1
			year += 1
		var candidate := "%04d-%02d-01" % [year, month]
		if candidate > to_date:
			break
		out.append(candidate)
		month += 1
	return out


static func month(save: LeagueSave, day: String) -> Dictionary:
	if save == null or not save.ensure_open() or day == "":
		return {"ok": false, "reason": "no_save", "ticked": 0}
	if not PLDatabase.table_exists("player_development"):
		return {"ok": false, "reason": "no_tables", "ticked": 0}
	var month_key := day.substr(0, 7)
	if str(save.meta.get(LAST_MONTH_KEY, "")) == month_key:
		return {"ok": true, "skipped": true, "ticked": 0}
	var seed := int(str(save.meta.get("seed", "0")))
	var grades := _club_grades(save, seed)
	var players := _players(save)
	var mentors := mentor_index(players)
	var ticked := 0
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for row in players:
		if _tick_player(save, row, month_key, day, seed, grades, mentors):
			ticked += 1
	PLDatabase.transaction("COMMIT;")
	save.put_meta(LAST_MONTH_KEY, month_key)
	_invalidate()
	var promoted := AcademyPromotion.run_ai_month(save, day)
	DevelopmentConstraints.scan("promote", {
		"records": promoted.get("records", []),
		"trigger": "monthly",
		"cap": AcademyPromotion.AI_MONTH_CAP,
	})
	for player_id in promoted.get("ids", []):
		DevelopmentConstraints.scan("promote", {"player_id": str(player_id)})
	DevelopmentConstraints.scan("tick", {"month": month_key})
	return {"ok": true, "skipped": false, "ticked": ticked,
		"promoted": int(promoted.get("promoted", 0))}


static func _players(save: LeagueSave) -> Array:
	var out: Array = []
	var columns := ("p.id, p.club_id, p.role, p.age, p.date_of_birth, p.ovr, p.subs, p.extras, "
		+ "d.potential, d.peak_age, d.curve_seed, d.sub_exact, d.sub_ceiling, d.sub_floor, "
		+ "d.dob_fallback, d.last_tick_month, ")
	var full := save.full_actives()
	var binds: Array = []
	var scope := "c.competition_id = ''"
	if not full.is_empty():
		var marks := ConstraintCommon.marks(full.size())
		for raw in full:
			binds.append(str(raw))
		scope = "c.competition_id IN (" + marks + ") OR c.competition_id = ''"
	for row in PLDatabase.rows(
			"SELECT " + columns + "c.competition_id FROM player p "
			+ "JOIN club c ON c.id = p.club_id "
			+ "JOIN player_development d ON d.player_id = p.id "
			+ "WHERE " + scope + " ORDER BY p.id;", binds):
		out.append(row)
	for row in PLDatabase.rows(
			"SELECT " + columns + "'' AS competition_id FROM player p "
			+ "JOIN player_development d ON d.player_id = p.id "
			+ "WHERE p.club_id = '' ORDER BY p.id;"):
		out.append(row)
	return out


static func _tick_player(save: LeagueSave, row: Dictionary, month_key: String, day: String,
		seed: int, grades: Dictionary, mentors: Dictionary) -> bool:
	var player_id := str(row.get("id", ""))
	var role := str(row.get("role", ""))
	var club_id := str(row.get("club_id", ""))
	if str(row.get("last_tick_month", "")) == month_key:
		return false
	var subs := _float_subs(row)
	if subs.is_empty():
		return false
	var ceiling := _json(row.get("sub_ceiling"))
	var floor_map := _json(row.get("sub_floor"))
	var peak := float(row.get("peak_age", 27.0))
	var curve := int(row.get("curve_seed", 0))
	var age := _age(row, day)
	var room := grades.get(club_id, {"facilities": 3, "coaching": 3, "mentoring": 3})
	var has_mentor := mentors.get(player_id, false)
	var up := DevelopmentCurve.env_up(int(room["facilities"]), int(room["coaching"]))
	var down := DevelopmentCurve.env_down(int(room["facilities"]), int(room["coaching"]))
	if club_id == "":
		down = DevelopmentCurve.FREE_AGENT_DOWN
	var mentor_value := DevelopmentCurve.mentor(int(room["mentoring"]), has_mentor)
	var next := {}
	for key in subs:
		var family := DevelopmentFamilies.family_of(str(key))
		if DevelopmentFamilies.frozen(str(key), role):
			next[str(key)] = subs[key]
			continue
		var f_peak := DevelopmentCurve.family_peak(peak, family)
		var value := DevelopmentCurve.phase(age, f_peak)
		if club_id == "" and value > 0.0:
			next[str(key)] = subs[key]
			continue
		var current := float(subs[key])
		var cell := DevelopmentCurve.step_sub(current,
			float(ceiling.get(key, DevelopmentCurve.MAX_SUB)),
			float(floor_map.get(key, DevelopmentCurve.MIN_SUB)), value,
			up if value > 0.0 else down, mentor_value,
			DevelopmentCurve.noise(curve, player_id, month_key, family, seed, true))
		next[str(key)] = cell
	_write_player(row, next, month_key, age)
	return true


static func _write_player(row: Dictionary, next: Dictionary, month_key: String,
		age: float) -> void:
	var player_id := str(row.get("id", ""))
	var role := str(row.get("role", ""))
	var extras := _json(row.get("extras"))
	var intl := int(extras.get("international_reputation", 1))
	var subs := {}
	var exact := {}
	for key in next:
		var cell := float(next[key])
		exact[str(key)] = cell
		subs[str(key)] = clampi(FCRatings.half_up(cell), 1, FCRatings.MAX)
	var card := FCRatings.card(subs, role, intl)
	var face: Dictionary = card["face"]
	var gk: Dictionary = card["gk"]
	extras["potential"] = int(row.get("potential", card["ovr"]))
	var bindings: Array = [JSON.stringify(subs),
		int(face.get("pace", 0)), int(face.get("shooting", 0)), int(face.get("passing", 0)),
		int(face.get("dribbling", 0)), int(face.get("defending", 0)),
		int(face.get("physic", 0)), int(gk.get("div", 0)), int(gk.get("han", 0)),
		int(gk.get("kic", 0)), int(gk.get("ref", 0)), int(gk.get("spd", 0)),
		int(card["ovr"]), JSON.stringify(extras), player_id]
	PLDatabase.execute(
		"UPDATE player SET subs = ?, pac = ?, sho = ?, pas = ?, dri = ?, def = ?, phy = ?, "
		+ "gk_div = ?, gk_han = ?, gk_kic = ?, gk_ref = ?, gk_spd = ?, ovr = ?, extras = ? "
		+ "WHERE id = ?;", bindings)
	PLDatabase.execute(
		"UPDATE player_development SET sub_exact = ?, last_tick_month = ? WHERE player_id = ?;",
		[JSON.stringify(exact), month_key, player_id])
	var previous := int(row.get("ovr", 0))
	var changed := int(card["ovr"]) != previous
	var half_year := month_key.ends_with("-01") or month_key.ends_with("-07")
	if changed or half_year:
		PLDatabase.execute(
			"INSERT OR REPLACE INTO player_development_history (player_id, month_key, age_years, ovr) "
			+ "VALUES (?, ?, ?, ?);", [player_id, month_key, age, int(card["ovr"])])


static func _age(row: Dictionary, day: String) -> float:
	var dob := str(row.get("date_of_birth", ""))
	if dob == "":
		dob = str(row.get("dob_fallback", ""))
	if dob == "" or day == "":
		return float(int(row.get("age", 24)))
	return float(FixtureCalendar.days_from(day) - FixtureCalendar.days_from(dob)) / 365.25


static func _club_grades(save: LeagueSave, seed: int) -> Dictionary:
	var out := {}
	if not PLDatabase.table_exists("club_academy"):
		return out
	var full := save.full_actives()
	if full.is_empty():
		return out
	var marks := ConstraintCommon.marks(full.size())
	var binds: Array = []
	for raw in full:
		binds.append(str(raw))
	for row in PLDatabase.rows(
			"SELECT a.club_id, a.facilities, a.coaching, a.mentoring, c.competition_id, "
			+ "f.reputation FROM club_academy a JOIN club c ON c.id = a.club_id "
			+ "JOIN club_finance f ON f.club_id = a.club_id WHERE c.stub = 0 "
			+ "AND c.competition_id IN (" + marks + ");", binds):
		var cid := str(row.get("club_id", ""))
		if int(row.get("facilities", 0)) <= 0:
			out[cid] = DevelopmentBootstrap.grades_for(cid, int(row.get("reputation", 0)), seed)
			continue
		out[cid] = {"facilities": int(row.get("facilities", 3)),
			"coaching": int(row.get("coaching", 3)), "mentoring": int(row.get("mentoring", 3))}
	return out


static func has_mentor(player_id: String, players: Array) -> bool:
	if player_id == "" or players.is_empty():
		return false
	return bool(mentor_index(players).get(player_id, false))


static func mentor_index(players: Array) -> Dictionary:
	var seniors := {}
	for row in players:
		var club_id := str(row.get("club_id", ""))
		if club_id == "":
			continue
		var family := str(MarketValuation.FAMILY.get(str(row.get("role", "")), ""))
		if family == "" or int(row.get("age", 0)) < MENTOR_MIN_AGE:
			continue
		if not seniors.has(club_id):
			seniors[club_id] = {}
		var table: Dictionary = seniors[club_id]
		var slot: Dictionary = table.get(family, {"first": -1, "first_id": "", "second": -1})
		var ovr := int(row.get("ovr", 0))
		if ovr > int(slot["first"]):
			slot["second"] = int(slot["first"])
			slot["first"] = ovr
			slot["first_id"] = str(row.get("id", ""))
		elif ovr > int(slot["second"]):
			slot["second"] = ovr
		table[family] = slot
		seniors[club_id] = table
	var out := {}
	for row in players:
		var club_id := str(row.get("club_id", ""))
		var player_id := str(row.get("id", ""))
		if club_id == "":
			out[player_id] = false
			continue
		var family := str(MarketValuation.FAMILY.get(str(row.get("role", "")), ""))
		var table: Dictionary = seniors.get(club_id, {})
		var slot: Dictionary = table.get(family, {})
		var best := -1
		if not slot.is_empty():
			best = int(slot["second"]) if str(slot["first_id"]) == player_id \
				else int(slot["first"])
		var ovr := int(row.get("ovr", 0))
		out[player_id] = best >= MENTOR_MIN_OVR or best >= ovr + MENTOR_OVR_GAP
	return out


static func _float_subs(dev: Dictionary) -> Dictionary:
	var out := {}
	var source := _json(dev.get("sub_exact"))
	for key in source:
		out[str(key)] = float(source[key])
	return out


static func _json(raw: Variant) -> Dictionary:
	if raw is Dictionary:
		return raw
	var parsed: Variant = JSON.parse_string(str(raw)) if str(raw) != "" else null
	return parsed if parsed is Dictionary else {}


static func _invalidate() -> void:
	PLRepository.shared().invalidate()
	MarketShortlist.reset()
	MarketNeeds.invalidate()
	PoissonModel.reset_means()
