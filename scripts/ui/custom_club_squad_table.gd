class_name CustomClubSquadTable
extends RefCounted

const CHIPS := ["ALL", "GK", "DEF", "MID", "FWD"]
const SORTS := ["#", "PLAYER", "POS", "OVR", "AGE"]
const SORT_DEFAULT_DESC := {"#": false, "PLAYER": false, "POS": false, "OVR": true,
	"AGE": false}
const GROUP_RANK := {"GK": 0, "DEF": 1, "MID": 2, "FWD": 3}


static func rows(draft: CustomClubDraft) -> Array:
	var club := draft.club
	var players: Array = club.get("players", []) if club.get("players") is Array else []
	var stature := str(club.get("stature", ""))
	var strength := CustomClubStature.strength(stature)
	var keepers := CustomClubPlayers.keeper_count(club)
	var average := CustomClubPlayers.average_ovr(club)
	var summary := "Target %d (%s) · %d players · %d GK · Avg %d OVR" % [strength,
		CustomClubStature.label(stature), players.size(), keepers, average]
	var compact := "Target %d (%s) · %d · %d GK · %d" % [strength,
		CustomClubStature.label(stature), players.size(), keepers, average]
	var out: Array = [{"kind": "summary", "value": summary, "compact": compact, "pin": true}]
	var actions: Array = [{"id": "act:regen", "label": "REGENERATE"}]
	if players.size() < CustomClubPlayers.MAX_PLAYERS:
		actions.append({"id": "act:add", "label": "+ ADD PLAYER"})
	out.append({"kind": "actions_row", "options": actions, "pin": true})
	for line in draft.errors_for(4):
		out.append({"kind": "note", "tone": &"danger", "label": str(line), "pin": true})
	if draft.squad_customized:
		out.append({"kind": "note", "tone": &"dim", "pin": true,
			"label": "Custom edits active — REGENERATE replaces all 24 players at %s strength (%d)."
				% [CustomClubStature.label(stature), strength]})
	var chips: Array = []
	for chip in CHIPS:
		chips.append({"id": "act:filter=" + str(chip), "label": str(chip),
			"chosen": draft.squad_filter == str(chip)})
	out.append({"kind": "filter_row", "options": chips, "pin": true})
	out.append({"kind": "column_header", "columns": header_columns(draft), "pin": true})
	var indices := visible_indices(draft)
	if indices.is_empty():
		var msg: String = "No players in this squad." if draft.squad_filter == "ALL" \
			else "No %s players in this squad." % draft.squad_filter
		out.append({"kind": "note", "tone": &"dim", "label": msg})
	for index in indices:
		var row: Dictionary = players[index] if players[index] is Dictionary else {}
		out.append({"kind": "player_row", "id": "player:%d" % int(index),
			"chosen": draft.player == int(index), "cells": cells(row)})
	return out


static func header_columns(draft: CustomClubDraft) -> Array:
	var out: Array = []
	for key in SORTS:
		var state := str(key)
		var arrow := ""
		if draft.squad_sort == state:
			arrow = " ▼" if draft.squad_desc else " ▲"
		out.append({"key": state, "id": "act:sort=" + state, "label": state + arrow,
			"active": draft.squad_sort == state})
	return out


static func columns(wide: float) -> Array:
	var width := maxf(wide, 220.0)
	var extra := width - 44.0 * 5.0
	var widths := [44.0, 44.0 + extra * 0.50, 44.0 + extra * 0.15,
		44.0 + extra * 0.15, 44.0 + extra * 0.20]
	var keys := ["#", "PLAYER", "POS", "OVR", "AGE"]
	var out: Array = []
	var x := 0.0
	for i in range(keys.size()):
		out.append({"key": keys[i], "x": x, "w": float(widths[i])})
		x += float(widths[i])
	return out


static func cells(row: Dictionary) -> Array:
	return [CustomClubDraft.shown(row.get("number")), str(row.get("name", "")),
		str(row.get("role", "")), CustomClubDraft.shown(row.get("ovr")),
		CustomClubDraft.shown(row.get("age"))]


static func chip_for_role(role: String) -> String:
	var group := MarketNeeds.group_of(role)
	return "FWD" if group == "ATT" else group


static func visible_indices(draft: CustomClubDraft) -> Array:
	var players: Array = draft.club.get("players", []) \
		if draft.club.get("players") is Array else []
	var out: Array = []
	for i in range(players.size()):
		if not players[i] is Dictionary:
			continue
		var role := str((players[i] as Dictionary).get("role", ""))
		if draft.squad_filter == "ALL" or chip_for_role(role) == draft.squad_filter:
			out.append(i)
	if draft.squad_sort == "" or not SORTS.has(draft.squad_sort):
		return out
	var key := draft.squad_sort
	var desc := draft.squad_desc
	out.sort_custom(func(a: int, b: int) -> bool:
		var cmp := CustomClubSquadTable.compare(players, key, a, b)
		if cmp == 0:
			return a < b
		return cmp > 0 if desc else cmp < 0)
	return out


static func compare(players: Array, key: String, a: int, b: int) -> int:
	var ra: Dictionary = players[a] if players[a] is Dictionary else {}
	var rb: Dictionary = players[b] if players[b] is Dictionary else {}
	match key:
		"#":
			return _cmp_int(int(ra.get("number", 0)), int(rb.get("number", 0)))
		"PLAYER":
			return _cmp_text(str(ra.get("name", "")).to_lower(),
				str(rb.get("name", "")).to_lower())
		"POS":
			var pa := _pos_key(str(ra.get("role", "")))
			var pb := _pos_key(str(rb.get("role", "")))
			if int(pa[0]) != int(pb[0]):
				return -1 if int(pa[0]) < int(pb[0]) else 1
			return _cmp_int(int(pa[1]), int(pb[1]))
		"OVR":
			return _cmp_int(int(ra.get("ovr", 0)), int(rb.get("ovr", 0)))
		"AGE":
			return _cmp_int(int(ra.get("age", 0)), int(rb.get("age", 0)))
	return 0


static func set_filter(draft: CustomClubDraft, chip: String) -> void:
	if CHIPS.has(chip):
		draft.squad_filter = chip


static func sort_by(draft: CustomClubDraft, key: String) -> void:
	if not SORTS.has(key):
		return
	if draft.squad_sort == key:
		draft.squad_desc = not draft.squad_desc
		return
	draft.squad_sort = key
	draft.squad_desc = bool(SORT_DEFAULT_DESC.get(key, false))


static func _pos_key(role: String) -> Array:
	var rank := int(GROUP_RANK.get(chip_for_role(role), 9))
	var order := Formations.CANONICAL_ROLES.find(role)
	return [rank, order if order >= 0 else 99]


static func _cmp_int(a: int, b: int) -> int:
	if a < b:
		return -1
	return 1 if a > b else 0


static func _cmp_text(a: String, b: String) -> int:
	if a < b:
		return -1
	return 1 if a > b else 0
