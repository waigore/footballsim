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
	var total := 0
	for cid in competitions(season, hemisphere):
		total += season.record.fixtures.unplayed(cid)
	return total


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
	if season == null or season.save == null or season.record == null:
		return ""
	var cycles := SeasonHemisphere.cycles(season)
	if cycles.size() <= 1:
		return ""
	var by_cycle := {}
	for raw in season.save.actives:
		var cid := str(raw)
		var active_cycle := SeasonHemisphere.of(cid)
		if not by_cycle.has(active_cycle):
			by_cycle[active_cycle] = []
		(by_cycle[active_cycle] as Array).append(cid)
	for raw_cycle in cycles:
		var hemisphere := str(raw_cycle)
		var comps: Array = by_cycle.get(hemisphere, [])
		if comps.is_empty():
			if not only_fast and cups_done(season, hemisphere):
				return hemisphere
			continue
		var fast := true
		for cid in comps:
			if season.save.is_full(str(cid)):
				fast = false
				break
		if fast != only_fast:
			continue
		var total := 0
		for cid in comps:
			total += season.record.fixtures.unplayed(str(cid))
			if total > 0:
				break
		if total == 0:
			return hemisphere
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
