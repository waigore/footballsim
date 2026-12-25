class_name CustomClubActions
extends RefCounted


static func find(rows: Array, path: String) -> Dictionary:
	for row in rows:
		if str((row as Dictionary).get("path", "")) == path:
			return row
	return {}


static func apply(draft: CustomClubDraft, rows: Array, id: String) -> bool:
	var colon := id.find(":")
	if colon < 0:
		return false
	return _apply(draft, rows, id.substr(0, colon), id.substr(colon + 1))


static func _apply(draft: CustomClubDraft, rows: Array, verb: String, arg: String) -> bool:
	if verb == "date":
		return CustomClubDatePicker.action(draft, arg)
	if draft.date_open:
		CustomClubDatePicker.commit_year(draft)
		CustomClubDatePicker.close(draft)
	if verb == "edit":
		draft.focus = "" if draft.focus == arg else arg
		return true
	draft.focus = ""
	if verb == "step":
		go(draft, int(arg))
	elif verb == "player":
		draft.player = -1 if draft.player == int(arg) else int(arg)
		draft.show_subs = false
	elif verb == "prev" or verb == "next":
		cycle(draft, find(rows, arg), 1 if verb == "next" else -1)
	elif verb == "dec" or verb == "inc":
		bump(draft, find(rows, arg), 1 if verb == "inc" else -1)
	elif verb == "pick":
		pick(draft, arg)
	elif verb == "act":
		return act(draft, arg)
	else:
		return false
	return true


static func go(draft: CustomClubDraft, index: int) -> void:
	if draft.date_open:
		CustomClubDatePicker.commit_year(draft)
		CustomClubDatePicker.close(draft)
	draft.step = clampi(index, 0, draft.steps().size() - 1)
	draft.focus = ""
	draft.player = -1
	draft.show_subs = false


static func cycle(draft: CustomClubDraft, row: Dictionary, delta: int) -> void:
	var choices: Array = row.get("choices", [])
	if choices.is_empty():
		return
	var at := choices.find(draft.text_of(str(row["path"])))
	var next: int = posmod(at + delta, choices.size()) if at >= 0 else \
		(0 if delta > 0 else choices.size() - 1)
	draft.write(str(row["path"]), choices[next])


static func bump(draft: CustomClubDraft, row: Dictionary, delta: int) -> void:
	if row.is_empty():
		return
	var path := str(row["path"])
	var now: int = int(draft.read(path)) if draft.read(path) != null else int(row["low"])
	draft.write(path, clampi(now + delta * int(row.get("step", 1)), int(row["low"]),
		int(row["high"])))


static func pick(draft: CustomClubDraft, arg: String) -> void:
	var eq := arg.find("=")
	if eq < 0:
		return
	var path := arg.substr(0, eq)
	var value := arg.substr(eq + 1)
	if path == "stature":
		if str(draft.club.get("stature", "")) == value:
			return
		draft.club["stature"] = value
		if draft.squad_customized:
			draft.squad_kept_notice = true
		else:
			draft.regenerate()
	else:
		draft.write(path, value)


static func track(draft: CustomClubDraft, row: Dictionary, unit: float) -> void:
	if row.is_empty():
		return
	var low := float(row.get("low", 0.0))
	var high := float(row.get("high", 1.0))
	var value := lerpf(low, high, clampf(unit, 0.0, 1.0))
	var path := str(row["path"])
	if path == "strength":
		return
	draft.write(path, snappedf(value, 0.01))


static func act(draft: CustomClubDraft, arg: String) -> bool:
	if arg.begins_with("style="):
		draft.apply_style(arg.substr(6))
	elif arg.begins_with("manager="):
		draft.apply_manager(arg.substr(8))
	elif arg.begins_with("lever="):
		draft.flip_lever(arg.substr(6))
	elif arg == "auto":
		draft.set_auto_colours(draft.club["colours"].has("dark"))
	elif arg == "regen":
		draft.reroll_seed()
	elif arg.begins_with("filter="):
		CustomClubSquadTable.set_filter(draft, arg.substr(7))
	elif arg.begins_with("sort="):
		CustomClubSquadTable.sort_by(draft, arg.substr(5))
	elif arg == "add":
		draft.add_player()
	elif arg == "remove":
		draft.remove_player(draft.player)
	elif arg == "close" or arg == "done":
		draft.player = -1
		draft.show_subs = false
	elif arg == "subs":
		draft.show_subs = not draft.show_subs
	else:
		return false
	return true
