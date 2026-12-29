class_name SeasonMidseasonSampler
extends RefCounted


const ATT_K := 0.78
const HOME_XG := 1.35
const AWAY_XG := 1.16
const RHO := 0.10
const MAX_GOALS := 9


static func sample(state: Dictionary, fixture_id: String, home: String, away: String) -> Vector2i:
	var cache: SeasonMidseasonCache = state["cache"]
	var ha_v: Variant = cache.attrs.get(home)
	var aa_v: Variant = cache.attrs.get(away)
	var comp: String = str((ha_v as Array)[9]) if ha_v is Array and not (ha_v as Array).is_empty() \
		else ""
	if not ha_v is Array or not aa_v is Array or (ha_v as Array).is_empty() \
			or (aa_v as Array).is_empty() or not cache.means.has(comp):
		var seed: int = int(state.get("season_seed", 0)) + absi(fixture_id.hash())
		var home_xi := cache.xi(home)
		var away_xi := cache.xi(away)
		var mods := PoissonModel.with_short_handicap({}, home_xi.size(), away_xi.size())
		return PoissonModel.new(seed, home, away, "clear", mods, {}, home_xi,
			away_xi).sample()
	var ha: Array = ha_v
	var aa: Array = aa_v
	var h: Vector2 = ha[8]
	var a: Vector2 = aa[8]
	var m: Vector2 = cache.means[comp]
	var ex_h: float = (ATT_K * ((h.x - m.x) + (m.y - a.y))) / 10.0
	var ex_a: float = (ATT_K * ((a.x - m.x) + (m.y - h.y))) / 10.0
	var cond := float(state.get("cond", 1.0))
	var hmod: float = 1.0
	var amod: float = 1.0
	var hc: int = int(ha[10])
	var ac: int = int(aa[10])
	if hc < PoissonModel.FULL_XI or ac < PoissonModel.FULL_XI:
		var hm := PoissonModel.short_missing(hc)
		var am := PoissonModel.short_missing(ac)
		if hm > 0 or am > 0:
			hmod = pow(PoissonModel.SHORT_OWN, hm) * pow(PoissonModel.SHORT_OPP, am)
			amod = pow(PoissonModel.SHORT_OWN, am) * pow(PoissonModel.SHORT_OPP, hm)
	var lh: float = clampf(HOME_XG * exp(ex_h) * cond * hmod, 0.05, 6.5)
	var la: float = clampf(AWAY_XG * exp(ex_a) * cond * amod, 0.05, 6.5)
	var rng: RandomNumberGenerator = state.get("rng")
	if rng == null:
		rng = RandomNumberGenerator.new()
		state["rng"] = rng
	rng.seed = int(state.get("season_seed", 0)) + absi(fixture_id.hash())
	return _sample_bivar(state, rng, lh, la)


static func _sample_bivar(state: Dictionary, rng: RandomNumberGenerator, lh: float,
		la: float) -> Vector2i:
	var ph: Variant = state.get("ph")
	var pa: Variant = state.get("pa")
	if not ph is Array or (ph as Array).size() != MAX_GOALS + 1:
		ph = []
		(ph as Array).resize(MAX_GOALS + 1)
		pa = []
		(pa as Array).resize(MAX_GOALS + 1)
		state["ph"] = ph
		state["pa"] = pa
	var ph_arr: Array = state["ph"]
	var pa_arr: Array = state["pa"]
	var p0h := exp(-lh)
	var p0a := exp(-la)
	ph_arr[0] = p0h
	pa_arr[0] = p0a
	var sh := p0h
	var sa := p0a
	for k in range(1, MAX_GOALS + 1):
		var hk: float = float(ph_arr[k - 1]) * lh / float(k)
		var ak: float = float(pa_arr[k - 1]) * la / float(k)
		ph_arr[k] = hk
		pa_arr[k] = ak
		sh += hk
		sa += ak
	var t00 := maxf(0.0, 1.0 - lh * la * RHO)
	var t01 := maxf(0.0, 1.0 + lh * RHO)
	var t10 := maxf(0.0, 1.0 + la * RHO)
	var t11 := maxf(0.0, 1.0 - RHO)
	var p01 := p0h * float(pa_arr[1])
	var p10 := float(ph_arr[1]) * p0a
	var p11 := float(ph_arr[1]) * float(pa_arr[1])
	var total := sh * sa + p0h * p0a * (t00 - 1.0) + p01 * (t01 - 1.0) \
		+ p10 * (t10 - 1.0) + p11 * (t11 - 1.0)
	var rest_a := sa - p0a - float(pa_arr[1])
	var ux := rng.randf() * total
	var acc := 0.0
	var gx := MAX_GOALS
	for x in range(MAX_GOALS + 1):
		var px: float = float(ph_arr[x]) * sa
		if x == 0:
			px = p0h * (p0a * t00 + float(pa_arr[1]) * t01 + rest_a)
		elif x == 1:
			px = float(ph_arr[1]) * (p0a * t10 + float(pa_arr[1]) * t11 + rest_a)
		acc += px
		if ux < acc:
			gx = x
			break
	var sy := sa
	if gx == 0:
		sy = p0a * t00 + float(pa_arr[1]) * t01 + rest_a
	elif gx == 1:
		sy = p0a * t10 + float(pa_arr[1]) * t11 + rest_a
	var uy := rng.randf() * sy
	var acc_y := 0.0
	var gy := MAX_GOALS
	for y in range(MAX_GOALS + 1):
		var w: float = float(pa_arr[y])
		if gx == 0:
			if y == 0:
				w *= t00
			elif y == 1:
				w *= t01
		elif gx == 1:
			if y == 0:
				w *= t10
			elif y == 1:
				w *= t11
		acc_y += w
		if uy < acc_y:
			gy = y
			break
	return Vector2i(gx, gy)


static func pick_cum(rng: RandomNumberGenerator, weights: PackedFloat64Array,
		cum: PackedFloat64Array, total: float, exclude: int) -> int:
	var skip := 0.0
	if exclude >= 0 and exclude < weights.size():
		skip = weights[exclude]
	var avail := total - skip
	if avail <= 0.0:
		for i in range(weights.size()):
			if i != exclude:
				return i
		return -1
	var roll := rng.randf() * avail
	var last := -1
	for i in range(weights.size()):
		if i == exclude or weights[i] <= 0.0:
			continue
		last = i
		var c := float(cum[i])
		if exclude >= 0 and i > exclude:
			c -= skip
		if roll <= c:
			return i
	return last
