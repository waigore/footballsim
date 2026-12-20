class_name TestTurkeyGuard
extends RefCounted


static func on_pitch_facts(seed_in: int, home: String, away: String,
		rules: Dictionary, foreign: Dictionary, sent_off: int = 0) -> Dictionary:
	var eng := MatchEngine.new(seed_in, home, away, Callable(), rules)
	eng.verbose = false
	if sent_off > 0:
		var sent := 0
		for p in eng.team_players(0):
			if sent >= sent_off:
				break
			p.sent_off = true
			sent += 1
		eng._touch_squad()
	var named: Array = []
	for row in eng._named_bench(0):
		named.append(str((row as Dictionary).get("id", "")))
	var foreign_on = null
	var home_on = null
	for p in eng.team_players(0):
		if foreign.has(str(p.key)) and foreign_on == null:
			foreign_on = p
		elif not foreign.has(str(p.key)) and home_on == null:
			home_on = p
	var capped: Array = []
	var swapped: Array = []
	var blocked: Array = []
	var picked := ""
	for row in eng._turkey_on_pitch_bench(0, eng._named_bench(0), {}):
		blocked.append(str((row as Dictionary).get("id", "")))
	if home_on != null:
		for row in eng._turkey_on_pitch_bench(0, eng._named_bench(0), {"id": str(home_on.key)}):
			capped.append(str((row as Dictionary).get("id", "")))
		var plan := eng._plan_substitution(0, home_on, false, true)
		picked = str((plan.get("player", {}) as Dictionary).get("id", ""))
	if foreign_on != null:
		for row in eng._turkey_on_pitch_bench(0, eng._named_bench(0),
				{"id": str(foreign_on.key)}):
			swapped.append(str((row as Dictionary).get("id", "")))
	return {
		"named_bench": named,
		"capped": capped,
		"swapped": swapped,
		"blocked": blocked,
		"picked": picked,
	}
