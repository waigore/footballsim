class_name WikiPlayer
extends RefCounted


const FACE_METRICS := ["player.pac", "player.sho", "player.pas", "player.dri",
	"player.def", "player.phy"]
const GK_METRICS := ["player.gk_div", "player.gk_han", "player.gk_kic",
	"player.gk_ref", "player.gk_spd"]


static func page(player_id: String, mode: String = "SIMPLIFIED", radar: WikiRadarState = null) -> Dictionary:
	var p := WikiModel.repo().player(player_id)
	if p.is_empty():
		return WikiLeague.page()
	var view := AttrView.normalize(mode)
	var club := WikiModel.repo().club(str(p["club_id"]))
	var out := _frame(p, player_id, club, view)
	_summary(out, p, player_id)
	var state: WikiRadarState = radar if radar is WikiRadarState else WikiRadarState.new()
	_attributes(out, p, view, club, state)
	out["blocks"].append_array(WikiPlayerDevelopment.blocks(player_id, str(p.get("club_id", "")),
		Prefs.load_dev_view(), club))
	_deals(out, p, player_id, _club_name(club))
	_form(out, player_id)
	_stats(out, p)
	_ledger(out, p, player_id, club)
	return out


static func _frame(p: Dictionary, player_id: String, club: Dictionary,
		view: String) -> Dictionary:
	var full := str(p.get("full_name", "")).strip_edges()
	if full.to_lower() == str(p.get("name", "")).strip_edges().to_lower():
		full = ""
	return {
		"page": WikiModel.PLAYER,
		"id": player_id,
		"title": str(p["name"]).to_upper(),
		"full_name": full,
		"eyebrow": str(club.get("abbr", "")),
		"subtitle": _identity(p, _club_name(club)),
		"accent": club.get("color", Color.WHITE),
		"palette": WikiClubPalette.from_club(club) if not club.is_empty() else WikiClubPalette.neutral(),
		"view": view,
		"blocks": [],
	}


static func _club_name(club: Dictionary) -> String:
	var name := str(club.get("name", "")).to_upper()
	return "FREE AGENT" if name == "" else name


static func _identity(p: Dictionary, club_name: String) -> String:
	var line := "%s  ·  %s  ·  #%d" % [club_name, str(p["pos"]), int(p["number"])]
	var extra: Array = []
	if int(p.get("age", 0)) > 0:
		extra.append("%d" % int(p["age"]))
	if str(p.get("nationality", "")) != "":
		extra.append(str(p["nationality"]).to_upper())
	if extra.is_empty():
		return line
	return line + "  ·  " + "  ·  ".join(PackedStringArray(extra))


static func _squad_label(p: Dictionary) -> String:
	if str(p.get("roster", "senior")) == PlayerRoster.ACADEMY:
		return "ACADEMY"
	if str(p.get("club_id", "")) == "":
		return "FREE AGENT"
	if str(p.get("squad", "")) in ["starter", "starters"]:
		return "STARTING XI"
	return "BENCH"


static func _summary(out: Dictionary, p: Dictionary, player_id: String) -> void:
	var full := str(out.get("full_name", ""))
	if full != "":
		out["blocks"].append({"k": "kv", "items": [["FULL NAME", full, false]],
			"cols": 1, "wrap": true, "card": true, "compact_only": true})
	var items: Array = [
		["OVERALL", str(int(p["ovr"])), true],
		["POSITION", str(p["pos"]), false],
		["ROLE", str(p["role"]), false],
		["HEIGHT", "%d CM" % int(p["height"]), false],
		["SQUAD", _squad_label(p), false],
	]
	items = WikiStatCues.attach_kv(items, ["player.overall", "", "", "", ""], player_id)
	if SeasonCondition.enabled():
		var condition := SeasonCondition.read(player_id)
		items.append(["CONDITION", SeasonCondition.band(condition), false])
	var status := _status_parts(str(p["club_id"]), player_id)
	if not status.is_empty():
		items.append(["STATUS", WikiAbsence.SEPARATOR.join(PackedStringArray(status)), false])
	out["blocks"].append({"k": "kv", "items": items, "card": true})


static func _status_parts(club_id: String, player_id: String) -> Array:
	var parts: Array = []
	var absence := WikiAbsence.status_of(club_id, player_id)
	if absence != "":
		parts.append_array(Array(absence.split(WikiAbsence.SEPARATOR)))
	for label in CupTied.labels_at(club_id, player_id):
		if not parts.has(label):
			parts.append(label)
	return parts


static func _attributes(out: Dictionary, p: Dictionary, view: String,
		club: Dictionary, radar: WikiRadarState) -> void:
	out["blocks"].append({"k": "section", "text": "ATTRIBUTES"})
	out["blocks"].append({"k": "door", "items": [
		{"text": "SIMPLIFIED", "id": "attrs:SIMPLIFIED",
			"on": view == "SIMPLIFIED"},
		{"text": "FULL", "id": "attrs:FULL",
			"on": view == "FULL"},
	]})
	out["blocks"].append_array(WikiPlayerRadar.blocks(p, club, radar))
	var player_id := str(p.get("id", ""))
	if view != "FULL":
		var bars := _stat_bars(_bar_items(p, radar), player_id, str(p.get("role", "")))
		out["blocks"].append({"k": "bars", "items": bars, "lane": "body"})
		return
	var role := str(p["role"])
	var compared_subs: Dictionary = {}
	var has_compared := false
	if str(radar.compare_id) != "":
		var other := StatRadar.shared().profile(str(radar.compare_id), StatRadar.FACE, role)
		if not other.is_empty():
			var other_row := WikiModel.repo().player(str(radar.compare_id))
			if not other_row.is_empty():
				compared_subs = other_row.get("subs", {})
				has_compared = true
	var groups := WikiStatCues.attach_grid(AttrView.grid_groups(role, p.get("subs", {}),
		compared_subs, has_compared), player_id)
	out["blocks"].append({
		"k": "grid", "cols": 3, "lane": "body", "groups": groups,
	})
	var extras := AttrView.extras(p)
	if not extras.is_empty():
		out["blocks"].append({"k": "section", "text": "CARD"})
		out["blocks"].append({"k": "kv", "items": extras})


static func _stat_bars(items: Array, player_id: String, role: String) -> Array:
	var ids: Array = GK_METRICS if role == "GK" else FACE_METRICS
	var out: Array = []
	for i in range(items.size()):
		var item: Variant = items[i]
		if i < ids.size():
			item = WikiStatCues.attach_bar(item, str(ids[i]), player_id)
		out.append(item)
	return out


static func _bar_items(p: Dictionary, radar: WikiRadarState) -> Array:
	var role := str(p.get("role", ""))
	var profile := StatRadar.shared().profile(str(p.get("id", "")), StatRadar.FACE)
	if profile.is_empty():
		return AttrView.face_bars(p)
	var compared: Array = []
	if str(radar.compare_id) != "":
		var other := StatRadar.shared().profile(str(radar.compare_id), StatRadar.FACE, role)
		if not other.is_empty():
			compared = other.get("values", [])
	return AttrView.player_bars(profile.get("values", []), role, compared)


static func _deals(out: Dictionary, p: Dictionary, player_id: String,
		club_name: String) -> void:
	var club_id := str(p.get("club_id", ""))
	out["blocks"].append_array(WikiPlayerContract.blocks(player_id, club_name, club_id))
	out["blocks"].append_array(WikiPlayerContract.registration_blocks(player_id, club_id))
	out["blocks"].append_array(WikiPlayerDeals.value_blocks(p, player_id))
	out["blocks"].append_array(WikiPlayerDeals.loan_blocks(player_id))
	out["blocks"].append_array(WikiPlayerDeals.demand_blocks(player_id))
	out["blocks"].append_array(WikiPlayerDeals.transfer_blocks(player_id))


static func _form(out: Dictionary, player_id: String) -> void:
	if not LeagueSaveSchema.table_exists("player_form"):
		return
	var rows := PlayerForm.recent(player_id, PlayerForm.LIMIT)
	if rows.is_empty():
		return
	var average := PlayerForm.average(player_id)
	out["blocks"].append({"k": "section", "text": "FORM"})
	var items: Array = [["FORM", "%.1f" % average, true]]
	var labels := PackedStringArray()
	for row in rows:
		labels.append("%.1f" % float((row as Dictionary).get("rating", 0.0)))
	items.append(["LAST %d" % rows.size(), " · ".join(labels), false])
	items = WikiStatCues.attach_kv(items, ["player.form", ""], player_id)
	out["blocks"].append({"k": "kv", "items": items})


static func form_band(rating: float) -> String:
	if rating >= 7.5:
		return "good"
	if rating >= 6.0:
		return "neutral"
	return "poor"


static func _stats(out: Dictionary, p: Dictionary) -> void:
	var season: Dictionary = p.get("season", {})
	var career: Dictionary = p.get("career", {})
	var player_id := str(p.get("id", ""))
	if LeagueLedger.bound():
		_save_season_stats(out, season, player_id)
		_save_career_stats(out, career, player_id)
		return
	_season_stats(out, season, player_id)
	_career_stats(out, career, player_id)


static func _save_season_stats(out: Dictionary, season: Dictionary,
		player_id: String) -> void:
	var head := "SEASON"
	var label := str(season.get("season_label", ""))
	if label != "":
		head += "  ·  " + label
	out["blocks"].append({"k": "section", "text": head})
	if int(season.get("matches", 0)) <= 0:
		out["blocks"].append({"k": "note",
			"text": "NO APPEARANCES YET  ·  HE HAS NOT PLAYED IN THIS SAVE"})
		return
	var items: Array = [
		["APPS", str(int(season.get("matches", 0))), true],
		["GOALS", count(season, "goals"), true],
		["ASSISTS", count(season, "assists"), false],
		["CARDS", "%d / %d" % [int(season.get("yellow", 0)), int(season.get("red", 0))], false],
	]
	items = WikiStatCues.attach_kv(items, ["player.season_apps", "player.season_goals",
		"player.season_assists", "player.season_cards"], player_id)
	out["blocks"].append({"k": "kv", "items": items})


static func _save_career_stats(out: Dictionary, career: Dictionary,
		player_id: String) -> void:
	out["blocks"].append({"k": "section", "text": "CAREER"})
	if int(career.get("matches", 0)) <= 0:
		out["blocks"].append({"k": "note",
			"text": "NO CAREER TOTALS YET  ·  HE HAS NOT PLAYED IN THIS SAVE"})
		return
	var items: Array = [
		["APPS", str(int(career.get("matches", 0))), true],
		["GOALS", count(career, "goals"), true],
		["ASSISTS", count(career, "assists"), false],
		["CARDS", "%d / %d" % [int(career.get("yellow", 0)), int(career.get("red", 0))], false],
	]
	items = WikiStatCues.attach_kv(items, ["player.career_apps", "player.career_goals",
		"player.career_assists", "player.career_cards"], player_id)
	out["blocks"].append({"k": "kv", "items": items})


static func _season_stats(out: Dictionary, season: Dictionary,
		player_id: String) -> void:
	var head := "SEASON"
	var label := str(season.get("season_label", ""))
	if label != "":
		head += "  ·  " + label
	out["blocks"].append({"k": "section", "text": head})
	if int(season.get("matches", 0)) <= 0:
		out["blocks"].append({"k": "note", "text": "NO SEASON STATISTICS YET"})
		return
	var items: Array = [
		["APPS", str(int(season["matches"])), true],
		["STARTS", str(int(season["starts"])), false],
		["GOALS", count(season, "goals"), true],
		["ASSISTS", count(season, "assists"), false],
		["MINUTES", str(int(season["minutes"])), false],
		["CARDS", "%d / %d" % [int(season["yellow"]), int(season["red"])], false],
	]
	items = WikiStatCues.attach_kv(items, ["player.season_apps", "player.season_starts",
		"player.season_goals", "player.season_assists", "player.season_minutes",
		"player.season_cards"], player_id)
	out["blocks"].append({"k": "kv", "items": items})


static func _career_stats(out: Dictionary, career: Dictionary,
		player_id: String) -> void:
	out["blocks"].append({"k": "section", "text": "CAREER"})
	if int(career.get("matches", 0)) <= 0:
		out["blocks"].append({"k": "note", "text": "NO CAREER TOTALS YET"})
		return
	var items: Array = [
		["APPS", str(int(career["matches"])), true],
		["GOALS", count(career, "goals"), true],
		["ASSISTS", count(career, "assists"), false],
	]
	items = WikiStatCues.attach_kv(items, ["player.career_apps", "player.career_goals",
		"player.career_assists"], player_id)
	out["blocks"].append({"k": "kv", "items": items})


static func _ledger(out: Dictionary, p: Dictionary, player_id: String,
		club: Dictionary) -> void:
	var sim: Dictionary = p.get("sim", {})
	var club_id := str(p.get("club_id", ""))
	out["blocks"].append_array(WikiHistory.player_blocks(player_id))
	if not LeagueLedger.bound():
		out["blocks"].append({"k": "section", "text": WikiLedger.heading("IN FOOTBALLSIM")})
		out["blocks"].append(WikiLedger.player_line(sim, false))
	var log := WikiPlayerLog.blocks(player_id, club_id)
	if not log.is_empty():
		log[0]["text"] = "MATCH BY MATCH"
	out["blocks"].append_array(log)
	if club_id != "":
		out["blocks"].append({"k": "chips", "items": [_club_chip(club, club_id)]})
	out["blocks"].append(WikiCompetitions.link(str(club.get("competition", ""))))


static func _club_chip(club: Dictionary, club_id: String) -> Dictionary:
	return {
		"text": str(club.get("name", "")).to_upper(),
		"target": {"page": WikiModel.TEAM, "id": club_id},
		"flag": EntityLabel.club_flag(club_id),
		"accent": WikiModel.hex(club.get("color", Color.WHITE)),
	}


static func count(source: Dictionary, key: String) -> String:
	var value := int(source.get(key, -1))
	return "—" if value < 0 else str(value)
