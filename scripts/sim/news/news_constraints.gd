class_name NewsConstraints
extends ConstraintDomain


const DEFERRED := []
const SCOPES := ["store", "copy", "gate"]
const DOMAIN := "news"

const ID_STORE := "C-NHUB-01"
const ID_IMMUTABLE := "C-NHUB-02"
const ID_RETENTION := "C-NHUB-03"
const ID_FOLLOWED := "C-NHUB-04"
const ID_COPY := "C-NHUB-05"
const ID_TEXT := "C-NHUB-06"
const ID_SAGA := "C-NHUB-07"
const ID_GATE_STOP := "C-NHUB-08"
const ID_GATE_VIEW := "C-NHUB-09"
const BOTH_SIDES := ["signed", "forced", "war_resolved", "loan", "loan_converted",
	"failed", "blocked", "war_blocked", "war_collapsed", "link_affiliation_formed",
	"link_affiliation_ended", "link_pact_formed", "link_pact_ended"]

static var assert_on_breach := false


static func scan(scope: String, ctx: Dictionary = {}) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	if not NewsStore.available():
		return finish(DOMAIN, scope, [], assert_on_breach)
	var found: Array = []
	if scope == "copy":
		found.append_array(NewsConstraintCopy.find())
	elif scope == "gate":
		found.append_array(NewsConstraintStore.gate(ctx))
	else:
		found.append_array(NewsConstraintStore.find())
	return finish(DOMAIN, scope, found, assert_on_breach)


static func _bad_text(text: String) -> bool:
	if text.strip_edges() == "":
		return true
	for token in ["<null>", "null", "None", "  ", " ,", "..", "{", "}", "_"]:
		if text.find(token) >= 0:
			return true
	return false
