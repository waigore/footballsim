class_name LeagueUefaAccess
extends RefCounted


const BASE_LAG := 2
const HONOUR_LAG := 1
const EPS_COUNT := 2
const TH_SLOTS := ["UCL", "UEL"]
const CUP_ONLY := ["LIE"]
const EXCLUDED := ["RUS"]


static func binding(save: LeagueSave, effective_season: int) -> Dictionary:
	if save == null or not save.ensure_open():
		return {}
	var out: Dictionary = {}
	for row in PLDatabase.rows(
			"SELECT competition_id, association, round_id, slots, source, slot_kind "
			+ "FROM uefa_access_binding WHERE effective_season = ? "
			+ "ORDER BY competition_id, round_id, association;", [effective_season]):
		var cid := str(row["competition_id"])
		if not out.has(cid):
			out[cid] = {}
		var iso := str(row["association"])
		if not (out[cid] as Dictionary).has(iso):
			(out[cid] as Dictionary)[iso] = {}
		var round_id := str(row["round_id"])
		var slot_kind := str(row["slot_kind"])
		var key := "%s|%s" % [round_id, slot_kind]
		var rows: Dictionary = (out[cid] as Dictionary)[iso]
		var entry: Dictionary = rows.get(key, {"round": round_id, "slots": 0,
			"source": str(row["source"]), "slot_kind": slot_kind})
		entry["slots"] = int(entry["slots"]) + int(row["slots"])
		rows[key] = entry
	return out


static func rebuild(save: LeagueSave, played_season: int) -> Dictionary:
	var out := {"ok": false, "base_season": 0, "honour_season": 0, "written": 0,
		"eps": [], "title_holders": {}}
	if save == null or not save.ensure_open():
		return out
	var base_season := played_season + BASE_LAG
	var honour_season := played_season + HONOUR_LAG
	var rank := LeagueUefaCoefficients.rank(save, played_season)
	var title_holders := _title_holders(save, played_season)
	var eps := _eps(save, played_season)
	write_base(save, base_season, rank)
	write_honours(save, honour_season, played_season, rank, title_holders, eps)
	out["ok"] = true
	out["base_season"] = base_season
	out["honour_season"] = honour_season
	out["eps"] = eps
	out["title_holders"] = title_holders
	return out


static func bootstrap(save: LeagueSave, effective_season: int) -> Dictionary:
	"""Bind a season from the seeded prior ranking alone.

	Seasons one and two have no live season behind them, so their shape is the
	shipped one: the prior ranking through the rank table (`C-UEFA-09`).
	"""
	var out := {"ok": false, "season": effective_season, "written": 0}
	if save == null or not save.ensure_open():
		return out
	if not binding(save, effective_season).is_empty():
		out["ok"] = true
		return out
	var rank := LeagueUefaCoefficients.rank(save, -1)
	out["written"] = write_base(save, effective_season, rank)
	out["ok"] = true
	return out


static func write_base(save: LeagueSave, effective_season: int, rank: Array) -> int:
	PLDatabase.execute(
		"DELETE FROM uefa_access_binding WHERE effective_season = ? AND source LIKE 'base%';",
		[effective_season])
	var table := _table()
	var written := 0
	for entry in rank:
		var iso := str((entry as Dictionary)["association"])
		var at := int((entry as Dictionary)["rank"])
		var bundle := _bundle(table, at)
		for cid in bundle.keys():
			for key in (bundle[cid] as Dictionary).keys():
				var parts := str(key).split("|", true, 1)
				var round_id := str(parts[0])
				var kind := str(parts[1]) if parts.size() > 1 else "place"
				var slots := int((bundle[cid] as Dictionary)[key])
				if _write(effective_season, str(cid), iso, round_id, slots, "base:" + kind,
						kind):
					written += 1
	return written


static func write_honours(save: LeagueSave, effective_season: int, played_season: int,
		rank: Array, title_holders: Dictionary, eps: Array) -> int:
	"""Record the season's honour holders for the league-phase labels.

	The shipped access list already folds the title holders into the Champions
	League's direct places, so an honour only **labels** a place the base shape
	already grants. Writing an extra slot here would push the league phase past 36.
	The champions path rebuild (a title holder already qualified) and the extra
	association place (a holder outside domestic Europe) are read from
	`uefa_honours`; the base counts stay as the table declares them.
	"""
	PLDatabase.execute(
		"DELETE FROM uefa_access_binding WHERE effective_season = ? AND source IN ('th', 'eps');",
		[effective_season])
	return 0


static func _write(effective_season: int, competition_id: String, association: String,
		round_id: String, slots: int, source: String, slot_kind: String = "place") -> bool:
	if slots <= 0:
		return false
	return PLDatabase.execute(
		"INSERT INTO uefa_access_binding (effective_season, competition_id, association, "
		+ "round_id, slots, source, slot_kind) VALUES (?, ?, ?, ?, ?, ?, ?) "
		+ "ON CONFLICT(effective_season, competition_id, association, round_id, source) "
		+ "DO UPDATE SET slots = slots + excluded.slots, slot_kind = excluded.slot_kind;",
		[effective_season, competition_id, association, round_id, slots, source, slot_kind])


static func _table() -> Dictionary:
	var out: Dictionary = {}
	for row in PLDatabase.rows(
			"SELECT rank, competition_id, round_id, slot_kind, COUNT(*) AS slots "
			+ "FROM uefa_access_rank GROUP BY rank, competition_id, round_id, slot_kind "
			+ "ORDER BY rank, competition_id, round_id, slot_kind;"):
		var at := int(row["rank"])
		var cid := str(row["competition_id"])
		if not out.has(at):
			out[at] = {}
		if not ((out[at] as Dictionary)).has(cid):
			(out[at] as Dictionary)[cid] = {}
		var key := "%s|%s" % [str(row["round_id"]), str(row["slot_kind"])]
		((out[at] as Dictionary)[cid] as Dictionary)[key] = int(row["slots"])
	return out


static func _bundle(table: Dictionary, rank: int) -> Dictionary:
	var bundle: Variant = table.get(rank, {})
	return bundle if bundle is Dictionary else {}


static func _title_holders(save: LeagueSave, played_season: int) -> Dictionary:
	var out: Dictionary = {}
	for row in PLDatabase.rows(
			"SELECT competition_id, winner_club_id FROM uefa_honours "
			+ "WHERE season_index = ?;", [played_season]):
		var cid := str(row["competition_id"])
		if TH_SLOTS.has(cid):
			out[cid] = str(row["winner_club_id"])
	return out


static func _eps(save: LeagueSave, played_season: int) -> Array:
	var single := LeagueUefaCoefficients.single_season(save, played_season)
	var order: Array = []
	for iso in single.keys():
		order.append(str(iso))
	order.sort_custom(func(a: String, b: String) -> bool:
		var left := float(single[a])
		var right := float(single[b])
		if left != right:
			return left > right
		return a < b
	)
	var out: Array = []
	for iso in order:
		if out.size() >= EPS_COUNT:
			break
		out.append(str(iso))
	return out


static func capture_honours(save: LeagueSave, played_season: int) -> Dictionary:
	if save == null or not save.ensure_open():
		return {}
	var binds: Array = []
	for cid in LeagueUefa.IDS:
		var competition_id := str(cid)
		var tie := LeagueCupState.final(competition_id)
		if tie.is_empty() or str(tie.get("winner_club_id", "")) == "":
			continue
		var winner := str(tie["winner_club_id"])
		var home := str(tie.get("home_club_id", ""))
		var runner := str(tie.get("away_club_id", "")) if winner == home \
			else str(tie.get("home_club_id", ""))
		binds.append([played_season, competition_id, winner, runner])
	var written := 0
	if PLDatabase.update_many(
			"INSERT OR REPLACE INTO uefa_honours (season_index, competition_id, "
			+ "winner_club_id, runner_up_club_id) VALUES (?, ?, ?, ?);", binds):
		written = binds.size()
	return {"written": written}
