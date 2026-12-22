class_name DebugTraceFormat
extends RefCounted


const PARTNERS := {"receiver": "to", "carrier": "on", "taker": "taker", "previous": "from"}
const NUMBERS := ["xg", "dist", "pressure", "chance", "roll", "speed"]


static func timeline(entries: Array, roster: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	for entry in entries:
		out.append(line(entry, roster))
	return out


static func line(entry: Dictionary, roster: Dictionary) -> String:
	var kind := str(entry.get("kind", ""))
	var parts: Array = [str(entry.get("display_clock", "")), kind]
	var variant := str(entry.get("variant", ""))
	if variant != "" and variant != kind:
		parts.append("(%s)" % variant)
	var who := name_of(entry.get("player", -1), roster)
	if who != "":
		parts.append(who)
	elif entry.has("team"):
		parts.append(team_of(int(entry["team"]), roster))
	for key in PARTNERS.keys():
		var other := name_of(entry.get(key, -1), roster)
		if other != "":
			parts.append("%s %s" % [PARTNERS[key], other])
	for key in NUMBERS:
		if entry.has(key):
			parts.append("%s=%.2f" % [key, float(entry[key])])
	if entry.has("pos"):
		parts.append("@%s" % _xy(entry["pos"]))
	return " ".join(parts)


static func name_of(id: Variant, roster: Dictionary) -> String:
	if not (id is int or id is float):
		return ""
	var row: Variant = roster.get(str(int(id)))
	if row == null:
		return ""
	return "%s #%d %s" % [str(row.get("team_short", "")), int(row.get("number", 0)),
		str(row.get("name", ""))]


static func team_of(team: int, roster: Dictionary) -> String:
	for row in roster.values():
		if int(row.get("team", -1)) == team:
			return str(row.get("team_short", ""))
	return "team %d" % team


static func _xy(pos: Variant) -> String:
	if pos is Array and (pos as Array).size() >= 2:
		return "(%.1f,%.1f)" % [float(pos[0]), float(pos[1])]
	if pos is Vector2:
		return "(%.1f,%.1f)" % [pos.x, pos.y]
	return str(pos)
