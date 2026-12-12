class_name LeagueInterest
extends RefCounted


const INSTALL_KEY := "interest_installs_since_sync"

static var resync_calls := 0

var save: LeagueSave = null

func _init(owner: LeagueSave) -> void:
	save = owner


func interests() -> Array:
	save.ensure_open()
	var out: Array = []
	for row in PLDatabase.rows(
		"SELECT i.club_id FROM league_interest i JOIN club c ON c.id = i.club_id ORDER BY c.name;"):
		out.append(str(row["club_id"]))
	return out

func is_interested(club_id: String) -> bool:
	save.ensure_open()
	return not PLDatabase.row(
		"SELECT club_id FROM league_interest WHERE club_id = ?;", [club_id]).is_empty()


func has_club(club_id: String) -> bool:
	save.ensure_open()
	return not PLDatabase.row("SELECT id FROM club WHERE id = ?;", [club_id]).is_empty()


func set_interest(club_id: String, follow: bool) -> bool:
	save.ensure_open()
	if follow:
		if not PLDatabase.execute(
			"INSERT INTO league_interest (club_id) VALUES (?) ON CONFLICT(club_id) DO NOTHING;",
			[club_id],
		):
			return false
		force_watch()
		return true
	PLDatabase.execute("DELETE FROM league_interest WHERE club_id = ?;", [club_id])
	release_watch(club_id)
	return true


func force_watch() -> bool:
	save.ensure_open()
	return resync()


static func note_install() -> void:
	if PLDatabase.get_db() == null:
		return
	PLDatabase.execute(
		"INSERT INTO save_meta (key, value) VALUES (?, '1') "
		+ "ON CONFLICT(key) DO UPDATE SET value = CAST(CAST(value AS INTEGER) + 1 AS TEXT);",
		[INSTALL_KEY])


static func pending_installs() -> int:
	if PLDatabase.get_db() == null:
		return 0
	var row := PLDatabase.row("SELECT value FROM save_meta WHERE key = ?;", [INSTALL_KEY])
	return int(str(row.get("value", "0")))


static func resync() -> bool:
	if PLDatabase.get_db() == null:
		return false
	resync_calls += 1
	PLDatabase.execute(
		"INSERT INTO save_meta (key, value) VALUES (?, '0') "
		+ "ON CONFLICT(key) DO UPDATE SET value = '0';", [INSTALL_KEY])
	return PLDatabase.execute(
		"UPDATE league_fixture SET watched = 1 WHERE status <> 'played' AND watched = 0 "
		+ "AND (home_club_id IN (SELECT club_id FROM league_interest) "
		+ "OR away_club_id IN (SELECT club_id FROM league_interest));")


func release_watch(club_id: String) -> bool:
	save.ensure_open()
	return PLDatabase.execute(
		"UPDATE league_fixture SET watched = 0 WHERE status <> 'played' AND watched = 1 "
		+ "AND (home_club_id = ? OR away_club_id = ?) "
		+ "AND home_club_id NOT IN (SELECT club_id FROM league_interest) "
		+ "AND away_club_id NOT IN (SELECT club_id FROM league_interest);",
		[club_id, club_id])


func holds(fixture_id: String) -> bool:
	save.ensure_open()
	return not PLDatabase.row(
		"SELECT f.id FROM league_fixture f WHERE f.id = ? AND ("
		+ "f.home_club_id IN (SELECT club_id FROM league_interest) OR "
		+ "f.away_club_id IN (SELECT club_id FROM league_interest));", [fixture_id]).is_empty()
