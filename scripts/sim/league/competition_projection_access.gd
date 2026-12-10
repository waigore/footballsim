class_name CompetitionProjectionAccess
extends RefCounted


static var _bound_key := ""
static var _bound: Dictionary = {}
static var _table_key := ""
static var _table: Dictionary = {}


static func binding(save: LeagueSave, effective_season: int) -> Dictionary:
	if save == null or not save.ensure_open():
		return {}
	var key := "%s|%d|%d" % [save.path, effective_season, PLDatabase.write_stamp]
	if key == _bound_key:
		return _bound
	var out := LeagueUefaAccess.binding(save, effective_season)
	if out.is_empty():
		out = rank_binding(save)
	_bound_key = key
	_bound = out
	return out


static func rank_binding(save: LeagueSave) -> Dictionary:
	var table := rank_table()
	var out: Dictionary = {}
	for entry in LeagueUefaCoefficients.rank(save, -1):
		var iso := str((entry as Dictionary).get("association", ""))
		var at := int((entry as Dictionary).get("rank", 0))
		var bundle: Variant = table.get(at, {})
		if not (bundle is Dictionary):
			continue
		for cid in (bundle as Dictionary).keys():
			var competition_id := str(cid)
			if not out.has(competition_id):
				out[competition_id] = {}
			var rows: Dictionary = out[competition_id]
			var by_key: Dictionary = rows.get(iso, {})
			var shape: Dictionary = (bundle as Dictionary)[cid]
			for key in shape.keys():
				var parts := str(key).split("|", true, 1)
				var round_id := str(parts[0])
				var kind := str(parts[1]) if parts.size() > 1 else "place"
				by_key[key] = {
					"round": round_id,
					"slots": int(shape[key]),
					"source": "rank:" + kind,
					"slot_kind": kind,
				}
			rows[iso] = by_key
			out[competition_id] = rows
	return out


static func rank_table() -> Dictionary:
	var stamp := str(PLDatabase.write_stamp)
	if stamp == _table_key:
		return _table
	var out: Dictionary = {}
	for row in PLDatabase.rows(
			"SELECT rank, competition_id, round_id, slot_kind, COUNT(*) AS slots "
			+ "FROM uefa_access_rank GROUP BY rank, competition_id, round_id, slot_kind "
			+ "ORDER BY rank, competition_id, round_id, slot_kind;"):
		var at := int(row["rank"])
		var cid := str(row["competition_id"])
		if not out.has(at):
			out[at] = {}
		var per_comp: Dictionary = out[at]
		if not per_comp.has(cid):
			per_comp[cid] = {}
		var key := "%s|%s" % [str(row["round_id"]), str(row["slot_kind"])]
		(per_comp[cid] as Dictionary)[key] = int(row["slots"])
	_table_key = stamp
	_table = out
	return out


static func associations(bound: Dictionary) -> Array:
	var out: Array = []
	for cid in LeagueUefa.IDS:
		var rows: Variant = bound.get(str(cid), {})
		if not (rows is Dictionary):
			continue
		for iso in (rows as Dictionary).keys():
			if not out.has(str(iso)):
				out.append(str(iso))
	return out


static func bundle(bound: Dictionary, competition_id: String, iso: String) -> Array:
	var out: Array = []
	var by_comp: Variant = bound.get(competition_id, {})
	if not (by_comp is Dictionary):
		return out
	var by_iso: Variant = (by_comp as Dictionary).get(iso, {})
	if not (by_iso is Dictionary):
		return out
	for key in (by_iso as Dictionary).keys():
		var entry: Dictionary = (by_iso as Dictionary)[key]
		var round_id := str(entry.get("round", ""))
		out.append({
			"competition": competition_id,
			"round": round_id,
			"round_label": LeagueEurope.badge(round_id),
			"slots": int(entry.get("slots", 0)),
			"slot_kind": str(entry.get("slot_kind", "place")),
			"source": str(entry.get("source", "")),
		})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if str(a["round"]) != str(b["round"]):
			return str(a["round"]) < str(b["round"])
		return str(a["slot_kind"]) < str(b["slot_kind"])
	)
	return out


static func slot_text(bundle: Array, iso: String = "") -> Array:
	var out: Array = []
	for row in bundle:
		var competition_id := str((row as Dictionary).get("competition", ""))
		var round_id := str((row as Dictionary).get("round", ""))
		var kind := str((row as Dictionary).get("slot_kind", "place"))
		var from := "PLACE"
		if kind == "cup":
			var cup := LeagueEuropePicks.cup_of(iso, competition_id, round_id)
			from = str(LeagueEuropePicks.CUP_NAMES.get(cup, cup))
			if from == "":
				from = "CUP"
		elif kind == "playoff":
			from = "ECL PLAY-OFF"
		out.append("%s · %s ×%d (%s)" % [
			competition_id,
			str((row as Dictionary)["round_label"]),
			int((row as Dictionary)["slots"]),
			from,
		])
	return out
