class_name GeometryAustriaScopes
extends RefCounted


static func breaches() -> Array:
	return GeometrySplitBandScopes.two_band_breaches({"cid": AustrianSplit.ABL,
		"after": AustrianSplit.AFTER, "pre": AustrianSplit.PRE, "band": AustrianSplit.BAND,
		"rounds": AustrianSplit.ROUNDS, "legs": 2, "name": "Bundesliga",
		"labels": ["Championship Group", "Qualification Group"], "lock": AustrianSplit.locked})
