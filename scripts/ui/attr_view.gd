class_name AttrView
extends RefCounted


const SIDES := ["SIMPLIFIED", "FULL"]

const GROUPS := AttrDefs.GROUPS

const KEEPER_GROUP := AttrDefs.KEEPER_GROUP

const LABELS := AttrDefs.LABELS

const FACE_KEYS := AttrDefs.FACE_KEYS
const FACE_HEADS := AttrDefs.FACE_HEADS
const FACE_TITLES := AttrDefs.FACE_TITLES

const GLOVE_KEYS := AttrDefs.GLOVE_KEYS
const GLOVE_TITLES := AttrDefs.GLOVE_TITLES

const TITLES := AttrDefs.TITLES


static func normalize(mode: String) -> String:
	return "FULL" if mode == "FULL" else "SIMPLIFIED"


static func band(value: int) -> String:
	if value >= 85:
		return "elite"
	if value >= 75:
		return "strong"
	if value >= 60:
		return "solid"
	return "weak"


static func delta(viewed: float, compared: float) -> int:
	return FCRatings.half_up(viewed) - FCRatings.half_up(compared)


static func delta_text(value: int) -> String:
	if value > 0:
		return "+%d" % value
	return str(value)


static func other(mode: String) -> String:
	return "SIMPLIFIED" if normalize(mode) == "FULL" else "FULL"


static func label(mode: String) -> String:
	return "%s VIEW" % normalize(mode)


static func next_label(mode: String) -> String:
	return "SHOW %s" % normalize(other(mode))


static func groups(role: String) -> Array:
	return AttrDefs.groups(role)


static func short(key: String) -> String:
	return AttrDefs.short(key)


static func title(key: String) -> String:
	return AttrDefs.title(key)


static func is_keeper(player: Dictionary) -> bool:
	return str(player.get("role", "")) == "GK"


static func face_values(player: Dictionary) -> Array:
	var out: Array = []
	if is_keeper(player):
		var glove: Dictionary = player.get("gk", {})
		for key in GLOVE_KEYS:
			out.append(int(glove.get(str(key), 0)))
		out.append(0)
		return out
	for key in FACE_KEYS:
		out.append(int(player.get(str(key), 0)))
	return out


static func face_bars(player: Dictionary, compared: Array = []) -> Array:
	var values := face_values(player)
	var titles: Array = GLOVE_TITLES if is_keeper(player) else FACE_TITLES
	var keys: Array = GLOVE_KEYS if is_keeper(player) else FACE_KEYS
	var out: Array = []
	for i in range(titles.size()):
		var raw := float(values[i])
		var meta := {"metric": str(keys[i]), "value": raw}
		if compared.size() == titles.size():
			var other := float(compared[i])
			meta["compared"] = other
			meta["delta"] = delta(raw, other)
		out.append([str(titles[i]), raw / 100.0, meta])
	return out


static func rows(role: String, subs: Dictionary, compared: Dictionary = {}) -> Array:
	var out: Array = []
	for group in groups(role):
		var cells: Array = []
		for key in group[1]:
			var metric := str(key)
			var value := float(int(subs.get(metric, 0)))
			var meta := {"metric": metric, "value": value}
			if not compared.is_empty():
				var other := float(int(compared.get(metric, 0)))
				meta["compared"] = other
				meta["delta"] = delta(value, other)
			cells.append([short(metric), str(int(value)), title(metric), meta])
		out.append({"title": str(group[0]), "cells": cells})
	return out


static func flat(role: String, subs: Dictionary) -> Array:
	"""Every sub-stat in reading order, as [short label, value, full title]."""
	var out: Array = []
	for group in groups(role):
		for key in group[1]:
			out.append([short(str(key)), str(int(subs.get(str(key), 0))), title(str(key))])
	return out


static func extras(player: Dictionary) -> Array:
	var info: Dictionary = player.get("extras", {})
	var out: Array = []
	if player.get("ratings_matched", false):
		out.append(["SOURCE", "SOFIFA"])
	else:
		out.append(["SOURCE", "SYNTHESIZED"])
	var potential := int(info.get("potential", 0))
	if potential > 0:
		out.append(["POTENTIAL", str(potential)])
	var weak := int(info.get("weak_foot", 0))
	if weak > 0:
		out.append(["WEAK FOOT", "%d/5" % weak])
	var moves := int(info.get("skill_moves", 0))
	if moves > 0:
		out.append(["SKILL MOVES", "%d/5" % moves])
	var rep := int(info.get("international_reputation", 0))
	if rep > 0:
		out.append(["INTL REP", "%d/5" % rep])
	return out
