class_name LeagueEurope
extends RefCounted


const KO_ROUNDS := ["KOPO", "R16", "QF", "SF", "F"]


static func active_ids(save: LeagueSave) -> Array:
	return LeagueUefa.active_ids(save)


static func available() -> bool:
	return not PLRepository.shared().continentals().is_empty()


static func runs(save: LeagueSave) -> bool:
	return not active_ids(save).is_empty()


static func badge(round_id: String) -> String:
	return CompetitionRules.badge(round_id)


static func round_title(competition_id: String, round_id: String) -> String:
	var rule := LeagueUefa.round_rule(competition_id, round_id)
	var name := str(rule.get("name", badge(round_id))).to_upper()
	var path := str(rule.get("path", ""))
	if path == "CH":
		return name + " · CHAMPIONS PATH"
	if path == "LP" or path == "MP":
		return name + " · LEAGUE PATH"
	return name


static func stage_of(competition_id: String, states: Dictionary = {}) -> String:
	if states.is_empty():
		states = LeagueUefa.stage_states(competition_id)
	return _stage_of(competition_id, states)


static func _stage_of(competition_id: String, states: Dictionary) -> String:
	var last := ""
	for rid in LeagueUefa.round_ids(competition_id):
		var round_id := str(rid)
		var state: Dictionary = states.get(round_id, {})
		if not bool(state.get("has", false)):
			continue
		if not bool(state.get("complete", false)):
			return round_id
		last = round_id
	return last


static func stage_label(competition_id: String, states: Dictionary = {}) -> String:
	if states.is_empty():
		states = LeagueUefa.stage_states(competition_id)
	var stage := _stage_of(competition_id, states)
	if stage == "":
		return "NOT DRAWN"
	var complete := bool((states.get(stage, {}) as Dictionary).get("complete", false))
	if stage == LeagueUefa.LEAGUE_STAGE:
		if complete:
			return "LEAGUE PHASE COMPLETE"
		return "LEAGUE PHASE MD %d" % league_matchday(competition_id)
	if KO_ROUNDS.has(stage):
		if complete:
			return badge(stage) + " · COMPLETE"
		return badge(stage)
	if complete:
		return "QUALIFYING %s · COMPLETE" % badge(stage)
	return "QUALIFYING %s" % badge(stage)


static func league_matchday(competition_id: String) -> int:
	var row := PLDatabase.row(
		"SELECT MIN(matchday) AS n FROM league_fixture WHERE competition_id = ? "
		+ "AND stage = ? AND status <> 'played';", [competition_id, LeagueUefa.LEAGUE_STAGE])
	if row.get("n", null) != null:
		return int(row["n"])
	var last := PLDatabase.row(
		"SELECT MAX(matchday) AS n FROM league_fixture WHERE competition_id = ? AND stage = ?;",
		[competition_id, LeagueUefa.LEAGUE_STAGE])
	return int(last.get("n", 0))


static func alive(competition_id: String, states: Dictionary = {}) -> int:
	if states.is_empty():
		states = LeagueUefa.stage_states(competition_id)
	var stage := _stage_of(competition_id, states)
	if stage == "":
		return 0
	if stage == LeagueUefa.LEAGUE_STAGE:
		var row := PLDatabase.row(
			"SELECT COUNT(*) AS n FROM league_table WHERE competition_id = ?;", [competition_id])
		return int(row.get("n", 0))
	return LeagueContinental.alive_from_ties(competition_id, stage)


static func next_night(save: LeagueSave, competition_id: String = "") -> String:
	return LeagueContinental.next_night(save, competition_id)


static func card(save: LeagueSave, competition_id: String) -> Dictionary:
	var comp := PLRepository.shared().competition(competition_id)
	var states := LeagueUefa.stage_states(competition_id)
	var stage := _stage_of(competition_id, states)
	var complete := stage != "" and bool((states.get(stage, {}) as Dictionary).get(
		"complete", false))
	return {
		"id": competition_id,
		"name": str(comp.get("name", competition_id)),
		"short": str(comp.get("short_name", competition_id)),
		"stage": stage_label(competition_id, states),
		"alive": alive(competition_id, states),
		"next": next_night(save, competition_id),
		"done": complete,
		"entry": LeagueEuropeEntries.summary(save, competition_id),
	}


static func tonight(save: LeagueSave) -> Array:
	return LeagueContinental.tonight_for(save, active_ids(save))


static func honours(save: LeagueSave) -> Array:
	return LeagueContinental.honours_for(save, active_ids(save), true)


static func score_line(honour: Dictionary) -> String:
	return LeagueContinental.score_line(honour)
