class_name MatchMarking
extends RefCounted


const ZONAL := 26.0
const MAN := 30.0


static func band(style: Dictionary) -> float:
	var marking := style.get("marking", "zonal")
	var out := MAN if str(marking) == "man" else ZONAL
	if MarkingConstraints.enabled:
		MarkingConstraints.audit("band", {"marking": marking, "band": out})
	return out
