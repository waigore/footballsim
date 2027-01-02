class_name MatchNarrativeLines
extends RefCounted


const MILESTONES := [10, 20, 30, 40]
const PRESSURE_BANDS := ["under_pressure", "on_the_brink"]
const CLEAR_LEAD_MIN := 0


static func apply(ctx: Dictionary) -> void:
	ctx["news_tag"] = news_tag(ctx)
	ctx["news_detail"] = news_detail(ctx)
	ctx["stakes_line"] = stakes_line(ctx)
	ctx["subplots"] = subplots(ctx)


static func news_tag(ctx: Dictionary) -> String:
	if bool(ctx.get("friendly", false)):
		return ""
	if bool(ctx.get("knockout", false)):
		var gk_raw: Variant = ctx.get("giant_killing", {})
		var gk: Dictionary = gk_raw if gk_raw is Dictionary else {}
		if not _is_final(ctx) and not _semi_final(ctx) and not gk.is_empty():
			return "GIANT-KILLING"
		return "KNOCKOUT"
	if bool(ctx.get("derby", false)):
		return "DERBY"
	var hp := int(ctx.get("home_position", 0))
	var ap := int(ctx.get("away_position", 0))
	if hp > 0 and ap > 0 and hp <= 4 and ap <= 4:
		return "TITLE RACE"
	if (hp > 0 and hp >= 16) or (ap > 0 and ap >= 16):
		return "RELEGATION"
	if not _pressure_side(ctx).is_empty():
		return "HOT SEAT"
	if not _streak_side(ctx).is_empty():
		return "STREAK"
	return ""


static func _is_final(ctx: Dictionary) -> bool:
	if bool(ctx.get("final", false)):
		return true
	var stage := str(ctx.get("stage", "")).to_upper()
	return stage in ["F", "FINAL"]


static func _semi_final(ctx: Dictionary) -> bool:
	var stage := str(ctx.get("stage", "")).to_upper()
	if stage == "SF" or stage.begins_with("SEMI"):
		return true
	if stage == "":
		return false
	var rule := CompetitionRules.round_rule(str(ctx.get("competition_id", "")), stage)
	var name := str(rule.get("name", "")).to_lower()
	return name.begins_with("semi-final") or name.begins_with("semi final")


static func news_detail(ctx: Dictionary) -> String:
	var tag := str(ctx.get("news_tag", ""))
	match tag:
		"KNOCKOUT", "GIANT-KILLING":
			var agg: Dictionary = ctx.get("aggregate", {})
			if agg.is_empty() or not bool(agg.get("has_aggregate", false)):
				return ""
			var th := int(agg.get("home_goals", 0))
			var ta := int(agg.get("away_goals", 0))
			if th == ta:
				return "The tie is level at %d–%d on aggregate." % [th, ta]
			var leader := str(agg.get("tie_home_name", "")) if th > ta \
				else str(agg.get("tie_away_name", ""))
			return "%s lead %d–%d on aggregate." % [leader, maxi(th, ta), mini(th, ta)]
		"HOT SEAT":
			var side := _pressure_side(ctx)
			if side.is_empty():
				return ""
			var info: Dictionary = side["info"]
			var manager := str(info.get("manager", ""))
			var club := str(info.get("club_name", ""))
			if manager != "":
				return "%s manager %s is under pressure." % [club, manager]
			return "%s are under board pressure." % club
		"STREAK":
			var sside := _streak_side(ctx)
			if sside.is_empty():
				return ""
			var s: Dictionary = sside["info"]
			return "%s are %s in %d." % [str(s.get("club_name", "")),
				str(s.get("kind", "")), int(s.get("run", 0))]
	return ""


static func stakes_line(ctx: Dictionary) -> String:
	if bool(ctx.get("friendly", false)):
		return ""
	var suffix := _stakes_suffix(ctx)
	if suffix == "":
		return ""
	var pair := _pos_pair(ctx)
	return suffix if pair == "" else "%s · %s" % [pair, suffix]


static func subplots(ctx: Dictionary) -> Array:
	var out: Array = []
	if bool(ctx.get("friendly", false)):
		return out
	var tag := str(ctx.get("news_tag", ""))
	var used := {}
	var cats := {}
	if tag != "KNOCKOUT" and tag != "GIANT-KILLING":
		var agg: Dictionary = ctx.get("aggregate", {})
		if not agg.is_empty() and bool(agg.get("has_aggregate", false)):
			var fact := _aggregate_fact(agg)
			if fact != "":
				_push_hook(out, cats, {"kind": "fixture", "category": "AGGREGATE",
					"entity_id": "", "club_id": "", "name": "", "fact": fact}, used)
	var starters: Array = []
	starters.append_array(ctx.get("home_starters", []))
	starters.append_array(ctx.get("away_starters", []))
	_push_hook(out, cats, _golden_boot_hook(ctx, starters, used), used)
	_push_hook(out, cats, _form_hook(starters, used), used)
	_push_hook(out, cats, _reunion_hook(starters, used), used)
	_push_hook(out, cats, _ban_hook(starters, used), used)
	if tag != "HOT SEAT":
		_push_hook(out, cats, _pressure_hook(ctx), used)
	if tag != "STREAK":
		_push_hook(out, cats, _streak_hook(ctx), used)
	return out


static func _push_hook(out: Array, cats: Dictionary, hook: Dictionary,
		used: Dictionary) -> void:
	if hook.is_empty():
		return
	var category := str(hook.get("category", ""))
	if category != "" and cats.has(category):
		return
	var kind := str(hook.get("kind", ""))
	var entity := str(hook.get("entity_id", ""))
	if kind == "player" and entity != "" and used.has(entity):
		return
	if category != "":
		cats[category] = true
	if kind == "player" and entity != "":
		used[entity] = true
	out.append(hook)


static func _pressure_side(ctx: Dictionary) -> Dictionary:
	var pressure: Dictionary = ctx.get("pressure", {})
	var best: Dictionary = {}
	var rank := 0
	for key in ["home", "away"]:
		var info: Dictionary = pressure.get(key, {})
		var band := str(info.get("band", ""))
		if not PRESSURE_BANDS.has(band):
			continue
		var value := 2 if band == "on_the_brink" else 1
		if value > rank:
			rank = value
			best = {"key": key, "info": info}
	return best


static func _streak_side(ctx: Dictionary) -> Dictionary:
	var streaks: Dictionary = ctx.get("streaks", {})
	var best: Dictionary = {}
	var run := 0
	for key in ["home", "away"]:
		var info: Dictionary = streaks.get(key, {})
		if info.is_empty():
			continue
		if int(info.get("run", 0)) > run:
			run = int(info.get("run", 0))
			best = {"key": key, "info": info}
	return best


static func _pos_pair(ctx: Dictionary) -> String:
	var hp := int(ctx.get("home_position", 0))
	var ap := int(ctx.get("away_position", 0))
	if hp <= 0 or ap <= 0:
		return ""
	return "%s v %s" % [_place_upper(hp), _place_upper(ap)]


static func _stakes_suffix(ctx: Dictionary) -> String:
	var agg: Dictionary = ctx.get("aggregate", {})
	if not agg.is_empty():
		var phrase := _aggregate_phrase(agg)
		if phrase != "":
			return phrase
	if bool(ctx.get("derby", false)):
		return "DERBY DAY"
	var hp := int(ctx.get("home_position", 0))
	var ap := int(ctx.get("away_position", 0))
	if hp > 0 and ap > 0 and hp <= 4 and ap <= 4:
		return "TITLE SIX-POINTER"
	if (hp > 0 and hp >= 16) or (ap > 0 and ap >= 16):
		return "SURVIVAL SIX-POINTER"
	var pside := _pressure_side(ctx)
	if not pside.is_empty():
		return "%s UNDER PRESSURE" % str((pside["info"] as Dictionary).get("club_abbr", ""))
	var sside := _streak_side(ctx)
	if not sside.is_empty():
		var info: Dictionary = sside["info"]
		return "%s %s IN %d" % [str(info.get("club_abbr", "")),
			str(info.get("kind", "")).to_upper(), int(info.get("run", 0))]
	return ""


static func _aggregate_phrase(agg: Dictionary) -> String:
	if bool(agg.get("final", false)) and not bool(agg.get("has_aggregate", false)):
		return "FINAL"
	if not bool(agg.get("has_aggregate", false)):
		return "KNOCKOUT TIE"
	var th := int(agg.get("home_goals", 0))
	var ta := int(agg.get("away_goals", 0))
	if th == ta:
		return "LEVEL ON AGGREGATE"
	var abbr := str(agg.get("tie_home_abbr", "")) if th > ta \
		else str(agg.get("tie_away_abbr", ""))
	return "%s LEAD %d–%d ON AGG" % [abbr, maxi(th, ta), mini(th, ta)]


static func _aggregate_fact(agg: Dictionary) -> String:
	var th := int(agg.get("home_goals", 0))
	var ta := int(agg.get("away_goals", 0))
	if th == ta:
		return "level at %d–%d from the first leg" % [th, ta]
	var leader := str(agg.get("tie_home_name", "")) if th > ta \
		else str(agg.get("tie_away_name", ""))
	return "%s lead %d–%d from the first leg" % [leader, maxi(th, ta), mini(th, ta)]


static func _golden_boot_hook(ctx: Dictionary, starters: Array,
		used: Dictionary) -> Dictionary:
	var scoring: Dictionary = ctx.get("scoring", {})
	var ranked: Array = scoring.get("ranked", [])
	if ranked.is_empty():
		return {}
	var players: Dictionary = scoring.get("players", {})
	var best: Dictionary = {}
	for raw in starters:
		var p: Dictionary = raw
		if not bool(p.get("eligible", true)):
			continue
		var pid := str(p.get("player_id", ""))
		if pid == "" or used.has(pid):
			continue
		var stat: Dictionary = players.get(pid, {})
		if stat.is_empty():
			continue
		if best.is_empty():
			best = stat
			continue
		var goals := int(stat.get("goals", 0))
		var best_goals := int(best.get("goals", 0))
		if goals > best_goals or (goals == best_goals
				and int(stat.get("assists", 0)) > int(best.get("assists", 0))):
			best = stat
	if best.is_empty():
		return {}
	var goals := int(best.get("goals", 0))
	var leader: Dictionary = scoring.get("leader", {})
	var fact := ""
	if str(best.get("player_id", "")) == str(leader.get("player_id", "")):
		var clear := int(scoring.get("clear", 0))
		if clear > CLEAR_LEAD_MIN:
			fact = "%d goals, %d clear at top" % [goals, clear]
		else:
			fact = "level on %d goals at the top" % goals
	else:
		var behind := maxi(int(leader.get("goals", 0)) - goals, 0)
		var leader_name := str(leader.get("name", "the leader"))
		fact = "%d goals, %d behind %s" % [goals, behind, leader_name]
	return _hook("player", "GOLDEN BOOT", str(best.get("player_id", "")),
		str(best.get("club_id", "")), str(best.get("name", "")), fact)


static func _form_hook(starters: Array, used: Dictionary) -> Dictionary:
	var milestone: Dictionary = {}
	var hot: Dictionary = {}
	for raw in starters:
		var p: Dictionary = raw
		if not bool(p.get("eligible", true)):
			continue
		var pid := str(p.get("player_id", ""))
		if pid == "" or used.has(pid):
			continue
		var goals := int(p.get("goals", 0))
		if milestone.is_empty() and MILESTONES.has(goals + 1):
			milestone = p
		var last5 := int(p.get("hot_last5", 0))
		if last5 >= 3 and (hot.is_empty() or last5 > int(hot.get("hot_last5", 0))):
			hot = p
	if not milestone.is_empty():
		var next := int(milestone.get("goals", 0)) + 1
		return _hook("player", "MILESTONE", str(milestone.get("player_id", "")),
			str(milestone.get("club_id", "")), str(milestone.get("name", "")),
			"one goal from %d this season" % next)
	if not hot.is_empty():
		return _hook("player", "HOT FORM", str(hot.get("player_id", "")),
			str(hot.get("club_id", "")), str(hot.get("name", "")),
			"%d goals in last 5" % int(hot.get("hot_last5", 0)))
	return {}


static func _reunion_hook(starters: Array, used: Dictionary) -> Dictionary:
	for raw in starters:
		var p: Dictionary = raw
		if not bool(p.get("eligible", true)):
			continue
		var pid := str(p.get("player_id", ""))
		if pid == "" or used.has(pid):
			continue
		var reunion: Dictionary = p.get("reunion", {})
		if reunion.is_empty():
			continue
		return _hook("player", "REUNION", pid, str(p.get("club_id", "")),
			str(p.get("name", "")),
			"faces former club %s" % str(reunion.get("former_club_name", "")))
	return {}


static func _ban_hook(starters: Array, used: Dictionary) -> Dictionary:
	for raw in starters:
		var p: Dictionary = raw
		if not bool(p.get("eligible", true)):
			continue
		var pid := str(p.get("player_id", ""))
		if pid == "" or used.has(pid):
			continue
		var tightrope: Dictionary = p.get("tightrope", {})
		if tightrope.is_empty():
			continue
		return _hook("player", "BAN RISK", pid, str(p.get("club_id", "")),
			str(p.get("name", "")), "one yellow from a league ban")
	return {}


static func _pressure_hook(ctx: Dictionary) -> Dictionary:
	var side := _pressure_side(ctx)
	if side.is_empty():
		return {}
	var info: Dictionary = side["info"]
	return _hook("club", "HOT SEAT", str(info.get("club_id", "")),
		str(info.get("club_id", "")), str(info.get("club_name", "")),
		"manager under pressure")


static func _streak_hook(ctx: Dictionary) -> Dictionary:
	var side := _streak_side(ctx)
	if side.is_empty():
		return {}
	var info: Dictionary = side["info"]
	return _hook("club", "STREAK", str(info.get("club_id", "")),
		str(info.get("club_id", "")), str(info.get("club_name", "")),
		"%s in %d" % [str(info.get("kind", "")), int(info.get("run", 0))])


static func _hook(kind: String, category: String, entity_id: String,
		club_id: String, name: String, fact: String) -> Dictionary:
	return {"kind": kind, "category": category, "entity_id": entity_id,
		"club_id": club_id, "name": name, "fact": fact}


static func _place_upper(n: int) -> String:
	return PreMatchCopy.place(n).to_upper()
