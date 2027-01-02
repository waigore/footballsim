class_name RolloverConstraints
extends ConstraintDomain


const DEFERRED := []
const SCOPES := ["rollover"]
const DOMAIN := "rollover"
const TRACE_KEY := ConstraintOracles.TRACE_KEY

const ID_BUMP := "C-ROLL-01"
const ID_ORDER := "C-ROLL-02"
const ID_REPLENISH := "C-ROLL-03"
const ID_SWITCH := "C-ROLL-04"

static var assert_on_breach := true


static func scan(scope: String, ctx: Dictionary = {}) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	var found: Array = []
	found.append_array(_check_bump(ctx))
	found.append_array(_check_trace(ctx))
	found.append_array(_check_replenish(ctx))
	found.append_array(_check_detail_switch(ctx))
	return _finish(scope, found)


static func _check_bump(ctx: Dictionary) -> Array:
	var found: Array = []
	var played_index := int(ctx.get("played_index", -1))
	var index := int(ctx.get("index", -2))
	if played_index >= 0 and index != played_index + 1:
		found.append(breach(ID_BUMP, "season_index moved from %d to %d" % [played_index, index]))
	var played_label := str(ctx.get("played_label", ""))
	var label := str(ctx.get("label", ""))
	var expected := str(ctx.get("expected_label", ""))
	if played_label != "" and expected != "" and label != expected:
		found.append(breach(ID_BUMP, "season_label %s does not follow %s" % [label, played_label]))
	var before: Dictionary = ctx.get("others_before", {})
	var after: Dictionary = ctx.get("others_after", {})
	for cycle in before.keys():
		if str(after.get(cycle, "")) != str(before[cycle]):
			found.append(breach(ID_BUMP, "the %s cycle moved from %s to %s" % [str(cycle),
				str(before[cycle]), str(after.get(cycle, ""))]))
	var before_date := str(ctx.get("before_date", ""))
	var after_date := str(ctx.get("after_date", ""))
	if before_date != "" and after_date != "" and after_date < before_date:
		found.append(breach(ID_BUMP, "the clock moved backward from %s to %s" % [before_date,
			after_date]))
	return found


static func _check_trace(ctx: Dictionary) -> Array:
	var trace: Variant = ctx.get("trace", null)
	if not trace is Array:
		return [breach(ID_ORDER, "the rollover wrote no step trace")]
	var rows: Array = trace
	var declared := fast_steps() if bool(ctx.get("fast", false)) else steps()
	if rows.size() != declared.size():
		return [breach(ID_ORDER, "the trace holds %d rows for %d steps" % [rows.size(),
			declared.size()])]
	var found: Array = []
	for index in range(declared.size()):
		if str(rows[index]) != str(declared[index]):
			found.append(breach(ID_ORDER, "step %d is %s, expected %s" % [index,
				str(rows[index]), str(declared[index])]))
	return found


static func steps() -> Array:
	return _declared("steps")


static func fast_steps() -> Array:
	return _declared("fast_steps")


static func _check_replenish(ctx: Dictionary) -> Array:
	var raw: Variant = ctx.get("replenish", null)
	if not raw is Dictionary:
		return []
	var state: Dictionary = raw
	var found: Array = []
	for raw_club in (state.get("clubs", []) as Array):
		var club: Dictionary = raw_club
		if int(club.get("stub", 0)) != 0:
			continue
		var club_id := str(club.get("id", ""))
		var senior := int(club.get("senior", 0))
		if senior < FastSquadMint.MIN_SENIOR:
			found.append(breach(ID_REPLENISH,
				"fast club %s fields %d seniors, under %d"
				% [club_id, senior, FastSquadMint.MIN_SENIOR]))
		var gk := int(club.get("gk", 0))
		if gk < FastSquadMint.MIN_GK:
			found.append(breach(ID_REPLENISH,
				"fast club %s fields %d goalkeepers, under %d"
				% [club_id, gk, FastSquadMint.MIN_GK]))
		if found.size() >= 16:
			break
	for raw_player in (state.get("players", []) as Array):
		found.append_array(_check_mint(raw_player as Dictionary))
		if found.size() >= 16:
			break
	return found


static func _check_mint(player: Dictionary) -> Array:
	var found: Array = []
	var player_id := str(player.get("id", ""))
	if int(player.get("stub", 0)) != 0:
		found.append(breach(ID_REPLENISH,
			"minted player %s joined a stub club" % player_id))
	if not bool(player.get("unique_id", true)):
		found.append(breach(ID_REPLENISH,
			"minted player id %s is not unique" % player_id))
	var age := int(player.get("age", 0))
	if age < 18 or age > 25:
		found.append(breach(ID_REPLENISH,
			"minted player %s is %d, outside 18..25" % [player_id, age]))
	if not bool(player.get("dob_ok", true)):
		found.append(breach(ID_REPLENISH,
			"minted player %s has a date of birth out of step with its age" % player_id))
	var height := int(player.get("height", 0))
	if not FCRatings.height_ok(height):
		found.append(breach(ID_REPLENISH,
			"minted player %s is %d cm tall, outside 160..210" % [player_id, height]))
	var role := str(player.get("role", ""))
	if not _canonical_role(role):
		found.append(breach(ID_REPLENISH,
			"minted player %s carries role %s" % [player_id, role]))
	var number := int(player.get("number", 0))
	if number < 1 or number > 99:
		found.append(breach(ID_REPLENISH,
			"minted player %s wears shirt %d, outside 1..99" % [player_id, number]))
	if not bool(player.get("number_unique", true)):
		found.append(breach(ID_REPLENISH,
			"minted player %s shares a club shirt number" % player_id))
	if not bool(player.get("subs_ok", true)):
		found.append(breach(ID_REPLENISH,
			"minted player %s has a sub-stat outside 1..99" % player_id))
	if not bool(player.get("ovr_ok", true)):
		found.append(breach(ID_REPLENISH,
			"minted player %s overall drifts from FCRatings.card" % player_id))
	if not bool(player.get("contract", true)):
		found.append(breach(ID_REPLENISH,
			"minted player %s has no active player_contract" % player_id))
	return found


static func _canonical_role(role: String) -> bool:
	if role == "GK":
		return true
	return FastSquadRoster.DEF_ROLES.has(role) or FastSquadRoster.MID_ROLES.has(role) \
		or FastSquadRoster.FWD_ROLES.has(role)


static func _check_detail_switch(ctx: Dictionary) -> Array:
	var raw: Variant = ctx.get("detail_switch", null)
	if not raw is Dictionary:
		return []
	var state: Dictionary = raw
	var found: Array = []
	if not bool(state.get("ok", true)):
		found.append(breach(ID_SWITCH, "detail_switch refused: %s" % str(state.get("reason", ""))))
	if int(state.get("full_count", 1)) < 1:
		found.append(breach(ID_SWITCH, "detail_switch left no Full league"))
	if not bool(state.get("full_first", true)):
		found.append(breach(ID_SWITCH, "detail_switch did not keep Full leagues first"))
	var pending := int(state.get("pending_left", 0))
	if pending > 0:
		found.append(breach(ID_SWITCH, "detail_switch left %d pending transitions" % pending))
	for raw_club in (state.get("missing_bootstrap", []) as Array):
		found.append(breach(ID_SWITCH,
			"detail_switch upgraded %s without its full bootstrap" % str(raw_club)))
	return found


static func _declared(key: String) -> Array:
	var out: Array = []
	var text := FileAccess.get_file_as_string("res://data/rollover_constraints.json")
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		return out
	for step in (parsed as Dictionary).get(key, []):
		out.append(str(step))
	return out


static func trace(season: LeagueSeason) -> Array:
	if season == null or season.save == null:
		return []
	var parsed: Variant = JSON.parse_string(
		str(season.save.meta.get(TRACE_KEY, "[]")))
	return parsed if parsed is Array else []


static func registry_counts() -> Dictionary:
	return ConstraintRegistry.counts("rollover")


static func checked_ids() -> Array:
	return [ID_BUMP, ID_ORDER, ID_REPLENISH, ID_SWITCH]


static func _finish(scope: String, found: Array) -> Dictionary:
	return finish(DOMAIN, scope, found, assert_on_breach)
