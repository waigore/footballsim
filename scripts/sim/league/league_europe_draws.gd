class_name LeagueEuropeDraws
extends RefCounted


static func seen(save: LeagueSave, competition_id: String, round_id: String) -> bool:
	return str(save.meta.get(_marker(competition_id, round_id), "")) == "1"


static func mark_seen(save: LeagueSave, competition_id: String, round_id: String) -> void:
	if save != null:
		save.put_meta(_marker(competition_id, round_id), "1")


static func _marker(competition_id: String, round_id: String) -> String:
	return "uefa_draw:%s:%s" % [competition_id, round_id]


static func drawn(competition_id: String, round_id: String) -> bool:
	return LeagueUefa.has_stage(competition_id, round_id)


static func draw_stage(season: LeagueSeason, competition_id: String, round_id: String,
		pool: Array) -> bool:
	if season == null or season.save == null:
		return false
	var ids := LeagueCupDraw.unique(pool)
	if ids.size() < 2:
		return false
	var rule := LeagueUefa.round_rule(competition_id, round_id)
	if round_id != LeagueUefa.LEAGUE_STAGE and not LeagueEurope.KO_ROUNDS.has(round_id):
		var pairs := _seeded_pairs(season, ids)
		return _install(season, competition_id, round_id, pairs, rule)
	var pairs := LeagueCupDraw.settle(season, competition_id, round_id, ids)
	if pairs.is_empty():
		return false
	return _install(season, competition_id, round_id, pairs, rule)


static func _seeded_pairs(season: LeagueSeasonReport, ids: Array) -> Array:
	var values := LeagueUefaCoefficients.seeding_values(season.save,
		season.save.season_index(), ids)
	var ranked := ids.duplicate()
	ranked.sort_custom(func(a: String, b: String) -> bool:
		var left := float(values.get(a, 0.0))
		var right := float(values.get(b, 0.0))
		if left != right:
			return left > right
		return LeagueUefa.club_name(a) < LeagueUefa.club_name(b)
	)
	var half := ranked.size() / 2
	var seeded := ranked.slice(0, half)
	var unseeded := ranked.slice(half)
	var pairs: Array = []
	for i in range(seeded.size()):
		pairs.append({"home": str(unseeded[i]), "away": str(seeded[i])})
	return pairs


static func _install(season: LeagueSeason, competition_id: String, round_id: String,
		pairs: Array, rule: Dictionary) -> bool:
	var position := LeagueUefa.round_ids(competition_id).find(round_id) + 1
	LeagueTieStore.install_round(competition_id, round_id, position, pairs, rule, "uefa",
		LeagueCycles.index_for(season.save, competition_id))
	season.save.set_status("in_progress")
	return true


static func pending_draws(save: LeagueSave) -> Array:
	var out: Array = []
	for cid in LeagueEurope.active_ids(save):
		var states := LeagueUefa.stage_states(str(cid))
		for rid in LeagueUefa.round_ids(str(cid)):
			var round_id := str(rid)
			if not bool((states.get(round_id, {}) as Dictionary).get("has", false)):
				continue
			if seen(save, str(cid), round_id):
				continue
			out.append({"competition": str(cid), "round": round_id,
				"label": "%s · %s" % [str(cid), LeagueEurope.badge(round_id)]})
	return out


static func draw_data(save: LeagueSave, competition_id: String, round_id: String) -> Dictionary:
	var comp := PLRepository.shared().competition(competition_id)
	return {
		"competition": competition_id,
		"short": str(comp.get("short_name", competition_id)),
		"name": str(comp.get("name", competition_id)),
		"round": round_id,
		"title": LeagueEurope.round_title(competition_id, round_id) + " DRAW",
		"date": str(LeagueUefa.round_rule(competition_id, round_id).get("date", "")),
		"pots": pots(save, competition_id, round_id),
		"fixtures": pairs(competition_id, round_id),
	}


static func pots(save: LeagueSave, competition_id: String, round_id: String) -> Array:
	if round_id != LeagueUefa.LEAGUE_STAGE:
		var entrants: Array = []
		for tie in LeagueEuropeTies.rows(competition_id, round_id, {}, {}):
			for key in ["home", "away"]:
				if not entrants.has(str(tie[key])):
					entrants.append(str(tie[key]))
		return [pot(entrants)]
	var ranked := ranked_clubs(save, competition_id)
	var out: Array = []
	var each := int(ceil(float(ranked.size()) / float(maxi(LeagueUefa.pots(competition_id), 1))))
	for i in range(LeagueUefa.pots(competition_id)):
		var start := i * each
		if start >= ranked.size():
			break
		out.append(pot(ranked.slice(start, mini(start + each, ranked.size()))))
	return out


static func pot(club_ids: Array) -> Array:
	var out: Array = []
	for club_id in club_ids:
		var id := str(club_id)
		var name := PLRepository.shared().club_name(id)
		var short := PLRepository.shared().club_short(id)
		if short == "":
			short = PLRepository.shared().club_abbr(id)
		out.append({"id": id, "name": name if name != "" else id,
			"short": short if short != "" else id,
			"country": PLRepository.shared().club_country(id)})
	return out


static func ranked_clubs(save: LeagueSave, competition_id: String) -> Array:
	var clubs: Array = []
	for row in PLDatabase.rows(
			"SELECT club_id FROM league_table WHERE competition_id = ?;", [competition_id]):
		clubs.append(str(row["club_id"]))
	var season_index := save.season_index() if save != null else 0
	return LeagueUefaPots.ranked(save, competition_id, season_index, clubs)


static func pairs(competition_id: String, round_id: String) -> Array:
	if round_id == LeagueUefa.LEAGUE_STAGE:
		var out: Array = []
		for fx in PLDatabase.rows(
				"SELECT f.*, h.name AS home_name, a.name AS away_name FROM league_fixture f "
				+ "JOIN club h ON h.id = f.home_club_id JOIN club a ON a.id = f.away_club_id "
				+ "WHERE f.competition_id = ? AND f.stage = ? ORDER BY f.matchday, f.kickoff, f.id;",
				[competition_id, round_id]):
			out.append({"home": str(fx["home_club_id"]), "away": str(fx["away_club_id"]),
				"home_name": str(fx["home_name"]), "away_name": str(fx["away_name"]),
				"date": str(fx["kickoff"]), "matchday": int(fx["matchday"])})
		return out
	var ties: Array = []
	for tie in LeagueEuropeTies.rows(competition_id, round_id, {}, {}):
		ties.append({"home": str(tie["home"]), "away": str(tie["away"]),
			"home_name": str(tie["home_name"]), "away_name": str(tie["away_name"]),
			"date": str(LeagueUefa.round_rule(competition_id, round_id).get("date", "")),
			"matchday": 0})
	return ties
