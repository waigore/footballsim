class_name PulseConstraints
extends ConstraintDomain


const DEFERRED := []
const SCOPES := ["bands", "cards"]
const DOMAIN := "pulse"

const ID_BANDS := "C-PULSE-01"
const ID_DETERMINISM := "C-PULSE-02"
const ID_TRUTH := "C-PULSE-03"

const MIN_GAMES := 6
const BAND_ORDER := {"secure": 0, "scrutiny": 1, "under_pressure": 2, "on_the_brink": 3}
const URGENCY_ORDER := {"critical": 0, "high": 1, "watch": 2}
const FAMILY_ORDER := {"hot_seat": 0, "club": 1, "player": 2}
const SOURCES := ["league_fixture", "player_form", "match_event", "job_news",
	"season_penalty", "club_finance", "club_seat", "player_development_history"]

static var assert_on_breach := false


static func scan(scope: String, _ctx: Dictionary = {}) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	if PLDatabase.get_db() == null or LeagueSave.current == null:
		return _finish(scope, [])
	var save := LeagueSave.current
	save.ensure_open()
	var found: Array = []
	if scope == "bands":
		found = _band_breaches(save)
	elif scope == "cards":
		found = _card_breaches(save)
	return _finish(scope, found)


static func _band_breaches(save: LeagueSave) -> Array:
	var found: Array = []
	var observed := WorldPulse.bands(save)
	var seats := _seat_map()
	var clubs := _club_ids(save)
	var pressures := JobExitLaw.pressures(clubs)
	var played := _played_map()
	var date := str(save.current_date())
	for raw in clubs:
		var club_id := str(raw)
		var seat: Dictionary = seats.get(club_id, {})
		var row: Dictionary = played.get(club_id, {})
		var expected := _expected_band(seat, float(pressures.get(club_id, 0.0)),
			int(row.get("played", 0)), date)
		var info: Dictionary = observed.get(club_id, {})
		var got := str(info.get("band", ""))
		if got != expected:
			found.append(breach(ID_BANDS, "%s band %s != %s" % [club_id, got, expected]))
		var single := WorldPulse.band_of(save, club_id)
		if str(single.get("band", "")) != got:
			found.append(breach(ID_BANDS, "%s single band read disagreed" % club_id))
		var state := str(seat.get("state", ""))
		if state != "seated" and got != "":
			found.append(breach(ID_BANDS, "%s vacant seat carries band %s" % [club_id, got]))
	found.append_array(_grid_breaches())
	return found


static func _seat_map() -> Dictionary:
	var out := {}
	if not PLDatabase.table_exists("club_seat"):
		return out
	for row in PLDatabase.rows("SELECT * FROM club_seat;"):
		out[str(row.get("club_id", ""))] = row
	return out


static func _played_map() -> Dictionary:
	var out := {}
	if not PLDatabase.table_exists("league_table"):
		return out
	for row in PLDatabase.rows("SELECT club_id, played FROM league_table;"):
		out[str(row.get("club_id", ""))] = row
	return out


static func _club_ids(save: LeagueSave) -> Array:
	var comps: Array = []
	for raw in save.actives:
		comps.append(str(raw))
	var rows := PLDatabase.select_in("SELECT id FROM club WHERE", "competition_id", comps,
		" AND stub = 0 ORDER BY id;")
	var out: Array = []
	for row in rows:
		out.append(str(row.get("id", "")))
	return out


static func _expected_band(seat: Dictionary, pressure: float, played: int,
		date: String) -> String:
	if seat.is_empty() or str(seat.get("state", "")) != "seated":
		return ""
	if played < MIN_GAMES or JobExitLaw.honeymoon(seat, date):
		return "secure"
	var patience := float(seat.get("board_patience", 0.5))
	var chance := clampf((pressure - (patience - 0.40)) * 0.20, 0.0, 0.20)
	if chance >= 0.20 - 0.000001 or pressure > 0.75:
		return "on_the_brink"
	if chance > 0.10 + 0.000001:
		return "under_pressure"
	if chance > 0.000001:
		return "scrutiny"
	return "secure"


static func _grid_breaches() -> Array:
	var found: Array = []
	var seat := {"state": "seated", "appointed_on": "2000-01-01", "board_patience": 0.5}
	var date := "2026-12-17"
	var b_step := 35
	while b_step <= 95:
		var patience := float(b_step) / 100.0
		seat["board_patience"] = patience
		var p_step := 0
		var previous := 0
		while p_step <= 30:
			var pressure := float(p_step) * 0.05
			var want := _expected_band(seat, pressure, 10, date)
			var want_order := int(BAND_ORDER.get(want, 0))
			if int(BAND_ORDER.get(JobPressure.band(pressure, patience, 10), -1)) \
					!= want_order:
				found.append(breach(ID_BANDS,
					"band helper disagreed at pressure %.2f patience %.2f" % [
						pressure, patience]))
			if want_order < previous:
				found.append(breach(ID_BANDS,
					"band fell at pressure %.2f patience %.2f" % [pressure, patience]))
			previous = want_order
			p_step += 1
		if b_step > 35:
			var probe := float(b_step - 5) / 100.0
			var lower := int(BAND_ORDER.get(_expected_band(
				{"state": "seated", "appointed_on": "2000-01-01", "board_patience": probe},
				0.6, 10, date), 0))
			var higher := int(BAND_ORDER.get(_expected_band(seat, 0.6, 10, date), 0))
			if higher > lower:
				found.append(breach(ID_BANDS,
					"band rose with patience at patience %.2f" % patience))
		b_step += 5
	return found


static func _card_breaches(save: LeagueSave) -> Array:
	var found: Array = []
	var before_write := PLDatabase.write_stamp
	var before_epoch := PLDatabase.db_epoch
	WorldPulse.clear_cache()
	var first := WorldPulse.snapshot(save)
	WorldPulse.clear_cache()
	var second := WorldPulse.snapshot(save)
	if JSON.stringify(first) != JSON.stringify(second):
		found.append(breach(ID_DETERMINISM, "two cold reads returned different data"))
	found.append_array(_rank_breaches(first))
	found.append_array(PulseTruth.breaches(save, first))
	if PLDatabase.write_stamp != before_write:
		found.append(breach(ID_TRUTH, "the detector wrote %d row(s)" % [
			PLDatabase.write_stamp - before_write]))
	if PLDatabase.db_epoch != before_epoch:
		found.append(breach(ID_TRUTH, "the detector changed the schema epoch"))
	return found


static func _rank_breaches(snap: Dictionary) -> Array:
	var found: Array = []
	var arcs: Array = snap.get("arcs", [])
	var seen := {}
	for i in range(arcs.size()):
		var arc: Dictionary = arcs[i]
		var family := str(arc.get("family", ""))
		var entity := str(arc.get("player_id", "")) if family == "player" \
			else str(arc.get("club_id", ""))
		var key := "%s|%s" % [family, entity]
		if seen.has(key):
			found.append(breach(ID_DETERMINISM, "two %s arcs for %s" % [family, entity]))
		seen[key] = true
		if i > 0 and _rank_cmp(arcs[i - 1] as Dictionary, arc) > 0:
			found.append(breach(ID_DETERMINISM,
				"ranking out of order at %s" % str(arc.get("arc_key", ""))))
	return found


static func _rank_cmp(left: Dictionary, right: Dictionary) -> int:
	var urgencies := [int(URGENCY_ORDER.get(str(left.get("urgency", "watch")), 2)),
		int(URGENCY_ORDER.get(str(right.get("urgency", "watch")), 2))]
	if urgencies[0] != urgencies[1]:
		return -1 if urgencies[0] < urgencies[1] else 1
	var families := [int(FAMILY_ORDER.get(str(left.get("family", "player")), 2)),
		int(FAMILY_ORDER.get(str(right.get("family", "player")), 2))]
	if families[0] != families[1]:
		return -1 if families[0] < families[1] else 1
	var ranks := [int(left.get("severity_rank", 0)), int(right.get("severity_rank", 0))]
	if ranks[0] != ranks[1]:
		return -1 if ranks[0] > ranks[1] else 1
	var club_a := str(left.get("club_id", ""))
	var club_b := str(right.get("club_id", ""))
	if club_a != club_b:
		return -1 if club_a < club_b else 1
	var key_a := str(left.get("arc_key", ""))
	var key_b := str(right.get("arc_key", ""))
	if key_a == key_b:
		return 0
	return -1 if key_a < key_b else 1




static func registry_counts() -> Dictionary:
	return ConstraintRegistry.counts("pulse")


static func checked_ids() -> Array:
	return [ID_BANDS, ID_DETERMINISM, ID_TRUTH]


static func _finish(scope: String, found: Array) -> Dictionary:
	return finish(DOMAIN, scope, found, assert_on_breach)
