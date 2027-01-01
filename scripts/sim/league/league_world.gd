class_name LeagueWorld
extends RefCounted


static func shipped_leagues() -> Array:
	var out: Array = []
	for raw in LeaguePyramidLinks.shipped():
		var cid := str(raw)
		if LeaguePyramidLinks.is_shipped(cid):
			out.append(cid)
	return out


static func replaced_ids(docs: Array) -> Dictionary:
	var out := {}
	for raw in docs:
		if not raw is Dictionary:
			continue
		var doc: Variant = (raw as Dictionary).get("doc", null)
		if not doc is Dictionary:
			continue
		var link: Variant = (doc as Dictionary).get("link", {})
		if not link is Dictionary:
			continue
		if str((link as Dictionary).get("mode", "")) != "replace_tier":
			continue
		var target := str((link as Dictionary).get("replaces", ""))
		if target != "":
			out[target] = true
	return out


static func resolve(full_shipped: Array, docs: Array = []) -> Dictionary:
	var replaced := replaced_ids(docs)
	var wanted: Array = []
	var extras: Array = []
	for raw in full_shipped:
		var cid := str(raw)
		if replaced.has(cid):
			continue
		if LeaguePyramidLinks.is_shipped(cid):
			if not wanted.has(cid):
				wanted.append(cid)
		elif not extras.has(cid):
			extras.append(cid)
	var closed := {}
	for raw in LeagueTiers.close_up(wanted):
		var cid := str(raw)
		if LeaguePyramidLinks.is_shipped(cid) and not replaced.has(cid):
			closed[cid] = true
	var full: Array = []
	var fast: Array = []
	for cid in shipped_leagues():
		if replaced.has(cid):
			continue
		if closed.has(cid):
			full.append(cid)
		else:
			fast.append(cid)
	full.append_array(extras)
	return {"full": full, "fast": fast, "world": full + fast, "replaced": replaced}
