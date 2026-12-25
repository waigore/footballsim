class_name CompetitionProjectionRules
extends RefCounted


const CONMEBOL_COMPETITIONS := ["LIB", "SUD", "REC"]
const AFC_COMPETITIONS := ["ACLE", "ACL2"]
const CUP_ONLY := ["LIE"]
const EXCLUDED := ["RUS"]


static func describe(season: LeagueSeason, target_id: String) -> Dictionary:
	var key := CompetitionProjectionMemo.key(season, target_id.to_upper())
	var found := CompetitionProjectionMemo.hit("describe", key)
	if not found.is_empty():
		return found
	return CompetitionProjectionMemo.keep("describe", key, _read(season, target_id))


static func _read(season: LeagueSeason, target_id: String) -> Dictionary:
	var target := target_id.to_upper()
	if CompetitionProjection.DOMESTIC.has(target):
		return domestic(season, target)
	if CompetitionProjectionContext.UEFA_COMPETITIONS.has(target):
		return continental_uefa(season, target)
	if CONMEBOL_COMPETITIONS.has(target):
		return continental_conmebol(season, target)
	if AFC_COMPETITIONS.has(target):
		return continental_afc(season, target)
	if target.length() == 3:
		return association(season, target)
	return {"ok": false, "target": target, "reason": "unknown_target"}


static func domestic(season: LeagueSeason, competition_id: String) -> Dictionary:
	var save: LeagueSave = season.save if season != null else null
	var active: bool = save != null and save.actives.has(competition_id)
	var rules: Dictionary = save.rules_for(competition_id) if active \
		else LeagueRules.template(competition_id)
	var iso := CompetitionProjectionTables.iso_of(competition_id)
	var out := {
		"ok": true,
		"kind": "domestic",
		"target": competition_id,
		"title": PLRepository.shared().competition_name(competition_id),
		"subtitle": subtitle(competition_id),
		"status": status(save, competition_id),
		"points": {"win": int(rules.get("win_points", 3)),
			"draw": int(rules.get("draw_points", 1))},
		"tiebreakers": CompetitionProjectionTiebreakers.pick(competition_id, rules),
		"structure": structure(rules),
		"places": rules_summary(rules),
		"special": CompetitionProjectionDomestic.notes(competition_id, rules),
		"continental": {},
		"conmebol": {},
		"banners": [],
		"lines": [],
	}
	if iso != "":
		out["continental"] = CompetitionProjectionContext.uefa(season, iso)
	if LeagueConmebolEntries.ASSOCIATION_NAMES.values().has(LeagueTiers.country_of(competition_id)):
		out["conmebol"] = CompetitionProjectionContext.conmebol(season, competition_id)
	out["lines"] = lines(competition_id, out)
	return out


static func association(season: LeagueSeason, iso: String) -> Dictionary:
	var save: LeagueSave = season.save if season != null else null
	var out := {
		"ok": true, "kind": "association", "target": iso, "title": iso,
		"subtitle": "UEFA ASSOCIATION", "status": association_status(save, iso),
		"points": {"win": 3, "draw": 1},
		"tiebreakers": CompetitionProjectionTiebreakers.ARTICLE_18,
		"structure": {"clubs": 0, "matchdays": 0, "groups": 0}, "places": {},
		"special": [], "continental": {}, "conmebol": {}, "banners": [],
		"lines": [],
	}
	out["continental"] = CompetitionProjectionContext.uefa(season, iso)
	out["entrants"] = CompetitionProjectionContext.association_entrants(save, iso)
	out["lines"] = association_lines(iso, out)
	return out


static func continental_uefa(season: LeagueSeason, competition_id: String) -> Dictionary:
	var save: LeagueSave = season.save if season != null else null
	var rounds: Array = []
	var labels := {"UCL": "CHAMPIONS LEAGUE", "UEL": "EUROPA LEAGUE", "UECL": "CONFERENCE LEAGUE"}
	for round_id in LeagueUefa.round_ids(competition_id):
		rounds.append({
			"round": str(round_id),
			"label": LeagueEurope.round_title(competition_id, str(round_id)),
			"entrants": LeagueUefa.entrants(competition_id, str(round_id)).size(),
			"phase": "league phase" if str(round_id) == LeagueUefa.LEAGUE_STAGE else "qualifying",
		})
	var notes: Array = ["LEAGUE PHASE ENGINE, 36 CLUBS, EIGHT MATCHES"]
	var eps := CompetitionProjectionContext.eps_leaders(save)
	if not eps.is_empty():
		notes.append("LIVE EPS · " + " / ".join(PackedStringArray(eps)))
	notes.append("TITLE HOLDER AND EPS SHIFTS FOR SEASON + 2 STAY INFORMATIONAL")
	return {
		"ok": true, "kind": "continental", "target": competition_id,
		"title": str(labels.get(competition_id, competition_id)),
		"subtitle": "UEFA", "status": "active" if save != null \
			and str(save.meta.get("uefa", "off")) == "on" else "off",
		"points": {"win": 3, "draw": 1},
		"tiebreakers": CompetitionProjectionTiebreakers.ARTICLE_18,
		"structure": {"clubs": LeagueUefa.league_clubs(competition_id),
			"matchdays": LeagueUefa.league_matches(competition_id),
			"groups": LeagueUefa.pots(competition_id)},
		"places": {}, "special": notes, "continental": {}, "conmebol": {},
		"rounds": rounds, "banners": [], "lines": [],
	}


static func continental_conmebol(season: LeagueSeason, competition_id: String) -> Dictionary:
	var rounds: Array = []
	var labels := {"LIB": "COPA LIBERTADORES", "SUD": "COPA SUDAMERICANA", "REC": "RECOPA"}
	for round_id in LeagueConmebol.round_ids(competition_id):
		rounds.append({
			"round": str(round_id),
			"label": LeagueEurope.round_title(competition_id, str(round_id)),
			"entrants": LeagueCup.entrants(competition_id, str(round_id)).size(),
			"phase": "group stage" if str(round_id) == LeagueConmebol.GROUP_STAGE else "knockout",
		})
	return {
		"ok": true, "kind": "continental", "target": competition_id,
		"title": str(labels.get(competition_id, competition_id)),
		"subtitle": "CONMEBOL", "status": "active" if CompetitionProjectionConmebol.runs(season) \
			else "off", "points": {"win": 3, "draw": 1},
		"tiebreakers": CompetitionProjectionTiebreakers.DEFAULT,
		"structure": _conmebol_shape(competition_id),
		"places": {}, "special": CompetitionProjectionConmebol.notes(season, competition_id),
		"continental": {}, "conmebol": {}, "rounds": rounds, "banners": [], "lines": [],
	}


static func continental_afc(season: LeagueSeason, competition_id: String) -> Dictionary:
	return {
		"ok": true, "kind": "continental", "target": competition_id,
		"title": str(CompetitionProjectionAfcContinental.LABELS.get(competition_id,
			competition_id)),
		"subtitle": "AFC",
		"status": "active" if CompetitionProjectionAfcContinental.runs(season) else "off",
		"points": {"win": 3, "draw": 1},
		"tiebreakers": CompetitionProjectionTiebreakers.DEFAULT,
		"structure": CompetitionProjectionAfcContinental.shape(competition_id),
		"places": {},
		"special": CompetitionProjectionAfcContinental.notes(season, competition_id),
		"continental": {}, "conmebol": {},
		"rounds": CompetitionProjectionAfcContinental.rounds(competition_id),
		"banners": [], "lines": [],
	}


static func rules_summary(rules: Dictionary) -> Dictionary:
	return {
		"win_points": int(rules.get("win_points", 3)),
		"draw_points": int(rules.get("draw_points", 1)),
		"clubs": int(rules.get("clubs", 0)),
		"matchdays": int(rules.get("matchdays", 0)),
		"groups": int(rules.get("groups", 1)),
		"wins_before_gd": bool(rules.get("wins_before_gd", false)),
		"playoff_format": str(rules.get("playoff_format", "")),
		"promotion_places": int(rules.get("promotion_places", 0)),
		"promotion_playoff_places": int(rules.get("promotion_playoff_places", 0)),
		"relegation_places": int(rules.get("relegation_places", 0)),
		"relegation_playoff_places": int(rules.get("relegation_playoff_places", 0)),
		"playout_places": int(rules.get("playout_places", 0)),
		"floor_places": int(rules.get("floor_places", 0)),
		"permanence_places": int(rules.get("permanence_places", 0)),
		"ucl_places": int(rules.get("ucl_places", 0)),
		"uel_places": int(rules.get("uel_places", 0)),
		"uecl_places": int(rules.get("uecl_places", 0)),
		"europe_playoff_places": int(rules.get("europe_playoff_places", 0)),
	}


static func _conmebol_shape(competition_id: String) -> Dictionary:
	if competition_id == "REC":
		return {"clubs": 2, "matchdays": 1, "groups": 0}
	return {"clubs": LeagueConmebol.group_count(competition_id)
		* LeagueConmebol.group_size(competition_id), "matchdays": 6,
		"groups": LeagueConmebol.group_count(competition_id)}


static func structure(rules: Dictionary) -> Dictionary:
	return {
		"clubs": int(rules.get("clubs", 0)),
		"matchdays": int(rules.get("matchdays", 0)),
		"groups": int(rules.get("groups", 1)),
		"group_size": int(rules.get("zone_size", 0)),
	}


static func status(save: LeagueSave, competition_id: String) -> String:
	if save == null:
		return "inactive"
	return "active" if save.actives.has(competition_id) else "inactive"


static func association_status(save: LeagueSave, iso: String) -> String:
	if EXCLUDED.has(iso):
		return "excluded"
	if CUP_ONLY.has(iso):
		return "cup_only"
	if not LeagueEuropePicks.ASSOCIATION_LEAGUE.has(iso):
		return "stub"
	var league := str(LeagueEuropePicks.ASSOCIATION_LEAGUE[iso])
	if save == null or not save.actives.has(league):
		return "carried_over"
	return "active"


static func subtitle(competition_id: String) -> String:
	var country := LeagueTiers.country_of(competition_id)
	var tier := LeagueTiers.tier_of(competition_id)
	if country == "":
		return ""
	return "%s · TIER %d" % [country.to_upper(), tier + 1]


static func lines(competition_id: String, described: Dictionary) -> Array:
	var out: Array = []
	var rules: Dictionary = described.get("places", {})
	var special: Array = described.get("special", [])
	if int(rules.get("ucl_places", 0)) + int(rules.get("uel_places", 0)) \
			+ int(rules.get("uecl_places", 0)) > 0:
		out.append("CONTINENTAL SLOTS COME FROM THE LIVE SEASON + 1 ACCESS BINDING")
	if int(rules.get("promotion_places", 0)) > 0:
		out.append("%d AUTOMATIC PROMOTION, %d INTO THE PLAY-OFF BRACKET"
			% [int(rules["promotion_places"]), int(rules["promotion_playoff_places"])])
	if int(rules.get("relegation_places", 0)) > 0:
		out.append("%d RELEGATED, %d INTO THE BARRAGE"
			% [int(rules["relegation_places"]), int(rules["relegation_playoff_places"])])
	out.append_array(special)
	if competition_id == "":
		out = []
	return out


static func association_lines(iso: String, described: Dictionary) -> Array:
	var out: Array = []
	var status := str(described.get("status", ""))
	if status == "cup_only":
		out.append("CUP ONLY · 1 UECL Q2MP")
	elif status == "excluded":
		out.append("NO ENTRY · EXCLUDED FROM UEFA COMPETITIONS")
	elif status == "stub":
		out.append("STUB ASSOCIATION · SEEDED ENTRANTS ONLY")
	elif status == "carried_over":
		out.append("CARRIED OVER · TOP LEAGUE IS INACTIVE IN THIS SAVE")
	for row in (described.get("continental", {}) as Dictionary).get("slots", []):
		out.append(str(row))
	return out
