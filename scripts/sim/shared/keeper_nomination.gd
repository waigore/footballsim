class_name KeeperNomination
extends RefCounted


static func pick(list: Array) -> Variant:
	var keeper: Variant = best_keeper(list)
	if keeper != null:
		return keeper
	return stand_in(list)


static func best_keeper(list: Array) -> Variant:
	var best: Variant = null
	for p in list:
		if p == null or not is_keeper(p) or out(p):
			continue
		if best == null or _by_ovr(p, best):
			best = p
	return best


static func stand_in(list: Array) -> Variant:
	var best: Variant = null
	for p in list:
		if p == null or is_keeper(p) or out(p):
			continue
		if best == null or better(p, best):
			best = p
	return best


static func better(a: Variant, b: Variant) -> bool:
	for key in ["def", "phy", "ovr"]:
		var mine := stat_of(a, key)
		var theirs := stat_of(b, key)
		if mine != theirs:
			return mine > theirs
	return number_of(a) < number_of(b)


static func is_keeper(p: Variant) -> bool:
	if p is Dictionary:
		return str((p as Dictionary).get("role", "")) == "GK"
	return str(p.role) == "GK"


static func out(p: Variant) -> bool:
	if p is Dictionary:
		return false
	if bool(p.sent_off) or bool(p.injured):
		return true
	return false


static func stat_of(p: Variant, key: String) -> int:
	if p is Dictionary:
		return int((p as Dictionary).get(key, 0))
	var attr: Dictionary = p.attr
	return int(attr.get(key, 0))


static func number_of(p: Variant) -> int:
	if p is Dictionary:
		return int((p as Dictionary).get("number", 0))
	return int(p.number)


static func _by_ovr(a: Variant, b: Variant) -> bool:
	var mine := stat_of(a, "ovr")
	var theirs := stat_of(b, "ovr")
	if mine != theirs:
		return mine > theirs
	return number_of(a) < number_of(b)
