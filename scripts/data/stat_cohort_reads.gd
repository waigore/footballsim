class_name StatCohortReads
extends RefCounted

const FFP_TERMS := {
	"gate": "revenue", "commercial": "revenue", "prize": "revenue",
	"wage": "cost", "amortisation": "cost", "agent": "cost", "release": "cost",
	"management": "cost",
	"fee": "capital", "sell_on": "capital", "solidarity": "capital",
	"training": "capital", "ffp": "capital", "affiliation": "capital",
}

const UEFA_ASSOCIATION_FLOOR := 0.2

static func available() -> bool:
	return PLDatabase.get_db() != null and PLDatabase.table_exists("club")


static func competition_rows() -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id, name, short_name, country, rules FROM competition;"):
		var kind := "league"
		var raw: Variant = row.get("rules", "{}")
		var parsed: Variant = raw if raw is Dictionary else JSON.parse_string(str(raw))
		if parsed is Dictionary:
			kind = str((parsed as Dictionary).get("kind", "league"))
		out.append({"id": str(row.get("id", "")), "name": str(row.get("name", "")),
			"short_name": str(row.get("short_name", "")),
			"country": str(row.get("country", "")), "kind": kind})
	return out


static func eligible_clubs() -> Dictionary:
	var kinds := {}
	for row in competition_rows():
		kinds[str(row["id"])] = str(row["kind"])
	var save := LeagueSave.current
	var active := {}
	if save != null:
		for raw in save.actives:
			var cid := str(raw)
			if str(kinds.get(cid, "")) == "league":
				active[cid] = true
	var out := {}
	for row in PLDatabase.rows(
			"SELECT id, name, abbr, country, competition_id, capacity, "
			+ "style_possession, style_tempo, style_press, style_line, style_width, "
			+ "style_directness, style_crossing, style_aggression FROM club ORDER BY id;"):
		var comp := str(row.get("competition_id", ""))
		if str(kinds.get(comp, "")) != "league":
			continue
		if save != null and not active.has(comp):
			continue
		var iso := MarketWindows.country_of_club(row)
		var region := ""
		if iso != "":
			region = LeagueRegions.region_id(str(MarketNationalities.row_of(iso).get("name", "")))
		var entry: Dictionary = row.duplicate()
		entry["country"] = iso
		entry["continent"] = region
		out[str(row.get("id", ""))] = entry
	return out


static func club_finance() -> Dictionary:
	var out := {}
	if not PLDatabase.table_exists("club_finance"):
		return out
	for row in PLDatabase.rows(
			"SELECT club_id, cash, reputation, revenue_base, wage_budget FROM club_finance;"):
		out[str(row.get("club_id", ""))] = {"cash": float(row.get("cash", 0)),
			"reputation": float(row.get("reputation", 0)),
			"revenue_base": float(row.get("revenue_base", 0)),
			"wage_budget": float(row.get("wage_budget", 0))}
	return out


static func club_wage_bill() -> Dictionary:
	var out := {}
	if not PLDatabase.table_exists("player_contract"):
		return out
	for row in PLDatabase.rows(
			"SELECT club_id, COALESCE(SUM(wage), 0) AS total FROM player_contract "
			+ "WHERE status = 'active' GROUP BY club_id;"):
		out[str(row.get("club_id", ""))] = float(int(row.get("total", 0)) * 52)
	return out


static func club_ffp_headroom(clubs: Dictionary) -> Dictionary:
	var out := {}
	if not PLDatabase.table_exists("club_ledger"):
		return out
	var save := LeagueSave.current
	var last := save.season_index() if save != null else 0
	var first := maxi(last - MarketRules.count("ffp", "window_years", 3) + 1, 0)
	var totals := {}
	for row in PLDatabase.rows(
			"SELECT club_id, kind, COALESCE(SUM(amount), 0) AS total FROM club_ledger "
			+ "WHERE season_index >= ? AND season_index <= ? GROUP BY club_id, kind;",
			[first, last]):
		var cid := str(row.get("club_id", ""))
		if not totals.has(cid):
			totals[cid] = {}
		(totals[cid] as Dictionary)[str(row.get("kind", ""))] = float(row.get("total", 0))
	for raw_id in clubs.keys():
		var cid := str(raw_id)
		var iso := str((clubs[raw_id] as Dictionary).get("country", ""))
		var revenue := 0.0
		var costs := 0.0
		var lines: Dictionary = totals.get(cid, {})
		for kind in lines.keys():
			var term := str(FFP_TERMS.get(str(kind), ""))
			if term == "revenue":
				revenue += float(lines[kind])
			elif term == "cost":
				costs += absf(float(lines[kind]))
		out[cid] = float(_allowed_loss(iso)) + revenue - costs
	return out


static func _allowed_loss(iso: String) -> int:
	var table: Variant = MarketRules.section("ffp").get("allowed_loss", {})
	if table is Dictionary and (table as Dictionary).has(iso):
		return int((table as Dictionary)[iso])
	return MarketRules.count("ffp", "default_allowed_loss", 45000000)


static func club_academy() -> Dictionary:
	var out := {}
	if not PLDatabase.table_exists("club_academy"):
		return out
	for row in PLDatabase.rows(
			"SELECT club_id, facilities, coaching, mentoring FROM club_academy;"):
		out[str(row.get("club_id", ""))] = {"facilities": float(row.get("facilities", 0)),
			"coaching": float(row.get("coaching", 0)),
			"mentoring": float(row.get("mentoring", 0))}
	return out


static func uefa_club_five() -> Dictionary:
	var save := LeagueSave.current
	if save == null or str(save.meta.get("uefa", "off")) != "on":
		return {}
	return LeagueUefaTable.club_five_year(save, save.season_index())


static func uefa_association_five() -> Dictionary:
	var out := {}
	var save := LeagueSave.current
	if save == null or str(save.meta.get("uefa", "off")) != "on":
		return out
	var index := save.season_index()
	var span := LeagueUefaTable.window_span(index)
	var start := int(span[0])
	var end := int(span[1])
	var window := LeagueUefaTable.WINDOW
	var by_season := {}
	for row in PLDatabase.rows(
			"SELECT season_index, association, coefficient FROM uefa_association_coefficient "
			+ "WHERE season_index BETWEEN ? AND ?;", [start, end]):
		var at := int(row.get("season_index", 0))
		var bucket: Array = by_season.get(at, [])
		bucket.append(row)
		by_season[at] = bucket
	for offset in range(window + 1):
		for row in (by_season.get(end - offset, []) as Array):
			var iso := str(row.get("association", ""))
			out[iso] = snappedf(float(out.get(iso, 0.0))
				+ float(row.get("coefficient", 0.0)), 0.001)
	for row in PLDatabase.rows(
			"SELECT association, coefficient FROM uefa_association_prior "
			+ "WHERE season_index BETWEEN ? AND ?;", [start, mini(end, -1)]):
		var iso := str(row.get("association", ""))
		out[iso] = snappedf(float(out.get(iso, 0.0)) + float(row.get("coefficient", 0.0)),
			0.001)
	return out


static func uefa_seeding(clubs: Dictionary) -> Dictionary:
	var out := {}
	var five := uefa_club_five()
	if five.is_empty():
		return out
	var association := uefa_association_five()
	for raw_id in five.keys():
		var cid := str(raw_id)
		if not clubs.has(cid):
			continue
		var iso := str((clubs[cid] as Dictionary).get("country", ""))
		var assoc := float(association.get(iso, 0.0))
		out[cid] = maxf(float(five[raw_id]), UEFA_ASSOCIATION_FLOOR * assoc)
	return out


static func conmebol_ranks() -> Dictionary:
	var out := {}
	var save := LeagueSave.current
	if save == null or str(save.meta.get("conmebol", "off")) != "on":
		return out
	if not _full_region(save, "south_america"):
		return out
	if not PLDatabase.table_exists("conmebol_club_ranking"):
		return out
	var rows := PLDatabase.rows(
		"SELECT club_id, score FROM conmebol_club_ranking ORDER BY score DESC, club_id ASC;")
	var seen: Variant = null
	var rank := 1
	for i in range(rows.size()):
		var score := float((rows[i] as Dictionary).get("score", 0.0))
		if seen == null or score != float(seen):
			rank = i + 1
			seen = score
		out[str((rows[i] as Dictionary).get("club_id", ""))] = float(rank)
	return out


static func _full_region(save: LeagueSave, region_id: String) -> bool:
	for raw in save.full_actives():
		var country := LeagueTiers.country_of(str(raw))
		if country != "" and LeagueRegions.region_id(country) == region_id:
			return true
	return false


static func afc_ranks() -> Dictionary:
	var out := {}
	var save := LeagueSave.current
	if save == null or str(save.meta.get("afc", "off")) != "on":
		return out
	if not _full_region(save, "asia_oceania"):
		return out
	if not CompetitionRules.is_continental("ACLE") and not CompetitionRules.is_continental("ACL2"):
		return out
	if not PLDatabase.table_exists("afc_club_order"):
		return out
	var rows := PLDatabase.rows("SELECT club_id, association, zone, slot FROM afc_club_order;")
	var ranks: Variant = CompetitionRules.rules("ACLE").get("association_rank", {})
	var rank_map := {}
	if ranks is Dictionary:
		for key in (ranks as Dictionary).keys():
			rank_map[str(key)] = int((ranks as Dictionary)[key])
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ra := int(rank_map.get(str(a.get("association", "")), 999))
		var rb := int(rank_map.get(str(b.get("association", "")), 999))
		if ra != rb:
			return ra < rb
		var sa := int(a.get("slot", 0))
		var sb := int(b.get("slot", 0))
		if sa != sb:
			return sa < sb
		return str(a.get("club_id", "")) < str(b.get("club_id", "")))
	for i in range(rows.size()):
		out[str((rows[i] as Dictionary).get("club_id", ""))] = float(i + 1)
	return out


static func season_table() -> Dictionary:
	var out := {}
	var save := LeagueSave.current
	if save != null:
		for row in LeagueLedger.table(""):
			_take_table_row(out, row)
		return out
	if not PLDatabase.table_exists("table_row"):
		return out
	for row in PLDatabase.rows("SELECT club_id, position, played, won, drawn, lost, gf, ga, "
			+ "points FROM table_row;"):
		_take_table_row(out, row)
	return out


static func _take_table_row(out: Dictionary, row: Dictionary) -> void:
	out[str(row.get("club_id", ""))] = {"position": float(row.get("position", 0)),
		"played": float(row.get("played", 0)), "won": float(row.get("won", 0)),
		"drawn": float(row.get("drawn", 0)), "lost": float(row.get("lost", 0)),
		"gf": float(row.get("gf", 0)), "ga": float(row.get("ga", 0)),
		"points": float(row.get("points", 0))}
