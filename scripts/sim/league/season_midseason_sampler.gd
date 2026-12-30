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
	if not ha_v is Array or not aa_v is Array:
		return _slow_sample(state, fixture_id, home, away)
	var ha: Array = ha_v
	var aa: Array = aa_v
	if ha.is_empty() or aa.is_empty():
		return _slow_sample(state, fixture_id, home, away)
	var m_v: Variant = cache.means.get(ha[9])
	if m_v == null:
		return _slow_sample(state, fixture_id, home, away)
	var m: Vector2 = m_v
	var h: Vector2 = ha[8]
	var a: Vector2 = aa[8]
	var ex_h: float = (ATT_K * ((h.x - m.x) + (m.y - a.y))) / 10.0
	var ex_a: float = (ATT_K * ((a.x - m.x) + (m.y - h.x))) / 10.0
	var cond: float = state["cond"]
	var hmod := 1.0
	var amod := 1.0
	var hc: int = ha[10]
	var ac: int = aa[10]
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
	rng.seed = state["season_seed"] + absi(fixture_id.hash())
	return _sample_bivar(state, rng, lh, la)


static func _slow_sample(state: Dictionary, fixture_id: String, home: String,
		away: String) -> Vector2i:
	var cache: SeasonMidseasonCache = state["cache"]
	var seed: int = int(state.get("season_seed", 0)) + absi(fixture_id.hash())
	var home_xi := cache.xi(home)
	var away_xi := cache.xi(away)
	var mods := PoissonModel.with_short_handicap({}, home_xi.size(), away_xi.size())
	return PoissonModel.new(seed, home, away, "clear", mods, {}, home_xi,
		away_xi).sample()


static func _sample_bivar(state: Dictionary, rng: RandomNumberGenerator, lh: float,
		la: float) -> Vector2i:
	var ph_v: Variant = state.get("ph")
	var ph: PackedFloat64Array
	var pa: PackedFloat64Array
	if ph_v is PackedFloat64Array and (ph_v as PackedFloat64Array).size() == MAX_GOALS + 1:
		ph = ph_v
		pa = state["pa"]
	else:
		ph = PackedFloat64Array()
		ph.resize(MAX_GOALS + 1)
		pa = PackedFloat64Array()
		pa.resize(MAX_GOALS + 1)
		state["ph"] = ph
		state["pa"] = pa
	var p0h := exp(-lh)
	var p0a := exp(-la)
	ph[0] = p0h
	pa[0] = p0a
	var sh := p0h
	var sa := p0a
	for k in range(1, MAX_GOALS + 1):
		var hk: float = ph[k - 1] * lh / float(k)
		var ak: float = pa[k - 1] * la / float(k)
		ph[k] = hk
		pa[k] = ak
		sh += hk
		sa += ak
	var t00 := maxf(0.0, 1.0 - lh * la * RHO)
	var t01 := maxf(0.0, 1.0 + lh * RHO)
	var t10 := maxf(0.0, 1.0 + la * RHO)
	var t11 := maxf(0.0, 1.0 - RHO)
	var p01 := p0h * pa[1]
	var p10 := ph[1] * p0a
	var p11 := ph[1] * pa[1]
	var total := sh * sa + p0h * p0a * (t00 - 1.0) + p01 * (t01 - 1.0) \
		+ p10 * (t10 - 1.0) + p11 * (t11 - 1.0)
	var rest_a := sa - p0a - pa[1]
	var ux := rng.randf() * total
	var acc := 0.0
	var gx := MAX_GOALS
	var px0 := p0h * (p0a * t00 + pa[1] * t01 + rest_a)
	if ux < px0:
		gx = 0
	else:
		acc = px0
		var px1 := ph[1] * (p0a * t10 + pa[1] * t11 + rest_a)
		if ux < acc + px1:
			gx = 1
		else:
			acc += px1
			for x in range(2, MAX_GOALS + 1):
				acc += ph[x] * sa
				if ux < acc:
					gx = x
					break
	var sy := sa
	if gx == 0:
		sy = p0a * t00 + pa[1] * t01 + rest_a
	elif gx == 1:
		sy = p0a * t10 + pa[1] * t11 + rest_a
	var uy := rng.randf() * sy
	var gy := _pick_y(pa, gx, uy, t00, t01, t10, t11)
	return Vector2i(gx, gy)


static func _pick_y(pa: PackedFloat64Array, gx: int, uy: float, t00: float,
		t01: float, t10: float, t11: float) -> int:
	var w0 := pa[0]
	var w1 := pa[1]
	if gx == 0:
		w0 *= t00
		w1 *= t01
	elif gx == 1:
		w0 *= t10
		w1 *= t11
	var acc_y := w0
	if uy < acc_y:
		return 0
	acc_y += w1
	if uy < acc_y:
		return 1
	for y in range(2, MAX_GOALS + 1):
		acc_y += pa[y]
		if uy < acc_y:
			return y
	return MAX_GOALS


static func pick_cum(rng: RandomNumberGenerator, weights: PackedFloat64Array,
		cum: PackedFloat64Array, total: float, exclude: int) -> int:
	var n: int = weights.size()
	var has_ex: bool = exclude >= 0 and exclude < n
	var skip: float = weights[exclude] if has_ex else 0.0
	var avail: float = total - skip
	if avail <= 0.0:
		for i in range(n):
			if i != exclude:
				return i
		return -1
	var roll: float = rng.randf() * avail
	var lo: int = 0
	var hi: int = n - 1
	while lo < hi:
		var mid: int = (lo + hi) >> 1
		var c: float = cum[mid]
		if has_ex and mid >= exclude:
			c -= skip
		if c >= roll:
			hi = mid
		else:
			lo = mid + 1
	var index := lo
	while index < n and (index == exclude or weights[index] <= 0.0):
		index += 1
	if index < n:
		return index
	index = mini(lo, n - 1)
	while index >= 0:
		if index != exclude and weights[index] > 0.0:
			return index
		index -= 1
	return -1
