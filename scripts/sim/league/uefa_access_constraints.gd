class_name UefaAccessConstraints
extends ConstraintDomain


const DEFERRED := []
const SCOPES := ["access", "composition", "pots", "ledger", "lag", "reserve", "priors",
	"projection", "read_only"]
const DOMAIN := "uefa-access"

const ID_PLACES := "C-UEFA-01"
const ID_EPS := "C-UEFA-02"
const ID_HOLDERS := "C-UEFA-03"
const ID_POTS := "C-UEFA-04"
const ID_ASSOCIATION := "C-UEFA-05"
const ID_LAG := "C-UEFA-06"
const ID_CLOSURE := "C-UEFA-07"
const ID_RESERVE := "C-UEFA-08"
const ID_PRIORS := "C-UEFA-09"
const ID_PROJECTION := "C-UEFA-10"
const ID_READ_ONLY := "C-UEFA-11"

static var assert_on_breach := true


static func scan(scope: String, ctx: Dictionary = {}) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	if ctx.is_empty():
		return _finish(scope, [])
	var found: Array = []
	match scope:
		"access":
			found.append_array(_check_places(ctx))
			found.append_array(_check_eps(ctx))
		"composition":
			found.append_array(_check_holders(ctx))
			found.append_array(_check_closure(ctx))
		"pots":
			found.append_array(_check_pots(ctx))
		"ledger":
			found.append_array(_check_association(ctx))
		"lag":
			found.append_array(_check_lag(ctx))
		"reserve":
			found.append_array(_check_reserve(ctx))
		"priors":
			found.append_array(_check_priors(ctx))
		"projection":
			found.append_array(_check_projection(ctx))
		"read_only":
			found.append_array(_check_read_only(ctx))
	return _finish(scope, found)


static func _check_places(ctx: Dictionary) -> Array:
	var found: Array = []
	var expected: Variant = ctx.get("expected", {})
	var bound: Variant = ctx.get("bound", {})
	if not (expected is Dictionary) or not (bound is Dictionary):
		return found
	for key in (expected as Dictionary).keys():
		var want := int((expected as Dictionary)[key])
		var got := int((bound as Dictionary).get(key, 0))
		if want != got:
			found.append(breach(ID_PLACES, "%s holds %d places, the rank table names %d"
				% [str(key), got, want]))
	return found


static func _check_eps(ctx: Dictionary) -> Array:
	var eps: Variant = ctx.get("eps", [])
	if not (eps is Array):
		return []
	if (eps as Array).size() > 2:
		return [breach(ID_EPS, "the season awarded %d EPS, more than two" % (eps as Array).size())]
	return []


static func _check_holders(ctx: Dictionary) -> Array:
	var holders: Variant = ctx.get("title_holders", {})
	if not (holders is Dictionary):
		return []
	var missing: Array = []
	for code in ["UCL", "UEL"]:
		var club_id := str((holders as Dictionary).get(code, ""))
		if club_id == "":
			missing.append(code)
	if missing.is_empty():
		return []
	return [breach(ID_HOLDERS, "no %s title holder bound for the league phase"
		% ", ".join(PackedStringArray(missing)))]


static func _check_closure(ctx: Dictionary) -> Array:
	var found: Array = []
	var need := int(ctx.get("need", 36))
	var direct := int(ctx.get("direct", 0))
	var winners := int(ctx.get("winners", 0))
	var drops := int(ctx.get("drops", 0))
	var honours := int(ctx.get("honours", 0))
	var held := direct + winners + drops
	if honours > 0:
		held += honours
	if held != need:
		found.append(breach(ID_CLOSURE, "the league phase composes to %d, not %d"
			% [held, need]))
	if winners % 2 != 0:
		found.append(breach(ID_CLOSURE, "a feeder round holds an odd winner count"))
	return found


static func _check_pots(ctx: Dictionary) -> Array:
	var order: Variant = ctx.get("order", [])
	var values: Variant = ctx.get("values", {})
	if not (order is Array) or not (values is Dictionary):
		return []
	var found: Array = []
	for index in range(1, (order as Array).size()):
		var previous := float((values as Dictionary).get(str((order as Array)[index - 1]), 0.0))
		var current := float((values as Dictionary).get(str((order as Array)[index]), 0.0))
		if previous + 0.0001 < current:
			found.append(breach(ID_POTS, "pot order %d climbs above a better seeding value"
				% index))
			break
	return found


static func _check_association(ctx: Dictionary) -> Array:
	var points := float(ctx.get("points", 0.0))
	var clubs := maxi(int(ctx.get("clubs", 1)), 1)
	var coefficient := float(ctx.get("coefficient", 0.0))
	var expected := snappedf(points / float(clubs), 0.001)
	if absf(expected - coefficient) > 0.002:
		return [breach(ID_ASSOCIATION, "the association coefficient divides to %.3f, not %.3f"
			% [expected, coefficient])]
	return []


static func _check_lag(ctx: Dictionary) -> Array:
	var base := int(ctx.get("base_season", 0)) - int(ctx.get("played", 0))
	var honour := int(ctx.get("honour_season", 0)) - int(ctx.get("played", 0))
	var found: Array = []
	if base != 2:
		found.append(breach(ID_LAG, "the base shape bound season +%d, not +2" % base))
	if honour != 1:
		found.append(breach(ID_LAG, "the honours bound season +%d, not +1" % honour))
	return found


static func _check_reserve(ctx: Dictionary) -> Array:
	var reserve := int(ctx.get("reserve", 0))
	var places := int(ctx.get("places", 0))
	if places > reserve:
		return [breach(ID_RESERVE, "an association needs %d places but holds %d reserve stubs"
			% [places, reserve])]
	return []


static func _check_priors(ctx: Dictionary) -> Array:
	var shipped: Variant = ctx.get("shipped", {})
	var derived: Variant = ctx.get("derived", {})
	if not (shipped is Dictionary) or not (derived is Dictionary):
		return []
	var found: Array = []
	for key in (shipped as Dictionary).keys():
		if int((derived as Dictionary).get(key, -1)) != int((shipped as Dictionary)[key]):
			found.append(breach(ID_PRIORS, "%s drifted from the shipped shape" % str(key)))
	return found


static func _check_projection(ctx: Dictionary) -> Array:
	var expected: Variant = ctx.get("rollover", {})
	var projected: Variant = ctx.get("projected", {})
	if not (expected is Dictionary) or not (projected is Dictionary):
		return []
	var keys: Array = (expected as Dictionary).keys()
	for key in (projected as Dictionary).keys():
		if not keys.has(key):
			keys.append(key)
	var found: Array = []
	for key in keys:
		var want := str((expected as Dictionary).get(key, ""))
		var got := str((projected as Dictionary).get(key, ""))
		if want == got:
			continue
		found.append(breach(ID_PROJECTION, "%s projects %s, the rollover writes %s"
			% [str(key), got if got != "" else "nothing",
				want if want != "" else "nothing"]))
		if found.size() >= 8:
			break
	return found


static func _check_read_only(ctx: Dictionary) -> Array:
	var writes := int(ctx.get("writes", 0))
	if writes <= 0:
		return []
	return [breach(ID_READ_ONLY, "the projection wrote %d rows to the save" % writes)]


static func checked_ids() -> Array:
	return [ID_PLACES, ID_EPS, ID_HOLDERS, ID_POTS, ID_ASSOCIATION, ID_LAG,
		ID_CLOSURE, ID_RESERVE, ID_PRIORS, ID_PROJECTION, ID_READ_ONLY]


static func context(save: LeagueSave, played_season: int) -> Dictionary:
	"""The readings the access, lag and ledger scopes check after a rollover."""
	if save == null or not save.ensure_open():
		return {}
	if str(save.meta.get("uefa", "off")) != "on":
		return {}
	var bound := LeagueUefaAccess.binding(save, played_season + 1)
	if bound.is_empty():
		return {}
	var expected: Dictionary = {}
	for cid in LeagueUefa.IDS:
		for round_id in LeagueUefa.round_ids(str(cid)):
			var want := _table_slots(str(cid), str(round_id), save, played_season + 1)
			if want > 0:
				expected["%s|%s" % [str(cid), str(round_id)]] = want
	var bound_slots: Dictionary = {}
	for cid in bound.keys():
		for iso in (bound[cid] as Dictionary).keys():
			for key in ((bound[cid] as Dictionary)[iso] as Dictionary).keys():
				var entry: Dictionary = (((bound[cid] as Dictionary)[iso] as Dictionary)[key]
					as Dictionary)
				var slot_key := "%s|%s" % [str(cid), str(entry.get("round", ""))]
				bound_slots[slot_key] = int(bound_slots.get(slot_key, 0)) \
					+ int(entry.get("slots", 0))
	var readings := LeagueUefaCoefficients.single_season(save, played_season)
	var title_holders: Dictionary = {}
	var eps: Array = []
	for row in PLDatabase.rows(
			"SELECT competition_id, winner_club_id FROM uefa_honours WHERE season_index = ?;",
			[played_season]):
		title_holders[str(row["competition_id"])] = str(row["winner_club_id"])
	return {
		"expected": expected, "bound": bound_slots,
		"eps": eps, "title_holders": title_holders,
		"played": played_season,
		"base_season": played_season + 2, "honour_season": played_season + 1,
		"readings": readings,
	}


static func _table_slots(competition_id: String, round_id: String, save: LeagueSave,
		effective_season: int) -> int:
	var row := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM uefa_access_rank WHERE competition_id = ? AND round_id = ? "
		+ "AND rank <= 54;", [competition_id, round_id])
	return int(row.get("n", 0))


static func _finish(scope: String, found: Array) -> Dictionary:
	return finish(DOMAIN, scope, found, assert_on_breach)
