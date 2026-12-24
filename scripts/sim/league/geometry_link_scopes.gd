class_name GeometryLinkScopes
extends RefCounted


const DIRECT := "direct"
const LADDER := "ladder"
const TIE := "tie"


static func link_breaches(active_leagues: Array) -> Array:
	var found := chain_breaches(LeaguePyramidLinks.chains(), LeaguePyramidLinks.unresolved())
	for pair in LeagueTiers.pairs(active_leagues):
		var top := str((pair as Array)[0])
		var bottom := str((pair as Array)[1])
		found.append_array(path_breaches(top, bottom, LeagueRules.read(top),
			LeagueRules.read(bottom)))
	return found


static func chain_breaches(chains_by: Dictionary, refused: Array) -> Array:
	var found: Array = []
	var seen := {}
	for key in chains_by.keys():
		var chain: Array = chains_by[key]
		if chain.is_empty():
			found.append(_breach("the %s chain holds no tier" % str(key)))
		for cid in chain:
			if seen.has(str(cid)):
				found.append(_breach("%s sits in both the %s and %s chains"
					% [str(cid), str(seen[str(cid)]), str(key)]))
			seen[str(cid)] = str(key)
	for link in refused:
		found.append(_breach("%s's %s link was refused: %s" % [
			str((link as Dictionary).get("competition_id", "")),
			str((link as Dictionary).get("mode", "")),
			str((link as Dictionary).get("reason", ""))]))
	return found


static func settle_path(top: String, bottom: String, top_rules: Dictionary,
		bottom_rules: Dictionary) -> String:
	if LeagueDirectSwap.swaps(top_rules, bottom_rules):
		return DIRECT
	if not LeagueDirectSwap.DIRECT_FORMATS.has(str(bottom_rules.get("playoff_format", ""))):
		return LADDER
	if top == LeagueRelegation.TOP and bottom == LeagueRelegation.SECOND:
		return TIE
	return ""


static func path_breaches(top: String, bottom: String, top_rules: Dictionary,
		bottom_rules: Dictionary) -> Array:
	if settle_path(top, bottom, top_rules, bottom_rules) != "":
		return []
	return [_breach("%s and %s have no settle path between them" % [top, bottom])]


static func _breach(detail: String) -> Dictionary:
	return SeasonGeometryConstraints.breach(SeasonGeometryConstraints.ID_PYRAMID_LINKS, detail)
