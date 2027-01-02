class_name MatchStoryGrounded
extends RefCounted


static func hook_gk(entry: Dictionary) -> String:
	var gk := _resolve(entry, "GIANT-KILLING")
	var dog := str(gk["underdog"])
	var giant := str(gk["giant"])
	var verb := str(gk["verb"])
	if dog == "" or giant == "":
		var facts: Dictionary = gk["facts"]
		var ht := int(facts.get("home_tier", 0))
		var at := int(facts.get("away_tier", 0))
		if ht > 0 and at > 0:
			return "Tier-%d hosts take on tier-%d opposition" % [ht, at]
		return ""
	var reason := str(gk["reason"])
	if reason == "tier_gap" and int(gk["underdog_tier"]) > 0 \
			and int(gk["giant_tier"]) > 0:
		return "Tier-%d %s %s Tier-%d %s" % [
			int(gk["underdog_tier"]), dog, verb, int(gk["giant_tier"]), giant]
	if reason == "strength_gap":
		return "%s %s heavy favourites %s" % [dog, verb, giant]
	return "Underdog %s take on %s" % [dog, giant]


static func hook_upset(entry: Dictionary) -> String:
	var up := _resolve(entry, "UPSET")
	var reason := str(up["reason"])
	var dog := str(up["underdog"])
	var giant := str(up["giant"])
	if reason == "":
		var win := str(up["winner"])
		var lost := str(up["loser"])
		if win == "":
			win = dog
		if lost == "":
			lost = giant
		return "%s stun %s" % [win, lost]
	if reason == "tier_gap" and int(up["underdog_tier"]) > 0 \
			and int(up["giant_tier"]) > 0:
		return "Tier-%d %s stun Tier-%d %s" % [
			int(up["underdog_tier"]), dog, int(up["giant_tier"]), giant]
	if dog != "" and giant != "":
		if reason == "strength_gap":
			return "Underdogs %s stun %s" % [dog, giant]
		return "%s %s stun %s" % [dog, str(up["verb"]), giant]
	return "%s stun %s" % [str(up["winner"]), str(up["loser"])]


static func row_cue(entry: Dictionary, compact := false) -> String:
	var tag := str(entry.get("tag", ""))
	if tag != "GIANT-KILLING" and tag != "UPSET":
		return ""
	var r := _resolve(entry, tag)
	var dog := str(r["underdog"])
	var giant := str(r["giant"])
	if dog == "":
		return ""
	var reason := str(r["reason"])
	if tag == "GIANT-KILLING":
		if reason == "tier_gap" and int(r["underdog_tier"]) > 0 \
				and int(r["giant_tier"]) > 0:
			if compact:
				return "%s · T%dvT%d" % [dog, int(r["underdog_tier"]),
					int(r["giant_tier"])]
			return "%s · Tier %d vs Tier %d" % [dog, int(r["underdog_tier"]),
				int(r["giant_tier"])]
		return "%s · major underdog" % dog if _major(r) \
			else "%s · big underdog" % dog
	if reason == "tier_gap" and int(r["underdog_tier"]) > 0 \
			and int(r["giant_tier"]) > 0:
		if compact:
			return "%s · T%d beat T%d" % [dog, int(r["underdog_tier"]),
				int(r["giant_tier"])]
		return "%s · Tier %d beat Tier %d" % [dog, int(r["underdog_tier"]),
			int(r["giant_tier"])]
	if compact:
		return "%s · upset" % dog
	if giant != "":
		return "%s stunned %s" % [dog, giant]
	return "%s upset" % dog


static func briefing(facts: Dictionary, venue: String, competition_or_round: String,
		aggregate_line: String) -> String:
	var r := _resolve({"tag": "GIANT-KILLING", "facts": facts}, "GIANT-KILLING")
	var dog := str(r["underdog"])
	var giant := str(r["giant"])
	var reason := str(r["reason"])
	var verb := str(r["verb"])
	var at := "" if venue == "" else " at %s" % venue
	var line := ""
	if dog != "" and giant != "":
		if reason == "tier_gap" and int(r["underdog_tier"]) > 0 \
				and int(r["giant_tier"]) > 0:
			var diff := absi(int(r["underdog_tier"]) - int(r["giant_tier"]))
			var step := "one division" if diff <= 1 else "%d divisions" % diff
			line = "Tier-%d %s %s Tier-%d %s%s — %s sit %s higher." % [
				int(r["underdog_tier"]), dog, verb, int(r["giant_tier"]), giant,
				at, giant, step]
		elif reason == "strength_gap" and _major(r):
			line = "%s %s heavy favourites %s%s — a major step up in squad strength." \
				% [dog, verb, giant, at]
		else:
			line = "%s %s favourites %s%s — a clear step up in squad strength." \
				% [dog, verb, giant, at]
	if line == "":
		var comp := competition_or_round.strip_edges()
		line = "A giant-killing is on the cards" \
			+ (" in the %s." % comp if comp != "" else ".")
	if aggregate_line != "":
		line += " " + aggregate_line
	return line


static func story_upset(entry: Dictionary, pick: int) -> String:
	var up := _resolve(entry, "UPSET")
	var fx: Dictionary = up["fixture"]
	var score := "%d–%d" % [int(fx.get("home_goals", 0)), int(fx.get("away_goals", 0))]
	var reason := str(up["reason"])
	var dog := str(up["underdog"])
	var giant := str(up["giant"])
	var win := str(up["winner"])
	var lost := str(up["loser"])
	if reason == "":
		return "%s upset %s %s." % [win, lost, score]
	if reason == "tier_gap" and int(up["underdog_tier"]) > 0 \
			and int(up["giant_tier"]) > 0:
		return MatchStoryCopy._pick(pick, [
			"Tier-%d %s pulled off an upset, beating Tier-%d %s %s." % [
				int(up["underdog_tier"]), dog, int(up["giant_tier"]), giant, score],
			"Tier-%d %s defied the odds to beat Tier-%d %s %s." % [
				int(up["underdog_tier"]), dog, int(up["giant_tier"]), giant, score],
		])
	if dog != "" and giant != "":
		var first := "Underdogs %s pulled off an upset, beating %s %s." % [
			dog, giant, score]
		if _major(up):
			first = "Heavy underdogs %s pulled off an upset, beating %s %s." % [
				dog, giant, score]
		return MatchStoryCopy._pick(pick, [
			first,
			"Underdogs %s stunned favourites %s %s." % [dog, giant, score],
		])
	return "%s upset %s %s." % [win, lost, score]


static func _resolve(entry: Dictionary, tag: String) -> Dictionary:
	var facts: Dictionary = entry.get("facts", {})
	var fx_raw: Variant = entry.get("fixture", {})
	var fx: Dictionary = fx_raw if fx_raw is Dictionary else {}
	var home := str(entry.get("home_name", ""))
	var away := str(entry.get("away_name", ""))
	if home == "":
		home = str(fx.get("home_name", ""))
	if away == "":
		away = str(fx.get("away_name", ""))
	var underdog := str(facts.get("underdog_name", ""))
	var giant := str(facts.get("giant_name", ""))
	var side := str(facts.get("underdog_side", ""))
	var reason := str(facts.get("reason", ""))
	var gap := float(facts.get("gap", 0.0))
	var basis := str(facts.get("gap_basis", ""))
	var ut := int(facts.get("underdog_tier", 0))
	var gt := int(facts.get("giant_tier", 0))
	if tag == "GIANT-KILLING" and reason == "":
		var ht := int(facts.get("home_tier", 0))
		var at := int(facts.get("away_tier", 0))
		if ht > 0 and at > 0 and ht != at:
			reason = "tier_gap"
			gap = float(absi(ht - at))
			basis = "tier"
			if ht > at:
				side = "home"
				underdog = home
				giant = away
			else:
				side = "away"
				underdog = away
				giant = home
			ut = maxi(ht, at)
			gt = mini(ht, at)
	var hg := int(fx.get("home_goals", 0))
	var ag := int(fx.get("away_goals", 0))
	var winner := str(facts.get("winner_name", ""))
	var loser := str(facts.get("loser_name", ""))
	if winner == "" and hg != ag:
		winner = home if hg > ag else away
	if loser == "" and hg != ag:
		loser = away if hg > ag else home
	if tag == "UPSET":
		if underdog == "":
			underdog = winner
		if giant == "":
			giant = loser
		if side == "":
			if underdog != "" and underdog == home:
				side = "home"
			elif underdog != "" and underdog == away:
				side = "away"
	var verb := "host"
	if side == "away":
		verb = "visit"
	elif side == "" and underdog != "" and underdog == away:
		verb = "visit"
	return {"facts": facts, "fixture": fx, "home": home, "away": away,
		"underdog": underdog, "giant": giant, "side": side, "verb": verb,
		"reason": reason, "gap": gap, "basis": basis,
		"underdog_tier": ut, "giant_tier": gt, "winner": winner, "loser": loser}


static func _major(res: Dictionary) -> bool:
	var basis := str(res.get("basis", ""))
	var gap := float(res.get("gap", 0.0))
	return (basis == "ovr" and gap >= 14.0) or (basis == "reputation" and gap >= 35.0)
