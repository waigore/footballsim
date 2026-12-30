class_name YouthIntake
extends RefCounted


const NAMES_PATH := "res://data/youth_names.json"
const ROLES := ["GK", "RB", "RCB", "LCB", "LB", "RDM", "LDM", "RW", "CAM", "LW", "ST"]
const ROLE_POOL := ["GK", "RB", "RCB", "LCB", "LB", "RDM", "LDM", "RW", "CAM", "LW", "ST",
	"RCB", "LCB", "RDM", "LDM", "CAM", "RW", "LW", "ST", "ST"]
const PLAYER_COLUMNS := ["id", "club_id", "name", "number", "role", "pos", "ovr", "pac",
	"sho", "pas", "dri", "def", "phy", "height", "gk_div", "gk_han", "gk_kic", "gk_ref",
	"gk_spd", "squad", "ord", "espn_id", "age", "nationality", "date_of_birth", "subs",
	"extras", "ratings_matched", "homegrown_club_id", "roster"]

static var _names: Dictionary = {}


static func names() -> Dictionary:
	if not _names.is_empty():
		return _names
	var text := FileAccess.get_file_as_string(NAMES_PATH)
	var parsed: Variant = JSON.parse_string(text) if text != "" else null
	_names = parsed if parsed is Dictionary else {}
	return _names


static func apply(save: LeagueSave, season_index: int, date: String,
		competitions: Array = []) -> Dictionary:
	if save == null or not save.ensure_open():
		return {"ok": false, "reason": "no_save", "clubs": 0, "players": 0}
	if date == "":
		date = save.current_date()
	var seed := int(str(save.meta.get("seed", "0")))
	var scoped := not competitions.is_empty()
	PLDatabase.transaction("BEGIN TRANSACTION;")
	var totals := _intake_clubs(save, seed, season_index, date, scoped, competitions)
	PLDatabase.transaction("COMMIT;")
	MarketFinance.invalidate()
	PLRepository.shared().invalidate()
	return {"ok": true, "clubs": totals["clubs"], "players": totals["players"],
		"by_club": totals["by_club"], "date": date}


static func _intake_clubs(save: LeagueSave, seed: int, season_index: int, date: String,
		scoped: bool, competitions: Array) -> Dictionary:
	var clubs := 0
	var players := 0
	var by_club := {}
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
		var made := _club(save, club, count, seed, season_index, date)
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


static func tier(club_id: String) -> Array:
	var rep := MarketFinance.reputation(club_id)
	if rep >= 75:
		return [64, 80]
	if rep >= 50:
		return [56, 72]
	if rep >= 25:
		return [48, 64]
	return [42, 58]


static func _club(save: LeagueSave, club: Dictionary, count: int, seed: int,
		season_index: int, date: String) -> int:
	var club_id := str(club["id"])
	var nationality := _nationality(club)
	var pool: Dictionary = names().get(nationality, names().get("Default", {}))
	var firsts: Array = pool.get("first", ["Alex"])
	var lasts: Array = pool.get("last", ["Novak"])
	var tier_band := tier(club_id)
	var ord_row := PLDatabase.row("SELECT COALESCE(MAX(ord), -1) AS n FROM player WHERE club_id = ?;",
		[club_id])
	var ord := int(ord_row.get("n", -1))
	var made := 0
	var candidate_ids: Array = []
	for n in range(count):
		candidate_ids.append("Y%d-%s-%02d" % [season_index, club_id, n + 1])
	var taken := _taken(candidate_ids)
	var manager_names := JobPeople.club_names(club_id)
	var values: Array = []
	for n in range(count):
		var id := str(candidate_ids[n])
		if taken.has(id):
			continue
		var salt := season_index * 101 + n
		var age := 16 + MarketSeed.mix(seed, id, salt) % 3
		var ovr := int(tier_band[0]) + MarketSeed.mix(seed, id, salt + 1) \
			% (int(tier_band[1]) - int(tier_band[0]) + 1)
		var role: String = ROLE_POOL[MarketSeed.mix(seed, id, salt + 2) % ROLE_POOL.size()]
		var name := _pick_name(firsts, lasts, seed, id, salt, 0)
		if JobPeople.clashes(name, manager_names):
			for attempt in range(1, maxi(firsts.size() * lasts.size(), 1)):
				var alt := _pick_name(firsts, lasts, seed, id, salt, attempt)
				if not JobPeople.clashes(alt, manager_names):
					name = alt
					break
		var height := 168 + MarketSeed.mix(seed, id, salt + 5) % 28
		var attrs := _attributes(ovr, role, seed, id, salt)
		ovr = int(FCRatings.card(attrs["subs"], role, 1)["ovr"])
		var dob := _dob(date, age, seed, id, salt)
		ord += 1
		values.append([id, club_id, name, 0, role, role, ovr, attrs["pac"], attrs["sho"],
			attrs["pas"], attrs["dri"], attrs["def"], attrs["phy"], height,
			attrs["gk"][0], attrs["gk"][1], attrs["gk"][2], attrs["gk"][3],
			attrs["gk"][4], "academy", ord, "", age, nationality, dob,
			JSON.stringify(attrs["subs"]), JSON.stringify({"potential": ovr}), 0, club_id,
			"academy"])
	if not values.is_empty() and PLDatabase.insert_many("player", PLAYER_COLUMNS, values):
		made = values.size()
	return made


static func _pick_name(firsts: Array, lasts: Array, seed: int, id: String, salt: int,
		attempt: int) -> String:
	var key: String = id if attempt == 0 else "%s|alt%d" % [id, attempt]
	var first: String = str(firsts[MarketSeed.mix(seed, key, salt + 3) % firsts.size()])
	var last: String = str(lasts[MarketSeed.mix(seed, key, salt + 4) % lasts.size()])
	return "%s %s" % [first.substr(0, 1) + ".", last]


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


static func _attributes(ovr: int, role: String, seed: int, id: String, salt: int) -> Dictionary:
	var wobble := (MarketSeed.mix(seed, id, salt + 21) % 13) - 6
	var subs := FCRatings.synthesize(float(ovr), role, wobble)
	var faces := FCRatings.face_stats(subs)
	var gk := FCRatings.keeper_stats(subs)
	return {
		"subs": subs,
		"pac": faces["pace"], "sho": faces["shooting"], "pas": faces["passing"],
		"dri": faces["dribbling"], "def": faces["defending"], "phy": faces["physic"],
		"gk": [gk["div"], gk["han"], gk["kic"], gk["ref"], gk["spd"]],
	}
