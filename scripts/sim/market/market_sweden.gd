class_name MarketSweden
extends RefCounted


const ASSOCIATION := "SWE"
const ID := "C-ELIG-23"
const CTX_KEY := "sweden_matchday_sheets"
const LEAGUES := ["ASV", "SUP"]
const CUP := "SVC"
const MIN_PERCENT := 50
const NON_HOMEGROWN_CAP := 9
const XI_SIZE := 11


static func applies(competition_id: String, club_id: String = "") -> bool:
	if min_pct(competition_id) < 0:
		return false
	if club_id == "":
		return true
	var row := PLDatabase.row("SELECT country, stub FROM club WHERE id = ?;", [club_id])
	return not row.is_empty() and int(row.get("stub", 0)) == 0 \
		and str(row.get("country", "")) == ASSOCIATION


static func min_pct(competition_id: String) -> int:
	return MarketTurkey.cap("matchday_homegrown_min_pct_by_competition", competition_id)


static func non_homegrown_cap(competition_id: String) -> int:
	return MarketTurkey.cap("matchday_non_homegrown_cap_by_competition", competition_id)


static func xi_cap(competition_id: String) -> int:
	return allowed_non_homegrown(XI_SIZE, competition_id)


static func min_homegrown(named: int, competition_id: String) -> int:
	var pct := min_pct(competition_id)
	if pct <= 0 or named <= 0:
		return 0
	return (named * pct + 99) / 100


static func allowed_non_homegrown(named: int, competition_id: String,
		home_fit: int = -1) -> int:
	var pct := min_pct(competition_id)
	if pct < 0 or named <= 0:
		return -1
	var allowed := named - min_homegrown(named, competition_id)
	var cap := non_homegrown_cap(competition_id)
	if cap >= 0:
		allowed = mini(allowed, cap)
	if home_fit >= 0:
		allowed = maxi(allowed, MatchFloor.MIN_PLAYERS - home_fit)
	if cap >= 0:
		allowed = mini(allowed, cap)
	return allowed


static func allowed_for_home(home_fit: int, competition_id: String) -> int:
	var pct := min_pct(competition_id)
	if pct < 0:
		return -1
	var allowed := home_fit * (100 - pct) / maxi(pct, 1)
	allowed = maxi(allowed, MatchFloor.MIN_PLAYERS - home_fit)
	allowed = maxi(allowed, 0)
	var cap := non_homegrown_cap(competition_id)
	if cap >= 0:
		allowed = mini(allowed, cap)
	return allowed


static func selection_cap(competition_id: String, home_fit: int) -> int:
	var xi := allowed_non_homegrown(XI_SIZE, competition_id, home_fit)
	var roster := allowed_for_home(home_fit, competition_id)
	if xi < 0 or roster < 0:
		return -1
	return mini(xi, roster)


static func is_homegrown(player: Dictionary, club_id: String) -> bool:
	if player.has("homegrown"):
		return bool(player["homegrown"])
	var row := player
	var id := str(row.get("id", ""))
	if id != "" and (not row.has("homegrown_club_id") or not row.has("nationality")):
		var found := PLDatabase.row(
			"SELECT nationality, homegrown_club_id FROM player WHERE id = ?;", [id])
		if not found.is_empty():
			row = row.duplicate()
			row["nationality"] = str(row.get("nationality", found.get("nationality", "")))
			row["homegrown_club_id"] = str(found.get("homegrown_club_id", ""))
	return MarketNorway.is_local(row, club_id, ASSOCIATION)


static func homegrown_ids(club_id: String) -> Dictionary:
	var out := {}
	for row in PLDatabase.rows(
			"SELECT id, nationality, homegrown_club_id FROM player WHERE club_id = ?;",
			[club_id]):
		if MarketNorway.is_local(row, club_id, ASSOCIATION):
			out[str(row["id"])] = true
	return out


static func non_homegrown_ids(club_id: String) -> Dictionary:
	var home := homegrown_ids(club_id)
	var out := {}
	for row in PLDatabase.rows("SELECT id FROM player WHERE club_id = ?;", [club_id]):
		var id := str(row.get("id", ""))
		if id != "" and not home.has(id):
			out[id] = true
	return out


static func squad_breaches(sheet: Dictionary) -> Array:
	var club_id := str(sheet.get("club_id", ""))
	var competition_id := str(sheet.get("competition_id", ""))
	if not applies(competition_id, club_id):
		return []
	var named: Array = sheet.get("named", [])
	var non := 0
	for raw in named:
		var player: Dictionary = raw if raw is Dictionary else {"nationality": str(raw)}
		if not is_homegrown(player, club_id):
			non += 1
	var home_fit := int(sheet.get("home_fit", sheet.get("home", named.size() - non)))
	var allowed := allowed_non_homegrown(named.size(), competition_id, home_fit)
	if allowed < 0 or non <= allowed:
		return []
	return [ConstraintCommon.breach(ID, "%s names %d non-homegrown players in %s against %d allowed"
		% [club_id, non, competition_id, allowed])]


static func breaches(ctx: Dictionary = {}) -> Array:
	var out := rule_breaches()
	var sheets: Variant = ctx.get(CTX_KEY, [])
	if sheets is Array:
		for sheet in sheets:
			if sheet is Dictionary:
				out.append_array(squad_breaches(sheet))
	return out


static func rule_breaches() -> Array:
	var out: Array = []
	for cid in LEAGUES + [CUP]:
		if min_pct(str(cid)) != MIN_PERCENT \
				or non_homegrown_cap(str(cid)) != NON_HOMEGROWN_CAP:
			out.append(ConstraintCommon.breach(ID,
				"%s lost its SvFF matchday homegrown rule" % str(cid)))
	if MarketNationalities.association_of("Sweden") != ASSOCIATION:
		out.append(ConstraintCommon.breach(ID, "Sweden does not map to SWE"))
	return out
