class_name SeasonCycleState
extends RefCounted


static func competitions(season: LeagueSeason, hemisphere: String) -> Array:
	var out: Array = []
	if season == null or season.save == null:
		return out
	for cid in season.save.actives:
		if SeasonHemisphere.of(str(cid)) == hemisphere:
			out.append(str(cid))
	return out


static func multi_cycle(season: LeagueSeason) -> bool:
	if season == null or season.save == null:
		return false
	return SeasonHemisphere.cycles(season).size() > 1


static func unplayed(season: LeagueSeason, hemisphere: String) -> int:
	if season == null or season.save == null:
		return 0
	var comps := competitions(season, hemisphere)
	if comps.is_empty():
		return 0
	var marks := ConstraintCommon.marks(comps.size())
	var binds: Array = [CompetitionRules.TIE_STAGE]
	for cid in comps:
		binds.append(str(cid))
	var row := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE status <> 'played' "
		+ "AND stage <> ? AND competition_id IN (" + marks + ");", binds)
	return int(row.get("n", 0))


static func finished(season: LeagueSeason, hemisphere: String) -> bool:
	if not competitions(season, hemisphere).is_empty():
		return unplayed(season, hemisphere) == 0
	return cups_done(season, hemisphere)


static func fast_only(season: LeagueSeason, hemisphere: String) -> bool:
	if season == null or season.save == null or hemisphere == "":
		return false
	var comps := competitions(season, hemisphere)
	if comps.is_empty():
		return false
	for raw in comps:
		if season.save.is_full(str(raw)):
			return false
	return true


static func cups_done(season: LeagueSeason, hemisphere: String) -> bool:
	for cid in SeasonHemisphere.cups(season, hemisphere):
		var rounds := LeagueCup.rounds(str(cid))
		if rounds.is_empty():
			continue
		var first := str((rounds[0] as Dictionary).get("id", ""))
		var last := str((rounds[rounds.size() - 1] as Dictionary).get("id", ""))
		if LeagueCup.has_round(str(cid), first) and not LeagueCup.round_complete(str(cid), last):
			return false
	return true


static func finished_cycle(season: LeagueSeason, only_fast: bool = false) -> String:
	if not multi_cycle(season):
		return ""
	var pending := {}
	if PLDatabase.get_db() != null and PLDatabase.table_exists("league_fixture"):
		for row in PLDatabase.rows(
				"SELECT competition_id, COUNT(*) AS n FROM league_fixture "
				+ "WHERE status <> 'played' AND stage <> ? GROUP BY competition_id;",
				[CompetitionRules.TIE_STAGE]):
			pending[str(row.get("competition_id", ""))] = int(row.get("n", 0))
	for cycle in SeasonHemisphere.cycles(season):
		var key := str(cycle)
		var comps := competitions(season, key)
		var fast := not comps.is_empty()
		if fast:
			for raw in comps:
				if season.save.is_full(str(raw)):
					fast = false
					break
		if fast != only_fast:
			continue
		if comps.is_empty():
			if cups_done(season, key):
				return key
			continue
		var total := 0
		for raw in comps:
			total += int(pending.get(str(raw), 0))
		if total == 0:
			return key
	return ""


static func cycle_over(season: LeagueSeason) -> bool:
	if season == null or season.save == null or season.record == null:
		return false
	if season.record.fixtures.unplayed() == 0:
		return true
	return finished_cycle(season) != ""


static func next_date(season: LeagueSeason, hemisphere: String) -> String:
	var earliest := ""
	for cid in competitions(season, hemisphere):
		var date := season.record.fixtures.next_date("", cid)
		if date == "":
			continue
		if earliest == "" or date < earliest:
			earliest = date
	return earliest


static func next_date_outside(season: LeagueSeason, hemisphere: String) -> String:
	var earliest := ""
	for cycle in SeasonHemisphere.CYCLES:
		if cycle == hemisphere:
			continue
		var date := next_date(season, str(cycle))
		if date != "" and (earliest == "" or date < earliest):
			earliest = date
	return earliest


static func scoped(season: LeagueSeason, comps: Array, fn: Callable) -> Variant:
	var actives: Array = season.save.actives
	season.save.actives = comps.duplicate()
	season.record.fixtures.scope = comps.duplicate()
	var out: Variant = fn.call()
	season.save.actives = actives
	season.record.fixtures.scope = []
	return out
