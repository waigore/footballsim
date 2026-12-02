class_name MatchPhaseEnd
extends RefCounted


const ID_SENDOFF := "C-PHASE-06"
const ID_FLOOR := "C-PHASE-12"
const ID_AWARD := "C-PHASE-13"


static func sent_off_ids(engine: MatchEngine) -> Array:
	var sent: Array = []
	for p in engine.players:
		if bool(p.sent_off):
			sent.append(int(p.id))
	return sent


static func sentoff(prev: Dictionary, engine: MatchEngine) -> Array:
	return sentoff_checks(prev.get("sent_off", []), sent_off_ids(engine), int(engine.ball.owner_id))


static func sentoff_checks(prev_off: Array, current_off: Array, ball_owner: int) -> Array:
	var found: Array = []
	for raw in prev_off:
		if not current_off.has(int(raw)):
			found.append(MatchPhaseConstraints.breach(ID_SENDOFF,
				"a sent-off player (%d) returned to the match" % int(raw)))
	for raw in current_off:
		if int(raw) == ball_owner:
			found.append(MatchPhaseConstraints.breach(ID_SENDOFF,
				"a sent-off player (%d) held the ball" % int(raw)))
	return found


static func floor_check(on_pitch: Array, abandoned: bool, phase: String) -> Array:
	var short: bool = MatchFloor.any_short(int(on_pitch[0]), int(on_pitch[1]))
	if short and not abandoned:
		return [MatchPhaseConstraints.breach(ID_FLOOR,
			"a side is short of seven (%d v %d) but the match plays on"
			% [int(on_pitch[0]), int(on_pitch[1])])]
	if abandoned and phase != "full_time":
		return [MatchPhaseConstraints.breach(ID_FLOOR,
			"an abandoned match sits in phase %s" % phase)]
	return []


static func award_check(counts: Array, live: Array, final: Array, reason: String,
		abandoned: bool) -> Array:
	if not abandoned or reason == MatchFloor.REASON_BOTH:
		return []
	var offender := MatchFloor.offender(counts)
	if offender < 0:
		return []
	var expected := MatchFloor.award(live, offender)
	if int(final[0]) != int(expected[0]) or int(final[1]) != int(expected[1]):
		return [MatchPhaseConstraints.breach(ID_AWARD, "an abandoned %d-%d was written %d-%d"
			% [int(live[0]), int(live[1]), int(final[0]), int(final[1])])]
	return []
