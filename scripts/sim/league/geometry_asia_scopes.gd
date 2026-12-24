class_name GeometryAsiaScopes
extends RefCounted


const LIMITS := {"ACLE": 2, "ACL2": 1}


static func context(rows: Array) -> Dictionary:
	var held: Array = []
	for row in rows:
		var comp := str((row as Dictionary).get("continental_comp", ""))
		if LIMITS.has(comp):
			held.append(str((row as Dictionary).get("club_id", "")))
	var country := {}
	for row in PLDatabase.select_in("SELECT id, country FROM club WHERE", "id", held):
		country[str(row["id"])] = str(row.get("country", ""))
	var out: Array = []
	for row in rows:
		var club := str((row as Dictionary).get("club_id", ""))
		out.append({"club_id": club, "country": str(country.get(club, "")),
			"continental_comp": str((row as Dictionary).get("continental_comp", ""))})
	return {"rows": out}


static func band_breaches(ctx: Dictionary) -> Array:
	var found: Array = []
	var counts := {}
	for raw in ctx.get("rows", []):
		var row: Dictionary = raw
		var comp := str(row.get("continental_comp", ""))
		if not LIMITS.has(comp):
			continue
		counts[comp] = int(counts.get(comp, 0)) + 1
		var country := str(row.get("country", ""))
		if country != CompetitionProjectionAfc.ELIGIBLE:
			found.append(_breach("%s (%s) holds an Asian %s band" % [
				str(row.get("club_id", "")), country, comp]))
	for comp in counts:
		if int(counts[comp]) > int(LIMITS[comp]):
			found.append(_breach("%d clubs hold %s, the AFC grants %d"
				% [int(counts[comp]), str(comp), int(LIMITS[comp])]))
	return found


static func _breach(detail: String) -> Dictionary:
	return SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_ASIA, detail)
