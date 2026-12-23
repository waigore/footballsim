class_name LeagueCup
extends RefCounted


const COUNTRY_LEAGUES := {
	"England": ["PL", "CH", "L1", "L2", "NL"],
	"Spain": ["LL"],
	"Germany": ["BL", "BL2"],
	"Italy": ["SA"],
	"Netherlands": ["ER", "ED"],
	"France": ["FL", "FL2"],
	"Brazil": ["BSA", "BSB"],
	"Argentina": ["APD", "APN"],
	"Portugal": ["LP1", "LP2"],
	"Belgium": ["JP", "CPL"],
	"Scotland": ["SPL", "SCH"],
	"Turkey": ["TSL", "TL1"],
	"Greece": ["GSL", "GSL2"],
	"Czechia": ["CZ1", "CZ2"],
	"Norway": ["ELS", "OBO"],
	"Austria": ["ABL", "AL2"],
	"Poland": ["EKS", "PL1"],
	"Australia": ["ALM"],
	"Colombia": ["CPA", "CPB"],
	"Uruguay": ["URU1", "URU2"],
	"Ecuador": ["ECU1", "ECU2"],
	"Chile": ["CHI1", "CHI2"],
	"Japan": ["J1L", "J2L"],
	"South Korea": ["KL1", "KL2"],
}

const LEAGUE_TIER := {
	"PL": 1, "CH": 2, "L1": 3, "L2": 4, "NL": 5, "LL": 1, "LL2": 2, "BL": 1, "BL2": 2,
	"SA": 1, "SB": 2, "ER": 1, "ED": 2, "FL": 1, "FL2": 2, "BSA": 1, "BSB": 2, "APD": 1,
	"APN": 2, "LP1": 1, "LP2": 2, "JP": 1, "CPL": 2, "SPL": 1, "SCH": 2,
	"TSL": 1, "TL1": 2, "GSL": 1, "GSL2": 2, "CZ1": 1, "CZ2": 2,
	"ELS": 1, "OBO": 2,
	"ABL": 1, "AL2": 2, "EKS": 1, "PL1": 2, "ALM": 1,
	"CPA": 1, "CPB": 2, "URU1": 1, "URU2": 2, "ECU1": 1, "ECU2": 2, "CHI1": 1, "CHI2": 2,
	"J1L": 1, "J2L": 2, "KL1": 1, "KL2": 2,
}


static func rules(competition_id: String) -> Dictionary:
	var row := PLRepository.shared().competition(competition_id)
	var data: Variant = row.get("rules", {})
	return data if data is Dictionary else {}


static func kind(competition_id: String) -> String:
	return str(rules(competition_id).get("kind", "league"))


static func is_cup(competition_id: String) -> bool:
	var cup_kind := kind(competition_id)
	return cup_kind == "cup" or cup_kind == "supercup"


static func is_cup_fixture(fixture: Dictionary) -> bool:
	return is_cup(str(fixture.get("competition_id", ""))) \
		and str(fixture.get("stage", "")) != ""


static func active_ids(save: LeagueSave) -> Array:
	var out: Array = []
	if not cups_enabled(save):
		return out
	for row in PLRepository.shared().cups():
		var cid := str(row.get("id", ""))
		var country := str(row.get("country", ""))
		if not country_cups_enabled(save, country):
			continue
		for league_id in COUNTRY_LEAGUES.get(country, []):
			if save.actives.has(league_id):
				out.append(cid)
				break
	return out


static func cups_enabled(save: LeagueSave) -> bool:
	return save != null and str(save.meta.get("cups", "off")) == "on"


static func country_cups_enabled(save: LeagueSave, country: String) -> bool:
	if not cups_enabled(save):
		return false
	var off := str(save.meta.get("cups_off", ""))
	return ("," + off + ",").find("," + country + ",") < 0


static func countries() -> Array:
	var out: Array = []
	for row in PLRepository.shared().cups():
		var country := str(row.get("country", ""))
		if country == "" or out.has(country):
			continue
		if not LeagueTiers.countries().has(country):
			continue
		out.append(country)
	return out


static func rounds(competition_id: String) -> Array:
	var list: Variant = rules(competition_id).get("rounds", [])
	return list if list is Array else []


static func round_rule(competition_id: String, round_id: String) -> Dictionary:
	for row in rounds(competition_id):
		if str((row as Dictionary).get("id", "")) == round_id:
			return row
	return {}


static func round_index(competition_id: String, round_id: String) -> int:
	var all := rounds(competition_id)
	for i in range(all.size()):
		if str((all[i] as Dictionary).get("id", "")) == round_id:
			return i
	return -1


static func next_round(competition_id: String, round_id: String) -> String:
	var index := round_index(competition_id, round_id)
	var all := rounds(competition_id)
	if index < 0 or index + 1 >= all.size():
		return ""
	return str((all[index + 1] as Dictionary).get("id", ""))


static func entrants(competition_id: String, round_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT member_id FROM competition_member WHERE competition_id = ? "
			+ "AND member_kind = 'club' AND role = ? ORDER BY member_id;",
			[competition_id, round_id]):
		out.append(str(row["member_id"]))
	return out


static func tier_of(club_id: String) -> int:
	var club := PLRepository.shared().club(club_id)
	var own := str(club.get("competition_id", ""))
	if LEAGUE_TIER.has(own):
		return int(LEAGUE_TIER[own])
	return int(club.get("tier", 9))


static func region_of(club_id: String) -> String:
	var club := PLRepository.shared().club(club_id)
	var region := str(club.get("region", ""))
	return region if region != "" else "south"


static func name_of(club_id: String) -> String:
	return str(PLRepository.shared().club(club_id).get("name", club_id))


static func abbr_of(club_id: String) -> String:
	return str(PLRepository.shared().club(club_id).get("abbr", club_id))


static func host_order(competition_id: String, round_id: String, a: String, b: String) -> Array:
	return CupHosting.host_order(competition_id, round_id, a, b)


static func is_neutral(competition_id: String, round_id: String) -> bool:
	return str(round_rule(competition_id, round_id).get("host", "draw")) == "neutral"


static func venue_of(competition_id: String, round_id: String) -> String:
	return str(round_rule(competition_id, round_id).get("venue", ""))


static func stage_of(competition_id: String) -> String:
	var open := ""
	for row in rounds(competition_id):
		var rid := str((row as Dictionary).get("id", ""))
		if not has_round(competition_id, rid):
			return open if open != "" else rid
		if not round_complete(competition_id, rid):
			return rid
		open = rid
	return open


static func has_round(competition_id: String, round_id: String) -> bool:
	var row := PLDatabase.row(
		"SELECT 1 AS n FROM cup_round WHERE competition_id = ? AND round_id = ?;",
		[competition_id, round_id])
	return not row.is_empty()


static func round_complete(competition_id: String, round_id: String) -> bool:
	var total := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM cup_tie WHERE competition_id = ? AND round_id = ?;",
		[competition_id, round_id])
	var done := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM cup_tie WHERE competition_id = ? AND round_id = ? "
		+ "AND winner_club_id <> '';",
		[competition_id, round_id])
	return int(total.get("n", 0)) > 0 and int(done.get("n", 0)) == int(total.get("n", 0))
