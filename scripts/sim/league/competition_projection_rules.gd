class_name CompetitionProjectionRules
extends RefCounted


const UEFA_COMPETITIONS := ["UCL", "UEL", "UECL"]
const CONMEBOL_COMPETITIONS := ["LIB", "SUD", "REC"]
const CUP_ONLY := ["LIE"]
const EXCLUDED := ["RUS"]
const TIEBREAKERS := ["POINTS", "GOAL DIFFERENCE", "GOALS FOR", "CLUB NAME"]
const TIEBREAKERS_WINS := ["POINTS", "WINS", "GOAL DIFFERENCE", "GOALS FOR", "CLUB NAME"]
const TIEBREAKERS_GREEK := ["POINTS", "HEAD-TO-HEAD POINTS", "HEAD-TO-HEAD GOAL DIFFERENCE",
	"REGULAR-SEASON FINISH", "GOAL DIFFERENCE", "GOALS FOR", "CLUB NAME"]
const TIEBREAKERS_GREEK_TWO := ["POINTS", "HEAD-TO-HEAD POINTS",
	"HEAD-TO-HEAD GOAL DIFFERENCE", "GOAL DIFFERENCE", "GOALS FOR", "CLUB NAME"]
const TIEBREAKERS_TURKEY := ["POINTS", "HEAD-TO-HEAD POINTS",
	"HEAD-TO-HEAD GOAL DIFFERENCE", "HEAD-TO-HEAD GOALS FOR", "GOAL DIFFERENCE",
	"GOALS FOR", "FORFEIT LOSSES", "CLUB NAME"]
const TIEBREAKERS_CZECH := ["POINTS", "HEAD-TO-HEAD POINTS",
	"HEAD-TO-HEAD GOAL DIFFERENCE", "HEAD-TO-HEAD GOALS FOR", "GOAL DIFFERENCE",
	"GOALS FOR", "CLUB NAME"]
const TIEBREAKERS_AUSTRIA := ["POINTS", "HEAD-TO-HEAD POINTS",
	"HEAD-TO-HEAD GOAL DIFFERENCE", "HEAD-TO-HEAD GOALS FOR", "GOAL DIFFERENCE",
	"GOALS FOR", "WINS", "AWAY WINS", "AWAY GOALS FOR", "CLUB NAME"]
const TIEBREAKERS_NORWAY := ["POINTS", "GOAL DIFFERENCE", "GOALS FOR",
	"HEAD-TO-HEAD POINTS", "HEAD-TO-HEAD GOAL DIFFERENCE", "HEAD-TO-HEAD GOALS FOR",
	"CLUB NAME"]
const ARTICLE_18 := ["POINTS", "GOAL DIFFERENCE", "GOALS FOR", "AWAY GOALS", "WINS",
	"COEFFICIENT"]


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
	if UEFA_COMPETITIONS.has(target):
		return continental_uefa(season, target)
	if CONMEBOL_COMPETITIONS.has(target):
		return continental_conmebol(season, target)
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
		"tiebreakers": tiebreakers(competition_id, rules),
		"structure": structure(rules),
		"places": rules_summary(rules),
		"special": CompetitionProjectionDomestic.notes(competition_id, rules),
		"continental": {},
		"conmebol": {},
		"banners": [],
		"lines": [],
	}
	if iso != "":
		out["continental"] = uefa_context(season, iso)
	if competition_id == "BSA" or competition_id == "BSB" or competition_id == "APD" \
			or competition_id == "APN":
		out["conmebol"] = conmebol_context(season, competition_id)
	out["lines"] = lines(competition_id, out)
	return out


static func uefa_context(season: LeagueSeason, iso: String) -> Dictionary:
	var save: LeagueSave = season.save if season != null else null
	if save == null:
		return {"on": false, "slots": [], "notes": []}
	var bound := CompetitionProjectionAccess.binding(save, save.season_index() + 1)
	var slots: Array = []
	for cid in UEFA_COMPETITIONS:
		slots.append_array(CompetitionProjectionAccess.slot_text(
			CompetitionProjectionAccess.bundle(bound, str(cid), iso), iso))
	var on := str(save.meta.get("uefa", "off")) == "on"
	var notes: Array = []
	if not on:
		notes.append("UEFA OFF IN THIS SAVE")
	var eps := eps_leaders(save)
	if not eps.is_empty():
		notes.append("LIVE EPS · " + " / ".join(PackedStringArray(eps)))
	var holders := title_holders(save, save.season_index())
	if not holders.is_empty():
		notes.append("TITLE HOLDERS · " + " / ".join(PackedStringArray(holders)))
	if not on or not save.actives.has(str(LeagueEuropePicks.ASSOCIATION_LEAGUE.get(iso, ""))):
		notes.append("CARRIED OVER ENTRANTS, NO DOMESTIC TABLE")
	var source := LeagueEuropeCalendar.source_note(save, iso)
	if source != "":
		notes.append(source)
	return {"on": on, "iso": iso, "effective": save.season_index() + 1,
		"slots": slots, "notes": notes}


static func conmebol_context(season: LeagueSeason, competition_id: String) -> Dictionary:
	var save: LeagueSave = season.save if season != null else null
	var on: bool = save != null and str(save.meta.get("conmebol", "off")) == "on"
	var notes := CompetitionProjectionConmebol.notes(season, competition_id)
	if not on and not notes.has("CONMEBOL OFF IN THIS SAVE"):
		notes.append("CONMEBOL OFF IN THIS SAVE")
	return {"on": on, "notes": notes}


static func association(season: LeagueSeason, iso: String) -> Dictionary:
	var save: LeagueSave = season.save if season != null else null
	var out := {
		"ok": true, "kind": "association", "target": iso, "title": iso,
		"subtitle": "UEFA ASSOCIATION", "status": association_status(save, iso),
		"points": {"win": 3, "draw": 1}, "tiebreakers": ARTICLE_18,
		"structure": {"clubs": 0, "matchdays": 0, "groups": 0}, "places": {},
		"special": [], "continental": {}, "conmebol": {}, "banners": [],
		"lines": [],
	}
	out["continental"] = uefa_context(season, iso)
	out["entrants"] = association_entrants(save, iso)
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
	var eps := eps_leaders(save)
	if not eps.is_empty():
		notes.append("LIVE EPS · " + " / ".join(PackedStringArray(eps)))
	notes.append("TITLE HOLDER AND EPS SHIFTS FOR SEASON + 2 STAY INFORMATIONAL")
	return {
		"ok": true, "kind": "continental", "target": competition_id,
		"title": str(labels.get(competition_id, competition_id)),
		"subtitle": "UEFA", "status": "active" if save != null \
			and str(save.meta.get("uefa", "off")) == "on" else "off",
		"points": {"win": 3, "draw": 1}, "tiebreakers": ARTICLE_18,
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
			else "off", "points": {"win": 3, "draw": 1}, "tiebreakers": TIEBREAKERS,
		"structure": _conmebol_shape(competition_id),
		"places": {}, "special": CompetitionProjectionConmebol.notes(season, competition_id),
		"continental": {}, "conmebol": {}, "rounds": rounds, "banners": [], "lines": [],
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


static func tiebreakers(competition_id: String, rules: Dictionary) -> Array:
	if bool(rules.get("wins_before_gd", false)):
		return TIEBREAKERS_WINS
	var country := LeagueTiers.country_of(competition_id)
	if country == "Greece":
		return TIEBREAKERS_GREEK if competition_id == "GSL" else TIEBREAKERS_GREEK_TWO
	if country == "Turkey":
		return TIEBREAKERS_TURKEY
	if country == "Czechia":
		return TIEBREAKERS_CZECH
	if country == "Austria":
		return TIEBREAKERS_AUSTRIA
	if country == "Norway":
		return TIEBREAKERS_NORWAY
	if CompetitionProjectionTables.iso_of(competition_id) != "":
		return TIEBREAKERS
	return TIEBREAKERS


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


static func eps_leaders(save: LeagueSave) -> Array:
	if save == null or str(save.meta.get("uefa", "off")) != "on":
		return []
	var single := LeagueUefaCoefficients.single_season(save, save.season_index() - 1)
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
		if out.size() >= LeagueUefaAccess.EPS_COUNT:
			break
		out.append(str(iso))
	return out


static func title_holders(save: LeagueSave, played_season: int) -> Array:
	var out: Array = []
	if save == null:
		return out
	for row in PLDatabase.rows(
			"SELECT competition_id, winner_club_id FROM uefa_honours "
			+ "WHERE season_index = ? AND winner_club_id <> '' ORDER BY competition_id;",
			[played_season]):
		out.append("%s · %s" % [str(row["competition_id"]),
			LeagueUefa.club_name(str(row["winner_club_id"]))])
	return out


static func association_entrants(save: LeagueSave, iso: String) -> Array:
	var out: Array = []
	if save == null:
		return out
	for row in PLDatabase.rows(
			"SELECT m.competition_id, m.member_id, m.role FROM competition_member m "
			+ "JOIN club c ON c.id = m.member_id WHERE m.member_kind = 'club' "
			+ "AND c.country = ? AND m.competition_id IN ('UCL', 'UEL', 'UECL', 'LIB', 'SUD') "
			+ "ORDER BY m.competition_id, m.member_id;", [iso]):
		out.append({
			"club_id": str(row["member_id"]),
			"name": LeagueUefa.club_name(str(row["member_id"])),
			"competition": str(row["competition_id"]),
			"round": str(row["role"]),
			"round_label": LeagueEurope.badge(str(row["role"])),
		})
	return out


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
