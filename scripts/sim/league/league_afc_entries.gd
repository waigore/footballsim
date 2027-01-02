class_name LeagueAfcEntries
extends RefCounted


const KINDS := ["LS", "PS", "GS", "PS2"]
const ROLES := {
	"LS": [LeagueAfc.ELITE, LeagueAfc.LEAGUE_STAGE],
	"PS": [LeagueAfc.ELITE, LeagueAfc.PRELIM],
	"GS": [LeagueAfc.TWO, LeagueAfc.GROUP_STAGE],
	"PS2": [LeagueAfc.TWO, LeagueAfc.PRELIM],
}
const NATIONS := {
	"JPN": {"league": "J1L", "cup": "EMPC"},
	"KOR": {"league": "KL1", "cup": "KORC"},
	"AUS": {"league": "ALM", "cup": "AUC"},
}
const ORDER_META := "afc_order"
const CUP_META := "afc_cup:%s"


static func regenerate(season: LeagueSeason) -> Dictionary:
	if season == null or season.save == null or not LeagueAfc.runs(season.save):
		return {"written": 0}
	var planned := plan(season.save)
	return {"written": write(season.save, planned)}


static func plan(save: LeagueSave, overrides: Dictionary = {}) -> Dictionary:
	var tables: Dictionary = overrides.get("tables", {})
	var cups: Dictionary = overrides.get("cups", {})
	var lists := {}
	var reserves := {}
	var taken := {}
	var world := save != null and save.is_world()
	for iso in associations():
		var code := str(iso)
		var table: Array = tables.get(code, []) if tables.has(code) else archived(save, code)
		if table.is_empty():
			var shipped := world and NATIONS.has(code) and _archive_exists(save, code)
			lists[code] = [] if shipped else _authored(code, taken)
			reserves[code] = []
			continue
		var winner := str(cups.get(code, "")) if cups.has(code) else cup_winner(save, code)
		var filled := fill(code, table, winner, taken)
		lists[code] = filled["list"]
		reserves[code] = filled["reserve"]
	var holders: Dictionary = overrides.get("holders", {
		LeagueAfc.ELITE: LeagueAfc.holder(save, LeagueAfc.ELITE),
		LeagueAfc.TWO: LeagueAfc.holder(save, LeagueAfc.TWO),
	})
	LeagueAfcHolders.seat(lists, reserves, holders)
	return {"lists": lists, "roles": roles(lists), "order": order(lists)}


static func associations() -> Array:
	var access: Variant = LeagueAfc.rules(LeagueAfc.ELITE).get("access", {})
	var out: Array = (access as Dictionary).keys() if access is Dictionary else []
	out.sort_custom(func(a: Variant, b: Variant) -> bool:
		var ra := LeagueAfcSeeds.rank_of(str(a))
		var rb := LeagueAfcSeeds.rank_of(str(b))
		return ra < rb if ra != rb else str(a) < str(b))
	return out


static func counts(iso: String) -> Dictionary:
	var access: Variant = LeagueAfc.rules(LeagueAfc.ELITE).get("access", {})
	var row: Variant = (access as Dictionary).get(iso, {}) if access is Dictionary else {}
	var out := {}
	for kind in KINDS:
		out[kind] = int((row as Dictionary).get(kind, 0)) if row is Dictionary else 0
	return out


static func kinds(iso: String) -> Array:
	var by_kind := counts(iso)
	var out: Array = []
	for kind in KINDS:
		for _i in range(int(by_kind[kind])):
			out.append(kind)
	return out


static func archived(save: LeagueSave, iso: String) -> Array:
	if save == null or not NATIONS.has(iso):
		return []
	var league := str((NATIONS[iso] as Dictionary)["league"])
	if not save.actives.has(league):
		return []
	var latest := PLDatabase.row(
		"SELECT MAX(season_index) AS n FROM season_archive WHERE competition_id = ?;", [league])
	if latest.get("n", null) == null:
		return []
	var out: Array = []
	for row in SeasonArchive.table(int(latest["n"]), league):
		out.append(str((row as Dictionary).get("club_id", "")))
	return out


static func _archive_exists(save: LeagueSave, iso: String) -> bool:
	if save == null or not NATIONS.has(iso):
		return false
	var league := str((NATIONS[iso] as Dictionary)["league"])
	if not save.actives.has(league):
		return false
	var row := PLDatabase.row(
		"SELECT 1 AS n FROM season_archive WHERE competition_id = ? LIMIT 1;", [league])
	return not row.is_empty()


static func cup_winner(save: LeagueSave, iso: String) -> String:
	if save == null or not NATIONS.has(iso):
		return ""
	var cup := str((NATIONS[iso] as Dictionary)["cup"])
	if not LeagueCupActive.ids(save).has(cup):
		return ""
	var stored := str(save.meta.get(CUP_META % cup, ""))
	return stored if stored != "" else LeagueCupState.winner(cup)


static func fill(iso: String, table: Array, winner: String, taken: Dictionary) -> Dictionary:
	var pool: Array = []
	for club in table:
		var id := str(club)
		if id != "" and not taken.has(id) and LeagueAfcSeeds.association_of(id) == iso:
			pool.append(id)
	var cup := winner if winner != "" and LeagueAfcSeeds.association_of(winner) == iso else ""
	var placed: Array = []
	for kind in kinds(iso):
		var pick := ""
		if kind == "GS" and cup != "" and not placed.has(cup) and not taken.has(cup):
			pick = cup
		else:
			for id in pool:
				if not placed.has(id):
					pick = str(id)
					break
		if pick == "":
			break
		placed.append(pick)
		taken[pick] = true
	var reserve: Array = []
	for id in pool:
		if not placed.has(id):
			reserve.append(id)
	return {"list": placed, "reserve": reserve}


static func _authored(iso: String, taken: Dictionary) -> Array:
	var out: Array = []
	if not PLDatabase.table_exists("afc_club_order"):
		return out
	var need := kinds(iso).size()
	for row in PLDatabase.rows(
			"SELECT club_id FROM afc_club_order WHERE association = ? ORDER BY slot, club_id;",
			[iso]):
		var id := str(row["club_id"])
		if out.size() >= need or taken.has(id):
			continue
		out.append(id)
		taken[id] = true
	return out


static func roles(lists: Dictionary) -> Dictionary:
	var out := {
		LeagueAfc.ELITE: {LeagueAfc.LEAGUE_STAGE: [], LeagueAfc.PRELIM: []},
		LeagueAfc.TWO: {LeagueAfc.GROUP_STAGE: [], LeagueAfc.PRELIM: []},
	}
	for iso in associations():
		var slots := kinds(str(iso))
		var clubs: Array = lists.get(str(iso), [])
		for i in range(mini(slots.size(), clubs.size())):
			var role: Array = ROLES[str(slots[i])]
			((out[role[0]] as Dictionary)[role[1]] as Array).append(str(clubs[i]))
	return out


static func order(lists: Dictionary) -> Dictionary:
	var out := {}
	for iso in lists.keys():
		var clubs: Array = lists[iso]
		for i in range(clubs.size()):
			out[str(clubs[i])] = i + 1
	return out


static func write(save: LeagueSave, planned: Dictionary) -> int:
	LeagueMembership.clear_competitions(LeagueAfc.IDS)
	var entries: Array = []
	var by_cid: Dictionary = planned.get("roles", {})
	for cid in by_cid.keys():
		for role in (by_cid[cid] as Dictionary).keys():
			for club in ((by_cid[cid] as Dictionary)[role] as Array):
				entries.append([str(cid), str(club), str(role)])
	LeagueMembership.add_roles(entries)
	if save != null:
		save.put_meta(ORDER_META, JSON.stringify(planned.get("order", {})))
	return entries.size()


static func slots(save: LeagueSave) -> Dictionary:
	if save == null or str(save.meta.get(ORDER_META, "")) == "":
		return {}
	var parsed: Variant = JSON.parse_string(str(save.meta[ORDER_META]))
	var out := {}
	if parsed is Dictionary:
		for club in (parsed as Dictionary).keys():
			out[str(club)] = int((parsed as Dictionary)[club])
	return out
