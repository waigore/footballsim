class_name SeasonAdvanceConstraints
extends ConstraintDomain


const DEFERRED := []
const SCOPES := ["state", "step", "to_date"]
const DOMAIN := "season-advance"

const ID_STEP := "C-ADV-01"
const ID_TARGET := "C-ADV-02"
const ID_EXCLUSIVE := "C-ADV-03"
const ID_DRAINED := "C-ADV-04"
const ID_GATE := "C-ADV-05"
const ID_MODE := "C-ADV-06"
const ID_KEEP := "C-ADV-07"

static var assert_on_breach := false


static func snapshot(season: LeagueSeason) -> Dictionary:
	var watch := {}
	var played := {}
	if season != null and season.save != null and PLDatabase.get_db() != null:
		season.save.ensure_open()
		for fx in season.record.fixtures.all():
			watch[str(fx["id"])] = int(fx["watched"])
			if str(fx["status"]) == "played":
				played[str(fx["id"])] = true
	return {
		"date": str(season.save.current_date()) if season != null and season.save != null else "",
		"watch": watch,
		"played": played,
		"interests": season.record.interest.interests() if season != null \
			else [],
	}


static func scan(scope: String, ctx: Dictionary = {}) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	if PLDatabase.get_db() == null:
		return _finish(scope, [])
	var found: Array = []
	match scope:
		"state":
			found.append_array(_no_mode())
			found.append_array(_gate())
		"step":
			found.append_array(_step(ctx))
		"to_date":
			found.append_array(_to_date(ctx))
	return _finish(scope, found)


static func _no_mode() -> Array:
	var found: Array = []
	for row in PLDatabase.rows("PRAGMA table_info(league_rules);"):
		if str(row.get("name", "")) == "advance_mode":
			found.append(breach(ID_MODE, "league_rules still carries advance_mode"))
	var meta := PLDatabase.row(
		"SELECT value FROM save_meta WHERE key = 'advance_mode';")
	if not meta.is_empty():
		found.append(breach(ID_MODE, "save_meta still carries advance_mode"))
	return found


static func _gate() -> Array:
	var found: Array = []
	var status := str(PLDatabase.row(
		"SELECT value FROM save_meta WHERE key = 'status';").get("value", "in_progress"))
	if status != "complete":
		return found
	var cycles := _active_cycles()
	if cycles.size() <= 1:
		var all := PLDatabase.row(
			"SELECT COUNT(*) AS n FROM league_fixture WHERE status <> 'played' AND stage <> ?;",
			[TieReports.STAGE])
		if int(all.get("n", 0)) > 0:
			found.append(breach(ID_GATE, "a complete season still holds %d unplayed fixtures"
				% int(all.get("n", 0))))
		return found
	var pending := _pending_by_competition()
	var full_pending := 0
	for cycle in cycles.keys():
		var state: Dictionary = cycles[cycle]
		if not bool(state.get("full", false)):
			continue
		var total := 0
		for cid in (state.get("comps", []) as Array):
			total += int(pending.get(str(cid), 0))
		if total == 0:
			return found
		full_pending += total
	found.append(breach(ID_GATE,
		"a complete multi-cycle save has no drained Full cycle (%d pending)" % full_pending))
	return found


static func _active_cycles() -> Dictionary:
	var out := {}
	if not PLDatabase.table_exists("save_competition"):
		return out
	for row in PLDatabase.rows(
			"SELECT competition_id, detail FROM save_competition WHERE active = 1;"):
		var cid := str(row.get("competition_id", ""))
		if cid == "":
			continue
		var cycle := SeasonHemisphere.of(cid)
		if not out.has(cycle):
			out[cycle] = {"full": false, "comps": []}
		var state: Dictionary = out[cycle]
		(state["comps"] as Array).append(cid)
		if str(row.get("detail", "full")) != "fast":
			state["full"] = true
	return out


static func _pending_by_competition() -> Dictionary:
	var out := {}
	for row in PLDatabase.rows(
			"SELECT competition_id, COUNT(*) AS n FROM league_fixture "
			+ "WHERE status <> 'played' AND stage <> ? GROUP BY competition_id;",
			[TieReports.STAGE]):
		out[str(row.get("competition_id", ""))] = int(row.get("n", 0))
	return out


static func _step(ctx: Dictionary) -> Array:
	var from_date := str(ctx.get("from", ""))
	var to_date := str(ctx.get("to", ""))
	if from_date == "" or to_date == "":
		return []
	var span := FixtureCalendar.days_from(to_date) - FixtureCalendar.days_from(from_date)
	if span != 1:
		return [breach(ID_STEP, "a step moved %d days from %s to %s" % [span, from_date, to_date])]
	return []


static func _to_date(ctx: Dictionary) -> Array:
	var found: Array = []
	var season: LeagueSeason = ctx.get("season", null)
	if season == null:
		return found
	var target := str(ctx.get("target", ""))
	var start := str(ctx.get("start", ""))
	var date := str(season.save.current_date())
	var complete := season.save.status() == "complete"
	var stopped := bool(ctx.get("stopped", false))
	if not complete and target != "" and date != target:
		var landed := date
		if stopped and start != "" and target != "":
			var within := landed >= start and landed <= target
			if not within:
				found.append(breach(ID_TARGET,
					"a stopped run landed on %s, outside %s..%s" % [landed, start, target]))
		else:
			found.append(breach(ID_TARGET, "the clock landed on %s, not %s" % [date, target]))
	if target != "" and date > target:
		found.append(breach(ID_EXCLUSIVE, "the clock landed on %s, past the target %s"
			% [date, target]))
	var before: Dictionary = ctx.get("before", {})
	var was_played: Dictionary = before.get("played", {})
	if target != "":
		for fx in season.record.fixtures.all():
			if str(fx["status"]) != "played" or was_played.has(str(fx["id"])):
				continue
			if str(fx["kickoff"]) >= target:
				found.append(breach(ID_EXCLUSIVE, "%s was played on or after the target"
					% str(fx["id"])))
	if date != "":
		for fx in season.record.fixtures.pending_upto(FixtureCalendar.add_days(date, -1)):
			found.append(breach(ID_DRAINED, "%s is unplayed before the clock %s"
				% [str(fx["id"]), date]))
	found.append_array(_kept(season, before))
	return found


static func _kept(season: LeagueSeason, before: Dictionary) -> Array:
	var found: Array = []
	if before.is_empty():
		return found
	var old_watch: Dictionary = before.get("watch", {})
	for fx in season.record.fixtures.all():
		var fixture_id := str(fx["id"])
		if str(fx["status"]) == "played" or not old_watch.has(fixture_id):
			continue
		if int(fx["watched"]) != int(old_watch[fixture_id]):
			found.append(breach(ID_KEEP, "%s lost its Watch flag" % fixture_id))
	if season.record.interest.interests() != before.get("interests", []):
		found.append(breach(ID_KEEP, "the interest shortlist changed"))
	return found


static func checked_ids() -> Array:
	return [ID_STEP, ID_TARGET, ID_EXCLUSIVE, ID_DRAINED, ID_GATE, ID_MODE, ID_KEEP]


static func registry_counts() -> Dictionary:
	return ConstraintRegistry.counts("season_advance")


static func _finish(scope: String, found: Array) -> Dictionary:
	return finish(DOMAIN, scope, found, assert_on_breach)
