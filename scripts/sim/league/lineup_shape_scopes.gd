class_name LineupShapeScopes
extends RefCounted


static func catalogue_breaches(team: Dictionary) -> Array:
	var found: Array = []
	var chosen := str(team.get("formation", TeamData.DEFAULT_FORMATION))
	if not TeamData.is_catalogue(chosen):
		found.append(LineupConstraints.breach(LineupConstraints.ID_CATALOGUE,
			"the club fields %s, which is off the catalogue" % chosen))
	for key in ["preferred_formation", "second_formation"]:
		var named := str(team.get(key, ""))
		if named != "" and not TeamData.is_catalogue(named):
			found.append(LineupConstraints.breach(LineupConstraints.ID_CATALOGUE,
				"%s names %s, which is off the catalogue" % [key, named]))
	return found


static func shirt_breaches(team: Dictionary, competition_id: String, stage: String) -> Array:
	var xi := LineupSelection.pick(team, competition_id, stage)
	if xi.is_empty():
		return []
	var found: Array = []
	var seen := {}
	for p in xi:
		var shirt := int(p.get("shirt", 0))
		if shirt < 1 or shirt > xi.size():
			found.append(LineupConstraints.breach(LineupConstraints.ID_SHIRT,
				"shirt %d is off the board" % shirt))
			continue
		if seen.has(shirt):
			found.append(LineupConstraints.breach(LineupConstraints.ID_SHIRT,
				"two bodies fill shirt %d" % shirt))
		seen[shirt] = true
	if seen.size() != xi.size():
		found.append(LineupConstraints.breach(LineupConstraints.ID_SHIRT,
			"the XI fills %d of %d shirts" % [seen.size(), xi.size()]))
	var saved := LineupConstraints.saved_xi(team)
	if not saved.is_empty():
		var composed: Array = []
		for p in xi:
			composed.append(str(p.get("id", "")))
		if saved.size() != composed.size():
			found.append(LineupConstraints.breach(LineupConstraints.ID_STAND,
				"the saved XI holds %d shirts, the composed one %d"
					% [saved.size(), composed.size()]))
		else:
			for i in range(saved.size()):
				if str(saved[i].get("id", "")) != composed[i]:
					found.append(LineupConstraints.breach(LineupConstraints.ID_STAND,
						"the saved shirt %d is not the composed one" % (i + 1)))
					break
	return found


static func selection_breaches(team: Dictionary, competition_id: String,
		stage: String) -> Array:
	var found: Array = []
	var choice := LineupSelection.choose(team, competition_id, stage)
	var preferred := str(team.get("preferred_formation", team.get("formation", "")))
	if preferred == "":
		preferred = str(team.get("formation", ""))
	if not TeamData.is_catalogue(preferred):
		return found
	var second := str(team.get("second_formation", ""))
	var preferred_xi := LineupSelection.pick_in(team, preferred, competition_id, stage)
	var chosen := str(choice.get("chosen", ""))
	if second == "" or not TeamData.is_catalogue(second) or second == preferred:
		if chosen != preferred:
			found.append(LineupConstraints.breach(LineupConstraints.ID_PREFERRED,
				"a club with no alternative left its preferred shape"))
	else:
		var second_xi := LineupSelection.pick_in(team, second, competition_id, stage)
		var gap := LineupSelection.shirt_score_sum(second_xi) - LineupSelection.shirt_score_sum(preferred_xi)
		var bar := LineupSelection.stubbornness_bar(JobPersona.profile(str(team.get("id", ""))))
		if chosen == preferred and gap > bar:
			found.append(LineupConstraints.breach(LineupConstraints.ID_PREFERRED,
				"the preferred shape stayed though %d clears %d" % [gap, bar]))
		elif chosen != preferred and gap <= bar:
			found.append(LineupConstraints.breach(LineupConstraints.ID_PREFERRED,
				"the shape switched though %d is inside %d" % [gap, bar]))
	var again := LineupSelection.choose(team, competition_id, stage)
	if str(again.get("chosen", "")) != chosen:
		found.append(LineupConstraints.breach(LineupConstraints.ID_PURE,
			"two picks of the same squad chose different shapes"))
	if str(Tactics.from_team(team, JobPersona.profile(str(team.get("id", "")))).formation) != str(team.get("formation", "")):
		found.append(LineupConstraints.breach(LineupConstraints.ID_ONE_SHAPE,
			"the engine would field a shape the club row does not carry"))
	return found
