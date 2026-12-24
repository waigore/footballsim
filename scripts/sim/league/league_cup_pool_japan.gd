class_name LeagueCupPoolJapan
extends RefCounted


const EMPEROR := "EMPC"
const LEVAIN := "LEVC"
const TOP := "J1L"
const SECOND := "J2L"
const BYES := 4
const STUB_TIER := 3


static func rows(played_index: int, afc: Array = []) -> Array:
	var top := LeagueCupPoolRows.tier(TOP, played_index)
	var second := LeagueCupPoolRows.tier(SECOND, played_index)
	var out: Array = []
	var entry := league_round()
	for club_id in LeagueCupPoolRows.stubs(EMPEROR):
		out.append(LeagueCupPoolRows.row(EMPEROR, str(club_id), "R1", "STUB SLOT"))
	for club_id in top:
		out.append(LeagueCupPoolRows.row(EMPEROR, str(club_id), entry, "J1 LEAGUE"))
	for club_id in second:
		out.append(LeagueCupPoolRows.row(EMPEROR, str(club_id), entry, "J2 LEAGUE"))
	var entered := afc if not afc.is_empty() else afc_entrants()
	var seeded := byes(played_index, top, entered)
	var order := LeagueCupPoolRows.places(played_index, TOP)
	for club_id in seeded:
		var source := "AFC ENTRANT" if entered.has(club_id) \
			else place(order.find(club_id) + 1)
		out.append(LeagueCupPoolRows.row(LEVAIN, str(club_id), "R2", source))
	for club_id in top:
		if not seeded.has(club_id):
			out.append(LeagueCupPoolRows.row(LEVAIN, str(club_id), "R1", "J1 LEAGUE"))
	for club_id in second:
		out.append(LeagueCupPoolRows.row(LEVAIN, str(club_id), "R1", "J2 LEAGUE"))
	for club_id in stubs(STUB_TIER):
		out.append(LeagueCupPoolRows.row(LEVAIN, str(club_id), "R1", "J3 STUB SLOT"))
	return out


static func entry_rounds() -> Array:
	var rules := LeagueCup.rules(EMPEROR)
	var raw: Variant = rules.get("entrants", {})
	var entrants: Dictionary = raw if raw is Dictionary else {}
	var rounds: Variant = rules.get("rounds", [])
	var out: Array = []
	for spec in (rounds if rounds is Array else []):
		var round_id := str((spec as Dictionary).get("id", "")) if spec is Dictionary else ""
		if int(entrants.get(round_id, 0)) > 0:
			out.append(round_id)
	return out if not out.is_empty() else ["R1"]


static func league_round() -> String:
	return str(entry_rounds().back())


static func byes(played_index: int, top: Array, afc: Array = []) -> Array:
	var order := LeagueCupPoolRows.places(played_index, TOP)
	var ranked: Array = []
	for club_id in order:
		if top.has(club_id) and afc.has(club_id):
			ranked.append(club_id)
	for club_id in order + top:
		if top.has(club_id) and not ranked.has(club_id):
			ranked.append(club_id)
	return ranked.slice(0, BYES)


static func afc_entrants() -> Array:
	var save := LeagueSave.current
	if save == null or not LeagueAfc.runs(save):
		return []
	return (LeagueAfcEntries.plan(save)["lists"] as Dictionary).get("JPN", [])


static func place(position: int) -> String:
	if position <= 0:
		return "J1 LEAGUE"
	return "J1 %s" % LeagueEuropePicks.ordinal(position)


static func stubs(tier: int) -> Array:
	var out: Array = []
	for row in PLDatabase.rows("SELECT id FROM club WHERE competition_id = ? AND stub = 1 "
			+ "AND tier = ? ORDER BY id;", [EMPEROR, tier]):
		out.append(str(row["id"]))
	return out
