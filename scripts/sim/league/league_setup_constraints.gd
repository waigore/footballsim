class_name LeagueSetupConstraints
extends ConstraintDomain


const DEFERRED := []
const SCOPES := ["league_setup", "season_start", "catchup", "continental", "custom_club",
	"custom_competition", "save_isolation", "detail_switch"]
const DOMAIN := "league_setup"

const ID_REGION := "C-SETUP-01"
const ID_FLOOR := "C-SETUP-02"
const ID_CUPS := "C-SETUP-03"
const ID_START := "C-SETUP-04"
const ID_CONTINENTAL := "C-SETUP-05"
const ID_CUSTOM := "C-SETUP-06"
const ID_STATURE := "C-SETUP-07"
const ID_PLACEMENT := "C-SETUP-08"
const ID_EXCISION := "C-SETUP-09"
const ID_LOAD := "C-SETUP-10"
const ID_COMPETITION := "C-SETUP-11"
const ID_ISOLATION := "C-SETUP-12"
const ID_DYNAMIC := "C-SETUP-13"
const ID_COMPETITION_LOAD := "C-SETUP-14"
const ID_PLAYER_GEN := "C-SETUP-15"
const ID_START_ALIGN := "C-SETUP-16"
const ID_NOTE := "C-SETUP-17"
const ID_CATCHUP := "C-SETUP-18"
const ID_DETAIL := "C-SETUP-19"

static var assert_on_breach := false


static func scan(scope: String, ctx: Dictionary = {}) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	var found: Array = []
	found.append_array(LeagueSetupPayloadScopes.regions(LeagueRegions.regions()))
	found.append_array(LeagueSetupPayloadScopes.payload(ctx))
	found.append_array(LeagueSetupPayloadScopes.season_start(ctx))
	found.append_array(LeagueSetupPayloadScopes.season_alignment(ctx))
	found.append_array(LeagueSetupPayloadScopes.midseason_notes(ctx))
	found.append_array(LeagueSetupPayloadScopes.catchup(ctx))
	found.append_array(LeagueSetupPayloadScopes.continental(ctx))
	found.append_array(LeagueSetupCustomScopes.custom_clubs(ctx.get("custom_clubs", [])))
	found.append_array(LeagueSetupCustomScopes.statures(ctx))
	found.append_array(LeagueSetupCustomScopes.placements(ctx.get("placement_cases", [])))
	found.append_array(LeagueSetupCustomScopes.excision(ctx.get("excision", {})))
	var loads: Array = (ctx.get("load_cases", []) as Array).duplicate()
	if ctx.get("competition_load_cases") is Array:
		loads.append_array(ctx["competition_load_cases"])
	found.append_array(LeagueSetupLoadScopes.load_cases(loads))
	found.append_array(LeagueSetupCustomScopes.custom_competitions(
		ctx.get("custom_competitions", []), ctx.get("custom_club_ids", {})))
	found.append_array(LeagueSetupCustomScopes.single_player_gen(
		ctx.get("single_player_gen", [])))
	found.append_array(LeagueSetupLoadScopes.dynamic_cases(ctx))
	found.append_array(LeagueSetupDetailScopes.cases(ctx.get("detail_cases", [])))
	found.append_array(LeagueSetupLoadScopes.save_isolation(ctx))
	return _finish(scope, found)


static func registry_counts() -> Dictionary:
	return ConstraintRegistry.counts("league_setup")


static func checked_ids() -> Array:
	return [ID_REGION, ID_FLOOR, ID_CUPS, ID_START, ID_CONTINENTAL, ID_CUSTOM,
		ID_STATURE, ID_PLACEMENT, ID_EXCISION, ID_LOAD, ID_COMPETITION, ID_ISOLATION, ID_DYNAMIC,
		ID_COMPETITION_LOAD, ID_PLAYER_GEN, ID_START_ALIGN, ID_NOTE, ID_CATCHUP, ID_DETAIL]


static func _finish(scope: String, found: Array) -> Dictionary:
	return finish_unique(DOMAIN, scope, ConstraintBreaches.unique(found), assert_on_breach,
		registry_counts(), false)
