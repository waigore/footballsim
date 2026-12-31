class_name NewsIngestMilestones
extends RefCounted


const GOAL_MARKS := [10, 20, 30]
const STREAK_LEN := 5
const HAT_TRICK := 3


static func from_match(season: Variant, row: Dictionary, scorers: Array,
		date: String) -> void:
	if NewsIngest.quiet or season == null or season.save == null \
			or not NewsStore.available():
		return
	var cid := str(row.get("competition_id", ""))
	_hat_tricks(season, row, cid, scorers, date)
	_goal_marks(season, row, cid, scorers, date)
	_streaks(season, row, cid, date)


static func _hat_tricks(season: Variant, row: Dictionary, cid: String, scorers: Array,
		date: String) -> void:
	var counts := {}
	var club_of := {}
	for raw in scorers:
		var scorer: Dictionary = raw
		if bool(scorer.get("own_goal", false)):
			continue
		var pid := str(scorer.get("player_id", ""))
		if pid == "":
			continue
		counts[pid] = int(counts.get(pid, 0)) + 1
		club_of[pid] = str(scorer.get("club_id", ""))
	for pid in counts:
		var scored := int(counts[pid])
		if scored < HAT_TRICK:
			continue
		_insert_player(season, row, str(pid), str(club_of.get(pid, "")), cid, date,
			"record", "HAT-TRICK", scored, "record|%s|HAT-TRICK|%s" % [str(pid), date])


static func _goal_marks(season: Variant, row: Dictionary, cid: String, scorers: Array,
		date: String) -> void:
	var players: Array = []
	for raw in scorers:
		var scorer: Dictionary = raw
		if bool(scorer.get("own_goal", false)):
			continue
		var pid := str(scorer.get("player_id", ""))
		if pid != "" and not players.has(pid):
			players.append(pid)
	if players.is_empty():
		return
	var stat_rows := PLDatabase.select_in(
		"SELECT player_id, competition_id, club_id, goals FROM league_player_stat WHERE",
		"player_id", players)
	for raw in stat_rows:
		var stat: Dictionary = raw
		if str(stat.get("competition_id", "")) != cid:
			continue
		var goals := int(stat.get("goals", 0))
		if not GOAL_MARKS.has(goals):
			continue
		var pid := str(stat.get("player_id", ""))
		var label := "%d GOALS" % goals
		_insert_player(season, row, pid, str(stat.get("club_id", "")), cid, date,
			"milestone", label, goals, "milestone|%s|%s|%s" % [pid, label, date])


static func _streaks(season: Variant, row: Dictionary, cid: String, date: String) -> void:
	if CompetitionRules.kind(cid) != "league":
		return
	var clubs := [str(row.get("home_club_id", "")), str(row.get("away_club_id", ""))]
	for club in clubs:
		if club == "":
			continue
		if _win_run(club, cid) != STREAK_LEN:
			continue
		var facts := NewsIngestFacts.blank()
		NewsIngestFacts.club(facts, "club_", club)
		NewsIngestFacts.competition(facts, cid)
		NewsIngestFacts.fixture(facts, row)
		facts["milestone_label"] = "5 STRAIGHT WINS"
		facts["milestone_value"] = STREAK_LEN
		NewsIngestFacts.seal(facts, "players", "streak", date)
		NewsStore.ingest({"category": "players", "kind": "streak", "date": date,
			"dedupe": "streak|%s|%d|%s" % [club, STREAK_LEN, date], "facts": facts,
			"ref_kind": "club", "ref_id": club, "visual_kind": "milestone",
			"season_index": season.save.season_index()}, season.save)


static func _win_run(club: String, cid: String) -> int:
	var rows := PLDatabase.rows(
		"SELECT home_club_id, away_club_id, home_goals, away_goals FROM league_fixture "
		+ "WHERE competition_id = ? AND status = 'played' "
		+ "AND (home_club_id = ? OR away_club_id = ?) "
		+ "ORDER BY kickoff DESC, id DESC LIMIT ?;", [cid, club, club, STREAK_LEN + 1])
	var run := 0
	for raw in rows:
		var row: Dictionary = raw
		var home := str(row.get("home_club_id", "")) == club
		var mine := int(row.get("home_goals", 0)) if home else int(row.get("away_goals", 0))
		var theirs := int(row.get("away_goals", 0)) if home else int(row.get("home_goals", 0))
		if mine > theirs:
			run += 1
		else:
			break
	return run


static func _insert_player(season: Variant, row: Dictionary, player_id: String,
		club_id: String, cid: String, date: String, kind: String, label: String, value: int,
		dedupe: String) -> int:
	var facts := NewsIngestFacts.blank()
	NewsIngestFacts.player(facts, player_id)
	NewsIngestFacts.club(facts, "club_", club_id)
	NewsIngestFacts.competition(facts, cid)
	NewsIngestFacts.fixture(facts, row)
	facts["milestone_label"] = label
	facts["milestone_value"] = value
	NewsIngestFacts.seal(facts, "players", kind, date)
	return NewsStore.ingest({"category": "players", "kind": kind, "date": date,
		"dedupe": dedupe, "facts": facts, "ref_kind": "player", "ref_id": player_id,
		"visual_kind": "milestone", "season_index": season.save.season_index()},
		season.save)
