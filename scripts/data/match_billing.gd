class_name MatchBilling
extends RefCounted


const FRIENDLY := "FRIENDLY"

const FRIENDLY_CAPTION := "FRIENDLY · SINGLE MATCH"


var competition_id := ""

var short_name := ""
var full_name := ""

var matchday := 0
var friendly := true


var stage := ""
var leg := 0
var legs := 0


var home_short := ""
var away_short := ""


func bind_fixture(home_id: String, fixture: Dictionary, away_id: String = "") -> void:
	if fixture.is_empty():
		bind_friendly(home_id, away_id)
		return
	var club := TeamData.get_team(home_id)
	if club.is_empty():
		bind_friendly(home_id, away_id)
		return
	friendly = false
	competition_id = str(club.get("competition", ""))
	short_name = str(club.get("competition_short", competition_id))
	full_name = str(club.get("competition_name", short_name))
	matchday = maxi(int(fixture.get("matchday", 1)), 1)
	stage = str(fixture.get("stage", ""))
	leg = int(fixture.get("leg", 0))
	legs = 0
	if stage != "":
		_bind_tie(fixture)
	home_short = short_name
	away_short = ""


func _bind_tie(fixture: Dictionary) -> void:
	var cid := str(fixture.get("competition_id", ""))
	if cid != "":
		var comp := PLRepository.shared().competition(cid)
		if not comp.is_empty():
			competition_id = cid
			short_name = str(comp.get("short_name", comp.get("name", cid)))
			full_name = str(comp.get("name", short_name))
	if LeagueUefa.is_continental(competition_id):
		legs = int(LeagueUefa.round_rule(competition_id, stage).get("legs", 0))
	else:
		legs = int(LeagueCup.round_rule(competition_id, stage).get("legs", 1))


func bind_friendly(home_id: String = "", away_id: String = "") -> void:
	friendly = true
	competition_id = ""
	short_name = ""
	full_name = ""
	matchday = 0
	stage = ""
	leg = 0
	legs = 0
	home_short = str(TeamData.get_team(home_id).get("competition_short", ""))
	away_short = str(TeamData.get_team(away_id).get("competition_short", ""))


func chrome_name() -> String:
	return FRIENDLY if friendly else short_name


func prose_name() -> String:
	return "a friendly" if friendly else "the " + full_name


func caption() -> String:
	if not friendly:
		var round := round_label()
		if round != "":
			return "%s · %s" % [short_name, round]
		return "%s · MATCHDAY %d" % [short_name, matchday]
	if home_short != "" and away_short != "" and home_short != away_short:
		return "FRIENDLY · %s v %s" % [home_short, away_short]
	return FRIENDLY_CAPTION


func round_label() -> String:
	var name := _round_name()
	if name == "":
		return ""
	if leg > 0 and legs > 1:
		return "%s · %s LEG" % [name, _ordinal(leg)]
	return name


func round_prose() -> String:
	var name := _round_prose_name()
	if name == "":
		return ""
	if leg > 0 and legs > 1:
		return "%s, %s leg" % [name, _ordinal(leg).to_lower()]
	return name


func _round_prose_name() -> String:
	if stage == "":
		return ""
	if LeagueUefa.is_continental(competition_id):
		if stage == LeagueUefa.LEAGUE_STAGE:
			return ""
		var rule := LeagueUefa.round_rule(competition_id, stage)
		if not rule.is_empty() and str(rule.get("name", "")) != "":
			return str(rule["name"]).to_lower()
		return LeagueEurope.badge(stage)
	var cup := LeagueCup.round_rule(competition_id, stage)
	if not cup.is_empty() and str(cup.get("name", "")) != "":
		return str(cup["name"]).to_lower()
	return stage


func _round_name() -> String:
	if stage == "":
		return ""
	if LeagueUefa.is_continental(competition_id):
		if stage == LeagueUefa.LEAGUE_STAGE:
			return ""
		return LeagueEurope.badge(stage)
	return str(LeagueCup.round_rule(competition_id, stage).get("name", stage)).to_upper()


static func _ordinal(n: int) -> String:
	var suffix := "TH"
	if n % 100 < 11 or n % 100 > 13:
		match n % 10:
			1:
				suffix = "ST"
			2:
				suffix = "ND"
			3:
				suffix = "RD"
	return "%d%s" % [n, suffix]


static func bind_scene(scene, home_id: String, fixture: Dictionary,
		away_id: String = "") -> MatchBilling:
	var binding = scene.get("billing") if scene != null else null
	if binding is MatchBilling:
		(binding as MatchBilling).bind_fixture(home_id, fixture, away_id)
		return binding as MatchBilling


	var made := MatchBilling.new()
	made.bind_fixture(home_id, fixture, away_id)
	return made


static func league_watch(scene: Variant) -> bool:
	var binding = scene.get("billing") if scene != null else null
	return binding is MatchBilling and not (binding as MatchBilling).friendly
