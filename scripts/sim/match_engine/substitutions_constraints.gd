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
	found.append_array(SubstitutionUsageScopes.bench_breaches(state))
	found.append_array(SubstitutionUsageScopes.change_breaches(state))
	found.append_array(SubstitutionUsageScopes.window_breaches(state))
	found.append_array(SubstitutionInjuryScopes.injury_breaches(state))
	found.append_array(SubstitutionUsageScopes.extra_time_breaches(state))
	found.append_array(SubstitutionInjuryScopes.keeper_breaches(state))
	found.append_array(SubstitutionInjuryScopes.cover_breaches(state))
	found.append_array(SubstitutionUsageScopes.selection_breaches(state))
	found.append_array(SubstitutionInjuryScopes.cause_breaches(state))
	found.append_array(SubstitutionInjuryScopes.entry_breaches(state))
	found.append_array(SubstitutionUsageScopes.who_off_breaches(state))
	found.append_array(SubstitutionUsageScopes.trigger_breaches(state))
	found.append_array(SubstitutionInjuryScopes.bench_availability_breaches(state, scope))
	found.append_array(SubstitutionUsageScopes.batch_breaches(state))
	return _finish(scope, found)


static func registry_counts() -> Dictionary:
	return ConstraintRegistry.counts("substitutions")


static func checked_ids() -> Array:
	return [ID_BENCH, ID_CHANGES, ID_WINDOWS, ID_INJURY, ID_EXTRA, ID_KEEPER, ID_COVER,
		ID_SELECTION, ID_CAUSE, ID_ENTRY, ID_WHO_OFF, ID_TRIGGER, ID_BENCH_AVAIL, ID_BATCH]


static func _finish(scope: String, found: Array) -> Dictionary:
	return finish(DOMAIN, scope, found, assert_on_breach)
