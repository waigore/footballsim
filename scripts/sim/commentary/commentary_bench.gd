class_name CommentaryBench
extends RefCounted


static func _pick(rng: Variant, lines: Array) -> String:
	return lines[rng.randi_range(0, lines.size() - 1)]


static func injury(rng: Variant, name: String, continues: bool,
		reason: String = "", headcount: int = 0) -> String:
	if reason == "replaced":
		return _pick(rng, [
			"%s is down and can't continue — he's coming off." % name,
			"%s pulls up and signals to the bench; he can't go on." % name,
			"%s stays down. The stretcher is on — his match is over." % name,
		])
	if reason == "no_change":
		return _pick(rng, [
			"%s can't continue and there's no change left — they play on with %d." % [name, headcount],
			"%s hobbles off. All five changes are gone, so they're down to %d." % [name, headcount],
		])
	if reason == "no_window":
		return _pick(rng, [
			"%s can't continue, but there's no substitution stoppage left — down to %d." % [name, headcount],
			"%s is done for the day. The changes remain, but the windows are used up: %d on the pitch." % [name, headcount],
		])
	if reason == "no_bench":
		return _pick(rng, [
			"%s can't continue and there's no eligible substitute left — they're down to %d." % [name, headcount],
			"%s goes off hurt. The bench has nobody left to call on: %d on the pitch." % [name, headcount],
		])
	if continues:
		return _pick(rng, [
			"%s is down and can't continue — a change is coming." % name,
			"%s pulls up. He signals to the bench." % name,
			"%s looks in trouble — the stretcher is on." % name,
		])
	return _pick(rng, [
		"%s can't continue and there's no change left — they're down to ten." % name,
		"%s hobbles off. No substitutions remaining." % name,
	])


static func substitution(rng: Variant, team_short: String, on_name: String,
		off_name: String, manager: String = "", reason: String = "") -> String:
	if reason == "injury" and manager != "":
		return _pick(rng, [
			"%s is forced into a change — %s on for the injured %s." % [manager, on_name, off_name],
			"%s turns to the bench: %s replaces %s, who cannot continue." % [manager, on_name, off_name],
		])
	if reason == "injury":
		return _pick(rng, [
			"Injury change for %s: %s comes on for %s, who cannot continue." % [team_short, on_name, off_name],
			"%s make the injury change — %s on for %s." % [team_short, on_name, off_name],
		])
	if manager != "":
		return _pick(rng, [
			"%s sends on %s for %s." % [manager, on_name, off_name],
			"%s makes his move — %s replaces %s." % [manager, on_name, off_name],
			"%s turns to the bench: %s on for %s." % [manager, on_name, off_name],
		])
	return _pick(rng, [
		"Change for %s: %s on for %s." % [team_short, on_name, off_name],
		"%s make a change — %s replaces %s." % [team_short, on_name, off_name],
	])



static func tactics(rng: Variant, manager: String, _team_short: String,
		changes: Array) -> String:
	var what := _brief(changes)
	return _pick(rng, [
		"%s signals a change — %s." % [manager, what],
		"%s adjusts it: %s." % [manager, what],
		"%s has seen enough — %s." % [manager, what],
		"%s tweaks it from the touchline: %s." % [manager, what],
	])


static func _brief(changes: Array) -> String:
	var out := ""
	for i in range(mini(3, changes.size())):
		out += ("" if out == "" else ", ") + str(changes[i])
	return "a shape change" if out == "" else out
