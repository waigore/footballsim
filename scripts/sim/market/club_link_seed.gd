class_name ClubLinkSeed
extends RefCounted


const PATH := "res://data/club_links.json"
const META_KEY := "club_links_seeded"


static func specs() -> Array:
	if not FileAccess.file_exists(PATH):
		return []
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not parsed is Dictionary:
		return []
	var links: Variant = (parsed as Dictionary).get("links", [])
	return links if links is Array else []


static func ensure(save: LeagueSave) -> Dictionary:
	if save == null or not save.ensure_open() or not ClubLinks.available():
		return {"ok": false, "reason": "no_save", "links": 0}
	if str(save.meta.get(META_KEY, "")) == "1":
		return {"ok": true, "skipped": true, "links": 0}
	var date := save.current_date()
	var written := 0
	for raw in specs():
		var spec: Dictionary = raw
		var fields := {}
		for key in ClubLinks.FIELDS:
			if spec.has(key):
				fields[key] = spec[key]
		fields["group_name"] = str(spec.get("group", ""))
		var out := ClubLinks.forge(str(spec.get("parent", "")), str(spec.get("feeder", "")),
			str(spec.get("kind", "")), fields, date, "seed")
		if bool(out.get("ok", false)):
			written += 1
	save.put_meta(META_KEY, "1")
	return {"ok": true, "skipped": false, "links": written}
