class_name GoalHighlight
extends RefCounted

const CODEC := "goal-highlight"
const VERSION := 4
const MIN_VERSION := 2

const FPS := 12
const PITCH_L := 105.0
const PITCH_W := 68.0
const OFFICIAL_MARGIN := 3.0


static func seed_for(save_seed: int, fixture_id: String, goal_index: int) -> int:
	var h := 0
	for i in range(fixture_id.length()):
		h = int((h * 31 + fixture_id.unicode_at(i)) % 2147483647)
	return int((save_seed % 2147483647) * 7 + h * 13 + goal_index * 977 + 1009) % 2147483647


static func commentary(goal: Dictionary, seed: int) -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var score: Array = goal.get("score_after", [0, 0])
	var scoring_home := str(goal.get("club_id", "")) == str(goal.get("home", ""))
	var club := str(goal.get("club_short", ""))
	var opp := str(goal.get("opp_short", ""))
	return Commentary.goal(
		rng,
		str(goal.get("player_name", "Unknown")),
		str(goal.get("assist_name", "")),
		bool(goal.get("own_goal", false)),
		club,
		club if scoring_home else opp,
		opp if scoring_home else club,
		int(score[0]),
		int(score[1]),
		int(goal.get("minute", 0)),
		bool(goal.get("penalty", false))
	)


static func request_of(goal: Dictionary) -> Dictionary:
	return {
		"fixture_id": str(goal.get("fixture_id", "")),
		"goal_index": int(goal.get("goal_index", 0)),
		"minute": int(goal.get("minute", 1)),
		"home": str(goal.get("home", "")),
		"away": str(goal.get("away", "")),
		"club_id": str(goal.get("club_id", goal.get("home", ""))),
		"scorer_id": str(goal.get("player_id", goal.get("scorer_id", ""))),
		"scorer_name": str(goal.get("player_name", goal.get("scorer_name", ""))),
		"assist_id": str(goal.get("assist_id", "")),
		"assist_name": str(goal.get("assist_name", "")),
		"penalty": bool(goal.get("penalty", false)),
		"own_goal": bool(goal.get("own_goal", false)),
		"score_after":
		[
			int((goal.get("score_after", [0, 0]) as Array)[0]),
			int((goal.get("score_after", [0, 0]) as Array)[1])
		],
	}


static func build(goal: Dictionary, sides: Dictionary, seed: int) -> Dictionary:
	var run := GoalClipBuild.play(request_of(goal), sides, seed)
	return assemble(goal, sides, seed, run)


static func assemble(goal: Dictionary, sides: Dictionary, seed: int, run: Dictionary) -> Dictionary:
	var home := str(goal.get("home", ""))
	var away := str(goal.get("away", ""))
	var club := str(goal.get("club_id", home))
	var score: Array = goal.get("score_after", [0, 0])
	return {
		"codec": CODEC,
		"version": VERSION,
		"seed": seed,
		"fixture_id": str(goal.get("fixture_id", "")),
		"home": home,
		"away": away,
		"goal_index": int(goal.get("goal_index", 0)),
		"minute": int(goal.get("minute", 1)),
		"club_id": club,
		"scorer": str(goal.get("player_name", "")),
		"scorer_id": str(goal.get("player_id", "")),
		"assist": str(goal.get("assist_name", "")),
		"assist_id": str(goal.get("assist_id", "")),
		"commentary": str(goal.get("commentary", "")),
		"source": str(goal.get("source", "auto")),
		"own_goal": bool(goal.get("own_goal", false)),
		"score": [int(score[0]), int(score[1])],
		"sides": sides,
		"keys": run.get("keys", []),
		"frames": run.get("frames", []),
		"goal": run.get("goal", {}),
		"intent": run.get("intent", {}),
	}


static func from_snapshots(snaps: Array, meta: Dictionary) -> Dictionary:
	if snaps.is_empty():
		return {}
	var keys: Array = []
	for pd in snaps[0].get("players", []):
		keys.append(str(pd.get("key", "")))
	var start := float(snaps[0].get("clock", 0.0))
	var before: Array = snaps[0].get("score", [0, 0])
	var frames: Array = []
	for snap in snaps:
		var flat: Array = []
		for pd in snap.get("players", []):
			var pos: Vector2 = pd.get("pos", Vector2.ZERO)
			flat.append(snappedf(pos.x, 0.01))
			flat.append(snappedf(pos.y, 0.01))
		var ball: Dictionary = snap.get("ball", {})
		var bp: Vector2 = ball.get("place_pos", ball.get("pos", Vector2.ZERO))
		var bz := float(ball.get("place_z", ball.get("z", 0.0)))
		var ba := clampf(float(ball.get("alpha", 1.0)), 0.0, 1.0)
		var official: Dictionary = snap.get("referee", {})
		var rpos: Vector2 = official.get("pos", Vector2(52.5, 24.0))
		var rfacing: Vector2 = official.get("facing", Vector2.RIGHT)
		var score: Array = snap.get("score", before)
		(
			frames
			. append(
				{
					"t": snappedf(float(snap.get("clock", 0.0)) - start, 0.01),
					"c": snappedf(float(snap.get("clock", 0.0)), 0.01),
					"s": [int(score[0]), int(score[1])],
					"g":
					1 if int(score[0]) + int(score[1]) > int(before[0]) + int(before[1]) else 0,
					"b":
					[
						snappedf(bp.x, 0.01),
						snappedf(bp.y, 0.01),
						snappedf(bz, 0.01),
						snappedf(ba, 0.01)
					],
					"p": flat,
					"r":
					[
						snappedf(rpos.x, 0.01),
						snappedf(rpos.y, 0.01),
						snappedf(rfacing.x, 0.01),
						snappedf(rfacing.y, 0.01)
					],
				}
			)
		)
	var score_after: Array = meta.get("score_after", snaps[snaps.size() - 1].get("score", before))
	return {
		"codec": CODEC,
		"version": VERSION,
		"seed": int(meta.get("seed", 0)),
		"fixture_id": str(meta.get("fixture_id", "")),
		"home": str(meta.get("home", "")),
		"away": str(meta.get("away", "")),
		"goal_index": int(meta.get("goal_index", 0)),
		"minute": int(meta.get("minute", 0)),
		"club_id": str(meta.get("club_id", "")),
		"scorer": str(meta.get("scorer_name", "")),
		"scorer_id": str(meta.get("scorer_id", "")),
		"assist": str(meta.get("assist_name", "")),
		"assist_id": str(meta.get("assist_id", "")),
		"commentary": str(meta.get("commentary", "")),
		"source": "watch",
		"score": [int(score_after[0]), int(score_after[1])],
		"sides": (meta.get("sides", {}) as Dictionary).duplicate(true),
		"keys": keys,
		"frames": frames,
		"goal": (meta.get("goal", {}) as Dictionary).duplicate(true),
	}


static func pack(clip: Dictionary) -> PackedByteArray:
	var raw := JSON.stringify(clip).to_utf8_buffer()
	var body := raw.compress(FileAccess.COMPRESSION_GZIP)
	var out := PackedByteArray()
	out.resize(4)
	out.encode_u32(0, raw.size())
	out.append_array(body)
	return out


static func unpack(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < 5:
		return {}
	var size := bytes.decode_u32(0)
	var raw := (bytes.slice(4)).decompress(size, FileAccess.COMPRESSION_GZIP)
	if raw.size() != size:
		return {}
	var parsed = JSON.parse_string(raw.get_string_from_utf8())
	if not parsed is Dictionary:
		return {}
	var version := int(parsed.get("version", 0))
	if version < MIN_VERSION or version > VERSION or str(parsed.get("codec", "")) != CODEC:
		return {}
	if not parsed.get("frames", []) is Array or (parsed["frames"] as Array).is_empty():
		return {}
	return parsed


static func player_at(frame: Dictionary, index: int) -> Vector2:
	var flat: Array = frame.get("p", [])
	var at := index * 2
	if at + 1 >= flat.size():
		return Vector2.ZERO
	return Vector2(float(flat[at]), float(flat[at + 1]))


static func ball_at(frame: Dictionary) -> Vector3:
	var b: Array = frame.get("b", [0.0, 0.0, 0.0])
	if b.size() < 3:
		return Vector3.ZERO
	return Vector3(float(b[0]), float(b[1]), float(b[2]))


static func ball_alpha(frame: Dictionary) -> float:
	var b: Array = frame.get("b", [0.0, 0.0, 0.0])
	if b.size() < 4:
		return 1.0
	return clampf(float(b[3]), 0.0, 1.0)


static func official_at(frame: Dictionary) -> Vector2:
	var r: Array = frame.get("r", [])
	if r.size() < 2:
		return Vector2(-1.0, -1.0)
	return Vector2(float(r[0]), float(r[1]))


static func official_on_pitch(frame: Dictionary) -> bool:
	var at := official_at(frame)
	return (
		at.x >= OFFICIAL_MARGIN
		and at.x <= PITCH_L - OFFICIAL_MARGIN
		and at.y >= OFFICIAL_MARGIN
		and at.y <= PITCH_W - OFFICIAL_MARGIN
	)


static func referee_at(frame: Dictionary) -> Array:
	return frame.get("r", [])


static func blend(a: Dictionary, b: Dictionary, alpha: float) -> Dictionary:
	var k := clampf(alpha, 0.0, 1.0)
	var ba := ball_at(a)
	var bb := ball_at(b)
	var oa := ball_alpha(a)
	var ob := ball_alpha(b)
	var ball_pos: Vector3
	if oa <= 0.0001 and ob <= 0.0001:
		ball_pos = ba
	elif oa <= 0.0001:
		ball_pos = bb
	elif ob <= 0.0001:
		ball_pos = ba
	else:
		ball_pos = Vector3(lerpf(ba.x, bb.x, k), lerpf(ba.y, bb.y, k),
			lerpf(ba.z, bb.z, k))
	var out: Array = []
	var pa: Array = a.get("p", [])
	var pb: Array = b.get("p", [])
	for i in range(mini(pa.size(), pb.size())):
		out.append(lerpf(float(pa[i]), float(pb[i]), k))
	var blended := {
		"b": [ball_pos.x, ball_pos.y, ball_pos.z, lerpf(oa, ob, k)],
		"p": out,
	}
	var ra: Array = a.get("r", [])
	var rb: Array = b.get("r", [])
	if ra.size() >= 2 and rb.size() >= 2:
		var official := [lerpf(float(ra[0]), float(rb[0]), k), lerpf(float(ra[1]), float(rb[1]), k)]
		if ra.size() >= 4 and rb.size() >= 4:
			official.append(lerpf(float(ra[2]), float(rb[2]), k))
			official.append(lerpf(float(ra[3]), float(rb[3]), k))
		blended["r"] = official
	return blended
