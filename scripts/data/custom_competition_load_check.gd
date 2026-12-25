class_name CustomCompetitionLoadCheck
extends RefCounted


const META_KEY := "custom_competitions"
const CLEAN := "clean"
const BLOCKED := "blocked"
const DRIFT := "drift"
const SPEC := {"meta": META_KEY, "id": "custom_competition_id", "doc": "competition",
	"name": "competition_name", "noun": "competition"}


static func run(save: LeagueSave) -> Dictionary:
	var spec := SPEC.duplicate()
	spec["read"] = func(id): return CustomCompetitionStore.read(str(id))
	return CustomClubLoadCheck.run_kind(save, spec)


static func remember(save: LeagueSave, names: Array) -> void:
	CustomClubLoadCheck.remember_kind("competition", save, names)


static func drift_for(save: LeagueSave) -> Array:
	return CustomClubLoadCheck.drift_for_kind("competition", save)


static func dismiss(save: LeagueSave) -> void:
	CustomClubLoadCheck.dismiss_kind("competition", save)


static func entries(save: LeagueSave) -> Array:
	return CustomClubLoadCheck.entries_kind(save, META_KEY)


static func judge(entry: Dictionary, read: Dictionary) -> String:
	return CustomClubLoadCheck.judge_kind(entry, read, "custom_competition_id", "competition")


static func reason(read: Dictionary) -> String:
	return CustomClubLoadCheck.reason(read)


static func message(blocked: Array) -> String:
	return CustomClubLoadCheck.message_kind(blocked, "competition_name", "competition")


static func drift_notice(names: Array) -> String:
	return CustomClubLoadCheck.drift_notice_kind(names, "competition")
