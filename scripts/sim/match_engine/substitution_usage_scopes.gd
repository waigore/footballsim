class_name SubstitutionUsageScopes
extends RefCounted


static func bench_breaches(state: Dictionary) -> Array:
	var found: Array = []
	var named := int(state.get("named", 0))
	var bench := int(state.get("bench_named", 0))
	if bench < 0:
		found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_BENCH,
			"the named bench is negative"))
	elif named > 0 and bench > named:
		found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_BENCH,
			"the named bench holds %d, cap %d" % [bench, named]))
	return found


static func change_breaches(state: Dictionary) -> Array:
	var found: Array = []
	var made := int(state.get("subs_made", 0))
	var limit := int(state.get("sub_limit", 0))
	var grant := int(state.get("et_grant_changes", 0))
	if int(state.get("subs_left", 0)) < 0:
		found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_CHANGES,
			"subs_left is negative"))
	if made > limit:
		found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_CHANGES,
			"%d changes were used against a limit of %d" % [made, limit]))
	if limit > int(state.get("changes", 0)) + grant:
		found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_CHANGES,
			"the change limit %d exceeds the grant" % limit))
	return found


static func window_breaches(state: Dictionary) -> Array:
	var found: Array = []
	var used := int(state.get("windows_used", 0))
	var limit := int(state.get("window_limit", 0))
	var grant := int(state.get("et_grant_windows", 0))
	if used > limit:
		found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_WINDOWS,
			"%d windows were used against a limit of %d" % [used, limit]))
	if limit > int(state.get("stoppages", 0)) + grant:
		found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_WINDOWS,
			"the window limit %d exceeds the grant" % limit))
	if bool(state.get("double_window_at_stoppage", false)):
		found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_WINDOWS,
			"two changes at one stoppage spent two windows"))
	if bool(state.get("break_spent_window", false)):
		found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_WINDOWS,
			"a half-time or extra-time break spent a window"))
	if bool(state.get("stoppage_token_stale", false)):
		found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_WINDOWS,
			"a distinct stoppage reused the previous stoppage's token"))
	if bool(state.get("window_reused_across_stoppages", false)):
		found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_WINDOWS,
			"a change reused a window token from an earlier stoppage"))
	if bool(state.get("final_window_batch_refused", false)):
		found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_WINDOWS,
			"a second change at a final-window stoppage was refused"))
	return found


static func extra_time_breaches(state: Dictionary) -> Array:
	var found: Array = []
	var extra_time := bool(state.get("extra_time", false))
	var grant_changes := int(state.get("et_grant_changes", 0))
	var grant_windows := int(state.get("et_grant_windows", 0))
	if not extra_time and (grant_changes > 0 or grant_windows > 0):
		found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_EXTRA,
			"an extra-time grant landed before extra time began"))
	if extra_time:
		if grant_changes > (1 if bool(state.get("et_extra_sub", false)) else 0):
			found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_EXTRA,
				"the extra-time change grant exceeds the block"))
		if grant_windows > (1 if bool(state.get("et_extra_opportunity", false)) else 0):
			found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_EXTRA,
				"the extra-time window grant exceeds the block"))
	if bool(state.get("emergency_gk_window", false)):
		found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_EXTRA,
			"the emergency keeper spent a window"))
	if bool(state.get("concussion_extra", false)):
		found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_EXTRA,
			"a concussion granted an extra change"))
	return found


static func selection_breaches(state: Dictionary) -> Array:
	var found: Array = []
	if bool(state.get("pick_reentered", false)):
		found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_SELECTION,
			"the bench pick already appeared in this match"))
	if not bool(state.get("pick_rank_ok", true)):
		found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_SELECTION,
			"the bench pick was not the highest condition-adjusted unused body"))
	if not bool(state.get("pick_for_gk", false)) \
			and bool(state.get("pick_unused_outfield", false)) \
			and str(state.get("pick_off_role", "")) == "":
		found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_SELECTION,
			"an outfield change ran with unused outfield bodies on the bench"))
	return found


static func who_off_breaches(state: Dictionary) -> Array:
	var found: Array = []
	if not bool(state.get("tired_fired", false)):
		return found
	if not bool(state.get("tired_off_ok", true)):
		found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_WHO_OFF,
			"the body taken off was not the highest-need outfielder"))
	if bool(state.get("tired_below_floor", false)):
		found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_WHO_OFF,
			"a tired-legs change fired with need at or below 0.10"))
	return found


static func trigger_breaches(state: Dictionary) -> Array:
	var found: Array = []
	if bool(state.get("tired_roll_over_cap", false)):
		found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_TRIGGER,
			"a tired-legs trigger roll passed 0.85"))
	if bool(state.get("follow_roll_over_cap", false)):
		found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_TRIGGER,
			"a follow-on substitution roll passed 0.85"))
	if not bool(state.get("tired_fired", false)):
		return found
	if bool(state.get("tired_too_early", false)):
		found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_TRIGGER,
			"a tired-legs change fired before 2700 s of clock"))
	if bool(state.get("tired_gap_short", false)):
		found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_TRIGGER,
			"a tired-legs change fired at a new stoppage within 200 s of the side's last substitution stoppage"))
	return found


static func batch_breaches(state: Dictionary) -> Array:
	var found: Array = []
	var batch := int(state.get("ordinary_batch_changes", 0))
	if batch > 3:
		found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_BATCH,
			"an ordinary manager batch made %d changes at one stoppage or break" % batch))
	if bool(state.get("follow_on_below_floor", false)):
		found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_BATCH,
			"a follow-on change fired below the 0.24 need floor"))
	if bool(state.get("ordinary_reserve_spent", false)):
		found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_BATCH,
			"an ordinary manager change spent the last reserve before 4800 s"))
	return found
