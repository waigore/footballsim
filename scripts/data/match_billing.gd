class_name MatchBilling
extends RefCounted


const FRIENDLY := "FRIENDLY"

const FRIENDLY_CAPTION := "FRIENDLY · SINGLE MATCH"


var competition_id := ""

var short_name := ""
var full_name := ""

var matchday := 0
var friendly := true
var season_friendly := false


var stage := ""
var leg := 0
var legs := 0
var round_name := ""
var round_text := ""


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
	var fixture_cid := str(fixture.get("competition_id", ""))
	if fixture_cid != "" \
			and PLRepository.shared().competition_kind(fixture_cid) == "friendly":
		_bind_season_friendly(home_id, fixture, away_id)
		return
	friendly = false
	season_friendly = false
	competition_id = str(club.get("competition", ""))
	short_name = str(club.get("competition_short", competition_id))
	full_name = str(club.get("competition_name", short_name))
	matchday = maxi(int(fixture.get("matchday", 1)), 1)
	stage = str(fixture.get("stage", ""))
	leg = int(fixture.get("leg", 0))
	legs = 0
	round_name = ""
	round_text = ""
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
	var continental := CompetitionRules.is_continental(competition_id)
	if continental and stage == CompetitionRules.LEAGUE_STAGE:
		return
	if continental:
		var uefa := CompetitionRules.round_rule(competition_id, stage)
		legs = int(uefa.get("legs", 0))
		round_name = CompetitionRules.badge(stage)
		round_text = str(uefa.get("name", "")).to_lower()
		if round_text == "":
			round_text = round_name.to_lower()
		return
	var cup := CompetitionRules.round_rule(competition_id, stage)
	legs = int(cup.get("legs", 1))
	round_name = str(cup.get("name", stage)).to_upper()
	round_text = str(cup.get("name", stage)).to_lower()


func bind_friendly(home_id: String = "", away_id: String = "") -> void:
	friendly = true
	season_friendly = false
	competition_id = ""
	short_name = ""
	full_name = ""
	matchday = 0
	stage = ""
	leg = 0
	legs = 0
	round_name = ""
	round_text = ""
	home_short = str(TeamData.get_team(home_id).get("competition_short", ""))
	away_short = str(TeamData.get_team(away_id).get("competition_short", ""))


func _bind_season_friendly(home_id: String, fixture: Dictionary, away_id: String) -> void:
	friendly = true
	season_friendly = true
	competition_id = str(fixture.get("competition_id", ""))
	var comp := PLRepository.shared().competition(competition_id)
	short_name = str(comp.get("short_name", comp.get("name", competition_id)))
	full_name = str(comp.get("name", short_name))
	matchday = 0
	stage = str(fixture.get("stage", ""))
	leg = int(fixture.get("leg", 1))
	legs = 1
	round_name = ""
	round_text = ""
	if stage != "":
		var round_rule := CompetitionRules.round_rule(competition_id, stage)
		round_name = str(round_rule.get("name", stage)).to_upper()
		round_text = str(round_rule.get("name", stage)).to_lower()
	home_short = str(TeamData.get_team(home_id).get("competition_short", ""))
	away_short = str(TeamData.get_team(away_id).get("competition_short", "")) \
		if away_id != "" else ""


func chrome_name() -> String:
	if friendly:
		if season_friendly and short_name != "":
			return short_name
		return FRIENDLY
	return short_name


func prose_name() -> String:
	if friendly:
		if season_friendly and full_name != "":
			return "the " + full_name
		return "a friendly"
	return "the " + full_name


func caption() -> String:
	if season_friendly:
		if stage != "" and round_name != "":
			return "%s · %s" % [chrome_name(), round_label()]
		return chrome_name()
	if not friendly:
		return "%s · %s" % [short_name, round_label()]
	if home_short != "" and away_short != "" and home_short != away_short:
		return "FRIENDLY · %s v %s" % [home_short, away_short]
	return FRIENDLY_CAPTION


static func matchday_label(matchday: int) -> String:
	return "GW %d" % matchday


func round_label() -> String:
	if season_friendly:
		if round_name == "":
			return ""
		if leg > 0 and legs > 1:
			return "%s · %s LEG" % [round_name, _ordinal(leg)]
		return round_name
	if friendly:
		return ""
	if round_name == "":
		return matchday_label(matchday)
	if leg > 0 and legs > 1:
		return "%s · %s LEG" % [round_name, _ordinal(leg)]
	return round_name


func round_prose() -> String:
	if round_text == "":
		return ""
	if leg > 0 and legs > 1:
		return "%s, %s leg" % [round_text, _ordinal(leg).to_lower()]
	return round_text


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
