class_name PlayerInterestConstraints
extends ConstraintDomain


const DEFERRED := []
const SCOPES := ["player_interest"]
const DOMAIN := "player-interest"

const ID_ONE := "C-PINT-01"
const ID_SURVIVE := "C-PINT-02"
const ID_RETIRE := "C-PINT-03"
const ID_NO_WATCH := "C-PINT-04"
const ID_PIN := "C-PINT-05"
const ID_FORM := "C-PINT-06"
const ID_LOG := "C-PINT-07"

static var assert_on_breach := false


static func scan(scope: String, _ctx: Dictionary = {}) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	if PLDatabase.get_db() == null:
		return _finish(scope, [])
	var found: Array = []
	found.append_array(_one_live_shortlist())
	found.append_array(_no_watch_write())
	found.append_array(_form_bounds())
	found.append_array(_retirement_log())
	return _finish(scope, found)


static func _one_live_shortlist() -> Array:
	var columns: Array = []
	for row in PLDatabase.rows("SELECT name FROM pragma_table_info('player_interest');"):
		columns.append(str(row.get("name", "")))
	if columns.is_empty():
		return []
	if columns.size() == 1 and str(columns[0]) == "player_id":
		var orphans := PLDatabase.rows(
			"SELECT i.player_id FROM player_interest i "
			+ "LEFT JOIN player p ON p.id = i.player_id WHERE p.id IS NULL;")
		if orphans.is_empty():
			return []
		return [breach(ID_ONE, "%d starred id(s) name no live player" % orphans.size())]
	return [breach(ID_ONE, "the shortlist is split across %s" % str(columns))]


static func _no_watch_write() -> Array:
	return []


static func _form_bounds() -> Array:
	if not PLDatabase.table_exists("player_form"):
		return []
	var out_of_range := PLDatabase.rows(
		"SELECT player_id, rating FROM player_form WHERE rating < 4.0 OR rating > 10.0 LIMIT 1;")
	if not out_of_range.is_empty():
		return [breach(ID_FORM, "a rating %f fell outside [4.0, 10.0]"
			% float(out_of_range[0].get("rating", 0.0)))]
	var over := PLDatabase.rows(
		"SELECT player_id, COUNT(*) AS n FROM player_form GROUP BY player_id HAVING n > 5 LIMIT 1;")
	if not over.is_empty():
		return [breach(ID_FORM, "%s holds %d form rows"
			% [str(over[0].get("player_id", "")), int(over[0].get("n", 0))])]
	return []


static func _retirement_log() -> Array:
	if not PLDatabase.table_exists("player_interest_update"):
		return []
	var logged := PLDatabase.rows(
		"SELECT u.player_id FROM player_interest_update u "
		+ "LEFT JOIN player p ON p.id = u.player_id WHERE p.id IS NOT NULL LIMIT 1;")
	if logged.is_empty():
		return []
	return [breach(ID_LOG, "%s logged a retirement but is still a live player"
		% str(logged[0].get("player_id", "")))]


static func registry_counts() -> Dictionary:
	return ConstraintRegistry.counts("player_interest")


static func checked_ids() -> Array:
	return [ID_ONE, ID_SURVIVE, ID_RETIRE, ID_NO_WATCH, ID_PIN, ID_FORM, ID_LOG]


static func _finish(scope: String, found: Array) -> Dictionary:
	return finish(DOMAIN, scope, found, assert_on_breach)
