class_name SubstitutionInjuryScopes
extends RefCounted


static func injury_breaches(state: Dictionary) -> Array:
	var found: Array = []
	var injured := int(state.get("injuries", 0))
	var replaced := int(state.get("injury_subs", 0))
	var exhausted := int(state.get("subs_left", 0)) <= 0 \
		or int(state.get("windows_used", 0)) >= int(state.get("window_limit", 0))
	if exhausted and injured > replaced and int(state.get("players_on", 11)) >= 11:
		found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_INJURY,
			"an injured player stayed on with no change or window left"))
	var came_on := bool(state.get("injury_replaced", false))
	var changes := int(state.get("injury_changes", 0))
	var windows := int(state.get("injury_windows", 0))
	if came_on and (changes != 1 or windows > 1):
		found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_INJURY,
			"an injury replacement spent %d changes and %d windows" % [changes, windows]))
	if not came_on and (changes != 0 or windows != 0):
		found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_INJURY,
			"a refused injury replacement still spent a change or a window"))
	if bool(state.get("injury_open_play", false)) and came_on \
			and not bool(state.get("injury_token_advanced", false)):
		found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_INJURY,
			"an open-play knock reused an earlier stoppage token"))
	if bool(state.get("injury_keeper", false)):
		if came_on:
			if str(state.get("injury_cover_kind", "")) != "bench_keeper":
				found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_INJURY,
					"the injured keeper's replacement was not a bench keeper"))
			if windows != 0:
				found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_INJURY,
					"the injured keeper's replacement spent a window"))
		else:
			if changes != 0 or windows != 0:
				found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_INJURY,
					"the injured keeper's cover spent a change or a window"))
			if bool(state.get("injury_stand_in_possible", false)) \
					and str(state.get("injury_cover_kind", "")) != "stand_in":
				found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_INJURY,
					"the injured keeper was not covered by the stand-in"))
	if bool(state.get("injury_can_replace", true)) \
			and bool(state.get("injury_same_group_empty", false)) \
			and bool(state.get("injury_unused_outfield", false)) \
			and bool(state.get("injury_played_short", false)):
		found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_INJURY,
			"a missing job group forced the side short while an unused outfielder sat on the bench"))
	return found


static func keeper_breaches(state: Dictionary) -> Array:
	var found: Array = []
	if not bool(state.get("keeper_on", true)):
		found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_KEEPER,
			"the side holds no body in the keeper slot"))
	return found


static func cover_breaches(state: Dictionary) -> Array:
	var found: Array = []
	var kind := str(state.get("cover_kind", ""))
	if kind == "stand_in":
		if int(state.get("cover_changes", 0)) != 0:
			found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_COVER,
				"a stand-in promotion spent a change"))
		if int(state.get("cover_windows", 0)) != 0:
			found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_COVER,
				"a stand-in promotion spent a window"))
	elif kind == "bench_keeper":
		if int(state.get("cover_changes", 0)) != 1:
			found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_COVER,
				"a bench keeper came on without spending one change"))
		if int(state.get("cover_windows", 0)) != 0:
			found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_COVER,
				"a bench keeper came on and spent a window"))
	elif kind != "":
		found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_COVER,
			"the keeper cover is unknown: %s" % kind))
	return found


static func cause_breaches(state: Dictionary) -> Array:
	var found: Array = []
	var cause := str(state.get("injury_cause", ""))
	if cause == "fatigue":
		if not bool(state.get("fatigue_open_play", true)):
			found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_CAUSE,
				"a fatigue injury rolled while play was stopped"))
		if bool(state.get("fatigue_picked_keeper", false)):
			found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_CAUSE,
				"the fatigue roll picked the keeper slot"))
	elif cause == "foul":
		if not bool(state.get("foul_victim_matches", true)):
			found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_CAUSE,
				"a foul injury hit a body other than the fouled player"))
	elif cause != "":
		found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_CAUSE,
			"the injury cause is unknown: %s" % cause))
	return found


static func entry_breaches(state: Dictionary) -> Array:
	var found: Array = []
	if bool(state.get("entry_fresh_wrong", false)):
		found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_ENTRY,
			"a substitute entered fresher than his carried condition"))
	return found


static func bench_availability_breaches(state: Dictionary, scope: String) -> Array:
	var found: Array = []
	var bad := int(state.get("bench_out", 0))
	if bad > 0:
		found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_BENCH_AVAIL,
			"the named bench holds %d unavailable or ineligible bodies" % bad))
	if bool(state.get("entry_out", false)):
		found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_BENCH_AVAIL,
			"an unavailable or ineligible body entered as a substitute"))
	var on := int(state.get("players_on", 11))
	var named := int(state.get("bench_named", 0))
	if scope == "kickoff" and on >= 7 and on < 11 and named > 0:
		found.append(SubstitutionsConstraints.breach(SubstitutionsConstraints.ID_BENCH_AVAIL,
			"a short side names %d bench bodies instead of starting empty" % named))
	return found
