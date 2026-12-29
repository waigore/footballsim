class_name SeasonAlignment
extends RefCounted


static func align_stored(save: LeagueSave, start: String, skip_league_rules: Array = []) -> Dictionary:
	if save == null or not save.ensure_open() or not SeasonStart.valid(start):
		return {}
	var skip := {}
	for cid in skip_league_rules:
		skip[str(cid)] = true
	var out := {}
	var binds: Array = []
	var league_writes: Array = []
	for row in PLRepository.shared().competitions():
		var cid := str(row.get("id", ""))
		if cid == "":
			continue
		var raw: Variant = row.get("rules", {})
		var rules: Dictionary = (raw as Dictionary).duplicate(true) if raw is Dictionary else {}
		var info := SeasonStart.classify_rules(rules, start)
		var years := int(info.get("years", 0))
		out[cid] = {"mode": str(info.get("mode", "")), "years": years}
		if years == 0:
			continue
		var shifted := SeasonStart.shift_rules(rules, years)
		binds.append([JSON.stringify(shifted), cid])
		if str(rules.get("kind", "league")) == "league" and not skip.has(cid):
			league_writes.append([cid, shifted])
	if not binds.is_empty():
		PLDatabase.update_many("UPDATE competition SET rules = ? WHERE id = ?;", binds)
	for entry in league_writes:
		LeagueRulesStore.write(str(entry[0]), entry[1] as Dictionary)
	if not binds.is_empty() or not league_writes.is_empty():
		PLDatabase.invalidate_caches()
		PLRepository.shared().invalidate()
	return out
