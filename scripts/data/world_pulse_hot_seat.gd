class_name WorldPulseHotSeat
extends RefCounted

const APPOINT_KINDS := ["appoint", "poach", "promote"]
const BAND_URGENCY := {
	"on_the_brink": "critical", "under_pressure": "high", "scrutiny": "watch",
}
const BAND_SEVERITY_RANK := {
	"on_the_brink": 5, "under_pressure": 4, "scrutiny": 3,
}
const BAND_TONE := {
	"secure": "live", "scrutiny": "soft", "under_pressure": "gold",
	"on_the_brink": "danger",
}
static func band_map(ctx: Dictionary) -> Dictionary:
	var out := {}
	var league: Dictionary = ctx["league"]
	var date := str(ctx["date"])
	for raw in ctx["club_ids"]:
		var club_id := str(raw)
		var info := _band_info(ctx, club_id, league.get(club_id, {}), date)
		out[club_id] = info
	return out
static func _band_info(ctx: Dictionary, club_id: String, row: Dictionary,
		date: String) -> Dictionary:
	var club: Dictionary = (ctx["clubs"] as Dictionary).get(club_id, {})
	var seat: Dictionary = (ctx["seats"] as Dictionary).get(club_id, {})
	var seated := not seat.is_empty() and str(seat.get("state", "")) == JobPressure.SEATED
	var played := int(row.get("played", 0))
	var pressure := float(row.get("pressure", 0.0))
	var patience := float(seat.get("board_patience", 0.5))
	var band := JobPressure.band_for(seat, pressure, played, date) if seated else ""
	var chance := JobPressure.chance(pressure, patience) if seated else 0.0
	var record := WorldPulseBeats.season_record(ctx, club_id)
	var position := int(record["position"]) if played > 0 else 0
	return {
		"club_id": club_id, "club_name": str(club.get("name", club_id)),
		"club_abbr": str(club.get("abbr", club_id)),
		"competition_id": str(club.get("competition_id", "")),
		"competition_name": str(club.get("competition_name", "")),
		"state": str(seat.get("state", "")), "seated": seated,
		"manager_id": str(seat.get("manager_id", "")) if seated else "",
		"manager_name": str(seat.get("manager_name", "")),
		"manager_status": str(seat.get("manager_status", "")),
		"caretaker_name": str(seat.get("caretaker_name", "")),
		"vacant_since": str(seat.get("vacant_since", "")),
		"appointed_on": str(seat.get("appointed_on", "")),
		"honeymoon": JobPressure.honeymoon(seat, date) if seated else false,
		"board_patience": patience, "pressure": pressure,
		"chance": chance, "band": band,
		"band_label": WorldPulseCopy.band_label(band) if band != "" else "",
		"band_tone": str(BAND_TONE.get(band, "soft")),
		"played": played, "won": int(record["won"]), "drawn": int(record["drawn"]),
		"lost": int(record["lost"]), "position": position, "target": int(record["target"]),
		"form": WorldPulseBeats.form_marks(ctx, club_id),
		"next_fixture": WorldPulseBeats.next_fixture(ctx, club_id),
	}
static func arcs(ctx: Dictionary, bands: Dictionary) -> Array:
	var out: Array = []
	var news_by: Dictionary = ctx.get("job_news_by_club", {})
	for raw in ctx["club_ids"]:
		var club_id := str(raw)
		var info: Dictionary = bands.get(club_id, {})
		if info.is_empty():
			continue
		if bool(info.get("seated", false)):
			var band := str(info.get("band", ""))
			if BAND_SEVERITY_RANK.has(band):
				out.append(_pressure_arc(ctx, info))
				continue
			var appointment := _appointment_arc(ctx, info, news_by)
			if not appointment.is_empty():
				out.append(appointment)
		elif str(info.get("state", "")) == "vacant":
			out.append(_vacancy_arc(ctx, info, news_by))
	return out
static func _pressure_arc(ctx: Dictionary, info: Dictionary) -> Dictionary:
	var club_id := str(info["club_id"])
	var band := str(info["band"])
	var fixtures: Array = (ctx["played_by"] as Dictionary).get(club_id, [])
	var all_beats: Array = []
	for i in range(fixtures.size()):
		var position := int(info["position"]) if i == fixtures.size() - 1 else 0
		all_beats.append(WorldPulseBeats.result_beat(ctx, fixtures[i] as Dictionary,
			club_id, position))
	var carried := WorldPulseBeats.carry(all_beats)
	var headline := "%s %s" % [str(info["manager_name"]).to_upper(), WorldPulseCopy.band_label(band)]
	var subline := "%s (expected %s) · %s" % [
		WorldPulseCopy.ordinal(int(info["position"])).to_lower(),
		WorldPulseCopy.ordinal(int(info["target"])).to_lower(),
		WorldPulseCopy.form_label(int(info["won"]), int(info["drawn"]), int(info["lost"]))]
	var arc := _shell(ctx, info, "hot_seat", "hot_seat", band,
		str(BAND_URGENCY.get(band, "watch")), int(BAND_SEVERITY_RANK.get(band, 0)),
		str(BAND_TONE.get(band, "soft")), carried)
	arc["headline"] = headline
	arc["subline"] = subline
	arc["manager_id"] = str(info["manager_id"])
	arc["manager_name"] = str(info["manager_name"])
	arc["band"] = band
	arc["band_label"] = str(info["band_label"])
	arc["pressure"] = float(info["pressure"])
	arc["board_patience"] = float(info["board_patience"])
	arc["position"] = int(info["position"])
	arc["target"] = int(info["target"])
	arc["played"] = int(info["played"])
	arc["form"] = (info["form"] as Array).duplicate()
	arc["arc_key"] = "hot_seat|%s|%s" % [band, club_id]
	return arc
static func _vacancy_arc(ctx: Dictionary, info: Dictionary, news_by: Dictionary) -> Dictionary:
	var club_id := str(info["club_id"])
	var news: Array = news_by.get(club_id, [])
	var all_beats: Array = []
	if news.is_empty():
		var since := str(info.get("vacant_since", ""))
		all_beats.append({
			"date": since if since != "" else str(ctx["date"]), "kind": "vacancy",
			"text": "Seat became vacant", "source": "club_seat", "ref": club_id,
		})
	else:
		for row in news:
			all_beats.append(WorldPulseBeats.news_beat(row as Dictionary))
	var carried := WorldPulseBeats.carry(all_beats)
	var days := JobPressure.days_between(str(info.get("vacant_since", "")), str(ctx["date"]))
	var caretaker := str(info.get("caretaker_name", "")).to_upper()
	var subline := "Vacant %dD" % days
	if caretaker != "":
		subline += " · caretaker %s" % caretaker
	var arc := _shell(ctx, info, "hot_seat", "hot_seat", "vacancy", "watch", 2, "soft",
		carried)
	arc["headline"] = "%s VACANT" % str(info["club_name"]).to_upper()
	arc["subline"] = subline
	arc["arc_key"] = "hot_seat|vacancy|%s" % club_id
	return arc
static func _appointment_arc(ctx: Dictionary, info: Dictionary,
		news_by: Dictionary) -> Dictionary:
	var club_id := str(info["club_id"])
	var all_beats: Array = []
	for raw in news_by.get(club_id, []):
		var row: Dictionary = raw
		if APPOINT_KINDS.has(str(row.get("kind", ""))):
			all_beats.append(WorldPulseBeats.news_beat(row))
	if all_beats.is_empty():
		return {}
	var carried := WorldPulseBeats.carry(all_beats)
	var arc := _shell(ctx, info, "hot_seat", "hot_seat", "appointment", "watch", 1, "soft",
		carried)
	arc["headline"] = "NEW MANAGER · %s" % str(info["manager_name"]).to_upper()
	arc["subline"] = WorldPulseCopy.position_label(int(info["position"]),
		int(info["target"]))
	arc["manager_id"] = str(info["manager_id"])
	arc["manager_name"] = str(info["manager_name"])
	arc["band"] = str(info["band"])
	arc["band_label"] = str(info["band_label"])
	arc["position"] = int(info["position"])
	arc["target"] = int(info["target"])
	arc["arc_key"] = "hot_seat|appointment|%s" % club_id
	return arc
static func _shell(ctx: Dictionary, info: Dictionary, family: String, category: String,
		severity: String, urgency: String, severity_rank: int, tone: String,
		carried: Dictionary) -> Dictionary:
	var beats: Array = carried["beats"]
	var date := str(ctx["date"])
	if not beats.is_empty():
		date = str((beats[beats.size() - 1] as Dictionary).get("date", date))
	return {
		"arc_key": "", "family": family, "category": category, "severity": severity,
		"severity_label": WorldPulseCopy.severity_label(severity),
		"severity_rank": severity_rank, "urgency": urgency, "tone": tone,
		"club_id": str(info["club_id"]), "club_name": str(info["club_name"]),
		"club_abbr": str(info["club_abbr"]),
		"competition_id": str(info["competition_id"]),
		"competition_name": str(info["competition_name"]),
		"club_ids": [str(info["club_id"])], "manager_id": "", "manager_name": "",
		"player_id": "", "player_name": "",
		"headline": "", "subline": "", "badge": "",
		"next_fixture": (info.get("next_fixture", {}) as Dictionary).duplicate(true),
		"beats": beats, "earlier": int(carried["earlier"]),
		"beat_total": int(carried["beat_total"]), "date": date,
	}
