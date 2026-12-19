class_name InterestConstraints
extends ConstraintDomain


const DEFERRED := []
const SCOPES := ["interest"]
const DOMAIN := "interest"

const ID_ONE := "C-INT-01"
const ID_WATCH := "C-INT-02"
const ID_SYNC := "C-INT-03"
const ID_AUTO := "C-INT-04"
const ID_SKIP := "C-INT-05"
const ID_VIEWED := "C-INT-06"
const ID_STOP := "C-INT-07"
const ID_PRESERVE := "C-INT-08"
const ID_CHOICE := "C-INT-09"
const ID_WATCH_WINS := "C-INT-10"
const ID_BULK := "C-INT-11"

static var assert_on_breach := false


static func scan(scope: String, _ctx: Dictionary = {}) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	if PLDatabase.get_db() == null:
		return _finish(scope, [])
	var found: Array = []
	found.append_array(_one_shortlist())
	found.append_array(_followed_watch())
	found.append_array(_post_install())
	found.append_array(_auto_meta())
	found.append_array(_no_skips())
	found.append_array(_inbox())
	found.append_array(_clean_day())
	found.append_array(_preserved())
	return _finish(scope, found)


static func _one_shortlist() -> Array:
	var columns: Array = []
	for row in PLDatabase.rows("SELECT name FROM pragma_table_info('league_interest');"):
		columns.append(str(row.get("name", "")))
	if columns.is_empty():
		return []
	if columns.size() == 1 and str(columns[0]) == "club_id":
		return []
	return [breach(ID_ONE, "the shortlist is split across %s" % str(columns))]


static func _followed_watch() -> Array:
	var found: Array = []
	for row in PLDatabase.rows(
			"SELECT f.id, f.competition_id, f.home_club_id, f.away_club_id, f.watched, "
			+ "f.watch_choice, (SELECT COUNT(*) FROM league_interest i "
			+ "WHERE i.club_id = f.home_club_id OR i.club_id = f.away_club_id) AS sides, "
			+ "CASE WHEN EXISTS (SELECT 1 FROM league_interest i "
			+ "LEFT JOIN league_watch_pref p ON p.club_id = i.club_id "
			+ "WHERE (i.club_id = f.home_club_id OR i.club_id = f.away_club_id) "
			+ "AND COALESCE(p.watch, 1) = 1) THEN 1 ELSE 0 END AS default_watch "
			+ "FROM league_fixture f WHERE f.status <> 'played' AND ("
			+ "f.home_club_id IN (SELECT club_id FROM league_interest) OR "
			+ "f.away_club_id IN (SELECT club_id FROM league_interest)) "
			+ "ORDER BY f.id;"):
		var label := "%s %s v %s" % [
			str(row.get("competition_id", "")), str(row.get("home_club_id", "")),
			str(row.get("away_club_id", ""))]
		var choice := str(row.get("watch_choice", "unset"))
		var actual := int(row.get("watched", 0))
		if choice != "unset" and choice != "watch" and choice != "auto":
			found.append(breach(ID_CHOICE, "%s carries watch choice '%s'" % [label, choice]))
			continue
		if choice == "watch" and actual != 1:
			found.append(breach(ID_CHOICE, "%s lost its explicit Watch" % label))
			continue
		if choice == "auto" and actual != 0:
			found.append(breach(ID_CHOICE, "%s lost its explicit Auto" % label))
			continue
		if choice != "unset":
			continue
		var expected := int(row.get("default_watch", 0))
		if actual != expected:
			found.append(breach(ID_WATCH, "%s is on %s" % [
				label, "Watch" if actual == 1 else "Auto"]))
		if int(row.get("sides", 0)) > 1 and actual != expected:
			found.append(breach(ID_WATCH_WINS, "%s resolved against watch-wins" % label))
	return found


static func _post_install() -> Array:
	var pending := LeagueInterest.pending_installs()
	if pending == 0:
		return []
	return [breach(ID_SYNC, "%d pending install(s) landed without a re-sync" % pending)]


static func _auto_meta() -> Array:
	var found: Array = []
	var row := PLDatabase.row("SELECT value FROM save_meta WHERE key = 'auto_advance';")
	var value := "off"
	if not row.is_empty():
		value = str(row.get("value", "off"))
	if value != "on" and value != "off":
		found.append(breach(ID_AUTO, "the Auto advance value is '%s'" % value))
	for entry in PLDatabase.rows(
			"SELECT a.club_id FROM league_interest_alerts a "
			+ "LEFT JOIN league_interest i ON i.club_id = a.club_id "
			+ "WHERE i.club_id IS NULL ORDER BY a.club_id;"):
		found.append(breach(ID_AUTO, "%s carries alerts without a follow" % str(entry["club_id"])))
	for entry in PLDatabase.rows(
			"SELECT i.club_id FROM league_interest i "
			+ "LEFT JOIN league_interest_alerts a ON a.club_id = i.club_id "
			+ "WHERE a.club_id IS NULL ORDER BY i.club_id;"):
		found.append(breach(ID_AUTO, "%s has no alert settings" % str(entry["club_id"])))
	return found


static func _no_skips() -> Array:
	var found: Array = []
	var date := _current_date()
	if date == "":
		return found
	for entry in PLDatabase.rows(
			"SELECT id FROM league_fixture WHERE status <> 'played' AND watched = 1 "
			+ "AND kickoff < ? ORDER BY id;", [date]):
		found.append(breach(ID_SKIP, "%s was skipped while on Watch" % str(entry["id"])))
	for entry in PLDatabase.rows(
			"SELECT e.id FROM interest_event e JOIN league_interest i ON i.club_id = e.club_id "
			+ "WHERE e.viewed = 0 AND e.date < ? ORDER BY e.id;", [date]):
		found.append(breach(ID_SKIP, "interest event %s was skipped" % str(entry["id"])))
	return found


static func _inbox() -> Array:
	var found: Array = []
	for entry in PLDatabase.rows(
			"SELECT id, viewed FROM interest_event WHERE viewed NOT IN (0, 1) ORDER BY id;"):
		found.append(breach(ID_VIEWED, "interest event %s carries viewed=%s" % [
			str(entry["id"]), str(entry["viewed"])]))
	for entry in PLDatabase.rows(
			"SELECT id FROM interest_event WHERE kind = '' OR club_id = '' ORDER BY id;"):
		found.append(breach(ID_VIEWED, "interest event %s has no kind or club" % str(entry["id"])))
	return found


static func _clean_day() -> Array:
	var found: Array = []
	var date := _current_date()
	if date == "":
		return found
	for entry in PLDatabase.rows(
			"SELECT id FROM league_fixture WHERE status <> 'played' AND kickoff < ? "
			+ "ORDER BY id;", [date]):
		found.append(breach(ID_STOP, "%s is unplayed before the clock" % str(entry["id"])))
	return found


static func _preserved() -> Array:
	var found: Array = []
	var status := str(PLDatabase.row(
		"SELECT value FROM save_meta WHERE key = 'status';").get("value", "in_progress"))
	if status != "complete":
		return found
	var unplayed := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE status <> 'played';").get("n", 0))
	if unplayed > 0:
		found.append(breach(ID_PRESERVE, "a complete season left %d unplayed" % unplayed))
	return found


static func _current_date() -> String:
	return str(PLDatabase.row(
		"SELECT value FROM save_meta WHERE key = 'current_date';").get("value", ""))


static func registry_counts() -> Dictionary:
	return ConstraintRegistry.counts("interest")


static func checked_ids() -> Array:
	return [ID_ONE, ID_WATCH, ID_SYNC, ID_AUTO, ID_SKIP, ID_VIEWED, ID_STOP, ID_PRESERVE,
		ID_CHOICE, ID_WATCH_WINS, ID_BULK]


static func _finish(scope: String, found: Array) -> Dictionary:
	return finish(DOMAIN, scope, found, assert_on_breach)
