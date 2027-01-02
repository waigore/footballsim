class_name CustomClubPlayers
extends RefCounted


const MIN_PLAYERS := 18
const MAX_PLAYERS := 35
const MIN_KEEPERS := 2
const MIN_AGE := 16
const MAX_AGE := 42
const MAX_NAME := 32
const MAX_FULL_NAME := 64
const FACE_COLUMNS := {
	"pace": "pac", "shooting": "sho", "passing": "pas",
	"dribbling": "dri", "defending": "def", "physic": "phy",
}
const KEEPER_COLUMNS := {"div": "gk_div", "han": "gk_han", "kic": "gk_kic", "ref": "gk_ref",
	"spd": "gk_spd"}


static func validate(club: Dictionary) -> Array:
	var raw: Variant = club.get("players")
	if not raw is Array:
		return ["players: missing"]
	var players: Array = raw
	var errors: Array = []
	if players.size() < MIN_PLAYERS or players.size() > MAX_PLAYERS:
		errors.append("players: need %d to %d players (found %d)"
			% [MIN_PLAYERS, MAX_PLAYERS, players.size()])
	var ids := {}
	var numbers := {}
	var keepers := 0
	for i in range(players.size()):
		var label := "players[%d]" % i
		if not players[i] is Dictionary:
			errors.append("%s: must be an object" % label)
			continue
		var player: Dictionary = players[i]
		errors.append_array(_player(player, label))
		errors.append_array(_unique(ids, str(player.get("id", "")), "%s.id" % label))
		if CustomClubSchema.whole(player.get("number")):
			errors.append_array(_unique(numbers, str(int(player["number"])),
				"%s.number" % label))
		if str(player.get("role", "")) == "GK":
			keepers += 1
	if keepers < MIN_KEEPERS:
		errors.append("players: need at least %d goalkeepers (found %d)" % [MIN_KEEPERS, keepers])
	return errors


static func _unique(seen: Dictionary, key: String, label: String) -> Array:
	if seen.has(key):
		return ["%s: %s is used twice" % [label, key]]
	seen[key] = true
	return []


static func _player(player: Dictionary, label: String) -> Array:
	var errors: Array = []
	if str(player.get("id", "")).strip_edges() == "":
		errors.append("%s.id: must not be empty" % label)
	var name_raw: Variant = player.get("name", "")
	if not name_raw is String:
		errors.append("%s.name: must be text" % label)
	else:
		var player_name := (name_raw as String).strip_edges()
		if player_name == "":
			errors.append("%s.name: must not be empty" % label)
		elif player_name.length() > MAX_NAME:
			errors.append("%s.name: must be at most %d characters" % [label, MAX_NAME])
	if player.has("full_name"):
		var full_raw: Variant = player["full_name"]
		if not full_raw is String:
			errors.append("%s.full_name: must be text" % label)
		else:
			var full := (full_raw as String).strip_edges()
			if full == "":
				errors.append("%s.full_name: must not be empty" % label)
			elif full.length() > MAX_FULL_NAME:
				errors.append("%s.full_name: must be at most %d characters"
					% [label, MAX_FULL_NAME])
	if not CustomClubSchema.whole_in(player.get("number"), 1, 99):
		errors.append("%s.number: must be 1 to 99" % label)
	var role := str(player.get("role", ""))
	if not Formations.CANONICAL_ROLES.has(role):
		errors.append("%s.role: must be one of %s" % [label, ", ".join(Formations.CANONICAL_ROLES)])
	if not CustomClubSchema.whole_in(player.get("age"), MIN_AGE, MAX_AGE):
		errors.append("%s.age: must be %d to %d" % [label, MIN_AGE, MAX_AGE])
	if not CustomClubSchema.date_ok(str(player.get("date_of_birth", ""))):
		errors.append("%s.date_of_birth: must be a real date written YYYY-MM-DD" % label)
	if not MarketNationalities.known(str(player.get("nationality", ""))):
		errors.append("%s.nationality: must be a known nationality" % label)
	var height: Variant = player.get("height")
	if not CustomClubSchema.whole(height) or not FCRatings.height_ok(int(height)):
		errors.append("%s.height: must be 160 to 210 cm" % label)
	if player.has("extras") and not player["extras"] is Dictionary:
		errors.append("%s.extras: must be an object" % label)
	if not Formations.CANONICAL_ROLES.has(role):
		return errors
	errors.append_array(_ratings(player, role, label))
	return errors


static func _ratings(player: Dictionary, role: String, label: String) -> Array:
	var subs: Variant = player.get("subs", {})
	if subs is Dictionary and (subs as Dictionary).is_empty():
		if not CustomClubSchema.whole_in(player.get("ovr"), 1, 99):
			return ["%s.subs: missing, so ovr must be 1 to 99" % label]
		subs = FCRatings.synthesize_for(int(player["ovr"]), role)
	if not subs is Dictionary:
		return ["%s.subs: must be an object" % label]
	var errors: Array = []
	var clean := {}
	for key in FCRatings.sub_stat_keys():
		var value: Variant = (subs as Dictionary).get(key)
		if not CustomClubSchema.whole_in(value, 1, 99):
			errors.append("%s.subs.%s: must be 1 to 99" % [label, key])
			continue
		clean[str(key)] = int(value)
	if errors.is_empty():
		derive(player, clean, role)
	return errors


static func normalize(club: Dictionary) -> void:
	var players: Variant = club.get("players")
	if not players is Array:
		return
	for raw in (players as Array):
		if not raw is Dictionary:
			continue
		var player: Dictionary = raw
		var name := str(player.get("name", "")).strip_edges()
		var full := str(player.get("full_name", "")).strip_edges()
		player["full_name"] = full if full != "" else name


static func derive(player: Dictionary, subs: Dictionary, role: String) -> void:
	var extras: Dictionary = player.get("extras", {})
	var card := FCRatings.card(subs, role, int(extras.get("international_reputation", 1)))
	var merged: Dictionary = player.get("subs", {}) if player.get("subs") is Dictionary else {}
	merged.merge(subs, true)
	player["subs"] = merged
	player["ovr"] = int(card["ovr"])
	for face in FACE_COLUMNS:
		player[FACE_COLUMNS[face]] = int((card["face"] as Dictionary).get(face, 1))
	for key in KEEPER_COLUMNS:
		player[KEEPER_COLUMNS[key]] = int((card["gk"] as Dictionary).get(key, 1))
	if str(player.get("pos", "")) == "":
		player["pos"] = FCRatings.position_for(role)
	if not player.has("extras"):
		player["extras"] = {}


static func average_ovr(club: Dictionary) -> int:
	var players: Array = club.get("players", []) if club.get("players") is Array else []
	if players.is_empty():
		return 0
	var total := 0
	for player in players:
		total += int((player as Dictionary).get("ovr", 0)) if player is Dictionary else 0
	return int(round(float(total) / float(players.size())))


static func keeper_count(club: Dictionary) -> int:
	var players: Array = club.get("players", []) if club.get("players") is Array else []
	return players.filter(func(p): return p is Dictionary and str(p.get("role", "")) == "GK").size()
