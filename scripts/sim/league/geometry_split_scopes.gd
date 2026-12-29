class_name GeometrySplitScopes
extends RefCounted


static func split_breaches() -> Array:
	var found: Array = []
	found.append_array(GeometryScotlandScopes.breaches())
	found.append_array(GeometryGreeceScopes.breaches())
	found.append_array(GeometryCzechScopes.breaches())
	found.append_array(GeometryAustriaScopes.breaches())
	found.append_array(GeometryKoreaScopes.split_breaches())
	found.append_array(GeometryDanishScopes.breaches())
	found.append_array(GeometrySwissScopes.split_breaches())
	return found
