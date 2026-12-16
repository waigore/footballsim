extends GdToolsTest

var club_ids: Array = []
var club_data: Dictionary = {}

func before_all() -> void:
	club_ids = TeamData.team_ids()
	for id in club_ids:
		club_data[str(id)] = TeamData.get_team(str(id))



const CLUBS := 20

func test_every_club_has_a_full_squad() -> void:
	for competition_id in ["PL", "LL"]:
		var ids: Array = TeamData.team_ids(competition_id)
		assert_eq(ids.size(), CLUBS, "%s does not hold twenty clubs" % competition_id)
		var names := {}
		for id in ids:
			var team: Dictionary = TeamData.get_team(id)
			assert_false(team.is_empty(), "%s resolves to no squad" % id)
			assert_false(str(team["name"]) == "", "%s has no club name" % id)
			assert_false(str(team["short"]) == "", "%s has no short name" % id)
			assert_false(str(team["manager"]) == "", "%s has no manager" % id)
			assert_eq(str(team["competition_id"]), competition_id,
				"%s is filed under the wrong competition" % id)
			names[str(team["name"])] = true
			assert_eq((team["starters"] as Array).size(), 11, "%s does not field eleven starters" % id)
			assert_gte((team["bench"] as Array).size(), 7, "%s bench is too short to make five changes" % id)
			assert_true(Formations.FORMATIONS.has(str(team["formation"])), "%s lines up in an unknown formation" % id)
		assert_eq(names.size(), CLUBS, "%s has two clubs sharing a name" % competition_id)

func test_starters_cover_every_role_in_their_formation() -> void:
	for id in TeamData.team_ids():
		var team: Dictionary = TeamData.get_team(id)
		var formation := str(team["formation"])
		var jobs := Formations.jobs(formation)
		var played := {}
		for pd in team["starters"]:
			var role := str(pd["role"])
			assert_true(jobs.has(role), "%s starts a %s its shape has no shirt for" % [id, role])
			var slot: Vector2 = Formations.formation_slot(team, role)
			assert_between(slot.x, 0.0, 1.0, "%s %s slot x is off the pitch" % [id, role])
			assert_between(slot.y, 0.0, 1.0, "%s %s slot y is off the pitch" % [id, role])
			played[role] = int(played.get(role, 0)) + 1
		assert_eq(played.size(), jobs.size(), "%s does not field one player per shirt" % id)
		assert_true(played.has("GK"), "%s starts without a keeper" % id)

func test_formation_slots_are_inside_the_pitch_for_every_shape() -> void:
	for formation in Formations.FORMATIONS.keys():
		var shirts: Array = Formations.shirts(formation)
		assert_eq(shirts.size(), 11, "%s does not place eleven players" % formation)
		for shirt in shirts:
			var slot: Vector2 = shirt["pos"]
			assert_between(slot.x, 0.0, 1.0, "%s %s slot x is off the pitch" % [formation, shirt["job"]])
			assert_between(slot.y, 0.0, 1.0, "%s %s slot y is off the pitch" % [formation, shirt["job"]])

func test_the_catalogue_holds_the_agreed_twelve_shapes() -> void:
	var want := [
		"4-2-3-1", "4-3-3", "4-4-2", "4-1-4-1", "3-5-2", "5-3-2",
		"3-4-2-1", "3-4-3", "3-4-1-2", "4-2-2-2", "4-3-2-1", "4-3-1-2",
	]
	assert_eq(Formations.FORMATIONS.size(), want.size(), "the catalogue is not the closed v1 list")
	for id in want:
		assert_true(Formations.is_catalogue(str(id)), "%s is missing from the catalogue" % id)

func test_every_shape_fills_from_one_squad_with_distinct_bodies() -> void:
	var team: Dictionary = TeamData.get_team("ENG-MUN1")
	var base := str(team["formation"])
	for formation in Formations.FORMATIONS.keys():
		team["formation"] = formation
		var xi := LineupPick.pick(team)
		assert_eq(xi.size(), 11, "%s does not fill eleven shirts from the squad" % formation)
		var ids := {}
		var seats := {}
		for p in xi:
			var id := str(p["id"])
			assert_false(ids.has(id), "%s fielded %s twice" % [formation, id])
			ids[id] = true
			var shirt := int(p["shirt"])
			assert_between(shirt, 1, 11, "%s carries an off-pitch shirt index" % formation)
			assert_false(seats.has(shirt), "%s seated two bodies in shirt %d" % [formation, shirt])
			seats[shirt] = true
	team["formation"] = base

func test_the_label_table_maps_every_common_alias() -> void:
	var aliases := {
		"4-2-3-1": "4-2-3-1", "4-3-3 False 9": "4-3-3", "4-4-2 classic": "4-4-2",
		"3-5-2 flat": "3-5-2", "4-2-3-1 wide": "4-2-3-1", "4-1-4-1 attacking": "4-1-4-1",
	}
	for raw in aliases.keys():
		assert_eq(Formations.map_label(str(raw)), str(aliases[raw]),
			"%s did not map into the catalogue" % raw)
	assert_true(Formations.is_catalogue(Formations.map_label("4-5-1")),
		"an unlisted but well-formed label did not take a nearest shape")
	assert_eq(Formations.map_label("NONSENSE"), Formations.DEFAULT_FORMATION,
		"an unreadable label did not fall back to the default shape")

func test_unknown_formation_falls_back_to_the_default_shape() -> void:
	var fallback: Array = Formations.shirts("9-9-9")
	assert_eq(fallback.size(), 11, "an unknown formation does not fall back to a legal shape")
	assert_eq(fallback, Formations.FORMATIONS[Formations.DEFAULT_FORMATION], "the fallback is not the default shape")

func test_bench_roles_fall_back_to_a_sensible_line() -> void:


	var cb: Vector2 = Formations.formation_slot_for("4-2-3-1", "CB")
	var cdm: Vector2 = Formations.formation_slot_for("4-2-3-1", "CDM")
	var cm: Vector2 = Formations.formation_slot_for("4-2-3-1", "CM")
	var st: Vector2 = Formations.formation_slot_for("4-2-3-1", "ST")
	var gk: Vector2 = Formations.formation_slot_for("4-2-3-1", "GK")
	assert_lt(cb.x, cdm.x, "the centre-back fallback stands ahead of the holding mid")
	assert_lt(cdm.x, cm.x, "the holding mid fallback stands ahead of the centre-mid")
	assert_lt(cm.x, st.x, "the centre-mid fallback stands ahead of the striker")
	assert_lt(gk.x, cb.x, "the keeper fallback does not stand deepest")
	for role in ["CB", "CDM", "CM", "LM", "RM", "LW", "RW", "CAM", "ST", "GK"]:
		var slot: Vector2 = Formations.formation_slot_for("4-2-3-1", role)
		assert_between(slot.x, 0.0, 1.0, "%s fallback x is off the pitch" % role)
		assert_between(slot.y, 0.0, 1.0, "%s fallback y is off the pitch" % role)
	var unknown: Vector2 = Formations.formation_slot_for("4-2-3-1", "SWEEPER")
	assert_between(unknown.x, 0.0, 1.0, "an unknown role has no fallback slot")
	assert_between(unknown.y, 0.0, 1.0, "an unknown role has no fallback slot")

func test_named_slot_wins_over_the_fallback() -> void:
	var slot: Vector2 = Formations.formation_slot_for("4-2-3-1", "ST")
	assert_eq(slot, Formations.role_slot("4-2-3-1", "ST"),
		"a formation's own slot was ignored in favour of the fallback")

func test_other_club_is_the_fixture_opponent() -> void:
	assert_eq(TestSquad.other("ENG-MUN1"), "ENG-MCI1", "Manchester United's opponent is not City")
	assert_eq(TestSquad.other("ENG-MCI1"), "ENG-MUN1", "Manchester City's opponent is not United")
	assert_true(TeamData.team_ids().has(TestSquad.other("ENG-MUN1")), "the opponent is not in the league")

func test_incomplete_profile_is_rejected() -> void:
	assert_false(ManagerData.has_full_profile({}), "an empty profile reads as complete")
	var partial: Dictionary = ManagerData.DEFAULT.duplicate(true)
	partial.erase("patience")
	assert_false(ManagerData.has_full_profile(partial), "a profile missing a lever reads as complete")
	assert_true(ManagerData.has_full_profile(ManagerData.profile("ENG-MUN1")),
		"a real club profile does not read as complete")

func test_trait_line_reads_off_the_profile() -> void:
	for id in TeamData.team_ids():
		var line: String = ManagerData.trait_line(id)
		assert_false(line == "", "%s has no trait line for the overlay" % id)
		assert_eq(line, str(ManagerData.profile(id)["trait"]), "%s trait line drifted from its profile" % id)

func _sides(home_id: String, away_id: String) -> Array:
	return [
		{"id": home_id, "data": club_data[home_id]},
		{"id": away_id, "data": club_data[away_id]},
	]

func _shirt(sides: Array, t: int) -> Color:
	var kit: Dictionary = sides[t].get("kit", {})
	if kit.has("shirt"):
		return kit["shirt"]
	return sides[t]["data"]["color"]

func test_no_fixture_clashes() -> void:
	for a in club_ids:
		var home_shirt: Color = club_data[str(a)]["color"]
		for b in club_ids:
			if a == b:
				continue
			var away_shirt: Color = club_data[str(b)]["color"]
			if not Kits.clash(home_shirt, away_shirt):
				continue
			var sides := _sides(str(a), str(b))
			Kits.assign(sides)
			assert_false(Kits.clash(_shirt(sides, 0), _shirt(sides, 1)),
				"%s v %s both wear %s" % [a, b, _shirt(sides, 0).to_html(false)])

func test_home_keeps_first_choice() -> void:
	var eng := MatchEngine.new(1, "ENG-ARS1", "ENG-NFO1")
	assert_eq(eng.kit_color(0), eng.teams[0]["data"]["color"], "home side changed kit")

func test_visitors_change_when_shirts_clash() -> void:
	var eng := MatchEngine.new(1, "ENG-ARS1", "ENG-NFO1")
	assert_ne(eng.kit_color(1), eng.teams[1]["data"]["color"], "Forest kept a red shirt at Arsenal")
	assert_false(Kits.clash(eng.kit_color(0), eng.kit_color(1)), "change kit still clashes")

func test_ink_contrast() -> void:
	assert_lt(Kits.ink(Color.WHITE).get_luminance(), 0.3, "ink on white is not dark")
	assert_gt(Kits.ink(Color.BLACK).get_luminance(), 0.7, "ink on black is not light")
