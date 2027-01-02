class_name LeagueSetupPlayerGenScopes
extends RefCounted


const KINDS := ["generate", "randomize", "sub_stats"]
const LOCK_KEYS := ["lock", "locks", "locked", "lock_state"]


static func cases(list: Array) -> Array:
	var found: Array = []
	for raw in list:
		var case: Dictionary = raw if raw is Dictionary else {}
		for problem in _case_problems(case):
			found.append(LeagueSetupConstraints.breach(LeagueSetupConstraints.ID_PLAYER_GEN,
				str(problem)))
	return found


static func _case_problems(case: Dictionary) -> Array:
	var problems: Array = []
	var kind := str(case.get("kind", ""))
	if not KINDS.has(kind):
		return ["unknown case kind"]
	var club: Dictionary = case.get("club", {}) if case.get("club") is Dictionary else {}
	var locks: Dictionary = case.get("locks", {}) if case.get("locks") is Dictionary else {}
	var after: Dictionary = case.get("after", {}) if case.get("after") is Dictionary else {}
	if after.is_empty():
		return ["the case holds no result player"]
	var players: Array = club.get("players", []) if club.get("players") is Array else []
	var index := -1
	var before: Dictionary = {}
	if kind != "generate":
		index = int(case.get("index", -1))
		if index < 0 or index >= players.size():
			return ["the case index is outside the squad"]
		before = case.get("before", {}) if case.get("before") is Dictionary else {}
		if before.is_empty():
			return ["the case holds no starting player"]
	if _has_lock_keys(after):
		problems.append("lock state leaked into the player")
	if case.has("club_after") and _has_lock_keys(case["club_after"]):
		problems.append("lock state leaked into the club")
	if case.has("again") and case["again"] != after:
		problems.append("the same seed did not reproduce the player")
	var squad := _squad_after(players, after, -1 if kind == "generate" else index)
	var detail := _player_detail_problems(after)
	if not detail.is_empty():
		return problems + detail
	problems.append_array(_squad_problems(squad))
	if kind == "sub_stats":
		problems.append_array(_sub_only_problems(before, after))
	if kind != "generate":
		problems.append_array(_lock_problems(before, after, locks, kind))
	problems.append_array(_card_problems(kind, before, after))
	problems.append_array(_coupling_problems(kind, club, before, after, locks, index))
	problems.append_array(_calibration_problems(kind, club, before, after, locks))
	return problems


static func _squad_after(players: Array, after: Dictionary, index: int) -> Array:
	var squad: Array = players.duplicate(true)
	if index < 0:
		squad.append(after.duplicate(true))
	else:
		squad[index] = after.duplicate(true)
	return squad


static func _player_detail_problems(player: Dictionary) -> Array:
	var problems: Array = []
	if str(player.get("id", "")).strip_edges() == "":
		problems.append("player id is empty")
	if not CustomClubSchema.whole_in(player.get("number"), 1, 99):
		problems.append("shirt number is not 1 to 99")
	if not Formations.CANONICAL_ROLES.has(str(player.get("role", ""))):
		problems.append("role is not canonical")
	if not CustomClubSchema.whole_in(player.get("age"), CustomClubPlayers.MIN_AGE,
			CustomClubPlayers.MAX_AGE):
		problems.append("age is outside 16 to 42")
	var dob := str(player.get("date_of_birth", ""))
	if not CustomClubSchema.date_ok(dob):
		problems.append("date of birth is not a real date")
	elif _age_from_dob(dob) != int(player.get("age", -1)):
		problems.append("date of birth is not synced to age on the reference date")
	if not MarketNationalities.known(str(player.get("nationality", ""))):
		problems.append("nationality is not known")
	var player_name := str(player.get("name", ""))
	if player_name == "" or player_name != PlayerNameRules.tidy(player_name) \
			or player_name.length() > PlayerNameRules.NAME_CAP:
		problems.append("name is empty, untidy or too long")
	var player_full := str(player.get("full_name", ""))
	if player_full == "" or player_full != PlayerNameRules.tidy(player_full) \
			or player_full.length() > PlayerNameRules.FULL_CAP:
		problems.append("full name is empty, untidy or too long")
	if not CustomClubSchema.whole(player.get("height")) \
			or not FCRatings.height_ok(int(player["height"])):
		problems.append("height is outside 160 to 210")
	var subs: Variant = player.get("subs")
	if not subs is Dictionary:
		problems.append("sub-stats are missing")
	else:
		for key in FCRatings.sub_stat_keys():
			if not CustomClubSchema.whole_in((subs as Dictionary).get(str(key)), 1, 99):
				problems.append("sub-stat %s is outside 1 to 99" % str(key))
	return problems


static func _squad_problems(squad: Array) -> Array:
	var problems: Array = []
	if squad.size() < CustomClubPlayers.MIN_PLAYERS \
			or squad.size() > CustomClubPlayers.MAX_PLAYERS:
		problems.append("squad: need %d to %d players (found %d)"
			% [CustomClubPlayers.MIN_PLAYERS, CustomClubPlayers.MAX_PLAYERS, squad.size()])
	var ids := {}
	var numbers := {}
	var keepers := 0
	for raw in squad:
		if not raw is Dictionary:
			problems.append("squad: a player is not an object")
			continue
		var player: Dictionary = raw
		var id := str(player.get("id", ""))
		if ids.has(id):
			problems.append("squad: id %s is used twice" % id)
		ids[id] = true
		var number: Variant = player.get("number")
		if CustomClubSchema.whole_in(number, 1, 99):
			if numbers.has(int(number)):
				problems.append("squad: shirt number %d is used twice" % int(number))
			numbers[int(number)] = true
		if str(player.get("role", "")) == "GK":
			keepers += 1
	if keepers < CustomClubPlayers.MIN_KEEPERS:
		problems.append("squad: need at least %d goalkeepers (found %d)"
			% [CustomClubPlayers.MIN_KEEPERS, keepers])
	return problems


static func _card_problems(kind: String, before: Dictionary, after: Dictionary) -> Array:
	var problems: Array = []
	var subs: Dictionary = after.get("subs", {}) if after.get("subs") is Dictionary else {}
	var extras: Dictionary = after.get("extras", {}) if after.get("extras") is Dictionary else {}
	var rep := int(extras.get("international_reputation", 1))
	var card := FCRatings.card(subs, str(after.get("role", "")), rep)
	if int(after.get("ovr", -1)) != int(card["ovr"]):
		problems.append("derived overall does not match the card")
	for face in CustomClubPlayers.FACE_COLUMNS:
		var column := str(CustomClubPlayers.FACE_COLUMNS[face])
		if int(after.get(column, -1)) != int((card["face"] as Dictionary).get(face, 0)):
			problems.append("derived %s does not match the card" % column)
	for key in CustomClubPlayers.KEEPER_COLUMNS:
		var column := str(CustomClubPlayers.KEEPER_COLUMNS[key])
		if int(after.get(column, -1)) != int((card["gk"] as Dictionary).get(key, 0)):
			problems.append("derived %s does not match the card" % column)
	var before_extras: Dictionary = before.get("extras", {}) \
		if before.get("extras") is Dictionary else {}
	if kind == "sub_stats":
		if extras.has("potential") and not before_extras.has("potential"):
			problems.append("sub-stats-only mode added a potential")
		elif before_extras.has("potential"):
			var floor := clampi(int(before_extras["potential"]), int(card["ovr"]),
				CustomClubSquad.MAX_OVR)
			if int(extras.get("potential", -1)) != floor:
				problems.append("potential is not clamped to the final overall and 94")
	else:
		var expected := clampi(int(card["ovr"])
			+ maxi(0, (24 - int(after.get("age", 18))) * 2), int(card["ovr"]),
			CustomClubSquad.MAX_OVR)
		if not extras.has("potential") or int(extras["potential"]) != expected:
			problems.append("potential does not follow the overall and age formula")
	return problems


static func _lock_problems(before: Dictionary, after: Dictionary, locks: Dictionary,
		kind: String) -> Array:
	var problems: Array = []
	if kind == "sub_stats":
		if CustomClubPlayerGen.subs_all_locked(locks) and before != after:
			problems.append("all sub-stats locked but the player changed")
	elif CustomClubPlayerGen.all_locked(locks) and before != after:
		problems.append("every field locked but the player changed")
	for field in ["name", "role", "nationality"]:
		if CustomClubPlayerGen.locked(locks, field) \
				and str(before.get(field, "")) != str(after.get(field, "")):
			problems.append("locked %s changed" % field)
	if CustomClubPlayerGen.locked(locks, "name") \
			and _resolved_full(before) != str(after.get("full_name", "")):
		problems.append("locked name changed the full name")
	for field in ["number", "age", "height"]:
		if CustomClubPlayerGen.locked(locks, field) \
				and int(before.get(field, -1)) != int(after.get(field, -2)):
			problems.append("locked %s changed" % field)
	if CustomClubPlayerGen.locked(locks, "age") \
			and str(before.get("date_of_birth", "")) != str(after.get("date_of_birth", "")):
		problems.append("locked age changed the date of birth")
	if CustomClubPlayerGen.locked(locks, "role") \
			and str(before.get("pos", "")) != str(after.get("pos", "")):
		problems.append("locked role changed the position")
	var before_subs: Dictionary = before.get("subs", {}) if before.get("subs") is Dictionary else {}
	var after_subs: Dictionary = after.get("subs", {}) if after.get("subs") is Dictionary else {}
	for key in FCRatings.sub_stat_keys():
		var name := str(key)
		if CustomClubPlayerGen.locked(locks, name) \
				and int(before_subs.get(name, -1)) != int(after_subs.get(name, -2)):
			problems.append("locked sub-stat %s changed" % name)
	return problems


static func _sub_only_problems(before: Dictionary, after: Dictionary) -> Array:
	var problems: Array = []
	for field in ["id", "name", "full_name", "role", "nationality", "date_of_birth", "pos"]:
		if str(before.get(field, "")) != str(after.get(field, "")):
			problems.append("sub-stats-only mode changed %s" % field)
	for field in ["number", "age", "height"]:
		if int(before.get(field, -1)) != int(after.get(field, -2)):
			problems.append("sub-stats-only mode changed %s" % field)
	var before_extras: Dictionary = before.get("extras", {}) \
		if before.get("extras") is Dictionary else {}
	var after_extras: Dictionary = after.get("extras", {}) \
		if after.get("extras") is Dictionary else {}
	for key in before_extras:
		if str(key) == "potential":
			continue
		if not after_extras.has(key) or after_extras[key] != before_extras[key]:
			problems.append("sub-stats-only mode changed extra %s" % str(key))
	for key in after_extras:
		if str(key) != "potential" and not before_extras.has(key):
			problems.append("sub-stats-only mode added extra %s" % str(key))
	return problems


static func _coupling_problems(kind: String, club: Dictionary, before: Dictionary,
		after: Dictionary, locks: Dictionary, index: int) -> Array:
	var problems: Array = []
	var players: Array = club.get("players", []) if club.get("players") is Array else []
	var others: Array = []
	for i in range(players.size()):
		if i != index and players[i] is Dictionary:
			others.append(players[i])
	var role := str(after.get("role", ""))
	var role_unlocked: bool = kind == "randomize" and not CustomClubPlayerGen.locked(locks, "role")
	var name_unlocked: bool = kind == "generate" \
		or (kind == "randomize" and not CustomClubPlayerGen.locked(locks, "name"))
	var height_unlocked: bool = kind == "generate" \
		or (kind == "randomize" and not CustomClubPlayerGen.locked(locks, "height"))
	var shirt_unlocked: bool = kind == "randomize" \
		and not CustomClubPlayerGen.locked(locks, "number")
	if kind == "generate":
		var keepers := 0
		for raw in others:
			if str((raw as Dictionary).get("role", "")) == "GK":
				keepers += 1
		if keepers < CustomClubPlayers.MIN_KEEPERS and role != "GK":
			problems.append("generated role is not GK while the squad needs goalkeepers")
	elif role_unlocked:
		var keepers := 0
		for raw in players:
			if raw is Dictionary and str((raw as Dictionary).get("role", "")) == "GK":
				keepers += 1
		if keepers == CustomClubPlayers.MIN_KEEPERS \
				and str(before.get("role", "")) == "GK" and role != "GK":
			problems.append("unlocked role dropped the spare goalkeeper")
	if kind == "generate" or role_unlocked:
		if str(after.get("pos", "")) != FCRatings.position_for(role):
			problems.append("position does not follow the role")
	if kind == "randomize" and not role_unlocked:
		if str(after.get("pos", "")) != str(before.get("pos", "")):
			problems.append("locked role changed the position")
	if height_unlocked and not _in_height_band(role, int(after.get("height", 0))):
		problems.append("height is outside the role band")
	if shirt_unlocked and int(after.get("number", 0)) == int(before.get("number", -1)):
		problems.append("unlocked shirt number did not change")
	if name_unlocked:
		var taken := {}
		for raw in others:
			var row: Dictionary = raw
			taken[JobPeople.normalise_name(str(row.get("name", "")))] = true
			taken[JobPeople.normalise_name(_resolved_full(row))] = true
		var avoid := {}
		if kind != "generate":
			avoid["name"] = str(before.get("name", ""))
			avoid["full_name"] = _resolved_full(before)
		problems.append_array(_name_problems(str(after.get("name", "")),
			str(after.get("full_name", "")), str(after.get("nationality", "")), taken, avoid))
	if kind != "generate" and str(after.get("id", "")) != str(before.get("id", "")):
		problems.append("the player id changed")
	return problems


static func _resolved_full(player: Dictionary) -> String:
	var full := str(player.get("full_name", ""))
	return full if full != "" else str(player.get("name", ""))


static func _name_problems(name: String, full_name: String, nationality: String,
		taken: Dictionary, avoid: Dictionary) -> Array:
	if not PlayerNameGen.pair_valid_for_pool(name, full_name, nationality):
		return ["name or full name is not from the effective nation's pool"]
	var problems: Array = []
	var free_space := PlayerNameGen.space_size(nationality)
	var key_name := JobPeople.normalise_name(name)
	var key_full := JobPeople.normalise_name(full_name)
	if (taken.has(key_name) or taken.has(key_full)) and taken.size() < free_space:
		problems.append("name duplicates another squad player while a free pool name exists")
	var avoid_name := str(avoid.get("name", ""))
	var avoid_full := str(avoid.get("full_name", ""))
	if avoid_name != "" and key_name == JobPeople.normalise_name(avoid_name) \
			and key_full == JobPeople.normalise_name(avoid_full) \
			and taken.size() < free_space:
		problems.append("name kept the current name while a free different name exists")
	return problems


static func _calibration_problems(kind: String, club: Dictionary, before: Dictionary,
		after: Dictionary, locks: Dictionary) -> Array:
	var problems: Array = []
	var subs: Dictionary = after.get("subs", {}) if after.get("subs") is Dictionary else {}
	var role := str(after.get("role", ""))
	var extras: Dictionary = after.get("extras", {}) if after.get("extras") is Dictionary else {}
	var rep := int(extras.get("international_reputation", 1))
	var mask := {} if kind == "generate" else locks
	var interval := CustomClubPlayerGen.feasible_interval(subs, role, rep, mask)
	var low := int(interval[0])
	var high := int(interval[1])
	var ovr := int(after.get("ovr", -1))
	if kind == "sub_stats":
		var before_subs: Dictionary = before.get("subs", {}) \
			if before.get("subs") is Dictionary else {}
		var before_extras: Dictionary = before.get("extras", {}) \
			if before.get("extras") is Dictionary else {}
		var before_rep := int(before_extras.get("international_reputation", 1))
		var target := FCRatings.overall(before_subs, str(before.get("role", "")), before_rep)
		if ovr != clampi(target, low, high):
			problems.append("sub-stats-only overall %d missed %d"
				% [ovr, clampi(target, low, high)])
		return problems
	if kind == "randomize" and CustomClubPlayerGen.locked(locks, "ovr"):
		var goal := clampi(int(before.get("ovr", 0)), low, high)
		if ovr != goal:
			problems.append("locked Target OVR %d landed on %d instead of %d"
				% [int(before.get("ovr", 0)), ovr, goal])
		return problems
	var strength := CustomClubStature.strength(str(club.get("stature", "")))
	var want_low := clampi(strength - 4, CustomClubSquad.MIN_OVR, CustomClubSquad.MAX_OVR)
	var want_high := clampi(strength + 4, CustomClubSquad.MIN_OVR, CustomClubSquad.MAX_OVR)
	var goal_low := clampi(want_low, low, high)
	var goal_high := clampi(want_high, low, high)
	if ovr < goal_low or ovr > goal_high:
		problems.append("overall %d is outside the feasible target range %d to %d"
			% [ovr, goal_low, goal_high])
	return problems


static func _in_height_band(role: String, height: int) -> bool:
	if role == "GK":
		return height >= 185 and height <= 198
	if ["RCB", "LCB", "CB"].has(role):
		return height >= 181 and height <= 195
	return height >= 168 and height <= 188


static func _age_from_dob(dob: String) -> int:
	var parts := dob.split("-")
	var ref := CustomClubSquad.REFERENCE_DATE.split("-")
	var age := int(ref[0]) - int(parts[0])
	if int(parts[1]) > int(ref[1]) \
			or (int(parts[1]) == int(ref[1]) and int(parts[2]) > int(ref[2])):
		age -= 1
	return age


static func _has_lock_keys(value: Variant) -> bool:
	if value is Dictionary:
		for key in (value as Dictionary):
			if LOCK_KEYS.has(str(key)):
				return true
			if _has_lock_keys((value as Dictionary)[key]):
				return true
	elif value is Array:
		for item in (value as Array):
			if _has_lock_keys(item):
				return true
	return false
