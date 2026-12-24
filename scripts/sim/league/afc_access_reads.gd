class_name AfcAccessReads
extends RefCounted


const KINDS := {"ACLE|LS": "LS", "ACLE|PS": "PS", "ACL2|GS": "GS", "ACL2|PS": "PS2"}
const INELIGIBLE := "NZL"


static func access() -> Dictionary:
	var data: Variant = LeagueAfc.rules(LeagueAfc.ELITE).get("access", {})
	return data if data is Dictionary else {}


static func zone_map() -> Dictionary:
	var out := {}
	var zones: Variant = LeagueAfc.rules(LeagueAfc.ELITE).get("zones", {})
	if not zones is Dictionary:
		return out
	for zone in LeagueAfc.ZONES:
		for iso in ((zones as Dictionary).get(zone, []) as Array):
			out[str(iso)] = str(zone)
	return out


static func rank_of(iso: String) -> int:
	return LeagueAfcSeeds.rank_of(iso)


static func kind_of(competition_id: String, role: String) -> String:
	return str(KINDS.get("%s|%s" % [competition_id, role], ""))


static func members() -> Array:
	return PLDatabase.rows(
		"SELECT m.competition_id, m.member_id, m.role, COALESCE(c.country, '') AS country "
		+ "FROM competition_member m LEFT JOIN club c ON c.id = m.member_id "
		+ "WHERE m.competition_id IN ('ACLE', 'ACL2') AND m.member_kind = 'club' "
		+ "ORDER BY m.competition_id, m.role, m.member_id;")


static func fixtures() -> Array:
	return PLDatabase.rows(
		"SELECT f.competition_id, f.stage, f.home_club_id AS home, f.away_club_id AS away, "
		+ "COALESCE(h.country, '') AS home_country, COALESCE(a.country, '') AS away_country "
		+ "FROM league_fixture f LEFT JOIN club h ON h.id = f.home_club_id "
		+ "LEFT JOIN club a ON a.id = f.away_club_id "
		+ "WHERE f.competition_id IN ('ACLE', 'ACL2') ORDER BY f.id;")


static func groups() -> Array:
	return PLDatabase.rows(
		"SELECT g.group_id, g.club_id, COALESCE(c.country, '') AS country "
		+ "FROM group_member g LEFT JOIN club c ON c.id = g.club_id "
		+ "WHERE g.competition_id = 'ACL2' ORDER BY g.group_id, g.club_id;")


static func active() -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT DISTINCT c.country FROM club c JOIN save_competition s "
			+ "ON s.competition_id = c.competition_id WHERE s.active = 1 "
			+ "AND c.competition_id NOT IN ('ACLE', 'ACL2') ORDER BY c.country;"):
		out.append(str(row["country"]))
	return out


static func authored() -> Dictionary:
	var out := {}
	if not PLDatabase.table_exists("afc_club_order"):
		return out
	for row in PLDatabase.rows(
			"SELECT club_id, association FROM afc_club_order ORDER BY club_id;"):
		out[str(row["club_id"])] = str(row["association"])
	return out


static func holders(save: LeagueSave) -> Dictionary:
	var out := {}
	for cid in LeagueAfc.IDS:
		var club := LeagueAfc.holder(save, str(cid))
		if club != "":
			out[str(cid)] = club
	return out


static func pair_rows(competition_id: String, stage: String, pairs: Array) -> Array:
	var out: Array = []
	for pair in pairs:
		var home := str((pair as Dictionary).get("home", ""))
		var away := str((pair as Dictionary).get("away", ""))
		out.append({"competition_id": competition_id, "stage": stage, "home": home,
			"away": away, "home_country": LeagueAfcSeeds.association_of(home),
			"away_country": LeagueAfcSeeds.association_of(away)})
	return out


static func group_rows(letters: Array, placed: Array) -> Array:
	var out: Array = []
	for i in range(mini(letters.size(), placed.size())):
		for club in (placed[i] as Array):
			out.append({"group_id": str(letters[i]), "club_id": str(club),
				"country": LeagueAfcSeeds.association_of(str(club))})
	return out
