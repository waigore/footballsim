class_name AfcAccessConstraints
extends ConstraintDomain


const DEFERRED := []
const SCOPES := ["entrants", "zones", "finals", "new_zealand", "regeneration", "prizes"]
const DOMAIN := "afc-access"

const ID_ELITE := "C-AFC-01"
const ID_TWO := "C-AFC-02"
const ID_ZONES := "C-AFC-03"
const ID_FINALS := "C-AFC-04"
const ID_NEW_ZEALAND := "C-AFC-05"
const ID_REGEN := "C-AFC-06"
const ID_PRIZES := "C-AFC-07"

const ELITE_TOTAL := 36
const TWO_TOTAL := 35
const ZONE_FIELD := 16
const DROPS_PER_ZONE := 2
const LOCAL_STAGES := {"ACLE": ["PS", "LS", "R16"], "ACL2": ["PS", "GS", "R16", "QF", "SF"]}
const CROSS_STAGES := {"ACLE": "QF", "ACL2": "F"}
const AUSTRALIA := "AUS"

static var assert_on_breach := true


static func scan(scope: String, ctx: Dictionary = {}) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	var found: Array = []
	match scope:
		"entrants":
			found.append_array(_check_elite(ctx))
			found.append_array(_check_two(ctx))
		"zones":
			found.append_array(_check_zones(ctx))
		"finals":
			found.append_array(_check_finals(ctx))
		"new_zealand":
			found.append_array(_check_new_zealand(ctx))
		"regeneration":
			found.append_array(AfcAccessRegen.check(_with_reads(ctx)))
		"prizes":
			found.append_array(_check_prizes(ctx))
	return _finish(scope, found)


static func audit(ctx: Dictionary = {}) -> Dictionary:
	var full := _with_reads(ctx)
	var ids: Array = []
	for scope in SCOPES:
		for item in (scan(str(scope), full).get("breaches", []) as Array):
			var id := str((item as Dictionary).get("id", ""))
			if not ids.has(id):
				ids.append(id)
	ids.sort()
	return {"ok": ids.is_empty(), "breached": ids}


static func _with_reads(ctx: Dictionary) -> Dictionary:
	var full := ctx.duplicate()
	if not full.has("members"):
		full["members"] = AfcAccessReads.members()
	if not full.has("fixtures"):
		full["fixtures"] = AfcAccessReads.fixtures()
	if not full.has("groups"):
		full["groups"] = AfcAccessReads.groups()
	if not full.has("active"):
		full["active"] = AfcAccessReads.active()
	if not full.has("authored"):
		full["authored"] = AfcAccessReads.authored()
	if not full.has("holders"):
		full["holders"] = AfcAccessReads.holders(LeagueSave.current)
	if not full.has("prelim_done"):
		full["prelim_done"] = LeagueAfc.stage_complete(LeagueAfc.ELITE, LeagueAfc.PRELIM)
	return full


static func _members(ctx: Dictionary) -> Array:
	return ctx["members"] if ctx.has("members") else AfcAccessReads.members()


static func _fixtures(ctx: Dictionary) -> Array:
	return ctx["fixtures"] if ctx.has("fixtures") else AfcAccessReads.fixtures()


static func _groups(ctx: Dictionary) -> Array:
	return ctx["groups"] if ctx.has("groups") else AfcAccessReads.groups()


static func places(kind: String) -> Dictionary:
	var zones := AfcAccessReads.zone_map()
	var table := AfcAccessReads.access()
	var out := {LeagueAfc.WEST: 0, LeagueAfc.EAST: 0}
	for iso in table.keys():
		var zone := str(zones.get(str(iso), ""))
		if out.has(zone):
			out[zone] = int(out[zone]) + int((table[iso] as Dictionary).get(kind, 0))
	return out


static func _seated(members: Array, competition_id: String, role: String) -> Dictionary:
	var zones := AfcAccessReads.zone_map()
	var out := {LeagueAfc.WEST: 0, LeagueAfc.EAST: 0, "": 0}
	for row in members:
		if str(row["competition_id"]) != competition_id or str(row["role"]) != role:
			continue
		var zone := str(zones.get(str(row["country"]), ""))
		out[zone] = int(out[zone]) + 1
	return out


static func _compare(id: String, label: String, got: Dictionary, want: Dictionary) -> Array:
	var found: Array = []
	for zone in LeagueAfc.ZONES:
		if int(got.get(zone, 0)) != int(want.get(zone, 0)):
			found.append(breach(id, "%s seats %d %s clubs, the access list names %d"
				% [label, int(got.get(zone, 0)), str(zone), int(want.get(zone, 0))]))
	if int(got.get("", 0)) > 0:
		found.append(breach(id, "%s seats %d clubs from outside both zones"
			% [label, int(got[""])]))
	return found


static func _check_elite(ctx: Dictionary) -> Array:
	var members := _members(ctx)
	var found := _compare(ID_ELITE, "ACLE LS", _seated(members, LeagueAfc.ELITE, "LS"),
		places("LS"))
	found.append_array(_compare(ID_ELITE, "ACLE PS", _seated(members, LeagueAfc.ELITE, "PS"),
		places("PS")))
	var total := 0
	for row in members:
		if str(row["competition_id"]) == LeagueAfc.ELITE \
				and not str(row["role"]).begins_with("drop:"):
			total += 1
	if total != ELITE_TOTAL:
		found.append(breach(ID_ELITE, "ACLE has %d entrants, the format names %d"
			% [total, ELITE_TOTAL]))
	var games := int(LeagueAfcLeaguePhase.spec().get("matches", 8))
	for zone in LeagueAfc.ZONES:
		var played := _appearances(_fixtures(ctx), LeagueAfc.ELITE, "LS", str(zone))
		if played.is_empty():
			continue
		if played.size() != ZONE_FIELD:
			found.append(breach(ID_ELITE, "the %s league stage holds %d clubs, not %d"
				% [str(zone), played.size(), ZONE_FIELD]))
		for club in played.keys():
			if int(played[club]) != int(games):
				found.append(breach(ID_ELITE, "%s plays %d league-stage games, not %d"
					% [str(club), int(played[club]), int(games)]))
	return found


static func _appearances(fixtures: Array, competition_id: String, stage: String,
		zone: String) -> Dictionary:
	var zones := AfcAccessReads.zone_map()
	var out := {}
	for fx in fixtures:
		if str(fx["competition_id"]) != competition_id or str(fx["stage"]) != stage:
			continue
		for side in ["home", "away"]:
			if str(zones.get(str(fx[side + "_country"]), "")) == zone:
				out[str(fx[side])] = int(out.get(str(fx[side]), 0)) + 1
	return out


static func _check_two(ctx: Dictionary) -> Array:
	var members := _members(ctx)
	var found := _compare(ID_TWO, "ACL2 GS", _seated(members, LeagueAfc.TWO, "GS"),
		places("GS"))
	found.append_array(_compare(ID_TWO, "ACL2 PS", _seated(members, LeagueAfc.TWO, "PS"),
		places("PS2")))
	var drops := _seated(members, LeagueAfc.TWO, "drop:GS")
	var dropped := int(drops[LeagueAfc.WEST]) + int(drops[LeagueAfc.EAST]) + int(drops[""])
	var done := bool(ctx.get("prelim_done",
		LeagueAfc.stage_complete(LeagueAfc.ELITE, LeagueAfc.PRELIM)))
	if done or dropped > 0:
		var want := {LeagueAfc.WEST: DROPS_PER_ZONE, LeagueAfc.EAST: DROPS_PER_ZONE}
		found.append_array(_compare(ID_TWO, "ACL2 drop:GS", drops, want))
	var total := dropped
	for row in members:
		if str(row["competition_id"]) == LeagueAfc.TWO \
				and not str(row["role"]).begins_with("drop:"):
			total += 1
	if done and total != TWO_TOTAL:
		found.append(breach(ID_TWO, "ACL2 has %d entrants, the format names %d"
			% [total, TWO_TOTAL]))
	found.append_array(_check_group_sizes(_groups(ctx)))
	return found


static func _check_group_sizes(groups: Array) -> Array:
	var found: Array = []
	if groups.is_empty():
		return found
	var sizes := {}
	for row in groups:
		sizes[str(row["group_id"])] = int(sizes.get(str(row["group_id"]), 0)) + 1
	var spec := LeagueAfcGroups.spec()
	if sizes.size() != int(spec.get("groups", 8)):
		found.append(breach(ID_TWO, "ACL2 drew %d groups, not %d"
			% [sizes.size(), int(spec.get("groups", 8))]))
	for group_id in sizes.keys():
		if int(sizes[group_id]) != int(spec.get("size", 4)):
			found.append(breach(ID_TWO, "ACL2 group %s holds %d clubs"
				% [str(group_id), int(sizes[group_id])]))
	return found


static func _zone(zones: Dictionary, country: Variant) -> String:
	return str(zones.get(str(country), ""))


static func _check_zones(ctx: Dictionary) -> Array:
	var found: Array = []
	var zones := AfcAccessReads.zone_map()
	for fx in _fixtures(ctx):
		var cid := str(fx["competition_id"])
		if not (LOCAL_STAGES.get(cid, []) as Array).has(str(fx["stage"])):
			continue
		var home := _zone(zones, fx["home_country"])
		var away := _zone(zones, fx["away_country"])
		if home == "" or home != away:
			found.append(breach(ID_ZONES, "%s %s pairs %s (%s) with %s (%s)"
				% [cid, str(fx["stage"]), str(fx["home"]), home, str(fx["away"]), away]))
	for row in _groups(ctx):
		var letter_zone := LeagueAfcGroups.zone_of_group(str(row["group_id"]))
		if letter_zone != _zone(zones, row["country"]):
			found.append(breach(ID_ZONES, "ACL2 group %s (%s) holds %s"
				% [str(row["group_id"]), letter_zone, str(row["club_id"])]))
	return found


static func _check_finals(ctx: Dictionary) -> Array:
	var found: Array = []
	var zones := AfcAccessReads.zone_map()
	for fx in _fixtures(ctx):
		var cid := str(fx["competition_id"])
		if str(CROSS_STAGES.get(cid, "")) != str(fx["stage"]):
			continue
		var home := _zone(zones, fx["home_country"])
		var away := _zone(zones, fx["away_country"])
		if home == "" or away == "" or home == away:
			found.append(breach(ID_FINALS, "%s %s is %s v %s, not East v West"
				% [cid, str(fx["stage"]), home, away]))
	return found


static func _check_new_zealand(ctx: Dictionary) -> Array:
	var found: Array = []
	for row in _members(ctx):
		if str(row["country"]) == AfcAccessReads.INELIGIBLE:
			found.append(breach(ID_NEW_ZEALAND, "%s enters %s %s from New Zealand"
				% [str(row["member_id"]), str(row["competition_id"]), str(row["role"])]))
	for fx in _fixtures(ctx):
		for side in ["home", "away"]:
			if str(fx[side + "_country"]) == AfcAccessReads.INELIGIBLE:
				found.append(breach(ID_NEW_ZEALAND, "%s plays %s %s from New Zealand"
					% [str(fx[side]), str(fx["competition_id"]), str(fx["stage"])]))
	var holders: Dictionary = ctx.get("holders", AfcAccessReads.holders(LeagueSave.current))
	for cid in holders.keys():
		if LeagueAfcSeeds.association_of(str(holders[cid])) == AUSTRALIA:
			return found
	var own: Dictionary = AfcAccessReads.access().get(AUSTRALIA, {})
	for key in AfcAccessReads.KINDS.keys():
		var parts := str(key).split("|")
		var seated := 0
		for row in _members(ctx):
			if str(row["competition_id"]) == parts[0] and str(row["role"]) == parts[1] \
					and str(row["country"]) == AUSTRALIA:
				seated += 1
		var want := int(own.get(str(AfcAccessReads.KINDS[key]), 0))
		if seated != want:
			found.append(breach(ID_NEW_ZEALAND, "Australia fills %d %s %s places, not %d"
				% [seated, parts[0], parts[1], want]))
	return found


static func _check_prizes(_ctx: Dictionary) -> Array:
	var found: Array = []
	for cid in LeagueAfc.IDS:
		if LeagueAfcPrize.rule(str(cid)).is_empty():
			found.append(breach(ID_PRIZES, "%s has no AFC prize table" % str(cid)))
	for row in PLDatabase.rows(
			"SELECT club_id, counterparty, season_index, COUNT(*) AS n, MIN(amount) AS lo "
			+ "FROM club_ledger WHERE kind = ? AND (counterparty LIKE 'ACLE:%' "
			+ "OR counterparty LIKE 'ACL2:%') GROUP BY club_id, counterparty, season_index;",
			[MarketFinance.KIND_PRIZE]):
		if int(row.get("n", 0)) > 1:
			found.append(breach(ID_PRIZES, "%s paid %d times for %s"
				% [str(row["club_id"]), int(row["n"]), str(row["counterparty"])]))
		if int(row.get("lo", 0)) <= 0:
			found.append(breach(ID_PRIZES, "%s received a non-positive prize for %s"
				% [str(row["club_id"]), str(row["counterparty"])]))
	return found


static func checked_ids() -> Array:
	return [ID_ELITE, ID_TWO, ID_ZONES, ID_FINALS, ID_NEW_ZEALAND, ID_REGEN, ID_PRIZES]


static func context(_save: LeagueSave = null, _played_season: int = 0) -> Dictionary:
	return {}


static func _finish(scope: String, found: Array) -> Dictionary:
	return finish(DOMAIN, scope, found, assert_on_breach)
