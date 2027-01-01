class_name NewsGateChecks
extends RefCounted


static func expected_followed(save: LeagueSave, date: String) -> Dictionary:
	var masks := {}
	for raw in PLDatabase.rows(
			"SELECT li.club_id AS club_id, COALESCE(al.transfers_mask, 63) AS transfers_mask "
			+ "FROM league_interest li LEFT JOIN league_interest_alerts al "
			+ "ON al.club_id = li.club_id;"):
		var club: Dictionary = raw
		masks[str(club.get("club_id", ""))] = int(club.get("transfers_mask", 63))
	var players := {}
	for raw in PLDatabase.rows("SELECT player_id FROM player_interest;"):
		players[str((raw as Dictionary).get("player_id", ""))] = true
	var expected := {}
	for raw in PLDatabase.rows(
			"SELECT a.id AS id, a.kind AS kind, e.entity_kind AS entity_kind, "
			+ "e.entity_id AS entity_id FROM news_article a "
			+ "JOIN news_article_entity e ON e.article_id = a.id "
			+ "WHERE a.viewed = 0 AND a.date <= ?;", [date]):
		var row: Dictionary = raw
		var kind := str(row.get("kind", ""))
		var linked := str(row.get("entity_kind", ""))
		var entity_id := str(row.get("entity_id", ""))
		var keep := false
		if linked == "club" and masks.has(entity_id):
			keep = LeagueInterestAlerts.allows_kind(int(masks[entity_id]), kind)
		elif linked == "player" and players.has(entity_id):
			keep = true
		if keep:
			expected[int(row.get("id", 0))] = true
	return expected


static func gate() -> Array:
	var found: Array = []
	var save := LeagueSave.current
	if save == null or not save.ensure_open():
		return found
	var date := save.current_date()
	var expected := expected_followed(save, date)
	var legacy := not LeagueInterestEvent.unviewed(save, date).is_empty()
	var gate_ok := expected.size() > 0 or legacy
	var reported := NewsQuery.has_unread(save, date)
	if reported != gate_ok:
		found.append(NewsConstraints.breach(NewsConstraints.ID_GATE,
			"has_unread disagrees with the unread gate"))
	if NewsQuery.unread_followed_count(save, date) != expected.size():
		found.append(NewsConstraints.breach(NewsConstraints.ID_GATE,
			"unread followed count disagrees with the gate"))
	if not gate_ok:
		var world := 0
		for raw in PLDatabase.rows(
				"SELECT id FROM news_article WHERE viewed = 0 AND date <= ?;", [date]):
			var row: Dictionary = raw
			if not expected.has(int(row.get("id", 0))):
				world += 1
		if world > 0 and reported:
			found.append(NewsConstraints.breach(NewsConstraints.ID_GATE,
				"%d unfollowed world stories stop the advance" % world))
	if not _contains("res://scripts/sim/league/league_season_advance.gd", "NewsQuery.has_unread"):
		found.append(NewsConstraints.breach(NewsConstraints.ID_GATE,
			"season advance does not gate on NewsQuery.has_unread"))
	if not _contains("res://scripts/ui/league_season_advance_flow.gd",
			"LeagueNewsDoors.open_hub(screen, {\"lens\": \"following\"})"):
		found.append(NewsConstraints.breach(NewsConstraints.ID_GATE,
			"finish_auto does not land on the following News Hub"))
	if not _contains("res://scripts/ui/league_season_advance_flow.gd",
			"NewsQuery.mark_followed_viewed"):
		found.append(NewsConstraints.breach(NewsConstraints.ID_GATE,
			"CONTINUE does not mark followed alerts read"))
	return found


static func read() -> Array:
	var found: Array = []
	var save := LeagueSave.current
	if save == null or not save.ensure_open():
		return found
	var date := save.current_date()
	var expected := expected_followed(save, date).size()
	var badge := NewsQuery.unread_followed_count(save, date)
	if badge != expected:
		found.append(NewsConstraints.breach(NewsConstraints.ID_READ,
			"unread badge count %d differs from %d" % [badge, expected]))
	if not _contains("res://scripts/data/news_query.gd",
			"UPDATE news_article SET viewed = 1 WHERE id = ? AND viewed = 0"):
		found.append(NewsConstraints.breach(NewsConstraints.ID_READ,
			"mark_viewed changes more than the viewed column"))
	if not _contains("res://scripts/ui/league_news_doors.gd", "NewsQuery.mark_viewed"):
		found.append(NewsConstraints.breach(NewsConstraints.ID_READ,
			"opening an article does not mark it viewed"))
	if not _contains("res://scripts/ui/league_nav_stack.gd", "\"news_filter\"") \
			or not _contains("res://scripts/ui/league_nav_stack.gd", "\"news_article_id\""):
		found.append(NewsConstraints.breach(NewsConstraints.ID_READ,
			"the nav stack does not restore the news filter"))
	if not _contains("res://scripts/ui/league_news_filters.gd", "const CAP := 99") \
			or not _contains("res://scripts/ui/league_news_filters.gd", "\"99+\""):
		found.append(NewsConstraints.breach(NewsConstraints.ID_READ,
			"the drawer badge does not cap at 99+"))
	return found


static func _contains(path: String, needle: String) -> bool:
	return FileAccess.file_exists(path) and FileAccess.get_file_as_string(path).contains(needle)
