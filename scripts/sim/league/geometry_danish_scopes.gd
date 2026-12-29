class_name GeometryDanishScopes
extends RefCounted


static func breaches() -> Array:
	var found: Array = []
	for cid in DanishSplit.META.keys():
		found.append_array(GeometrySplitBandScopes.two_band_breaches({"cid": str(cid),
			"after": DanishSplit.AFTER, "pre": DanishSplit.PRE, "band": DanishSplit.BAND,
			"rounds": DanishSplit.ROUNDS, "legs": 2,
			"name": str(DanishSplit.NAMES.get(str(cid), str(cid))),
			"labels": ["Championship Group", "Qualification Group"],
			"lock": DanishSplit.locked}))
	return found
