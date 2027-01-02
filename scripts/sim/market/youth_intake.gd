class_name YouthIntake
extends RefCounted


const ROLES := ["GK", "RB", "RCB", "LCB", "LB", "RDM", "LDM", "RW", "CAM", "LW", "ST"]
const ROLE_POOL := ["GK", "RB", "RCB", "LCB", "LB", "RDM", "LDM", "RW", "CAM", "LW", "ST",
	"RCB", "LCB", "RDM", "LDM", "CAM", "RW", "LW", "ST", "ST"]
const START_MIN := 40
const START_MAX := 80
const START_BASE_FLOOR := 41.0
const START_REP_LIFT := 10.0
const START_GRADE_LIFT := 6.0
const START_SKEW_SPAN := 18.0
const START_SKEW_EXP := 1.55
const START_AGE_MIN := 16
const START_AGE_MAX := 18
const START_AGE_SPAN := 2.0
const START_BUCKETS := 10000.0
const DEFAULT_GRADE := 3
const PLAYER_COLUMNS := ["id", "club_id", "name", "full_name", "number", "role", "pos", "ovr",
	"pac", "sho", "pas", "dri", "def", "phy", "height", "gk_div", "gk_han", "gk_kic", "gk_ref",
	"gk_spd", "squad", "ord", "espn_id", "age", "nationality", "date_of_birth", "subs",
	"extras", "ratings_matched", "homegrown_club_id", "roster"]


static func names() -> Dictionary:
	return PlayerNameGen.pools()


static func write_players(rows: Array) -> bool:
	if rows.is_empty():
		return true
	if LeagueSaveSchema.columns("player").has("full_name"):
		return PLDatabase.insert_many("player", PLAYER_COLUMNS, rows)
	var at := PLAYER_COLUMNS.find("full_name")
	var columns: Array = PLAYER_COLUMNS.duplicate()
	columns.remove_at(at)
	var trimmed: Array = []
	for raw in rows:
		var row: Array = (raw as Array).duplicate()
		row.remove_at(at)
		trimmed.append(row)
	return PLDatabase.insert_many("player", columns, trimmed)


static func apply(save: LeagueSave, season_index: int, date: String,
		competitions: Array = []) -> Dictionary:
	var state := YouthIntakeRun.begin(save, season_index, date, competitions)
	while not YouthIntakeRun.step(state, -1):
		pass
	return state["result"]


static func _intake_clubs(save: LeagueSave, seed: int, season_index: int, date: String,
		scoped: bool, competitions: Array) -> Dictionary:
	var clubs := 0
	var players := 0
	var by_club := {}
	var grades := grades_map()
	for row in PLDatabase.rows("SELECT * FROM club ORDER BY id;"):
		var club: Dictionary = row
		var cid := str(club.get("competition_id", ""))
		if scoped and not competitions.has(cid):
			continue
		if not scoped and not save.full_actives().has(cid):
			continue
		if int(club.get("stub", 0)) == 1:
			continue
		var club_id := str(club["id"])
		var count := intake_count(club_id, seed, season_index)
		var made := _club(save, club, count, seed, season_index, date, grades)
		if made > 0:
			clubs += 1
			players += made
			by_club[club_id] = made
	return {"clubs": clubs, "players": players, "by_club": by_club}


static func intake_count(club_id: String, seed: int, season_index: int) -> int:
	var weight := clampf(float(MarketFinance.reputation(club_id)) / 100.0, 0.0, 1.0)
	var base := 2 + int(round(weight * 6.0))
	var jitter := (MarketSeed.mix(seed, club_id, season_index * 13 + 3) % 3) - 1
	return clampi(base + jitter, 2, 8)


static func starting_ovr(seed: int, player_id: String, salt: int, reputation: int,
		facilities: int, coaching: int, age: int) -> int:
	var floor_ovr := _starting_floor(reputation, facilities, coaching)
	var u1 := _unit10000(seed, player_id, salt + 1)
	var u2 := _unit10000(seed, player_id + "|a", salt + 11)
	var u3 := _unit10000(seed, player_id + "|bb", salt + 17)
	var bell := (u1 + u2 + u3) / 3.0
	var skew := pow(bell, START_SKEW_EXP)
	var age_bump := clampf(float(age - START_AGE_MIN), 0.0, START_AGE_SPAN)
	return clampi(roundi(floor_ovr + START_SKEW_SPAN * skew + age_bump), START_MIN, START_MAX)


static func starting_band(reputation: int, facilities: int, coaching: int, age: int) -> Array:
	var floor_ovr := _starting_floor(reputation, facilities, coaching)
	var age_bump := clampf(float(age - START_AGE_MIN), 0.0, START_AGE_SPAN)
	var min_ovr := clampi(roundi(floor_ovr + age_bump), START_MIN, START_MAX)
	var max_ovr := clampi(roundi(floor_ovr + START_SKEW_SPAN + age_bump), START_MIN, START_MAX)
	return [min_ovr, max_ovr]


static func grades_map() -> Dictionary:
	var out := {}
	if not PLDatabase.table_exists("club_academy"):
		return out
	for row in PLDatabase.rows(
			"SELECT club_id, facilities, coaching FROM club_academy ORDER BY club_id;"):
		out[str(row.get("club_id", ""))] = {
			"facilities": int(row.get("facilities", DEFAULT_GRADE)),
			"coaching": int(row.get("coaching", DEFAULT_GRADE)),
		}
	return out


static func _starting_floor(reputation: int, facilities: int, coaching: int) -> float:
	var rep_norm := clampf(float(reputation) / 100.0, 0.0, 1.0)
	var grade_norm := clampf(float(clampi(facilities, 1, 5) + clampi(coaching, 1, 5) - 2)
		/ 8.0, 0.0, 1.0)
	return START_BASE_FLOOR + START_REP_LIFT * rep_norm + START_GRADE_LIFT * grade_norm


static func _unit10000(seed: int, player_id: String, salt: int) -> float:
	return float(MarketSeed.mix(seed, player_id, salt) % int(START_BUCKETS)) / START_BUCKETS


static func _grades_for(club_id: String, grades: Dictionary = {}) -> Dictionary:
	if grades.has(club_id):
		var row: Dictionary = grades[club_id]
		return {"facilities": int(row.get("facilities", DEFAULT_GRADE)),
			"coaching": int(row.get("coaching", DEFAULT_GRADE))}
	if PLDatabase.table_exists("club_academy"):
		var direct := PLDatabase.row(
			"SELECT facilities, coaching FROM club_academy WHERE club_id = ?;", [club_id])
		if not direct.is_empty():
			return {"facilities": int(direct.get("facilities", DEFAULT_GRADE)),
				"coaching": int(direct.get("coaching", DEFAULT_GRADE))}
	return {"facilities": DEFAULT_GRADE, "coaching": DEFAULT_GRADE}


static func _club(save: LeagueSave, club: Dictionary, count: int, seed: int,
		season_index: int, date: String, grades: Dictionary = {}) -> int:
	var club_id := str(club["id"])
	var nationality := _nationality(club)
	var club_grades := _grades_for(club_id, grades)
	var reputation := MarketFinance.reputation(club_id)
	var ord_row := PLDatabase.row("SELECT COALESCE(MAX(ord), -1) AS n FROM player WHERE club_id = ?;",
		[club_id])
	var ord := int(ord_row.get("n", -1))
	var made := 0
	var candidate_ids: Array = []
	for n in range(count):
		candidate_ids.append("Y%d-%s-%02d" % [season_index, club_id, n + 1])
	var taken := _taken(candidate_ids)
	var name_taken := _club_names_taken(club_id)
	var values: Array = []
	for n in range(count):
		var id := str(candidate_ids[n])
		if taken.has(id):
			continue
		var salt := season_index * 101 + n
		var age := 16 + MarketSeed.mix(seed, id, salt) % 3
		var ovr := starting_ovr(seed, id, salt, reputation,
			int(club_grades["facilities"]), int(club_grades["coaching"]), age)
		var role: String = ROLE_POOL[MarketSeed.mix(seed, id, salt + 2) % ROLE_POOL.size()]
		var pair := PlayerNameGen.generate(nationality, seed, id, salt + 3, name_taken)
		name_taken[JobPeople.normalise_name(str(pair["name"]))] = true
		name_taken[JobPeople.normalise_name(str(pair["full_name"]))] = true
		var height := 168 + MarketSeed.mix(seed, id, salt + 5) % 28
		var attrs := _attributes(ovr, role)
		var dob := _dob(date, age, seed, id, salt)
		ord += 1
		values.append([id, club_id, str(pair["name"]), str(pair["full_name"]), 0, role, role,
			ovr, attrs["pac"], attrs["sho"], attrs["pas"], attrs["dri"], attrs["def"],
			attrs["phy"], height, attrs["gk"][0], attrs["gk"][1], attrs["gk"][2],
			attrs["gk"][3], attrs["gk"][4], "academy", ord, "", age, nationality, dob,
			JSON.stringify(attrs["subs"]), JSON.stringify({"potential": ovr}), 0, club_id,
			"academy"])
	if not values.is_empty() and write_players(values):
		made = values.size()
	return made


static func _club_names_taken(club_id: String) -> Dictionary:
	var out := {}
	for raw in JobPeople.club_names(club_id):
		out[JobPeople.normalise_name(str(raw))] = true
	var select := "name, full_name" if LeagueSaveSchema.columns("player").has("full_name") \
		else "name"
	for row in PLDatabase.rows("SELECT %s FROM player WHERE club_id = ?;" % select, [club_id]):
		out[JobPeople.normalise_name(str(row.get("name", "")))] = true
		var full := str(row.get("full_name", ""))
		out[JobPeople.normalise_name(full if full != "" else str(row.get("name", "")))] = true
	return out


static func _taken(ids_in: Array) -> Dictionary:
	var out := {}
	for row in PLDatabase.select_in("SELECT id FROM player WHERE", "id", ids_in):
		out[str(row.get("id", ""))] = true
	return out


static func _nationality(club: Dictionary) -> String:
	var code := MarketWindows.country_of_club(club)
	var by_code := {
		"ENG": "England", "WAL": "England", "SCO": "Scotland", "NIR": "England",
		"ESP": "Spain", "GER": "Germany", "ITA": "Italy", "FRA": "France",
		"NED": "Netherlands", "POR": "Portugal", "BRA": "Brazil",
		"ARG": "Argentina", "BOL": "Bolivia", "CHI": "Chile", "COL": "Colombia",
		"ECU": "Ecuador", "PAR": "Paraguay", "PER": "Peru", "URU": "Uruguay",
		"VEN": "Venezuela",
		"BEL": "Belgium", "TUR": "Turkey", "CZE": "Czechia", "AUT": "Austria",
		"POL": "Poland", "GRE": "Greece", "NOR": "Norway", "DEN": "Denmark",
		"SUI": "Switzerland", "SWE": "Sweden", "ISR": "Israel",
		"JPN": "Japan", "KOR": "South Korea", "AUS": "Australia", "NZL": "New Zealand",
	}
	if by_code.has(code):
		return str(by_code[code])
	var country := str(club.get("country", ""))
	if by_code.has(country):
		return str(by_code[country])
	if names().has(country):
		return country
	return "Default"


static func _dob(date: String, age: int, seed: int, id: String, salt: int) -> String:
	var year := int(date.substr(0, 4)) - age
	var month := 1 + MarketSeed.mix(seed, id, salt + 6) % 12
	var day := 1 + MarketSeed.mix(seed, id, salt + 7) % 28
	return "%04d-%02d-%02d" % [year, month, day]


static func _attributes(ovr: int, role: String) -> Dictionary:
	var subs := FCRatings.synthesize_for(ovr, role, 0)
	var faces := FCRatings.face_stats(subs)
	var gk := FCRatings.keeper_stats(subs)
	return {
		"subs": subs,
		"pac": faces["pace"], "sho": faces["shooting"], "pas": faces["passing"],
		"dri": faces["dribbling"], "def": faces["defending"], "phy": faces["physic"],
		"gk": [gk["div"], gk["han"], gk["kic"], gk["ref"], gk["spd"]],
	}
