class_name PulseTruth
extends RefCounted


const ID_TRUTH := "C-PULSE-03"
const SOURCES := ["league_fixture", "player_form", "match_event", "job_news",
	"season_penalty", "club_finance", "club_seat", "player_development_history"]


static func breaches(save: LeagueSave, snap: Dictionary) -> Array:
	var found: Array = []
	var refs := {}
	for raw in snap.get("arcs", []):
		var arc: Dictionary = raw
		for beat_raw in arc.get("beats", []):
			var beat: Dictionary = beat_raw
			var source := str(beat.get("source", ""))
			var ref := str(beat.get("ref", ""))
			if not SOURCES.has(source) or ref == "":
				found.append(_breach( "a beat has no backing row (%s)" % source))
				continue
			if not refs.has(source):
				refs[source] = []
			(refs[source] as Array).append(ref)
	if not (refs.get("league_fixture", []) as Array).is_empty():
		_check_fixture(refs["league_fixture"], found)
	if not (refs.get("player_form", []) as Array).is_empty():
		_check_form(refs["player_form"], int(save.season_index()), found)
	if not (refs.get("match_event", []) as Array).is_empty():
		_check_event(refs["match_event"], found)
	if not (refs.get("job_news", []) as Array).is_empty():
		_check_news(refs["job_news"], int(save.season_index()), found)
	if not (refs.get("season_penalty", []) as Array).is_empty():
		_check_penalty(refs["season_penalty"], int(save.season_index()), found)
	if not (refs.get("club_finance", []) as Array).is_empty():
		_check_finance(refs["club_finance"], int(save.season_index()), found)
	if not (refs.get("club_seat", []) as Array).is_empty():
		_check_seat(refs["club_seat"], found)
	if not (refs.get("player_development_history", []) as Array).is_empty():
		_check_dev(refs["player_development_history"], found)
	return found


static func _check_fixture(refs: Array, found: Array) -> void:
	var ids := {}
	for raw in refs:
		ids[str(raw)] = true
	var rows := PLDatabase.select_in(
		"SELECT id, status, stage, result_kind FROM league_fixture WHERE", "id",
		ids.keys())
	var seen := {}
	for row in rows:
		var id := str(row.get("id", ""))
		seen[id] = true
		if str(row.get("status", "")) != "played" \
				or str(row.get("stage", "")) == CompetitionRules.TIE_STAGE \
				or str(row.get("result_kind", "")) == "void":
			found.append(_breach( "fixture beat %s is not a settled league row" % id))
	for raw in ids:
		if not seen.has(str(raw)):
			found.append(_breach( "fixture beat %s has no row" % str(raw)))


static func _check_form(refs: Array, season: int, found: Array) -> void:
	var pairs := {}
	var pids := {}
	for raw in refs:
		var text := str(raw)
		var cut := text.find("|")
		if cut <= 0:
			found.append(_breach( "player form beat ref %s is malformed" % text))
			continue
		pairs[text] = true
		pids[text.substr(0, cut)] = true
	if pids.is_empty():
		return
	var rows := PLDatabase.select_in(
		"SELECT player_id, fixture_id, season_index FROM player_form WHERE", "player_id",
		pids.keys())
	var seen := {}
	for row in rows:
		if int(row.get("season_index", -1)) == season:
			seen["%s|%s" % [str(row.get("player_id", "")),
				str(row.get("fixture_id", ""))]] = true
	for raw in pairs:
		if not seen.has(str(raw)):
			found.append(_breach( "player form beat %s has no current-season row" % str(raw)))


static func _check_event(refs: Array, found: Array) -> void:
	var ids := {}
	for raw in refs:
		ids[str(raw)] = true
	var rows := PLDatabase.select_in(
		"SELECT e.id, f.status, f.stage FROM match_event e "
		+ "JOIN league_fixture f ON f.id = e.fixture_id WHERE", "e.id", ids.keys())
	var seen := {}
	for row in rows:
		var id := str(row.get("id", ""))
		seen[id] = true
		if str(row.get("status", "")) != "played":
			found.append(_breach( "event beat %s is not on a settled fixture" % id))
	for raw in ids:
		if not seen.has(str(raw)):
			found.append(_breach( "event beat %s has no row" % str(raw)))


static func _check_news(refs: Array, season: int, found: Array) -> void:
	var ids := {}
	for raw in refs:
		ids[str(raw)] = true
	var rows := PLDatabase.select_in("SELECT id, season_index FROM job_news WHERE", "id",
		ids.keys())
	var seen := {}
	for row in rows:
		var id := str(row.get("id", ""))
		seen[id] = true
		if int(row.get("season_index", -1)) != season:
			found.append(_breach( "news beat %s is not from this season" % id))
	for raw in ids:
		if not seen.has(str(raw)):
			found.append(_breach( "news beat %s has no row" % str(raw)))


static func _check_penalty(refs: Array, season: int, found: Array) -> void:
	var rows := PLDatabase.rows(
		"SELECT club_id, competition_id, season_index FROM season_penalty "
		+ "WHERE season_index = ? AND voided = 0 AND points > 0;", [season])
	var seen := {}
	for row in rows:
		seen["%s|%s|%d" % [str(row.get("club_id", "")),
			str(row.get("competition_id", "")), int(row.get("season_index", -1))]] = true
	for raw in refs:
		if not seen.has(str(raw)):
			found.append(_breach( "penalty beat %s has no current-season row" % str(raw)))


static func _check_finance(refs: Array, season: int, found: Array) -> void:
	var ids := {}
	for raw in refs:
		ids[str(raw)] = true
	var rows := PLDatabase.select_in(
		"SELECT club_id, season_index FROM club_finance WHERE", "club_id", ids.keys())
	var seen := {}
	for row in rows:
		var id := str(row.get("club_id", ""))
		seen[id] = true
		if int(row.get("season_index", -1)) != season:
			found.append(_breach( "finance beat %s is not from this season" % id))
	for raw in ids:
		if not seen.has(str(raw)):
			found.append(_breach( "finance beat %s has no row" % str(raw)))


static func _check_seat(refs: Array, found: Array) -> void:
	var ids := {}
	for raw in refs:
		ids[str(raw)] = true
	var rows := PLDatabase.select_in("SELECT club_id FROM club_seat WHERE", "club_id",
		ids.keys())
	var seen := {}
	for row in rows:
		seen[str(row.get("club_id", ""))] = true
	for raw in ids:
		if not seen.has(str(raw)):
			found.append(_breach( "seat beat %s has no row" % str(raw)))


static func _check_dev(refs: Array, found: Array) -> void:
	var pairs := {}
	var pids := {}
	for raw in refs:
		var text := str(raw)
		var cut := text.find("|")
		if cut <= 0:
			found.append(_breach( "development beat ref %s is malformed" % text))
			continue
		pairs[text] = true
		pids[text.substr(0, cut)] = true
	if pids.is_empty():
		return
	var season_row := PLDatabase.row("SELECT MIN(kickoff) AS m FROM league_fixture;")
	var season_month := str(season_row.get("m", "") if season_row.get("m", null) != null \
		else "").substr(0, 7)
	var rows := PLDatabase.select_in(
		"SELECT player_id, month_key FROM player_development_history WHERE",
		"player_id", pids.keys())
	var seen := {}
	for row in rows:
		var month := str(row.get("month_key", ""))
		if season_month == "" or month >= season_month:
			seen["%s|%s" % [str(row.get("player_id", "")), month]] = true
	for raw in pairs:
		if not seen.has(str(raw)):
			found.append(_breach(
				"development beat %s has no current-season row" % str(raw)))




static func _breach(detail: String) -> Dictionary:
	return {"id": ID_TRUTH, "detail": detail}
