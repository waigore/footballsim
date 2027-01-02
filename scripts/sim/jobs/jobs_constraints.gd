class_name JobsConstraints
extends ConstraintDomain


const DEFERRED := []
const SCOPES := ["seated", "appoint", "retire", "accrue", "money", "world"]
const DOMAIN := "jobs"

const ID_SEAT := "C-JOB-01"
const ID_EMPLOYMENT := "C-JOB-02"
const ID_APPOINT := "C-JOB-03"
const ID_RETIRED := "C-JOB-04"
const ID_PERSONA := "C-JOB-05"
const ID_ACCRUAL := "C-JOB-06"
const ID_BLOCK := "C-JOB-07"
const ID_MONEY := "C-JOB-08"
const ID_LINEUP := "C-JOB-09"
const ID_NAME := "C-JOB-10"

static var assert_on_breach := false


static func scan(scope: String, _ctx: Dictionary = {}) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	if not JobPeople.available():
		return _finish(scope, [])
	var found: Array = []
	found.append_array(_seats())
	found.append_array(_employment())
	found.append_array(_appointments())
	found.append_array(_retired())
	found.append_array(_personas())
	found.append_array(_accruals())
	found.append_array(_blocks())
	found.append_array(_money())
	found.append_array(_lineups())
	found.append_array(_generated_names())
	return _finish(scope, found)


static func _seats() -> Array:
	var found: Array = []
	for row in _clubs():
		var club_id := str(row.get("id", ""))
		var seat := JobSeat.row(club_id)
		if seat.is_empty():
			found.append(breach(ID_SEAT, "%s has no seat row" % club_id))
			continue
		if str(seat.get("state", "")) == JobSeat.SEATED:
			if str(seat.get("manager_id", "")) == "":
				found.append(breach(ID_SEAT, "%s is seated without a manager" % club_id))
		elif str(seat.get("caretaker_id", "")) == "":
			found.append(breach(ID_SEAT, "%s is vacant without a caretaker" % club_id))
	return found


static func _employment() -> Array:
	if not JobPeople.available():
		return []
	var found: Array = []
	for row in PLDatabase.rows(
			"SELECT manager_id, COUNT(DISTINCT club_id) AS n FROM manager_contract "
			+ "WHERE status = 'active' GROUP BY manager_id HAVING n > 1;"):
		found.append(breach(ID_EMPLOYMENT, "%s holds %d live contracts" % [
			str(row.get("manager_id", "")), int(row.get("n", 0))]))
	for row in PLDatabase.rows(
			"SELECT manager_id, COUNT(*) AS n FROM club_seat "
			+ "WHERE manager_id <> '' GROUP BY manager_id HAVING n > 1;"):
		found.append(breach(ID_EMPLOYMENT, "%s is seated twice" % str(row.get("manager_id", ""))))
	return found


static func _appointments() -> Array:
	var found: Array = []
	for row in PLDatabase.rows("SELECT * FROM club_seat WHERE state = 'seated';"):
		var club_id := str(row.get("club_id", ""))
		if str(row.get("caretaker_id", "")) != "":
			found.append(breach(ID_APPOINT, "%s kept a caretaker after appointing" % club_id))
		var search := JobSeat.search_row(club_id)
		if not search.is_empty() and str(search.get("state", "")) == JobSeat.SEARCHING:
			found.append(breach(ID_APPOINT, "%s still searches after appointing" % club_id))
	return found


static func _retired() -> Array:
	var found: Array = []
	var retired := PLDatabase.rows("SELECT manager_id FROM manager WHERE status = 'retired';")
	var ids: Array = []
	for row in retired:
		ids.append(str(row.get("manager_id", "")))
	var shortlisted := {}
	for row in PLDatabase.select_in("SELECT manager_id FROM job_shortlist WHERE",
			"manager_id", ids):
		shortlisted[str(row.get("manager_id", ""))] = true
	for row in retired:
		var manager_id := str(row.get("manager_id", ""))
		if not JobPeople.active_contracts(manager_id).is_empty():
			found.append(breach(ID_RETIRED, "%s retired with a live contract" % manager_id))
		if JobSeat.club_of(manager_id) != "":
			found.append(breach(ID_RETIRED, "%s retired but still holds a seat" % manager_id))
		if shortlisted.has(manager_id):
			found.append(breach(ID_RETIRED, "%s retired but is still shortlisted" % manager_id))
	return found


static func _personas() -> Array:
	var found: Array = []
	for row in PLDatabase.rows(
			"SELECT s.club_id, m.manager_id, m.preferred_formation, m.levers FROM club_seat s "
			+ "JOIN manager m ON m.manager_id = s.manager_id WHERE s.state = 'seated';"):
		var manager_id := str(row.get("manager_id", ""))
		if str(row.get("preferred_formation", "")) == "":
			found.append(breach(ID_PERSONA, "%s has no preferred shape" % manager_id))
		var levers := JobPeople.levers(row)
		if levers.is_empty():
			found.append(breach(ID_PERSONA, "%s has no levers" % manager_id))
	return found


static func _accruals() -> Array:
	var found: Array = []
	for row in PLDatabase.rows(
			"SELECT s.fixture_id, s.club_id, s.manager_id, s.season_index, "
			+ "f.home_club_id, f.away_club_id, f.home_manager_id, f.away_manager_id, "
			+ "f.status, f.season_index AS fixture_season FROM job_fixture_stat s "
			+ "LEFT JOIN league_fixture f ON f.id = s.fixture_id;"):
		if row.get("status", null) == null:
			continue
		if str(row.get("status", "")) != "played":
			found.append(breach(ID_ACCRUAL, "%s accrued on an unplayed fixture" % str(
				row.get("fixture_id", ""))))
			continue
		if int(row.get("season_index", 0)) != int(row.get("fixture_season", 0)):
			found.append(breach(ID_ACCRUAL, "%s accrued into another season" % str(
				row.get("fixture_id", ""))))
			continue
		var club_id := str(row.get("club_id", ""))
		var expected := ""
		if club_id == str(row.get("home_club_id", "")):
			expected = str(row.get("home_manager_id", ""))
		elif club_id == str(row.get("away_club_id", "")):
			expected = str(row.get("away_manager_id", ""))
		if expected != str(row.get("manager_id", "")):
			found.append(breach(ID_ACCRUAL, "%s stamp does not match the seated man" % str(
				row.get("fixture_id", ""))))
	return found


static func _blocks() -> Array:
	var found: Array = []
	for row in PLDatabase.rows("SELECT * FROM job_block;"):
		var club_id := str(row.get("club_id", ""))
		var manager_id := str(row.get("manager_id", ""))
		if str(JobSeat.row(club_id).get("manager_id", "")) == manager_id:
			found.append(breach(ID_BLOCK, "%s appointed a blocked man (%s)" % [
				club_id, manager_id]))
	return found


static func _money() -> Array:
	var found: Array = []
	for row in PLDatabase.rows(
			"SELECT id, amount FROM club_ledger WHERE kind = 'management';"):
		if int(row.get("amount", 0)) == 0:
			found.append(breach(ID_MONEY, "management ledger row %d moved no cash" % int(
				row.get("id", 0))))
	return found


static func _lineups() -> Array:
	var found: Array = []
	for row in PLDatabase.rows("SELECT club_id, manager_id FROM club_seat WHERE state = 'seated';"):
		var club_id := str(row.get("club_id", ""))
		var profile := JobPersona.profile(club_id)
		if str(profile.get("manager_id", "")) != str(row.get("manager_id", "")):
			found.append(breach(ID_LINEUP, "%s resolves a different manager" % club_id))
		if str(profile.get("preferred_formation", "")) == "":
			found.append(breach(ID_LINEUP, "%s resolves no preferred shape" % club_id))
	return found


static func _generated_names() -> Array:
	var found: Array = []
	for row in _clubs():
		var club_id := str(row.get("id", ""))
		var seat := JobSeat.row(club_id)
		if seat.is_empty():
			continue
		for column in ["manager_id", "caretaker_id"]:
			var manager_id := str(seat.get(column, ""))
			if manager_id == "":
				continue
			var manager := JobPeople.manager(manager_id)
			if manager.is_empty() or int(manager.get("generated", 0)) != 1:
				continue
			if JobMint.clashes(str(manager.get("name", "")),
					JobMint.player_names(club_id)):
				found.append(breach(ID_NAME,
					"%s generated manager %s shares a player's name" % [
						club_id, manager_id]))
	return found


static func _clubs() -> Array:
	if LeagueSave.current == null:
		return []
	var out: Array = []
	for row in PLDatabase.rows("SELECT id, competition_id FROM club WHERE stub = 0 ORDER BY id;"):
		var competition_id := str(row.get("competition_id", ""))
		if LeagueSave.current.actives.has(competition_id) \
				and LeagueSave.current.is_full(competition_id):
			out.append(row)
	return out


static func registry_counts() -> Dictionary:
	return ConstraintRegistry.counts("jobs")


static func checked_ids() -> Array:
	return [ID_SEAT, ID_EMPLOYMENT, ID_APPOINT, ID_RETIRED, ID_PERSONA, ID_ACCRUAL,
		ID_BLOCK, ID_MONEY, ID_LINEUP, ID_NAME]


static func _finish(scope: String, found: Array) -> Dictionary:
	return finish(DOMAIN, scope, found, assert_on_breach)
