class_name DevelopmentBootstrap
extends RefCounted


const SALT_FACILITIES := 111
const SALT_COACHING := 113
const SALT_MENTORING := 115
const GRADE_MIN := 1
const GRADE_MAX := 5


static func ensure(save: LeagueSave) -> Dictionary:
	if save == null or not save.ensure_open():
		return {"ok": false, "reason": "no_save", "clubs": 0, "players": 0}
	if not PLDatabase.table_exists("club_academy"):
		return {"ok": false, "reason": "no_tables", "clubs": 0, "players": 0}
	PLDatabase.execute(LeagueSaveDdlDevelopment.ROSTER_INDEX)
	var seed := int(str(save.meta.get("seed", "0")))
	var clubs := _seed_academy(save, seed)
	var players := _seed_players(save, seed, _grades_map())
	return {"ok": true, "clubs": clubs, "players": players}


static func ensure_new(save: LeagueSave) -> Dictionary:
	if save == null or not save.ensure_open():
		return {"ok": false, "reason": "no_save", "players": 0}
	if not PLDatabase.table_exists("player_development"):
		return {"ok": false, "reason": "no_tables", "players": 0}
	if not PLDatabase.row(
			"SELECT p.id FROM player p LEFT JOIN player_development d ON d.player_id = p.id "
			+ "WHERE d.player_id IS NULL LIMIT 1;").is_empty():
		var seed := int(str(save.meta.get("seed", "0")))
		return {"ok": true, "players": _seed_players(save, seed, _grades_map())}
	return {"ok": true, "players": 0}


static func grades_for(club_id: String, reputation: int, seed: int) -> Dictionary:
	return {
		"facilities": _grade(reputation, seed, club_id, SALT_FACILITIES),
		"coaching": _grade(reputation, seed, club_id, SALT_COACHING),
		"mentoring": _grade(reputation, seed, club_id, SALT_MENTORING),
	}


static func base_grade(reputation: int) -> int:
	if reputation < 25:
		return 1
	if reputation < 45:
		return 2
	if reputation < 65:
		return 3
	if reputation < 83:
		return 4
	return 5


static var _gloves: Dictionary = {}


static func _glove_keys() -> Dictionary:
	if _gloves.is_empty():
		for key in DevelopmentFamilies.MEMBERS[DevelopmentFamilies.GLOVES]:
			_gloves[str(key)] = true
	return _gloves


static func _development_row(save: LeagueSave, seed: int, row: Dictionary,
		subs: Dictionary, potential: int, month_key: String, anchor: String) -> Array:
	var player_id := str(row.get("id", ""))
	var role := str(row.get("role", ""))
	var age := int(row.get("age", 24))
	var ovr := int(row.get("ovr", 1))
	var dob := str(row.get("date_of_birth", ""))
	var peak := DevelopmentSeed.peak_age(player_id, role, seed)
	var curve := DevelopmentSeed.curve_seed(player_id, seed)
	var fallback := ""
	if dob == "":
		fallback = DevelopmentSeed.fallback_dob(player_id, age, seed, anchor)
	var room := float(potential - ovr)
	var frozen := _glove_keys() if role != "GK" else {}
	var exact := {}
	var ceiling := {}
	var floor_map := {}
	for key in subs:
		var initial := float(subs[key])
		exact[str(key)] = initial
		if frozen.has(str(key)):
			ceiling[str(key)] = initial
		else:
			ceiling[str(key)] = clampf(initial + room, initial, DevelopmentCurve.MAX_SUB)
		floor_map[str(key)] = clampf(0.55 * initial, 20.0, 55.0)
	return [player_id, potential, peak, curve, fallback, ovr,
		JSON.stringify(exact), JSON.stringify(ceiling), JSON.stringify(floor_map)]


static func _seed_academy(save: LeagueSave, seed: int) -> int:
	var rows: Array = []
	for row in PLDatabase.rows(
			"SELECT c.id, c.competition_id, f.reputation FROM club c "
			+ "JOIN club_finance f ON f.club_id = c.id WHERE c.stub = 0 ORDER BY c.id;"):
		var cid := str(row.get("id", ""))
		if not save.full_actives().has(str(row.get("competition_id", ""))):
			continue
		var grades := grades_for(cid, int(row.get("reputation", 0)), seed)
		rows.append([cid, grades["facilities"], grades["coaching"], grades["mentoring"]])
	PLDatabase.insert_many("club_academy",
		["club_id", "facilities", "coaching", "mentoring"], rows, "IGNORE")
	return rows.size()


static func _grades_map() -> Dictionary:
	var out := {}
	for row in PLDatabase.rows("SELECT * FROM club_academy;"):
		out[str(row.get("club_id", ""))] = {
			"facilities": int(row.get("facilities", 3)),
			"coaching": int(row.get("coaching", 3)),
			"mentoring": int(row.get("mentoring", 3)),
		}
	return out


static func _seed_players(save: LeagueSave, seed: int, academy: Dictionary) -> int:
	var anchor := save.current_date()
	var month_key := anchor.substr(0, 7) if anchor != "" else "1970-01"
	var development: Array = []
	var history: Array = []
	var marks: Array = []
	var binds: Array = []
	for cid in save.full_actives():
		marks.append("?")
		binds.append(str(cid))
	if marks.is_empty():
		return 0
	for row in PLDatabase.rows(
			"SELECT p.id, p.role, p.ovr, p.age, p.subs, p.date_of_birth, p.roster, p.club_id, "
			+ "p.nationality, c.competition_id FROM player p JOIN club c ON c.id = p.club_id "
			+ "LEFT JOIN player_development d ON d.player_id = p.id "
			+ "WHERE d.player_id IS NULL AND c.competition_id IN ("
			+ ",".join(PackedStringArray(marks)) + ");", binds):
		var role := str(row.get("role", ""))
		var ovr := int(row.get("ovr", 1))
		var age := int(row.get("age", 24))
		var subs := _json(row.get("subs"))
		if subs.is_empty():
			continue
		var peak := DevelopmentSeed.peak_age(str(row.get("id", "")), role, seed)
		var potential := int(DevelopmentSeed.potential(ovr, peak, float(age), seed,
			str(row.get("id", ""))))
		if str(row.get("roster", "senior")) == "academy":
			var grades: Dictionary = academy.get(str(row.get("club_id", "")),
				{"facilities": 3, "coaching": 3, "mentoring": 3})
			potential = DevelopmentSeed.youth_potential(ovr, int(grades["facilities"]),
				int(grades["coaching"]), seed, str(row.get("id", "")),
				str(row.get("nationality", "")))
		development.append(_development_row(save, seed, row, subs, potential, month_key, anchor))
		history.append([str(row.get("id", "")), month_key, float(age), ovr])
	PLDatabase.transaction("BEGIN TRANSACTION;")
	var stored := PLDatabase.insert_many("player_development",
		["player_id", "potential", "peak_age", "curve_seed", "dob_fallback", "base_ovr",
			"sub_exact", "sub_ceiling", "sub_floor"], development, "REPLACE")
	stored = stored and PLDatabase.insert_many("player_development_history",
		["player_id", "month_key", "age_years", "ovr"], history, "REPLACE")
	PLDatabase.transaction("COMMIT;")
	if not stored:
		return 0
	return development.size()


static func grades(club_id: String) -> Dictionary:
	if club_id == "" or not PLDatabase.table_exists("club_academy"):
		return {"facilities": 3, "coaching": 3, "mentoring": 3}
	var row := PLDatabase.row("SELECT * FROM club_academy WHERE club_id = ?;", [club_id])
	if row.is_empty():
		return {"facilities": 3, "coaching": 3, "mentoring": 3}
	return {
		"facilities": int(row.get("facilities", 3)),
		"coaching": int(row.get("coaching", 3)),
		"mentoring": int(row.get("mentoring", 3)),
	}


static func _grade(reputation: int, seed: int, club_id: String, salt: int) -> int:
	var base := base_grade(reputation)
	var jitter := (MarketSeed.mix(seed, club_id, salt) % 3) - 1
	return clampi(base + jitter, GRADE_MIN, GRADE_MAX)


static func _json(raw: Variant) -> Dictionary:
	if raw is Dictionary:
		return raw
	var parsed: Variant = JSON.parse_string(str(raw)) if str(raw) != "" else null
	return parsed if parsed is Dictionary else {}
