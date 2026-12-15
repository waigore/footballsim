class_name SeasonCondition
extends RefCounted


const FRESH := 1.0
const DAY_RECOVERY := 0.10
const AUTO_RATE := 0.42
const AUTO_MINUTES := 90.0

const BAND_FRESH := 0.90
const BAND_GOOD := 0.75
const BAND_TIRED := 0.50


static func enabled() -> bool:
	var season := LeagueSeason.active
	return season != null and season.save != null and PLDatabase.get_db() != null \
		and LeagueSaveSchema.table_exists("player_condition")


static func read(player_id: String) -> float:
	if player_id == "" or not enabled():
		return FRESH
	return read_in(map_all(), player_id)


static func read_in(conditions: Dictionary, player_id: String) -> float:
	if not conditions.has(player_id):
		return FRESH
	return clampf(float(conditions[player_id]), 0.0, FRESH)


static func map_all() -> Dictionary:
	var out := {}
	if not enabled():
		return out
	for row in PLDatabase.rows(
			"SELECT player_id, condition FROM player_condition WHERE condition < ?;",
			[FRESH]):
		out[str(row["player_id"])] = clampf(float(row.get("condition", FRESH)), 0.0, FRESH)
	return out


static func map_for(ids: Array) -> Dictionary:
	var out := {}
	if ids.is_empty() or not enabled():
		return out
	var marks := ConstraintCommon.marks(ids.size())
	for row in PLDatabase.rows(
			"SELECT player_id, condition FROM player_condition WHERE player_id IN ("
			+ marks + ");", ids):
		out[str(row["player_id"])] = clampf(float(row.get("condition", FRESH)), 0.0, FRESH)
	return out


static func auto_drain(sta: float, minutes: float) -> float:
	var span := clampf(minutes / AUTO_MINUTES, 0.0, 2.0)
	return AUTO_RATE * span * AttrStamina.factor_from(sta)


static func band(condition: float) -> String:
	var value := clampf(condition, 0.0, FRESH)
	if value >= BAND_FRESH:
		return "FRESH"
	if value >= BAND_GOOD:
		return "GOOD"
	if value >= BAND_TIRED:
		return "TIRED"
	return "SHOT"


static func write(player_id: String, condition: float, date: String = "") -> bool:
	if player_id == "" or not enabled():
		return false
	var value := clampf(condition, 0.0, FRESH)
	var stamp := date
	if stamp == "":
		stamp = str(LeagueSeason.active.save.current_date())
	return PLDatabase.execute(
		"INSERT INTO player_condition (player_id, condition, updated_on) VALUES (?, ?, ?) "
		+ "ON CONFLICT(player_id) DO UPDATE SET condition = excluded.condition, "
		+ "updated_on = excluded.updated_on;",
		[player_id, value, stamp])


static func apply_engine(engine: MatchEngine) -> int:
	if engine == null or not enabled():
		return 0
	var stamp := str(LeagueSeason.active.save.current_date())
	var written := 0
	for p in engine.appeared:
		if write(str(p.key), float(p.stamina), stamp):
			written += 1
	return written


static func apply_auto(xi: Array, minutes: float = AUTO_MINUTES) -> int:
	return apply_auto_many([xi], minutes)


static func apply_auto_many(xis: Array, minutes: float = AUTO_MINUTES) -> int:
	if not enabled():
		return 0
	var stamp := str(LeagueSeason.active.save.current_date())
	var ids: Array = []
	var seen := {}
	for xi in xis:
		for raw in xi:
			var id := str((raw as Dictionary).get("id", ""))
			if id != "" and not seen.has(id):
				seen[id] = true
				ids.append(id)
	if ids.is_empty():
		return 0
	var conditions := map_for(ids)
	var binds: Array = []
	for xi in xis:
		for raw in xi:
			var p: Dictionary = raw
			var id := str(p.get("id", ""))
			if id == "":
				continue
			var sta := float(p.get("sta", p.get("phy", 50)))
			var now := clampf(read_in(conditions, id) - auto_drain(sta, minutes), 0.0, FRESH)
			conditions[id] = now
			binds.append([id, now, stamp])
	if binds.is_empty():
		return 0
	PLDatabase.update_many(
		"INSERT INTO player_condition (player_id, condition, updated_on) VALUES (?, ?, ?) "
		+ "ON CONFLICT(player_id) DO UPDATE SET condition = excluded.condition, "
		+ "updated_on = excluded.updated_on;", binds)
	return binds.size()


static func day_tick(from_date: String, to_date: String) -> int:
	if not enabled() or to_date == "":
		return 0
	var elapsed := 0
	if from_date != "":
		elapsed = maxi(FixtureCalendar.days_from(to_date) - FixtureCalendar.days_from(from_date), 0)
	if elapsed <= 0:
		return 0
	var delta := DAY_RECOVERY * float(elapsed)
	PLDatabase.execute(
		"UPDATE player_condition SET condition = CASE WHEN condition + ? >= 1.0 "
		+ "THEN 1.0 ELSE condition + ? END, updated_on = ? "
		+ "WHERE condition < 1.0 OR updated_on <> ?;",
		[delta, delta, to_date, to_date])
	return int(PLDatabase.row("SELECT changes() AS n;").get("n", 0))


static func reset_all() -> void:
	if not enabled():
		return
	PLDatabase.execute("DELETE FROM player_condition;")


static func reset_all_for(comps: Array) -> void:
	if not enabled() or comps.is_empty():
		return
	var binds: Array = []
	for cid in comps:
		binds.append([str(cid)])
	PLDatabase.update_many(
		"DELETE FROM player_condition WHERE player_id IN "
		+ "(SELECT p.id FROM player p JOIN club c ON c.id = p.club_id "
		+ "WHERE c.competition_id = ?);", binds)
