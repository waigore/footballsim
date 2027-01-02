class_name DevelopmentConstraints
extends ConstraintDomain


const DEFERRED := []
const SCOPES := ["tick", "promote", "world", "archetypes", "projection", "intake",
	"fast_dev"]
const DOMAIN := "development"

const ID_DETERMINISM := "C-DEV-01"
const ID_BOUNDS := "C-DEV-02"
const ID_CARD := "C-DEV-03"
const ID_SHAPE := "C-DEV-04"
const ID_ISOLATION := "C-DEV-05"
const ID_PROMOTION := "C-DEV-06"
const ID_INTAKE := "C-DEV-07"
const ID_ARCHETYPES := "C-DEV-08"
const ID_PROJECTION := "C-DEV-09"
const ID_AI_PROMOTION := "C-DEV-11"
const ID_FAST_DEV := "C-DEV-12"

const SUB_KEYS := [
	"acceleration", "sprint_speed", "agility", "balance", "stamina", "strength", "jumping",
	"finishing", "shot_power", "long_shots", "volleys", "penalties", "dribbling", "ball_control",
	"short_passing", "long_passing", "crossing", "curve", "fk_accuracy", "vision",
	"marking_awareness", "standing_tackle", "sliding_tackle", "interceptions",
	"heading_accuracy", "aggression", "positioning", "reactions", "composure",
	"gk_diving", "gk_handling", "gk_kicking", "gk_positioning", "gk_reflexes",
]

static var assert_on_breach := false


static func scan(scope: String, ctx: Dictionary = {}) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	if scope == "archetypes":
		return _finish(scope, DevelopmentArchetypeScopes.archetypes(ctx))
	if scope == "projection":
		return _finish(scope, DevelopmentProjectionScopes.projection(ctx))
	if scope == "fast_dev":
		return _finish(scope, DevelopmentFastScopes.fast(ctx))
	if not PLDatabase.table_exists("player_development"):
		return _finish(scope, [])
	var found: Array = []
	if scope == "tick":
		var month := str(ctx.get("month", ""))
		found.append_array(DevelopmentTickScopes.bounds(month))
		found.append_array(DevelopmentTickScopes.cards(month))
		found.append_array(DevelopmentTickScopes.determinism(ctx))
	elif scope == "promote":
		found.append_array(DevelopmentPromotionScopes.promotions(ctx))
	elif scope == "intake":
		found.append_array(DevelopmentIntakeScopes.intake(ctx))
	else:
		found.append_array(DevelopmentWorldScopes.shapes())
		found.append_array(DevelopmentWorldScopes.isolations())
		found.append_array(DevelopmentWorldScopes.intakes())
		found.append_array(DevelopmentWorldScopes.promotion_shapes())
		found.append_array(DevelopmentArchetypeScopes.archetypes({}))
		found.append_array(DevelopmentProjectionScopes.projection({}))
		found.append_array(DevelopmentIntakeScopes.intake({}))
		found.append_array(DevelopmentFastScopes.fast({}))
	return _finish(scope, found)


static func registry_counts() -> Dictionary:
	return ConstraintRegistry.counts(DOMAIN)


static func checked_ids() -> Array:
	return [ID_DETERMINISM, ID_BOUNDS, ID_CARD, ID_SHAPE, ID_ISOLATION, ID_PROMOTION,
		ID_INTAKE, ID_ARCHETYPES, ID_PROJECTION, DevelopmentIntakeScopes.ID_INTAKE_CALIBRATION,
		ID_AI_PROMOTION, ID_FAST_DEV]


static func _finish(scope: String, found: Array) -> Dictionary:
	return finish(DOMAIN, scope, found, assert_on_breach)
