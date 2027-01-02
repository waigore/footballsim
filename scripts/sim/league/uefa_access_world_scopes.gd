class_name UefaAccessWorldScopes
extends RefCounted


static func qualification(ctx: Dictionary) -> Array:
	var found: Array = []
	if not bool(ctx.get("world", false)):
		return found
	if int(ctx.get("played", -1)) < 0:
		return found
	var shipped := _shipped(ctx)
	var raw_carried: Variant = ctx.get("carried", [])
	if raw_carried is Array:
		for item in (raw_carried as Array):
			if not shipped.has(str(item)):
				continue
			found.append(UefaAccessConstraints.breach(
				UefaAccessConstraints.ID_WORLD_QUALIFICATION,
				"shipped association %s fell back to CARRIED OVER" % str(item)))
	var raw_entries: Variant = ctx.get("entries", {})
	if raw_entries is Dictionary:
		for raw_key in (raw_entries as Dictionary).keys():
			var row: Variant = (raw_entries as Dictionary)[raw_key]
			if not (row is Dictionary):
				continue
			var iso := str((row as Dictionary).get("association", ""))
			if not shipped.has(iso):
				continue
			var source := str((row as Dictionary).get("source", ""))
			if not source.begins_with("CARRIED OVER") and not source.begins_with("STUB SLOT"):
				continue
			found.append(UefaAccessConstraints.breach(
				UefaAccessConstraints.ID_WORLD_QUALIFICATION,
				"%s (%s) entered through %s instead of a real table" % [str(raw_key), iso, source]))
	return found


static func _shipped(ctx: Dictionary) -> Array:
	var out: Array = []
	var raw: Variant = ctx.get("shipped", null)
	if raw is Array:
		for item in (raw as Array):
			out.append(str(item))
		return out
	for iso in LeagueEuropePicks.ASSOCIATION_LEAGUE.keys():
		out.append(str(iso))
	return out


static func context(save: LeagueSave) -> Dictionary:
	if save == null or not save.ensure_open():
		return {}
	if not CompetitionDetail.is_world(save):
		return {"world": false}
	var parsed: Variant = JSON.parse_string(str(save.meta.get(LeagueEuropeEntries.META, "{}")))
	var meta: Dictionary = parsed if parsed is Dictionary else {}
	var entries: Dictionary = {}
	for cid in LeagueUefa.IDS:
		var rows: Dictionary = LeagueEuropeEntries.reading(save, str(cid))
		for raw_club in rows.keys():
			var row: Dictionary = rows[raw_club]
			entries["%s|%s" % [str(cid), str(raw_club)]] = {
				"association": str(row.get("association", "")),
				"source": str(row.get("source", "")),
			}
	return {
		"world": true,
		"played": int(meta.get("season", -1)),
		"shipped": LeagueEuropePicks.ASSOCIATION_LEAGUE.keys(),
		"carried": LeagueEuropeEntries.carried(save),
		"entries": entries,
	}
