class_name NewsIngestPeople
extends RefCounted


const INJURY_OVR_MIN := 80
const SUSPENSION_OVR_MIN := 75


static func from_job(kind: String, date: String, club_id: String, manager_id: String,
		from_club_id: String, detail: String, job_key: String) -> int:
	if NewsIngest.quiet or not NewsStore.available():
		return 0
	var facts := NewsIngestFacts.blank()
	NewsIngestFacts.manager(facts, manager_id)
	NewsIngestFacts.club(facts, "club_", club_id)
	NewsIngestFacts.club(facts, "other_club_", from_club_id)
	NewsIngestFacts.club(facts, "from_club_", from_club_id)
	facts["detail"] = detail
	facts["detail_text"] = detail
	var row := PLDatabase.row("SELECT id FROM job_news WHERE dedupe_key = ?;", [job_key])
	var ref_id := str(int(row.get("id", 0))) if not row.is_empty() else ""
	NewsIngestFacts.seal(facts, "managers", kind, date)
	return NewsStore.ingest({"category": "managers", "kind": kind, "date": date,
		"dedupe": "job|" + job_key, "facts": facts, "ref_kind": "job", "ref_id": ref_id,
		"visual_kind": "manager"})


static func from_injury(save: LeagueSave, date: String, club_id: String, player_id: String,
		grade: String, days: int, due_on: String) -> int:
	if NewsIngest.quiet or not NewsStore.available():
		return 0
	if not _interesting(save, club_id, player_id, INJURY_OVR_MIN):
		return 0
	var facts := NewsIngestFacts.blank()
	NewsIngestFacts.player(facts, player_id)
	NewsIngestFacts.club(facts, "club_", club_id)
	facts["grade"] = grade
	facts["days"] = days
	facts["due_on"] = due_on
	NewsIngestFacts.seal(facts, "players", "injury", date)
	return NewsStore.ingest({"category": "players", "kind": "injury", "date": date,
		"dedupe": "injury|%s|%s|%s" % [player_id, date, club_id], "facts": facts,
		"ref_kind": "absence", "ref_id": player_id, "visual_kind": "medical"}, save)


static func from_suspension(save: LeagueSave, date: String, club_id: String,
		player_id: String, reason: String, matches: int, competition_id: String) -> int:
	if NewsIngest.quiet or not NewsStore.available():
		return 0
	if not _interesting(save, club_id, player_id, SUSPENSION_OVR_MIN):
		return 0
	var facts := NewsIngestFacts.blank()
	NewsIngestFacts.player(facts, player_id)
	NewsIngestFacts.club(facts, "club_", club_id)
	NewsIngestFacts.competition(facts, competition_id)
	facts["matches"] = matches
	facts["detail"] = reason
	facts["detail_text"] = LeagueInterestNewsCopy.short_reason(reason)
	NewsIngestFacts.seal(facts, "players", "suspension", date)
	return NewsStore.ingest({"category": "players", "kind": "suspension", "date": date,
		"dedupe": "suspension|%s|%s|%s" % [player_id, date, club_id], "facts": facts,
		"ref_kind": "absence", "ref_id": player_id, "visual_kind": "medical"}, save)


static func from_promoted(player_id: String, club_id: String, date: String) -> int:
	if NewsIngest.quiet or not NewsStore.available():
		return 0
	var facts := NewsIngestFacts.blank()
	NewsIngestFacts.player(facts, player_id)
	NewsIngestFacts.club(facts, "club_", club_id)
	NewsIngestFacts.seal(facts, "players", "youth_promotion", date)
	return NewsStore.ingest({"category": "players", "kind": "youth_promotion", "date": date,
		"dedupe": "promoted|%s|%s|%s" % [player_id, club_id, date], "facts": facts,
		"ref_kind": "club", "ref_id": club_id, "visual_kind": "milestone"})


static func _interesting(save: LeagueSave, club_id: String, player_id: String,
		min_ovr: int) -> bool:
	if save == null or PLDatabase.get_db() == null or PLDatabase.current_path() != save.path:
		return false
	if PLDatabase.table_exists("league_interest") and LeagueInterest.follows(save, club_id):
		return true
	if PLDatabase.table_exists("player_interest"):
		var hit := PLDatabase.row(
			"SELECT player_id FROM player_interest WHERE player_id = ?;", [player_id])
		if not hit.is_empty():
			return true
	var ovr := int(PLDatabase.row(
		"SELECT ovr FROM player WHERE id = ?;", [player_id]).get("ovr", 0))
	return ovr >= min_ovr
