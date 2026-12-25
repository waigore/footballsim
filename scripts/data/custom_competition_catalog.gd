class_name CustomCompetitionCatalog
extends RefCounted


const PREFIX := "custom:"


static func internal_id(ref: String) -> String:
	var own := CustomCompetitionSchema.custom_id(ref)
	if own == "":
		own = ref
	return CustomCompetitionSchema.ref_for(own)


static func custom_id(ref: String) -> String:
	return CustomCompetitionSchema.custom_id(ref)


static func is_custom(ref: String) -> bool:
	if ref.begins_with(PREFIX):
		return true
	return CustomCompetitionStore.path_for(ref) != "" \
		and FileAccess.file_exists(CustomCompetitionStore.path_for(ref))


static func referencing(id: String) -> Array:
	var own := custom_id(id) if id != "" else ""
	var wanted := own if own != "" else id
	return LeagueSaveCatalog.referencing_competition(wanted)


static func save_names_using(id: String) -> Array:
	return referencing(id)


static func installed_entries(save: LeagueSave) -> Array:
	return CustomCompetitionLoadCheck.entries(save)


static func installed_ids(save: LeagueSave) -> Array:
	var out: Array = []
	for raw in installed_entries(save):
		if raw is Dictionary and str((raw as Dictionary).get("custom_competition_id", "")) != "":
			out.append(str((raw as Dictionary)["custom_competition_id"]))
	return out


static func installed_club_ids(save: LeagueSave) -> Array:
	var out: Array = []
	for raw in installed_entries(save):
		if not raw is Dictionary:
			continue
		for club_id in ((raw as Dictionary).get("club_ids", []) as Array):
			out.append(str(club_id))
	return out
