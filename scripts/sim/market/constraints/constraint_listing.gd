class_name ConstraintListing
extends RefCounted


const NATIONAL_QUOTAS := [
	{"id": "C-ELIG-17", "association": "TUR", "leagues": ["TSL", "TL1"]},
	{"id": "C-ELIG-18", "association": "NOR", "leagues": ["ELS", "OBO"]},
	{"id": "C-ELIG-19", "association": "AUS", "leagues": ["ALM"]},
]


static func ids() -> Array:
	return ["C-ELIG-10", "C-ELIG-11", "C-ELIG-12", "C-ELIG-13", "C-ELIG-14", "C-ELIG-15",
		"C-ELIG-16", "C-ELIG-17", "C-ELIG-18", "C-ELIG-19", "C-ELIG-20",
		MarketJapan.ID, MarketKorea.ID, MarketSweden.ID]


static func check(ctx: Dictionary) -> Array:
	if not MarketRegistration.available():
		return []
	match str(ctx.get("scope", "")):
		"deal":
			return _signed_reason() + _registration_reason(ctx)
		"world":
			return _over_reads_registered() + _override_reads(ctx) + _broken_floors() \
				+ _unlisted_with_room() + _stale_provisional(ctx) + _signed_reason() \
				+ _override_release(ctx) + _released() + _subsequent_cap() \
				+ _national_quotas() + MarketJapan.breaches(ctx) \
				+ MarketKorea.breaches(ctx) + MarketSweden.breaches(ctx)
	return []


static func _national_quotas() -> Array:
	var out: Array = []
	for spec in NATIONAL_QUOTAS:
		var leagues: Array = spec["leagues"]
		for row in PLDatabase.select_in("SELECT id, competition_id FROM club WHERE stub = 0 AND",
				"competition_id", leagues, " ORDER BY id LIMIT 400;"):
			var club_id := str(row.get("id", ""))
			var competition_id := str(row.get("competition_id", ""))
			var counts_now := MarketRegistration.tally(club_id, competition_id)
			var reasons := MarketEligibility.breaches(competition_id, str(spec["association"]),
				counts_now)
			var salary := reasons.has(MarketSalaryCap.SALARY)
			reasons.erase(MarketSalaryCap.SALARY)
			if reasons.is_empty() and not salary:
				continue
			if MarketRegistration.state_of(club_id, competition_id) != MarketRegistration.REGISTERED:
				continue
			if not reasons.is_empty():
				out.append(ConstraintCommon.breach(str(spec["id"]),
					"%s reads registered at %s with %s" % [club_id, competition_id,
						str(reasons)]))
			if salary:
				out.append(ConstraintCommon.breach("C-ELIG-20",
					"%s reads registered at %s over its salary cap" % [club_id, competition_id]))
	return out


static func _subsequent_cap() -> Array:
	var out: Array = []
	if not SubsequentRegistration.available():
		return out
	for row in PLDatabase.rows(
			"SELECT club_id, competition_id, COUNT(*) AS n FROM subsequent_submission "
			+ "WHERE season_index = ? GROUP BY club_id, competition_id "
			+ "HAVING n > ? ORDER BY club_id LIMIT 200;",
			[SubsequentRegistration.season_index(), SubsequentRegistration.CAP]):
		out.append(ConstraintCommon.breach("C-ELIG-16",
			"%s holds %d subsequent names at %s" % [str(row.get("club_id", "")),
				int(row.get("n", 0)), str(row.get("competition_id", ""))]))
	return out


static func _over_reads_registered() -> Array:
	var out: Array = []
	for row in _clubs():
		var club_id := str(row.get("id", ""))
		var competition_id := str(row.get("competition_id", ""))
		if not MarketRepair.over(club_id, competition_id):
			continue
		var state := MarketRegistration.state_of(club_id, competition_id)
		if state != MarketRegistration.PROVISIONAL:
			out.append(ConstraintCommon.breach("C-ELIG-10",
				"%s is over its %s ceiling but reads %s" % [club_id, competition_id, state]))
		elif MarketRepair.next_candidate(club_id, competition_id) == "" \
				and MarketRepairFloors.blocking_of(club_id, competition_id) == "":
			out.append(ConstraintCommon.breach("C-ELIG-10",
				"%s is over its %s ceiling but names no blocking quota" % [
					club_id, competition_id]))
	return out


static func _override_reads(ctx: Dictionary) -> Array:
	var held: Array = ctx.get("list_state", [])
	var out: Array = []
	for row in held:
		var entry: Dictionary = row
		if str(entry.get("state", "")) != MarketRegistration.PROVISIONAL:
			out.append(ConstraintCommon.breach("C-ELIG-10",
				"%s is over its ceiling but reads %s" % [str(entry.get("club_id", "")),
					str(entry.get("state", ""))]))
	return out


static func _broken_floors() -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT DISTINCT r.club_id, r.competition_id FROM player_registration r "
			+ "JOIN club c ON c.id = r.club_id AND c.competition_id = r.competition_id AND c.stub = 0 "
			+ "WHERE r.state = 'unlisted' ORDER BY r.club_id LIMIT 400;"):
		var club_id := str(row.get("club_id", ""))
		var competition_id := str(row.get("competition_id", ""))
		if LeagueSave.current != null and not LeagueSave.current.is_full(competition_id):
			continue
		var counts_now := MarketRegistration.tally(club_id, competition_id)
		var short := MarketEligibility.breaches(competition_id,
			str(counts_now.get("association_code", "")), counts_now)
		var keepers := int(PLDatabase.row(
			"SELECT COUNT(*) AS n FROM player_registration r JOIN player p ON p.id = r.player_id "
			+ "WHERE r.club_id = ? AND r.competition_id = ? AND p.pos = 'GK' "
			+ "AND r.state <> 'closed' AND r.state <> 'unlisted';",
			[club_id, competition_id]).get("n", 0))
		var unlisted_keepers := int(PLDatabase.row(
			"SELECT COUNT(*) AS n FROM player_registration r JOIN player p ON p.id = r.player_id "
			+ "WHERE r.club_id = ? AND r.competition_id = ? AND p.pos = 'GK' AND r.state = 'unlisted';",
			[club_id, competition_id]).get("n", 0))
		if unlisted_keepers > 0 and keepers < MarketRepair.KEEPER_MIN:
			out.append(ConstraintCommon.breach("C-ELIG-11",
				"%s lists %d keepers at %s while a keeper sits unlisted" % [
					club_id, keepers, competition_id]))
		for code in short:
			if str(code) == "list_full" or str(code) == MarketAustralia.ROSTER_MIN \
					or MarketAustralia.HARD.has(str(code)):
				continue
			out.append(ConstraintCommon.breach("C-ELIG-11",
				"%s is short of %s at %s while players sit unlisted" % [
					club_id, str(code), competition_id]))
	return out


static func _unlisted_with_room() -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT r.club_id, r.competition_id, r.player_id, r.u21_exempt, p.age, "
			+ "p.date_of_birth, p.nationality, p.homegrown_club_id, p.pos "
			+ "FROM player_registration r "
			+ "JOIN player p ON p.id = r.player_id "
			+ "JOIN club c ON c.id = r.club_id AND c.competition_id = r.competition_id "
			+ "AND c.stub = 0 WHERE r.state = 'unlisted' "
			+ "ORDER BY r.club_id, p.ovr DESC LIMIT 400;"):
		var club_id := str(row.get("club_id", ""))
		var competition_id := str(row.get("competition_id", ""))
		if MarketRepair.over(club_id, competition_id) or _window_shut(club_id):
			continue
		var counts_now := MarketRegistration.tally(club_id, competition_id)
		if int(counts_now.get("slots", 0)) \
				>= MarketEligibility.slots(competition_id):
			continue
		var incoming := {
			"player_id": str(row.get("player_id", "")),
			"club_id": club_id,
			"nationality": str(row.get("nationality", "")),
			"age": int(row.get("age", 0)),
			"date_of_birth": str(row.get("date_of_birth", "")),
			"homegrown_club_id": str(row.get("homegrown_club_id", "")),
			"exempt": int(row.get("u21_exempt", 0)) == 1
				or MarketLists.young_on(int(row.get("age", 0)),
					str(row.get("date_of_birth", ""))),
		}
		if not MarketEligibility.admits(competition_id,
				str(counts_now.get("association_code", "")), counts_now, incoming).is_empty():
			continue
		out.append(ConstraintCommon.breach("C-ELIG-12",
			"%s keeps %s unlisted at %s while the list has room" % [
				club_id, str(row.get("player_id", "")), competition_id]))
	return out


static func _stale_provisional(ctx: Dictionary) -> Array:
	if not bool(ctx.get("submitted", false)):
		return []
	var out: Array = []
	for row in _clubs():
		var club_id := str(row.get("id", ""))
		var competition_id := str(row.get("competition_id", ""))
		if MarketRegistration.state_of(club_id, competition_id) != MarketRegistration.PROVISIONAL:
			continue
		if MarketRepair.next_candidate(club_id, competition_id) != "" and not _window_shut(club_id):
			out.append(ConstraintCommon.breach("C-ELIG-13",
				"%s stays provisional at %s after a submission with a legal shed free" % [
					club_id, competition_id]))
	return out


static func _signed_reason() -> Array:
	var out: Array = []
	var sql := "SELECT id, reason FROM deal WHERE state = 'signed' AND god <> 'force' "
	sql += "AND reason IN ('homegrown_min', 'association_trained_min', 'italy_club_min', "
	sql += "'italy_association_min', 'non_eu_cap', 'list_full', 'foreign_cap', "
	sql += "'senior_foreign_cap', 'domestic_min', 'non_local_cap', 'visa_cap', "
	sql += "'visa_u20_cap', 'salary_cap') ORDER BY id LIMIT 200;"
	for row in PLDatabase.rows(sql):
		out.append(ConstraintCommon.breach("C-ELIG-14",
			"a signed deal carries %s as its reason" % str(row.get("reason", "")),
			str(row.get("id", ""))))
	return out


static func _registration_reason(ctx: Dictionary) -> Array:
	var out: Array = []
	var sql := "SELECT d.id, COALESCE(r.state, '') AS reg_state, "
	sql += "COALESCE(r.reason, '') AS reg_reason FROM deal d "
	sql += "LEFT JOIN club b ON b.id = d.to_club_id "
	sql += "LEFT JOIN player_registration r ON r.player_id = d.player_id "
	sql += "AND r.club_id = d.to_club_id AND r.competition_id = b.competition_id "
	sql += "WHERE d.state = 'signed' AND d.kind IN ('permanent', 'loan_converted') "
	sql += "AND r.state = 'ineligible' ORDER BY d.id LIMIT 400;"
	for row in PLDatabase.rows(sql):
		if str(row.get("reg_reason", "")) == "":
			out.append(ConstraintCommon.breach("C-ELIG-14",
				"an unregistered signing records no blocking reason",
				str(row.get("id", ""))))
	return out


static func _override_release(ctx: Dictionary) -> Array:
	var held: Array = ctx.get("released", [])
	var out: Array = []
	for row in held:
		var entry: Dictionary = row
		if int(entry.get("left", 0)) < MarketRepair.PLAYABLE:
			out.append(ConstraintCommon.breach("C-ELIG-15",
				"%s released down to %d players" % [str(entry.get("club_id", "")),
					int(entry.get("left", 0))]))
	return out


static func _released() -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT player_id, club_id FROM club_ledger WHERE kind = 'release' "
			+ "ORDER BY id DESC LIMIT 200;"):
		var player_id := str(row.get("player_id", ""))
		if player_id == "":
			continue
		var player := PLDatabase.row("SELECT club_id FROM player WHERE id = ?;", [player_id])
		if not player.is_empty() and str(player.get("club_id", "")) != "":
			out.append(ConstraintCommon.breach("C-ELIG-15",
				"a released player is still at a club", player_id))
	return out


static func _window_shut(club_id: String) -> bool:
	var competition_id := PLRepository.competition_of(club_id)
	if LeagueSave.current == null or not (MarketAustralia.applies(competition_id)
			or ["KL1", "KL2"].has(competition_id)):
		return false
	var club := PLRepository.shared().club_row(club_id)
	var day := LeagueSave.current.current_date()
	return day != "" and MarketWindows.open_window(day, MarketWindows.country_of_club(club)).is_empty()


static func _clubs() -> Array:
	return PLDatabase.rows(
		"SELECT id, competition_id FROM club WHERE stub = 0 AND competition_id <> '' "
		+ "ORDER BY id LIMIT 400;")
