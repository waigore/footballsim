class_name SubstitutionsConstraints
extends ConstraintDomain


const DEFERRED := []
const SCOPES := ["kickoff", "full_time", "et_start", "removal", "selection", "injury",
	"injury_cause", "entry", "tired_legs", "batch"]
const DOMAIN := "substitutions"

const ID_BENCH := "C-SUB-01"
const ID_CHANGES := "C-SUB-02"
const ID_WINDOWS := "C-SUB-03"
const ID_INJURY := "C-SUB-04"
const ID_EXTRA := "C-SUB-05"
const ID_KEEPER := "C-SUB-06"
const ID_COVER := "C-SUB-07"
const ID_SELECTION := "C-SUB-08"
const ID_CAUSE := "C-SUB-09"
const ID_ENTRY := "C-SUB-10"
const ID_WHO_OFF := "C-SUB-11"
const ID_TRIGGER := "C-SUB-12"
const ID_BENCH_AVAIL := "C-SUB-13"
const ID_BATCH := "C-SUB-14"


static var assert_on_breach := true


static func state_of(team: Dictionary, rules: Dictionary, extra: Dictionary = {}) -> Dictionary:
	var changes := int(rules.get("changes", 5))
	var stoppages := int(rules.get("stoppages", 3))
	var sub_limit := int(team.get("sub_limit", changes))
	var window_limit := int(team.get("window_limit", stoppages))
	var data: Variant = team.get("data", {})
	var starters: Variant = (data as Dictionary).get("starters", []) if data is Dictionary else []
	var state := {
		"named": int(rules.get("named", 0)),
		"changes": changes,
		"stoppages": stoppages,
		"bench_named": int(team.get("bench_named", 0)),
		"bench_out": int(team.get("bench_out", 0)),
		"subs_made": int(team.get("subs_made", 0)),
		"sub_limit": sub_limit,
		"subs_left": int(team.get("subs_left", sub_limit)),
		"windows_used": int(team.get("windows_used", 0)),
		"window_limit": window_limit,
		"extra_time": bool(rules.get("extra_time", false)),
		"et_extra_sub": bool(rules.get("et_extra_sub", false)),
		"et_extra_opportunity": bool(rules.get("et_extra_opportunity", false)),
		"et_grant_changes": maxi(sub_limit - changes, 0),
		"et_grant_windows": maxi(window_limit - stoppages, 0),
		"injuries": 0,
		"injury_subs": 0,
		"players_on": len(starters) if starters is Array else 0,
		"emergency_gk_window": false,
		"concussion_extra": false,
		"keeper_on": true,
		"cover_kind": "",
		"cover_changes": 0,
		"cover_windows": 0,
		"pick_for_gk": false,
		"pick_family_matched": true,
		"pick_rank_ok": true,
		"pick_reentered": false,
		"pick_unused_outfield": false,
		"pick_off_role": "",
		"injury_cause": "",
		"injury_replaced": false,
		"injury_changes": 0,
		"injury_windows": 0,
		"injury_open_play": false,
		"injury_token_advanced": false,
		"injury_keeper": false,
		"injury_cover_kind": "",
		"injury_same_group_empty": false,
		"injury_unused_outfield": false,
		"injury_played_short": false,
		"injury_can_replace": int(team.get("subs_left", sub_limit)) > 0
			and int(team.get("windows_used", 0)) < window_limit,
		"injury_stand_in_possible": false,
		"fatigue_open_play": true,
		"fatigue_picked_keeper": false,
		"foul_victim_matches": true,
		"entry_fresh_wrong": false,
		"entry_out": false,
		"tired_fired": false,
		"tired_off_ok": true,
		"tired_below_floor": false,
		"tired_too_early": false,
		"tired_gap_short": false,
		"tired_roll_over_cap": false,
		"follow_roll_over_cap": false,
		"stoppage_token_stale": false,
		"window_reused_across_stoppages": false,
		"final_window_batch_refused": false,
		"ordinary_batch_changes": 0,
		"follow_on_below_floor": false,
		"ordinary_reserve_spent": false,
	}
	for key in extra:
		state[key] = extra[key]
	return state


static func audit(scope: String, state: Dictionary) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	var found: Array = []
	found.append_array(_bench(state))
	found.append_array(_changes(state))
	found.append_array(_windows(state))
	found.append_array(_injury(state))
	found.append_array(_extra(state))
	found.append_array(_keeper(state))
	found.append_array(_cover(state))
	found.append_array(_selection(state))
	found.append_array(_cause(state))
	found.append_array(_entry(state))
	found.append_array(_who_off(state))
	found.append_array(_trigger(state))
	found.append_array(_bench_avail(state, scope))
	found.append_array(_batch(state))
	return _finish(scope, found)



static func _bench(state: Dictionary) -> Array:
	var found: Array = []
	var named := int(state.get("named", 0))
	var bench := int(state.get("bench_named", 0))
	if bench < 0:
		found.append(breach(ID_BENCH, "the named bench is negative"))
	elif named > 0 and bench > named:
		found.append(breach(ID_BENCH, "the named bench holds %d, cap %d" % [bench, named]))
	return found


static func _changes(state: Dictionary) -> Array:
	var found: Array = []
	var made := int(state.get("subs_made", 0))
	var limit := int(state.get("sub_limit", 0))
	var grant := int(state.get("et_grant_changes", 0))
	if int(state.get("subs_left", 0)) < 0:
		found.append(breach(ID_CHANGES, "subs_left is negative"))
	if made > limit:
		found.append(breach(ID_CHANGES, "%d changes were used against a limit of %d" % [
			made, limit]))
	if limit > int(state.get("changes", 0)) + grant:
		found.append(breach(ID_CHANGES, "the change limit %d exceeds the grant" % limit))
	return found


static func _windows(state: Dictionary) -> Array:
	var found: Array = []
	var used := int(state.get("windows_used", 0))
	var limit := int(state.get("window_limit", 0))
	var grant := int(state.get("et_grant_windows", 0))
	if used > limit:
		found.append(breach(ID_WINDOWS, "%d windows were used against a limit of %d" % [
			used, limit]))
	if limit > int(state.get("stoppages", 0)) + grant:
		found.append(breach(ID_WINDOWS, "the window limit %d exceeds the grant" % limit))
	if bool(state.get("double_window_at_stoppage", false)):
		found.append(breach(ID_WINDOWS, "two changes at one stoppage spent two windows"))
	if bool(state.get("break_spent_window", false)):
		found.append(breach(ID_WINDOWS, "a half-time or extra-time break spent a window"))
	if bool(state.get("stoppage_token_stale", false)):
		found.append(breach(ID_WINDOWS,
			"a distinct stoppage reused the previous stoppage's token"))
	if bool(state.get("window_reused_across_stoppages", false)):
		found.append(breach(ID_WINDOWS,
			"a change reused a window token from an earlier stoppage"))
	if bool(state.get("final_window_batch_refused", false)):
		found.append(breach(ID_WINDOWS,
			"a second change at a final-window stoppage was refused"))
	return found


static func _injury(state: Dictionary) -> Array:
	var found: Array = []
	var injured := int(state.get("injuries", 0))
	var replaced := int(state.get("injury_subs", 0))
	var exhausted := int(state.get("subs_left", 0)) <= 0 \
		or int(state.get("windows_used", 0)) >= int(state.get("window_limit", 0))
	if exhausted and injured > replaced and int(state.get("players_on", 11)) >= 11:
		found.append(breach(ID_INJURY,
			"an injured player stayed on with no change or window left"))
	var came_on := bool(state.get("injury_replaced", false))
	var changes := int(state.get("injury_changes", 0))
	var windows := int(state.get("injury_windows", 0))
	if came_on and (changes != 1 or windows > 1):
		found.append(breach(ID_INJURY,
			"an injury replacement spent %d changes and %d windows" % [changes, windows]))
	if not came_on and (changes != 0 or windows != 0):
		found.append(breach(ID_INJURY,
			"a refused injury replacement still spent a change or a window"))
	if bool(state.get("injury_open_play", false)) and came_on \
			and not bool(state.get("injury_token_advanced", false)):
		found.append(breach(ID_INJURY,
			"an open-play knock reused an earlier stoppage token"))
	if bool(state.get("injury_keeper", false)):
		if came_on:
			if str(state.get("injury_cover_kind", "")) != "bench_keeper":
				found.append(breach(ID_INJURY,
					"the injured keeper's replacement was not a bench keeper"))
			if windows != 0:
				found.append(breach(ID_INJURY,
					"the injured keeper's replacement spent a window"))
		else:
			if changes != 0 or windows != 0:
				found.append(breach(ID_INJURY,
					"the injured keeper's cover spent a change or a window"))
			if bool(state.get("injury_stand_in_possible", false)) \
					and str(state.get("injury_cover_kind", "")) != "stand_in":
				found.append(breach(ID_INJURY,
					"the injured keeper was not covered by the stand-in"))
	if bool(state.get("injury_can_replace", true)) \
			and bool(state.get("injury_same_group_empty", false)) \
			and bool(state.get("injury_unused_outfield", false)) \
			and bool(state.get("injury_played_short", false)):
		found.append(breach(ID_INJURY,
			"a missing job group forced the side short while an unused outfielder sat on the bench"))
	return found


static func _selection(state: Dictionary) -> Array:
	var found: Array = []
	if bool(state.get("pick_reentered", false)):
		found.append(breach(ID_SELECTION,
			"the bench pick already appeared in this match"))
	if not bool(state.get("pick_rank_ok", true)):
		found.append(breach(ID_SELECTION,
			"the bench pick was not the highest condition-adjusted unused body"))
	if not bool(state.get("pick_for_gk", false)) \
			and bool(state.get("pick_unused_outfield", false)) \
			and str(state.get("pick_off_role", "")) == "":
		found.append(breach(ID_SELECTION,
			"an outfield change ran with unused outfield bodies on the bench"))
	return found


static func _cause(state: Dictionary) -> Array:
	var found: Array = []
	var cause := str(state.get("injury_cause", ""))
	if cause == "fatigue":
		if not bool(state.get("fatigue_open_play", true)):
			found.append(breach(ID_CAUSE,
				"a fatigue injury rolled while play was stopped"))
		if bool(state.get("fatigue_picked_keeper", false)):
			found.append(breach(ID_CAUSE, "the fatigue roll picked the keeper slot"))
	elif cause == "foul":
		if not bool(state.get("foul_victim_matches", true)):
			found.append(breach(ID_CAUSE,
				"a foul injury hit a body other than the fouled player"))
	elif cause != "":
		found.append(breach(ID_CAUSE, "the injury cause is unknown: %s" % cause))
	return found


static func _entry(state: Dictionary) -> Array:
	var found: Array = []
	if bool(state.get("entry_fresh_wrong", false)):
		found.append(breach(ID_ENTRY,
			"a substitute entered fresher than his carried condition"))
	return found


static func _who_off(state: Dictionary) -> Array:
	var found: Array = []
	if not bool(state.get("tired_fired", false)):
		return found
	if not bool(state.get("tired_off_ok", true)):
		found.append(breach(ID_WHO_OFF,
			"the body taken off was not the highest-need outfielder"))
	if bool(state.get("tired_below_floor", false)):
		found.append(breach(ID_WHO_OFF,
			"a tired-legs change fired with need at or below 0.10"))
	return found


static func _trigger(state: Dictionary) -> Array:
	var found: Array = []
	if bool(state.get("tired_roll_over_cap", false)):
		found.append(breach(ID_TRIGGER, "a tired-legs trigger roll passed 0.85"))
	if bool(state.get("follow_roll_over_cap", false)):
		found.append(breach(ID_TRIGGER, "a follow-on substitution roll passed 0.85"))
	if not bool(state.get("tired_fired", false)):
		return found
	if bool(state.get("tired_too_early", false)):
		found.append(breach(ID_TRIGGER,
			"a tired-legs change fired before 2700 s of clock"))
	if bool(state.get("tired_gap_short", false)):
		found.append(breach(ID_TRIGGER,
			"a tired-legs change fired at a new stoppage within 200 s of the side's last substitution stoppage"))
	return found


static func _batch(state: Dictionary) -> Array:
	var found: Array = []
	var batch := int(state.get("ordinary_batch_changes", 0))
	if batch > 3:
		found.append(breach(ID_BATCH,
			"an ordinary manager batch made %d changes at one stoppage or break" % batch))
	if bool(state.get("follow_on_below_floor", false)):
		found.append(breach(ID_BATCH,
			"a follow-on change fired below the 0.24 need floor"))
	if bool(state.get("ordinary_reserve_spent", false)):
		found.append(breach(ID_BATCH,
			"an ordinary manager change spent the last reserve before 4800 s"))
	return found



static func _extra(state: Dictionary) -> Array:
	var found: Array = []
	var extra_time := bool(state.get("extra_time", false))
	var grant_changes := int(state.get("et_grant_changes", 0))
	var grant_windows := int(state.get("et_grant_windows", 0))
	if not extra_time and (grant_changes > 0 or grant_windows > 0):
		found.append(breach(ID_EXTRA, "an extra-time grant landed before extra time began"))
	if extra_time:
		if grant_changes > (1 if bool(state.get("et_extra_sub", false)) else 0):
			found.append(breach(ID_EXTRA, "the extra-time change grant exceeds the block"))
		if grant_windows > (1 if bool(state.get("et_extra_opportunity", false)) else 0):
			found.append(breach(ID_EXTRA, "the extra-time window grant exceeds the block"))
	if bool(state.get("emergency_gk_window", false)):
		found.append(breach(ID_EXTRA, "the emergency keeper spent a window"))
	if bool(state.get("concussion_extra", false)):
		found.append(breach(ID_EXTRA, "a concussion granted an extra change"))
	return found


static func _keeper(state: Dictionary) -> Array:
	var found: Array = []
	if not bool(state.get("keeper_on", true)):
		found.append(breach(ID_KEEPER, "the side holds no body in the keeper slot"))
	return found


static func _cover(state: Dictionary) -> Array:
	var found: Array = []
	var kind := str(state.get("cover_kind", ""))
	if kind == "stand_in":
		if int(state.get("cover_changes", 0)) != 0:
			found.append(breach(ID_COVER, "a stand-in promotion spent a change"))
		if int(state.get("cover_windows", 0)) != 0:
			found.append(breach(ID_COVER, "a stand-in promotion spent a window"))
	elif kind == "bench_keeper":
		if int(state.get("cover_changes", 0)) != 1:
			found.append(breach(ID_COVER,
				"a bench keeper came on without spending one change"))
		if int(state.get("cover_windows", 0)) != 0:
			found.append(breach(ID_COVER, "a bench keeper came on and spent a window"))
	elif kind != "":
		found.append(breach(ID_COVER, "the keeper cover is unknown: %s" % kind))
	return found


static func _bench_avail(state: Dictionary, scope: String) -> Array:
	var found: Array = []
	var bad := int(state.get("bench_out", 0))
	if bad > 0:
		found.append(breach(ID_BENCH_AVAIL,
			"the named bench holds %d unavailable or ineligible bodies" % bad))
	if bool(state.get("entry_out", false)):
		found.append(breach(ID_BENCH_AVAIL,
			"an unavailable or ineligible body entered as a substitute"))
	var on := int(state.get("players_on", 11))
	var named := int(state.get("bench_named", 0))
	if scope == "kickoff" and on >= 7 and on < 11 and named > 0:
		found.append(breach(ID_BENCH_AVAIL,
			"a short side names %d bench bodies instead of starting empty" % named))
	return found

static func registry_counts() -> Dictionary:
	return ConstraintRegistry.counts("substitutions")


static func checked_ids() -> Array:
	return [ID_BENCH, ID_CHANGES, ID_WINDOWS, ID_INJURY, ID_EXTRA, ID_KEEPER, ID_COVER,
		ID_SELECTION, ID_CAUSE, ID_ENTRY, ID_WHO_OFF, ID_TRIGGER, ID_BENCH_AVAIL, ID_BATCH]



static func _finish(scope: String, found: Array) -> Dictionary:
	return finish(DOMAIN, scope, found, assert_on_breach)
