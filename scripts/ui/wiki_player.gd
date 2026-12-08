class_name WikiPlayer
extends RefCounted


static func page(player_id: String, mode: String = "SIMPLIFIED") -> Dictionary:
	var p := WikiModel.repo().player(player_id)
	if p.is_empty():
		return WikiLeague.page()
	var view := AttrView.normalize(mode)
	var club := WikiModel.repo().club(str(p["club_id"]))
	var season: Dictionary = p.get("season", {})
	var career: Dictionary = p.get("career", {})
	var sim: Dictionary = p.get("sim", {})
	var club_name := str(club.get("name", "")).to_upper()
	if club_name == "":
		club_name = "FREE AGENT"
	var identity := "%s  ·  %s  ·  #%d" % [club_name, str(p["pos"]), int(p["number"])]
	var extra: Array = []
	if int(p.get("age", 0)) > 0:
		extra.append("%d" % int(p["age"]))
	if str(p.get("nationality", "")) != "":
		extra.append(str(p["nationality"]).to_upper())
	if extra.size() > 0:
		identity += "  ·  " + "  ·  ".join(PackedStringArray(extra))
	var out := {
		"page": WikiModel.PLAYER,
		"id": player_id,
		"title": str(p["name"]).to_upper(),
		"eyebrow": str(club.get("abbr", "")),
		"subtitle": identity,
		"accent": club.get("color", Color.WHITE),
		"view": view,
		"blocks": [],
	}
	var summary: Array = [
		["OVERALL", str(int(p["ovr"])), true],
		["POSITION", str(p["pos"]), false],
		["ROLE", str(p["role"]), false],
		["HEIGHT", "%d CM" % int(p["height"]), false],
		["SQUAD", "STARTING XI" if str(p["squad"]) == "starter" else "BENCH", false],
	]
	if SeasonCondition.enabled():
		var condition := SeasonCondition.read(player_id)
		summary.append(["CONDITION", SeasonCondition.band(condition), false])
	var status_parts: Array = []
	var absence := WikiAbsence.status_of(str(p["club_id"]), player_id)
	if absence != "":
		status_parts.append_array(Array(absence.split(WikiAbsence.SEPARATOR)))
	for label in CupTied.labels_at(str(p["club_id"]), player_id):
		if not status_parts.has(label):
			status_parts.append(label)
	if not status_parts.is_empty():
		summary.append(["STATUS", WikiAbsence.SEPARATOR.join(PackedStringArray(status_parts)), false])
	out["blocks"].append({"k": "kv", "items": summary})
	out["blocks"].append({"k": "section", "text": "ATTRIBUTES"})
	out["blocks"].append({"k": "door", "items": [
		{"text": "SIMPLIFIED", "id": "attrs:SIMPLIFIED", "accent": WikiModel.hex(club.get("color", Color.WHITE)),
			"on": view == "SIMPLIFIED"},
		{"text": "FULL", "id": "attrs:FULL", "accent": WikiModel.hex(club.get("color", Color.WHITE)),
			"on": view == "FULL"},
	]})
	if view == "FULL":
		out["blocks"].append({
			"k": "grid", "cols": 3,
			"groups": AttrView.rows(str(p["role"]), p.get("subs", {})),
		})
		var extras := AttrView.extras(p)
		if not extras.is_empty():
			out["blocks"].append({"k": "section", "text": "CARD"})
			out["blocks"].append({"k": "kv", "items": extras})
	else:
		var bars: Array = []
		if str(p["role"]) == "GK":
			for pair in [["div", "DIVING"], ["han", "HANDLING"], ["kic", "KICKING"], ["ref", "REFLEXES"], ["spd", "SPEED"]]:
				bars.append([str(pair[1]), float(p["gk"].get(pair[0], 30)) / 100.0])
		else:
			for pair in [["pac", "PACE"], ["sho", "SHOOTING"], ["pas", "PASSING"], ["dri", "DRIBBLING"], ["def", "DEFENDING"], ["phy", "PHYSICAL"]]:
				bars.append([str(pair[1]), float(p[pair[0]]) / 100.0])
		out["blocks"].append({"k": "bars", "items": bars})
	out["blocks"].append_array(WikiPlayerContract.blocks(player_id, club_name, str(p.get("club_id", ""))))
	out["blocks"].append_array(WikiPlayerContract.registration_blocks(player_id, str(p.get("club_id", ""))))
	out["blocks"].append_array(WikiPlayerDeals.value_blocks(p, player_id))
	out["blocks"].append_array(WikiPlayerDeals.loan_blocks(player_id))
	out["blocks"].append_array(WikiPlayerDeals.demand_blocks(player_id))
	out["blocks"].append_array(WikiPlayerDeals.transfer_blocks(player_id))
	var season_label := str(season.get("season_label", ""))
	var season_head := "SEASON"
	if season_label != "":
		season_head += "  ·  " + season_label
	out["blocks"].append({"k": "section", "text": season_head})
	if int(season.get("matches", 0)) > 0:
		out["blocks"].append({
			"k": "kv",
			"items": [
				["APPS", str(int(season["matches"])), true], ["STARTS", str(int(season["starts"])), false],
				["GOALS", count(season, "goals"), true], ["ASSISTS", count(season, "assists"), false],
				["MINUTES", str(int(season["minutes"])), false],
				["CARDS", "%d / %d" % [int(season["yellow"]), int(season["red"])], false],
			],
		})
	else:
		out["blocks"].append({"k": "note", "text": "NO SEASON STATISTICS YET"})
	out["blocks"].append({"k": "section", "text": "CAREER"})
	if int(career.get("matches", 0)) > 0:
		out["blocks"].append({
			"k": "kv",
			"items": [
				["APPS", str(int(career["matches"])), true], ["GOALS", count(career, "goals"), true],
				["ASSISTS", count(career, "assists"), false],
			],
		})
	else:
		out["blocks"].append({"k": "note", "text": "NO CAREER TOTALS YET"})
	out["blocks"].append_array(WikiHistory.player_blocks(player_id))
	var season_open := WikiModel.repo().season_active()
	out["blocks"].append({"k": "section", "text": WikiLedger.heading("IN FOOTBALLSIM")})
	out["blocks"].append(WikiLedger.player_line(sim, season_open))
	out["blocks"].append_array(WikiPlayerLog.blocks(player_id, str(p["club_id"])))
	if str(p.get("club_id", "")) != "":
		out["blocks"].append({"k": "chips", "items": [{
			"text": str(club.get("name", "")).to_upper(),
			"target": {"page": WikiModel.TEAM, "id": str(p["club_id"])},
			"flag": EntityLabel.club_flag(str(p["club_id"])),
			"accent": WikiModel.hex(club.get("color", Color.WHITE)),
		}]})
	out["blocks"].append(WikiCompetitions.link(str(club.get("competition", ""))))
	return out


static func count(source: Dictionary, key: String) -> String:
	var value := int(source.get(key, -1))
	return "—" if value < 0 else str(value)
