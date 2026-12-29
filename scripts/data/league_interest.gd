class_name LeagueInterest
extends RefCounted


const INSTALL_KEY := "interest_installs_since_sync"
const AUTO_KEY := "auto_advance"
const SETUP_KEY := "setup_done"

static var resync_calls := 0
static var quiet_installs := false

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
		LeagueInterestAlerts.ensure(save, club_id)
		set_watch_pref(save, club_id, true)
		PLDatabase.execute(
			"UPDATE league_fixture SET watch_choice = 'unset' WHERE status <> 'played' "
			+ "AND (home_club_id = ? OR away_club_id = ?);", [club_id, club_id])
		force_watch()
		return true
	PLDatabase.execute("DELETE FROM league_interest WHERE club_id = ?;", [club_id])
	PLDatabase.execute("DELETE FROM league_watch_pref WHERE club_id = ?;", [club_id])
	LeagueInterestAlerts.remove(save, club_id)
	release_watch(club_id)
	return true


static func ready(save: LeagueSave) -> bool:
	return save != null and PLDatabase.get_db() != null \
		and PLDatabase.current_path() == save.path


static func follows(save: LeagueSave, club_id: String) -> bool:
	if save == null or club_id == "" or not ready(save):
		return false
	return not PLDatabase.row(
		"SELECT club_id FROM league_interest WHERE club_id = ?;", [club_id]).is_empty()


static func ids(save: LeagueSave) -> Array:
	if not ready(save):
		return []
	var out: Array = []
	for row in PLDatabase.rows(
		"SELECT i.club_id FROM league_interest i JOIN club c ON c.id = i.club_id "
		+ "ORDER BY c.name;"):
		out.append(str(row["club_id"]))
	return out


static func count(save: LeagueSave) -> int:
	if save == null or not save.ensure_open():
		return 0
	return int(PLDatabase.row("SELECT COUNT(*) AS n FROM league_interest;").get("n", 0))


static func auto_advance(save: LeagueSave) -> String:
	if save == null or not save.ensure_open():
		return "off"
	var value := str(save.meta.get(AUTO_KEY, ""))
	if value == "on" or value == "off":
		return value
	return "on" if count(save) > 0 else "off"


static func set_auto_advance(save: LeagueSave, value: bool) -> bool:
	if save == null:
		return false
	return save.put_meta(AUTO_KEY, "on" if value else "off")


static func setup_done(save: LeagueSave) -> bool:
	if save == null or not save.ensure_open():
		return true
	return str(save.meta.get(SETUP_KEY, "1")) == "1"


static func set_setup_done(save: LeagueSave, done: bool) -> bool:
	if save == null:
		return false
	return save.put_meta(SETUP_KEY, "1" if done else "0")


static func ensure_defaults(save: LeagueSave) -> void:
	if save == null or not save.ensure_open():
		return
	if not save.meta.has(AUTO_KEY):
		save.put_meta(AUTO_KEY, "on" if count(save) > 0 else "off")
	if not save.meta.has(SETUP_KEY):
		save.put_meta(SETUP_KEY, "1")
	for club in ids(save):
		LeagueInterestAlerts.ensure(save, club)


static func active(save: LeagueSave) -> bool:
	return auto_advance(save) == "on" and count(save) > 0


func force_watch() -> bool:
	save.ensure_open()
	return resync()


static func note_install() -> void:
	if PLDatabase.get_db() == null or quiet_installs:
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


static func watch_pref(save: LeagueSave, club_id: String) -> bool:
	if save == null or club_id == "" or not ready(save):
		return true
	var row := PLDatabase.row(
		"SELECT watch FROM league_watch_pref WHERE club_id = ?;", [club_id])
	if row.is_empty():
		return true
	return int(row.get("watch", 1)) == 1


static func set_watch_pref(save: LeagueSave, club_id: String, watch: bool) -> bool:
	if save == null or club_id == "":
		return false
	save.ensure_open()
	return PLDatabase.execute(
		"INSERT INTO league_watch_pref (club_id, watch) VALUES (?, ?) "
		+ "ON CONFLICT(club_id) DO UPDATE SET watch = excluded.watch;",
		[club_id, 1 if watch else 0])


static func set_club_watch(save: LeagueSave, club_id: String, watch: bool) -> bool:
	if save == null or club_id == "":
		return false
	save.ensure_open()
	if not set_watch_pref(save, club_id, watch):
		return false
	PLDatabase.execute(
		"UPDATE league_fixture SET watch_choice = 'unset' WHERE status <> 'played' "
		+ "AND (home_club_id = ? OR away_club_id = ?);", [club_id, club_id])
	return resync()


static func resync() -> bool:
	if PLDatabase.get_db() == null:
		return false
	resync_calls += 1
	PLDatabase.execute(
		"INSERT INTO save_meta (key, value) VALUES (?, '0') "
		+ "ON CONFLICT(key) DO UPDATE SET value = '0';", [INSTALL_KEY])
	return PLDatabase.execute(
		"UPDATE league_fixture SET watched = CASE WHEN EXISTS ("
		+ "SELECT 1 FROM league_interest i "
		+ "LEFT JOIN league_watch_pref p ON p.club_id = i.club_id "
		+ "WHERE (i.club_id = league_fixture.home_club_id "
		+ "OR i.club_id = league_fixture.away_club_id) "
		+ "AND COALESCE(p.watch, 1) = 1) THEN 1 ELSE 0 END "
		+ "WHERE status <> 'played' AND watch_choice = 'unset' "
		+ "AND (home_club_id IN (SELECT club_id FROM league_interest) "
		+ "OR away_club_id IN (SELECT club_id FROM league_interest));")


func release_watch(club_id: String) -> bool:
	save.ensure_open()
	return PLDatabase.execute(
		"UPDATE league_fixture SET watched = 0, watch_choice = 'unset' "
		+ "WHERE status <> 'played' AND (home_club_id = ? OR away_club_id = ?) "
		+ "AND home_club_id NOT IN (SELECT club_id FROM league_interest) "
		+ "AND away_club_id NOT IN (SELECT club_id FROM league_interest);",
		[club_id, club_id])


func holds(fixture_id: String) -> bool:
	save.ensure_open()
	return not PLDatabase.row(
		"SELECT id FROM league_fixture WHERE id = ? AND status = 'played';",
		[fixture_id]).is_empty()
