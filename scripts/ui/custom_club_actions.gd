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
	if verb == "nation":
		return _nation(draft, arg)
	if draft.nation_open != "":
		draft.nation_open = ""
		draft.nation_query = ""
	if verb == "date":
		if arg == "toggle" and not draft.date_open:
			ColourPickerActions.close(draft)
		return CustomClubDatePickerActions.action(draft, arg)
	if verb == "colour":
		if arg.begins_with("toggle:") and draft.date_open:
			CustomClubDatePickerActions.commit_year(draft)
			CustomClubDatePickerActions.close(draft)
		return ColourPickerActions.action(draft, arg)
	if verb == "away":
		return _away_toggle(draft, arg)
	if draft.date_open:
		CustomClubDatePickerActions.commit_year(draft)
		CustomClubDatePickerActions.close(draft)
	if verb == "edit":
		draft.focus = "" if draft.focus == arg else arg
		return true
	draft.focus = ""
	if verb == "step":
		go(draft, int(arg))
	elif verb == "player":
		var next := -1 if draft.player == int(arg) else int(arg)
		if next != draft.player:
			CustomClubPlayerOps.reset(draft)
		draft.player = next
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


static func _away_toggle(draft: CustomClubDraft, arg: String) -> bool:
	var parts := arg.split(":")
	if parts.size() != 2 or str(parts[0]) != "toggle" or not str(parts[1]).is_valid_int():
		return false
	var index := int(str(parts[1]))
	var kits := CustomClubAwayKits.list(draft.club.get("colours", {}))
	if index < 0 or index >= kits.size():
		return false
	draft.away_open = -1 if draft.away_open == index else index
	ColourPickerActions.close(draft)
	draft.focus = ""
	return true


static func _nation(draft: CustomClubDraft, arg: String) -> bool:
	if arg == "close":
		draft.nation_open = ""
		draft.nation_query = ""
		return true
	if arg == "band":
		return draft.nation_open != ""
	if arg.begins_with("pick:"):
		if draft.nation_open == "":
			return false
		draft.write(draft.nation_open, arg.substr(5))
		draft.nation_open = ""
		draft.nation_query = ""
		return true
	if arg == "":
		return false
	var path := arg.substr(7) if arg.begins_with("toggle:") else arg
	if draft.nation_open == path:
		draft.nation_open = ""
		draft.nation_query = ""
		return true
	CustomClubDatePickerActions.commit_year(draft)
	CustomClubDatePickerActions.close(draft)
	ColourPickerActions.close(draft)
	draft.focus = ""
	draft.nation_open = path
	draft.nation_query = ""
	return true


static func go(draft: CustomClubDraft, index: int) -> void:
	if draft.date_open:
		CustomClubDatePickerActions.commit_year(draft)
		CustomClubDatePickerActions.close(draft)
	ColourPickerActions.close(draft)
	draft.nation_open = ""
	draft.nation_query = ""
	draft.away_open = -1
	draft.step = clampi(index, 0, draft.steps().size() - 1)
	draft.focus = ""
	draft.player = -1
	draft.show_subs = false
	CustomClubPlayerOps.reset(draft)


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
		if draft.academy_customized:
			draft.academy_kept_notice = true
		else:
			draft.club["academy"] = CustomClubStature.academy_defaults(value)
			draft.academy_kept_notice = false
			draft.academy_customized = false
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
		ColourPickerActions.close(draft)
		draft.set_auto_colours(draft.club["colours"].has("dark"))
	elif arg == "away_add":
		var added := CustomClubAwayKits.add(draft.club["colours"])
		if added < 0:
			return false
		draft.away_open = added
		ColourPickerActions.close(draft)
	elif arg.begins_with("away_remove:"):
		var remove_index := arg.substr(12)
		if not remove_index.is_valid_int() \
				or not CustomClubAwayKits.remove(draft.club["colours"], int(remove_index)):
			return false
		draft.away_open = -1
		ColourPickerActions.close(draft)
	elif arg.begins_with("away_up:"):
		var up_index := arg.substr(8)
		if not up_index.is_valid_int() \
				or not CustomClubAwayKits.move_up(draft.club["colours"], int(up_index)):
			return false
		draft.away_open = int(up_index) - 1
		ColourPickerActions.close(draft)
	elif arg.begins_with("away_done:"):
		draft.away_open = -1
		ColourPickerActions.close(draft)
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
	elif arg == "randomize":
		CustomClubPlayerOps.randomize(draft)
	elif arg == "randomize_subs":
		CustomClubPlayerOps.randomize_subs(draft)
	elif arg.begins_with("lock:"):
		if not CustomClubPlayerOps.toggle(draft, arg.substr(5)):
			return false
	elif arg == "close" or arg == "done":
		draft.player = -1
		draft.show_subs = false
		CustomClubPlayerOps.reset(draft)
	elif arg == "subs":
		draft.show_subs = not draft.show_subs
	else:
		return false
	return true
