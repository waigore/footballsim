class_name ConmebolAccessConstraints
extends ConstraintDomain


const DEFERRED := []
const SCOPES := ["access", "composition", "pots", "recopa", "reserve", "determinism",
	"projection", "prizes", "live"]
const DOMAIN := "conmebol-access"

const ID_PLACES := "C-CONM-01"
const ID_LIB := "C-CONM-02"
const ID_SUD := "C-CONM-03"
const ID_POTS := "C-CONM-04"
const ID_RECOPA := "C-CONM-05"
const ID_RESERVE := "C-CONM-06"
const ID_DETERMINISM := "C-CONM-07"
const ID_PROJECTION := "C-CONM-08"
const ID_PRIZES := "C-CONM-09"
const ID_LIVE := "C-CONM-10"

const BASE_ACCESS := {"BRA": [7, 6], "ARG": [6, 6],
	"BOL": [4, 4], "CHI": [4, 4], "COL": [4, 4], "ECU": [4, 4],
	"PAR": [4, 4], "PER": [4, 4], "URU": [4, 4], "VEN": [4, 4]}

const LIB_STAGES := {"F1": 6, "F2": 16, "F3": 8, "GS": 32, "R16": 16}
const SUD_STAGES := {"F1": 32, "GS": 32, "KOPO": 16, "R16": 16}

static var assert_on_breach := true


static func scan(scope: String, ctx: Dictionary = {}) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	var found: Array = []
	match scope:
		"access":
			found.append_array(ConmebolAccessFieldScopes.access(ctx))
		"composition":
			found.append_array(ConmebolAccessFieldScopes.composition(ctx))
		"pots":
			found.append_array(ConmebolAccessDrawScopes.pots(ctx))
		"recopa":
			found.append_array(ConmebolAccessDrawScopes.recopa(ctx))
		"reserve":
			found.append_array(ConmebolAccessFieldScopes.reserve(ctx))
		"determinism":
			found.append_array(ConmebolAccessDrawScopes.determinism(ctx))
		"projection":
			found.append_array(ConmebolAccessSeasonScopes.projection(ctx))
		"prizes":
			found.append_array(ConmebolAccessSeasonScopes.prizes(ctx))
		"live":
			found.append_array(ConmebolAccessSeasonScopes.live(ctx))
	return _finish(scope, found)


static func checked_ids() -> Array:
	return SCOPES.map(func(scope: String) -> String:
		match scope:
			"access":
				return ID_PLACES
			"pots":
				return ID_POTS
			"recopa":
				return ID_RECOPA
			"reserve":
				return ID_RESERVE
			"determinism":
				return ID_DETERMINISM
			"projection":
				return ID_PROJECTION
			"prizes":
				return ID_PRIZES
			"live":
				return ID_LIVE
		return ID_LIB)


static func context(_save: LeagueSave = null, _played_season: int = 0) -> Dictionary:
	return {}


static func _finish(scope: String, found: Array) -> Dictionary:
	return finish(DOMAIN, scope, found, assert_on_breach)
