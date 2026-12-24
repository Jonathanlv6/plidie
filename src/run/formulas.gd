class_name Formulas
extends RefCounted
## Pure arithmetic. No state.


static func float_value_mult(f: float) -> float:
	if f < 0.0001:
		return 8.0 + 4.0 * (1.0 - f / 0.0001)
	if f < 0.001:
		return 3.5 + 2.5 * (1.0 - (f - 0.0001) / 0.0009)
	if f < 0.01:
		return 1.6 + 0.9 * (1.0 - (f - 0.001) / 0.009)
	if f < 0.1:
		return 1.1 + 0.35 * (1.0 - (f - 0.01) / 0.09)
	if f < 0.85:
		return 0.7 + 0.38 * (1.0 - (f - 0.1) / 0.75)
	if f < 0.99:
		return 0.9 + 0.45 * ((f - 0.85) / 0.14)
	return 2.2 + 2.3 * pow((f - 0.99) / 0.01, 1.5)


static func appraise(cfg: RulesConfig, orb: OwnedOrb) -> int:
	var base: float = float(cfg.section("materials")[orb.material]["base"])
	var finish: float = float(cfg.section("finishes")[orb.finish]["mult"])
	return maxi(1, roundi(base * finish * float_value_mult(orb.surface_float)))


static func base_yield(cfg: RulesConfig, value: int) -> float:
	return cfg.num("yield", "base_share") * minf(value, cfg.num("yield", "par_cap") * cfg.num("yield", "par"))


## Before rounding. `start_mult` is a risked orb's carry times any relic start bonus.
static func raw_yield(cfg: RulesConfig, y0: float, flat: float, add: float, comp: float, chute: float, start_mult: float = 1.0) -> float:
	return (y0 + flat) * (1.0 + add) * comp * chute * start_mult \
			* cfg.num("yield", "cabinet_mult") * (1.0 - cfg.num("yield", "audit_tax"))


static func run_mult(add: float, comp: float, chute: float, start_mult: float) -> float:
	return (1.0 + add) * comp * chute * start_mult


static func carry(cfg: RulesConfig, m_run: float, keep: float) -> float:
	return (1.0 + keep * (maxf(m_run, 1.0) - 1.0)) * cfg.num("risk", "streak")


static func shards(cfg: RulesConfig, orb: OwnedOrb, cause: String) -> int:
	if orb.loaner:
		return 0
	var s: Dictionary = cfg.section("salvage")
	var mu: float = float(s["cause"].get(cause, s["cause"]["furnace"]))
	return maxi(1, roundi(float(s["base"]) * pow(orb.value / 100.0, float(s["exponent"])) * float(s["cabinet"]) * mu))


## Marginal tax on what a run takes home.
static func heat_tax(cfg: RulesConfig, gross: int) -> int:
	var cap: float = cfg.num("heat_tax", "soft_cap")
	var tax: float = 0.0
	var low: float = 0.0
	for band: Array in cfg.section("heat_tax")["bands"]:
		var high: float = INF if float(band[0]) < 0.0 else float(band[0]) * cap
		tax += maxf(0.0, minf(gross, high) - low) * float(band[1])
		low = high
		if gross <= high:
			break
	return roundi(tax)
