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
	var state := ClubLinkSeedRun.begin(save)
	while not ClubLinkSeedRun.step(state, -1):
		pass
	return state["result"]
