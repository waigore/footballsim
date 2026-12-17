class_name WorldPulseBeats
extends RefCounted


const BEAT_MAX := 4


static func carry(all_beats: Array) -> Dictionary:
	var total := all_beats.size()
	if total <= BEAT_MAX:
		return {"beats": all_beats.duplicate(), "earlier": 0, "beat_total": total}
	var start := total - BEAT_MAX
	return {"beats": all_beats.slice(start, total), "earlier": start,
		"beat_total": total}


static func result_beat(ctx: Dictionary, fx: Dictionary, club_id: String,
		position: int = 0, variant: String = "") -> Dictionary:
	var side := opposing(fx, club_id)
	var home := bool(side["home"])
	var scored := int(side["scored"])
	var conceded := int(side["conceded"])
	var opponent_id := str(side["opponent_id"])
	var opp: Dictionary = (ctx["clubs"] as Dictionary).get(opponent_id, {})
	var opponent := str(opp.get("abbr", opponent_id))
	var opponent_name := str(opp.get("name", opponent_id))
	var text := ""
	if variant == "up":
		text = WorldPulseCopy.swing_text(scored, conceded, home, opponent, position, true)
	elif variant == "down":
		text = WorldPulseCopy.swing_text(scored, conceded, home, opponent, position, false)
	else:
		text = WorldPulseCopy.result_text(scored, conceded, home, opponent, position)
	return {
		"date": str(fx.get("kickoff", "")), "kind": "result", "text": text,
		"source": "league_fixture", "ref": str(fx.get("id", "")),
		"club_id": club_id, "opponent_id": opponent_id,
		"opponent_name": opponent_name,
		"home": home, "scored": scored, "conceded": conceded,
		"position": position,
	}


static func opposing(fx: Dictionary, club_id: String) -> Dictionary:
	var home_id := str(fx.get("home_club_id", ""))
	var away_id := str(fx.get("away_club_id", ""))
	var home := home_id == club_id
	var opponent_id := away_id if home else home_id
	return {
		"home": home, "opponent_id": opponent_id,
		"opponent_name": opponent_id, "opponent_abbr": opponent_id,
		"scored": int(fx.get("home_goals", 0)) if home else int(fx.get("away_goals", 0)),
		"conceded": int(fx.get("away_goals", 0)) if home else int(fx.get("home_goals", 0)),
	}


static func form_marks(ctx: Dictionary, club_id: String, limit: int = 5) -> Array:
	var rows: Array = (ctx["played_by"] as Dictionary).get(club_id, [])
	var out: Array = []
	var start := maxi(rows.size() - limit, 0)
	for i in range(start, rows.size()):
		var side := opposing(rows[i] as Dictionary, club_id)
		if int(side["scored"]) > int(side["conceded"]):
			out.append("W")
		elif int(side["scored"]) == int(side["conceded"]):
			out.append("D")
		else:
			out.append("L")
	return out


static func next_fixture(ctx: Dictionary, club_id: String) -> Dictionary:
	var fixture: Variant = (ctx["next_by"] as Dictionary).get(club_id, null)
	if not (fixture is Dictionary):
		return {}
	var fx: Dictionary = fixture
	var clubs: Dictionary = ctx["clubs"]
	var home_id := str(fx.get("home_club_id", ""))
	var away_id := str(fx.get("away_club_id", ""))
	var opponent_id := away_id if home_id == club_id else home_id
	var club: Dictionary = clubs.get(opponent_id, {})
	var opponent := str(club.get("abbr", opponent_id))
	var date := str(fx.get("kickoff", ""))
	var watching := int(fx.get("watched", 0)) == 1
	return {
		"id": str(fx.get("id", "")), "opponent_id": opponent_id,
		"opponent_name": str(club.get("name", opponent_id)),
		"opponent_abbr": opponent, "date": date,
		"watched": watching,
		"label": WorldPulseCopy.watch_label(opponent, date, watching),
	}


static func news_beat(row: Dictionary) -> Dictionary:
	var kind := str(row.get("kind", ""))
	var text := WorldPulseCopy.news_text(kind, str(row.get("manager_name", "")),
		str(row.get("detail", "")))
	return {
		"date": str(row.get("date", "")), "kind": "news", "text": text,
		"source": "job_news", "ref": str(row.get("id", "")),
		"news_kind": kind, "manager_id": str(row.get("manager_id", "")),
	}


static func season_record(ctx: Dictionary, club_id: String) -> Dictionary:
	var row: Dictionary = (ctx["league"] as Dictionary).get(club_id, {})
	return {"won": int(row.get("won", 0)), "drawn": int(row.get("drawn", 0)),
		"lost": int(row.get("lost", 0)), "played": int(row.get("played", 0)),
		"position": int(row.get("position", 0)), "target": int(row.get("target", 0))}
