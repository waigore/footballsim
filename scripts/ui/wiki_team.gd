class_name WikiTeam
extends RefCounted


const STYLE_LABELS := [
	["possession", "POSSESSION"], ["tempo", "TEMPO"], ["press", "PRESS"],
	["line", "LINE"], ["width", "WIDTH"], ["directness", "DIRECTNESS"],
	["crossing", "CROSSING"], ["aggression", "AGGRESSION"],
]


static func page(club_id: String, _mode: String = "SIMPLIFIED") -> Dictionary:
	var club := WikiModel.repo().club(club_id)
	if club.is_empty():
		return WikiLeague.page()
	var meta := WikiModel.repo().meta()
	var bound := LeagueLedger.bound()
	var active := bound and PLCompetitions.season_owns(str(club.get("competition", "")))
	var out := _page_shell(club, club_id)
	out["blocks"].append(WikiCompetitions.link(str(club.get("competition", ""))))
	out["blocks"].append({"k": "chips", "items": [_manager_chip(club, club_id)]})
	out["blocks"].append({"k": "section",
		"text": _record_heading(meta, bound, active, str(club.get("competition", "")))})
	out["blocks"].append({"k": "kv", "items": _summary_items(club), "card": true})
	out["blocks"].append_array(WikiFinalsHonours.club_blocks(club_id, str(club.get("competition", ""))))
	WikiTeamFinance.append_blocks(out, club_id)
	_append_coefficient(out, club_id, club)
	_append_conmebol_ranking(out, club_id)
	_append_afc_order(out, club_id)
	_append_position_race(out, club, club_id)
	_append_tactical_profile(out, club)
	WikiSquad.append(out, club_id, club)
	WikiTeamAcademy.append_academy(out, club_id, club)
	out["blocks"].append_array(WikiTeamRoster.uefa_lists(club_id))
	_append_tail_blocks(out, club_id)
	return out


static func _append_tail_blocks(out: Dictionary, club_id: String) -> void:
	out["blocks"].append_array(WikiHistory.club_transfer_blocks(club_id))
	out["blocks"].append_array(WikiTeamWars.blocks(club_id))
	out["blocks"].append_array(WikiTeamNetwork.blocks(club_id))
	WikiTeamFixtures.append_results(out, club_id)
	WikiTeamFixtures.append_upcoming(out, club_id)
	out["blocks"].append_array(WikiLedger.club_blocks(club_id))


static func _page_shell(club: Dictionary, club_id: String) -> Dictionary:
	return {
		"page": WikiModel.TEAM,
		"id": club_id,
		"title": str(club["name"]).to_upper(),
		"eyebrow": "%s  ·  %s" % [str(club["abbr"]), str(club["nickname"]).to_upper()],
		"subtitle": "%s  ·  %s  ·  %s" % [str(club["stadium"]).to_upper(), str(club["city"]).to_upper(), str(club["manager"]).to_upper()],
		"accent": club["color"],
		"palette": WikiClubPalette.from_club(club),
		"flag": EntityLabel.club_flag(club_id),
		"blocks": [],
	}


static func _record_heading(meta: Dictionary, bound: bool, active: bool,
		competition_id: String = "") -> String:
	if not bound:
		return WikiLedger.record_label(str(meta.get("season_label", "")))
	if active:
		var save := LeagueSave.current
		if save != null and save.is_fast(competition_id):
			return "SEASON  ·  FAST SIM"
		return "SEASON  ·  FULL SIM"
	return "SEASON  ·  NOT IN THIS SAVE"


static func _summary_items(club: Dictionary) -> Array:
	var table: Dictionary = club.get("table", {})
	var items: Array = [
		["POSITION", or_dash(table, "position"), true],
		["POINTS", or_dash(table, "points"), true],
		["PLAYED", or_dash(table, "played"), false],
		["WON", or_dash(table, "won"), false],
		["DRAWN", or_dash(table, "drawn"), false],
		["LOST", or_dash(table, "lost"), false],
		["GOALS FOR", or_dash(table, "gf"), false],
		["GOALS AGAINST", or_dash(table, "ga"), false],
		["CAPACITY", WikiTeamFinance.thousands(int(club["capacity"])), false],
		["PREFERRED", preferred_formation(club), false],
	]
	var metrics: Array = ["club.season_position", "club.season_points",
		"club.season_played", "club.season_won", "club.season_drawn", "club.season_lost",
		"club.season_gf", "club.season_ga", "club.capacity", ""]
	return WikiStatCues.attach_kv(items, metrics, str(club.get("id", "")))


static func _append_position_race(out: Dictionary, club: Dictionary, club_id: String) -> void:
	var race := PositionRace.series(club_id)
	if race.is_empty():
		return
	out["blocks"].append({"k": "section",
		"text": "POSITION  ·  %d FIXTURE DAYS" % (race["days"] as Array).size()})
	out["blocks"].append({
		"k": "spark", "points": race["days"], "clubs": int(race["clubs"]),
		"place": int(race["place"]), "best": int(race["best"]), "worst": int(race["worst"]),
		"accent": WikiModel.hex(club.get("color", Color.WHITE)),
	})


static func _append_tactical_profile(out: Dictionary, club: Dictionary) -> void:
	out["blocks"].append({"k": "section", "text": "TACTICAL PROFILE"})
	var style: Dictionary = club.get("style", {})
	var manager := _club_manager_profile(club)
	var club_id := str(club.get("id", ""))
	var bars: Array = []
	for pair in STYLE_LABELS:
		var key := str(pair[0])
		var label := str(pair[1])
		var full_key := "style_" + key
		var value := float(style.get(key, 0.5))
		var tag := StyleProfileCopy.tag(full_key, value).to_upper()
		var ends := StyleProfileCopy.slider_ends(full_key)
		var item := {
			"label": label, "value": value, "tag": tag,
			"low": str(ends[0]), "high": str(ends[1]),
			"slot_key": "club:" + full_key,
			"detail": StyleProfileCopy.club_note(full_key, style, manager),
			"header": "%s · %s · %d" % [label, tag, roundi(value * 100.0)],
		}
		var metric := "club." + full_key
		var stat := WikiStatCues.stat_for(metric, club_id)
		if not stat.is_empty():
			item["metric"] = metric
			item["stat"] = stat
		bars.append(item)
	out["blocks"].append({"k": "bars", "items": bars})


static func _club_manager_profile(club: Dictionary) -> Dictionary:
	var manager_id := str(club.get("manager_id", ""))
	if manager_id != "":
		return _manager_dict(JobPeople.manager(manager_id))
	var vacant := str(club.get("seat_state", "")) == "vacant"
	if vacant and str(club.get("caretaker_id", "")) == "":
		return {}
	var club_id := str(club.get("id", ""))
	if ManagerData.has_persona(club_id):
		return _manager_dict(ManagerData.profile(club_id))
	return {}


static func _manager_dict(source: Dictionary) -> Dictionary:
	var out := {}
	if source.is_empty():
		return out
	if source.has("name"):
		out["name"] = str(source.get("name", ""))
	for key in ["press_trigger", "marking"]:
		if source.has(key):
			out[key] = str(source.get(key, ""))
	return out


static func _append_coefficient(out: Dictionary, club_id: String, _club: Dictionary) -> void:
	var save := LeagueSave.current
	if save == null or str(save.meta.get("uefa", "off")) != "on":
		return
	var season_index := save.season_index()
	var club_five := LeagueUefaCoefficients.club_five_year(save, season_index)
	if not club_five.has(club_id):
		return
	var iso := LeagueUefa.association_of(club_id)
	var assoc_five := LeagueUefaCoefficients.five_year(save, season_index)
	var own := float(club_five[club_id])
	var association := float(assoc_five.get(iso, 0.0))
	var value := LeagueUefaCoefficients.seeding_value(own, association)
	out["blocks"].append({"k": "section", "text": "UEFA COEFFICIENT"})
	var items: Array = [
		["FIVE-SEASON", "%.2f" % own, true],
		["SEEDING VALUE", "%.2f" % value, true],
		["ASSOCIATION", "%s  ·  %.2f" % [str(iso), association], false],
	]
	items = WikiStatCues.attach_kv(items, ["club.uefa_five_year", "club.uefa_seeding",
		"club.uefa_association"], club_id)
	if value > own + 0.0001:
		items.append(["LIFTED BY", "ASSOCIATION FLOOR  ·  0.20 × %.2f" % association, false])
	out["blocks"].append({"k": "kv", "items": items})


static func _append_conmebol_ranking(out: Dictionary, club_id: String) -> void:
	var save := LeagueSave.current
	if save == null or LeagueConmebol.active_ids(save).is_empty():
		return
	var stat := WikiStatCues.stat_for("club.conmebol_rank", club_id)
	if stat.is_empty():
		return
	var rank := int(round(float(stat.get("value", 0.0))))
	out["blocks"].append({"k": "section", "text": "CONMEBOL RANKING"})
	out["blocks"].append({"k": "kv", "items": [
		["CLUB RANKING", "#%d" % rank, true, "", stat]]})


static func _append_afc_order(out: Dictionary, club_id: String) -> void:
	var save := LeagueSave.current
	if save == null or LeagueAfc.active_ids(save).is_empty():
		return
	var stat := WikiStatCues.stat_for("club.afc_rank", club_id)
	if stat.is_empty():
		return
	var rank := int(round(float(stat.get("value", 0.0))))
	var zone := LeagueAfcSeeds.zone_of(club_id).to_upper()
	var value := "#%d · %s" % [rank, zone] if zone != "" else "#%d" % rank
	out["blocks"].append({"k": "section", "text": "AFC ORDER"})
	out["blocks"].append({"k": "kv", "items": [
		["AFC ORDER", value, true, "", stat]]})


static func _manager_chip(club: Dictionary, club_id: String) -> Dictionary:
	var state := str(club.get("seat_state", "seated"))
	var caretaker := str(club.get("caretaker_id", ""))
	var manager_id := str(club.get("manager_id", ""))
	var text := str(club.get("manager", "The manager")).to_upper()
	var target_id := manager_id if manager_id != "" else club_id
	if state == "vacant" and caretaker != "":
		text = "VACANT  ·  CARETAKER %s" % WikiModel.repo().manager_name(caretaker).to_upper()
		target_id = caretaker
	return {"text": text, "target": {"page": WikiModel.MANAGER, "id": target_id},
		"accent": WikiModel.hex(club.get("color", Color.WHITE))}


static func preferred_formation(club: Dictionary) -> String:
	var preferred := str(club.get("preferred_formation", ""))
	if preferred != "" and TeamData.is_catalogue(preferred):
		return preferred
	return str(club.get("formation", ""))


static func or_dash(table: Dictionary, key: String) -> String:
	if table.is_empty() or table.get(key) == null:
		return "—"
	return str(int(table[key]))
