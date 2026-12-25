class_name GeometrySourcedCupScopes
extends RefCounted


static func cup_breaches() -> Array:
	var found: Array = []
	var save := LeagueSave.current
	if save == null or not save.ensure_open():
		return found
	for cid in LeagueCupActive.sourced(save):
		var sources := CupEntrantSources.sources(str(cid))
		var by_round := {}
		var held: Array = []
		for source in sources:
			var round := str((source as Dictionary).get("round", ""))
			if not by_round.has(round):
				by_round[round] = LeagueMembership.members(str(cid), round)
				held.append_array(by_round[round])
		if held.is_empty():
			continue
		found.append_array(source_breaches(str(cid), sources, by_round,
			clubs_of(held + _named(sources))))
	return found


static func clubs_of(ids: Array) -> Dictionary:
	var out := {}
	for row in PLDatabase.select_in("SELECT id, competition_id, country, stub FROM club WHERE",
			"id", ids):
		out[str(row["id"])] = {"league": str(row.get("competition_id", "")),
			"country": str(row.get("country", "")), "stub": int(row.get("stub", 0)) != 0}
	return out


static func _named(sources: Array) -> Array:
	var leagues: Array = []
	for source in sources:
		if ["all_of_league", "tier_range"].has(str((source as Dictionary).get("kind", ""))):
			leagues.append_array(CupEntrantSources.leagues_of(source))
	var out: Array = []
	for row in PLDatabase.select_in("SELECT id FROM club WHERE stub = 0 AND", "competition_id",
			leagues):
		out.append(str(row["id"]))
	return out


static func source_breaches(cup_id: String, sources: Array, by_round: Dictionary,
		clubs: Dictionary) -> Array:
	var found: Array = []
	var explained := {}
	var open := {}
	for raw in sources:
		var source: Dictionary = raw
		var round := str(source.get("round", ""))
		var held: Array = by_round.get(round, [])
		var leagues := CupEntrantSources.leagues_of(source)
		match str(source.get("kind", "")):
			"all_of_league", "tier_range":
				for club_id in clubs:
					if leagues.has(str(clubs[club_id]["league"])) and not bool(clubs[club_id]["stub"]):
						if not held.has(club_id):
							found.append(_breach("%s of %s is missing from %s's %s"
								% [club_id, str(clubs[club_id]["league"]), cup_id, round]))
						explained[club_id] = true
			"top_n_of_league":
				for club_id in held:
					if leagues.has(str(clubs.get(club_id, {}).get("league", ""))):
						explained[club_id] = true
			"explicit_clubs":
				for club_id in source.get("clubs", []):
					explained[str(club_id)] = true
			"stub_pool":
				for club_id in held:
					var row: Dictionary = clubs.get(club_id, {})
					if bool(row.get("stub", false)) \
							and str(row.get("country", "")) == str(source.get("nation", "")):
						explained[club_id] = true
			"cup_winner":
				open[round] = int(open.get(round, 0)) + 1
	for round in by_round:
		var loose := 0
		for club_id in by_round[round]:
			if not explained.has(str(club_id)):
				loose += 1
		if loose > int(open.get(round, 0)):
			found.append(_breach("%s's %s holds %d clubs no entrant source explains"
				% [cup_id, str(round), loose - int(open.get(round, 0))]))
	return found


static func _breach(detail: String) -> Dictionary:
	return SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_SOURCED_CUP, detail)
