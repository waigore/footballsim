class_name MatchStoryCopy
extends RefCounted


static func hook(entry: Dictionary) -> String:
	var tag := str(entry.get("tag", ""))
	var facts: Dictionary = entry.get("facts", {})
	var home := str(entry.get("home_name", ""))
	var away := str(entry.get("away_name", ""))
	var winner := str(facts.get("winner_name", home))
	var loser := str(facts.get("loser_name", away))
	match tag:
		"FINAL":
			return _knockout_hook("FINAL", entry)
		"SEMI-FINAL":
			return _knockout_hook("SEMI-FINAL", entry)
		"KNOCKOUT":
			return _knockout_hook("KNOCKOUT", entry)
		"TITLE RACE":
			return "%s vs %s · %d pt gap at the top" % [
				str(facts.get("home_place", "")), str(facts.get("away_place", "")),
				int(facts.get("gap", 0))]
		"TOP-4 CLASH":
			return "%s vs %s · top-four six-pointer" % [
				str(facts.get("home_place", "")), str(facts.get("away_place", ""))]
		"RELEGATION":
			return "%s vs %s · survival six-pointer" % [
				str(facts.get("home_place", "")), str(facts.get("away_place", ""))]
		"DERBY":
			return "Derby day · bragging rights and three points"
		"GIANT-KILLING":
			if facts.has("underdog_name"):
				var underdog := str(facts.get("underdog_name", ""))
				var giant := str(facts.get("giant_name", ""))
				if str(facts.get("reason", "")) == "tier_gap":
					return "Tier-%d underdogs %s take on tier-%d %s" % [
						int(facts.get("underdog_tier", 0)), underdog,
						int(facts.get("giant_tier", 0)), giant]
				return "Underdog %s take on %s" % [underdog, giant]
			return "Tier-%d hosts take on tier-%d opposition" % [
				int(facts.get("home_tier", 0)), int(facts.get("away_tier", 0))]
		"STREAK":
			if str(facts.get("streak_kind", "")) != "":
				return "%s on a %d-match %s run" % [
					str(facts.get("run_club_name", "")), int(facts.get("run", 0)),
					str(facts.get("streak_kind", "unbeaten"))]
			return "%s on a %d-match unbeaten run" % [winner, int(facts.get("run", 0))]
		"HOT SEAT":
			return "%s manager under board pressure" % str(facts.get("run_club_name", ""))
		"SHOOTOUT":
			var ph := int(facts.get("pens_home", -1))
			var pa := int(facts.get("pens_away", -1))
			if ph >= 0 and pa >= 0:
				return "Penalties settle it %d–%d after %s" % [
					ph, pa, str(facts.get("score_text", ""))]
			return "Penalties settle it after %s" % str(facts.get("score_text", ""))
		"EXTRA TIME":
			return "Extra time needed to separate them"
		"UPSET":
			return "%s stun %s" % [str(facts.get("underdog_name", winner)),
				str(facts.get("giant_name", loser))]
		"LATE WINNER":
			return "%s winner seals it for %s" % [
				_ordinal(int(facts.get("minute", 0))), winner]
		"10-MAN WIN":
			return "%s win with ten men" % winner
		"COMEBACK":
			return "%s fight back from behind" % winner
		"HAT-TRICK":
			return "%s hits three" % str(facts.get("player_name", "A striker"))
		"NEW LEADERS":
			return "%s go top" % winner
		"STREAK SNAPPED":
			return "%s unbeaten run ends" % loser
	return ""


static func story(entry: Dictionary) -> String:
	var tag := str(entry.get("tag", ""))
	var facts: Dictionary = entry.get("facts", {})
	var fx: Dictionary = entry.get("fixture", {})
	var home := str(fx.get("home_name", entry.get("home_name", "")))
	var away := str(fx.get("away_name", entry.get("away_name", "")))
	var score := "%d–%d" % [int(fx.get("home_goals", 0)), int(fx.get("away_goals", 0))]
	var hg := int(fx.get("home_goals", 0))
	var ag := int(fx.get("away_goals", 0))
	var winner := str(facts.get("winner_name", ""))
	var loser := str(facts.get("loser_name", ""))
	if winner == "" and hg != ag:
		winner = home if hg > ag else away
	if loser == "" and hg != ag:
		loser = away if hg > ag else home
	var seed := stable_seed(str(fx.get("id", "")))
	var pick := posmod(seed, 3)
	match tag:
		"SHOOTOUT":
			return _shootout_story(facts, home, away, winner, loser, score, pick)
		"EXTRA TIME":
			return _extra_time_story(hg, ag, home, away, winner, loser, score, pick)
		"UPSET":
			return _pick(pick, [
				"%s upset %s %s." % [winner, loser, score],
				"%s defied the odds to beat %s %s." % [winner, loser, score],
			])
		"LATE WINNER":
			return _pick(pick, [
				"%s struck in the %s minute to give %s a %s win over %s." % [
					str(facts.get("player_name", "The scorer")),
					_ordinal(int(facts.get("minute", 0))), winner, score, loser],
				"A %s-minute goal from %s sealed a %s victory for %s over %s." % [
					_ordinal(int(facts.get("minute", 0))),
					str(facts.get("player_name", "the scorer")),
					score, winner, loser],
			])
		"10-MAN WIN":
			return "%s overcame a red card to beat %s %s." % [winner, loser, score]
		"COMEBACK":
			return "%s came from behind to beat %s %s." % [winner, loser, score]
		"HAT-TRICK":
			return _hat_trick_story(facts, hg, ag, home, away, winner, loser, score)
		"NEW LEADERS":
			return "%s moved to the top of the table with a %s win over %s." % [
				winner, score, loser]
		"STREAK SNAPPED":
			return "%s ended %s's %d-match unbeaten run with a %s victory." % [
				winner, loser, int(facts.get("run", 0)), score]
		"STREAK":
			return "%s extended their unbeaten run to %d matches by beating %s %s." % [
				winner, int(facts.get("run", 0)), loser, score]
		"FINAL":
			return _final_story(hg, ag, home, away, winner, score)
		"DERBY":
			return _derby_story(hg, ag, home, away, winner, loser, score, pick)
	return quiet_story(fx)


static func _shootout_story(facts: Dictionary, home: String, away: String, winner: String,
		loser: String, score: String, pick: int) -> String:
	var ph := int(facts.get("pens_home", -1))
	var pa := int(facts.get("pens_away", -1))
	if winner == "":
		return "%s and %s could not be separated over %s; penalties decided it." % [
			home, away, score]
	if ph >= 0 and pa >= 0:
		return _pick(pick, [
			"%s beat %s %d–%d on penalties after a %s tie." % [
				winner, loser, ph, pa, score],
			"%s edged %s %d–%d in the shootout after the tie finished %s." % [
				winner, loser, ph, pa, score],
		])
	return _pick(pick, [
		"%s edged %s on penalties after a %s tie." % [winner, loser, score],
		"%s won the shootout after a %s tie." % [winner, score],
	])


static func _extra_time_story(hg: int, ag: int, home: String, away: String, winner: String,
		loser: String, score: String, pick: int) -> String:
	if hg == ag:
		return _pick(pick, [
			"Extra time could not separate %s and %s, who drew %s." % [home, away, score],
			"%s and %s remained level at %s after extra time." % [home, away, score],
		])
	return _pick(pick, [
		"%s beat %s %s after extra time." % [winner, loser, score],
		"Extra time was needed before %s took a %s win over %s." % [winner, score, loser],
	])


static func _hat_trick_story(facts: Dictionary, hg: int, ag: int, home: String, away: String,
		winner: String, loser: String, score: String) -> String:
	var hat_scorer := str(facts.get("player_name", "A striker"))
	if hg == ag:
		return "%s scored a hat-trick in a %s draw between %s and %s." % [
			hat_scorer, score, home, away]
	return "%s scored a hat-trick as %s finished %s against %s." % [
		hat_scorer, winner, score, loser]


static func _final_story(hg: int, ag: int, home: String, away: String, winner: String,
		score: String) -> String:
	if hg == ag:
		return "%s and %s drew %s in the final." % [home, away, score]
	return "%s won %s in the final." % [winner, score]


static func _derby_story(hg: int, ag: int, home: String, away: String, winner: String,
		loser: String, score: String, pick: int) -> String:
	if hg == ag:
		return _pick(pick, [
			"%s and %s shared the derby honours with a %s draw." % [home, away, score],
			"%s and %s could not be separated in the derby, drawing %s." % [home, away, score],
		])
	return "%s took the derby honours with a %s result against %s." % [
		winner, score, loser]


static func quiet_story(fx: Dictionary) -> String:
	var home := str(fx.get("home_name", ""))
	var away := str(fx.get("away_name", ""))
	var hg := int(fx.get("home_goals", 0))
	var ag := int(fx.get("away_goals", 0))
	if home == "" or away == "":
		return ""
	if hg == ag:
		return "%s and %s drew %d–%d." % [home, away, hg, ag]
	if hg > ag:
		return "%s beat %s %d–%d." % [home, away, hg, ag]
	return "%s beat %s %d–%d." % [away, home, ag, hg]


static func _knockout_hook(tag: String, entry: Dictionary) -> String:
	var tie := _entry_tie_legs(entry)
	var leg := int(tie[0])
	var legs := int(tie[1])
	if legs >= 2 and leg >= 2:
		match tag:
			"FINAL":
				return "Cup final second leg · decides the trophy"
			"SEMI-FINAL":
				return "Semi-final second leg · decides the finalist"
			"KNOCKOUT":
				return "Second leg · deciding leg of the tie"
	if legs >= 2:
		match tag:
			"FINAL":
				return "Cup final first leg · return leg to come"
			"SEMI-FINAL":
				return "Semi-final first leg · return leg to come"
			"KNOCKOUT":
				return "First leg · return leg still to come"
	match tag:
		"FINAL":
			return "Cup final · one match decides the trophy"
		"SEMI-FINAL":
			return "Semi-final · a place in the final is at stake"
		"KNOCKOUT":
			return "Knockout tie · no second chances"
	return ""


static func _entry_tie_legs(entry: Dictionary) -> Array:
	var facts: Dictionary = entry.get("facts", {})
	var leg := -1
	var legs := -1
	if facts.has("leg"):
		leg = int(facts.get("leg", 0))
	if facts.has("legs"):
		legs = int(facts.get("legs", 0))
	var fx: Variant = entry.get("fixture", {})
	if (leg < 0 or legs <= 0) and fx is Dictionary \
			and not (fx as Dictionary).is_empty():
		var fixture: Dictionary = fx
		var cid := str(fixture.get("competition_id", ""))
		var stage := str(fixture.get("stage", ""))
		var raw_leg := int(fixture.get("leg", 0))
		var rule := CompetitionRules.round_rule(cid, stage)
		var rule_legs := int(rule.get("legs", 1))
		if rule_legs <= 0:
			rule_legs = 1
		if leg < 0:
			leg = raw_leg
		if legs <= 0:
			legs = maxi(rule_legs, maxi(raw_leg, 1))
	if leg < 0:
		leg = 0
	if legs <= 0:
		legs = 1
	return [leg, legs]


static func _ordinal(n: int) -> String:
	var t := n % 100
	if t >= 11 and t <= 13:
		return "%dth" % n
	match n % 10:
		1:
			return "%dst" % n
		2:
			return "%dnd" % n
		3:
			return "%drd" % n
	return "%dth" % n


static func stable_seed(text: String) -> int:
	var value := 7
	for i in range(text.length()):
		value = int((value * 31 + text.unicode_at(i)) % 2147483647)
	return value


static func _pick(index: int, lines: Array) -> String:
	var count := lines.size()
	if count == 0:
		return ""
	return str(lines[posmod(index, count)])
