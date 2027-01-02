class_name CustomClubPlayerOps
extends RefCounted


static func reset(draft: CustomClubDraft) -> void:
	draft.locks = CustomClubPlayerGen.default_locks()
	draft.display_name_custom = false


static func close(draft: CustomClubDraft) -> void:
	draft.player = -1
	draft.show_subs = false
	reset(draft)


static func locked(draft: CustomClubDraft, key: String) -> bool:
	return bool(draft.locks.get(key, false))


static func toggle(draft: CustomClubDraft, key: String) -> bool:
	if not CustomClubPlayerGen.is_lockable(key):
		return false
	draft.locks[key] = not bool(draft.locks.get(key, false))
	return true


static func randomize(draft: CustomClubDraft) -> bool:
	var players: Array = draft.club.get("players", []) \
		if draft.club.get("players") is Array else []
	if draft.player < 0 or draft.player >= players.size() \
			or not players[draft.player] is Dictionary:
		return false
	if CustomClubPlayerGen.all_locked(draft.locks):
		return false
	players[draft.player] = CustomClubPlayerGen.randomize(players[draft.player], draft.club,
		draft.player, draft.locks, randi())
	if not locked(draft, "name"):
		draft.display_name_custom = false
	draft.squad_customized = true
	return true


static func randomize_subs(draft: CustomClubDraft) -> bool:
	var players: Array = draft.club.get("players", []) \
		if draft.club.get("players") is Array else []
	if draft.player < 0 or draft.player >= players.size() \
			or not players[draft.player] is Dictionary:
		return false
	if CustomClubPlayerGen.subs_all_locked(draft.locks):
		return false
	players[draft.player] = CustomClubPlayerGen.randomize_sub_stats(players[draft.player],
		draft.club, draft.player, draft.locks, randi())
	draft.squad_customized = true
	return true
