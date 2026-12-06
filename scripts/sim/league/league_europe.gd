class_name LeagueEurope
extends RefCounted


const KO_ROUNDS := ["KOPO", "R16", "QF", "SF", "F"]

const BADGE := {
	"Q1": "Q1", "Q2CH": "Q2", "Q2LP": "Q2", "Q2MP": "Q2",
	"Q3CH": "Q3", "Q3LP": "Q3", "Q3MP": "Q3", "PO": "PLAY-OFF",
	"POCH": "PLAY-OFF", "POLP": "PLAY-OFF", "POMP": "PLAY-OFF",
	"LP": "LEAGUE PHASE", "KOPO": "KO PLAY-OFF", "R16": "R16",
	"QF": "QUARTER-FINAL", "SF": "SEMI-FINAL", "F": "FINAL",
}


static func active_ids(save: LeagueSave) -> Array:
	return LeagueUefa.active_ids(save)


static func available() -> bool:
	return not PLRepository.shared().continentals().is_empty()


static func runs(save: LeagueSave) -> bool:
	return not active_ids(save).is_empty()


static func badge(round_id: String) -> String:
	return str(BADGE.get(round_id, round_id))


static func round_title(competition_id: String, round_id: String) -> String:
	var rule := LeagueUefa.round_rule(competition_id, round_id)
	var name := str(rule.get("name", badge(round_id))).to_upper()
	var path := str(rule.get("path", ""))
	if path == "CH":
		return name + " · CHAMPIONS PATH"
	if path == "LP" or path == "MP":
		return name + " · LEAGUE PATH"
	return name


static func stage_of(competition_id: String) -> String:
	var last := ""
	for rid in LeagueUefa.round_ids(competition_id):
		var round_id := str(rid)
		if not LeagueUefa.has_stage(competition_id, round_id):
			continue
		if not LeagueUefa.stage_complete(competition_id, round_id):
			return round_id
		last = round_id
	return last


static func stage_label(competition_id: String) -> String:
	var stage := stage_of(competition_id)
	if stage == "":
		return "NOT DRAWN"
	var complete := LeagueUefa.stage_complete(competition_id, stage)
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


static func alive(competition_id: String) -> int:
	var stage := stage_of(competition_id)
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
	var stage := stage_of(competition_id)
	return {
		"id": competition_id,
		"name": str(comp.get("name", competition_id)),
		"short": str(comp.get("short_name", competition_id)),
		"stage": stage_label(competition_id),
		"alive": alive(competition_id),
		"next": next_night(save, competition_id),
		"done": stage != "" and LeagueUefa.stage_complete(competition_id, stage),
		"entry": LeagueEuropeEntries.summary(save, competition_id),
	}


static func tonight(save: LeagueSave) -> Array:
	return LeagueContinental.tonight_for(save, active_ids(save))


static func honours(save: LeagueSave) -> Array:
	return LeagueContinental.honours_for(save, active_ids(save), true)


static func score_line(honour: Dictionary) -> String:
	return LeagueContinental.score_line(honour)
