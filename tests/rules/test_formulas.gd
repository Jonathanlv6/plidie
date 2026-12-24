extends TestSuite


func test_base_yield() -> void:
	near(Formulas.base_yield(cfg, 40), 10.0, "brass")
	near(Formulas.base_yield(cfg, 200), 50.0, "200 AC orb")
	near(Formulas.base_yield(cfg, 750), 187.5, "at the cap")
	near(Formulas.base_yield(cfg, 90000), 187.5, "over the cap")


func test_raw_yield_uses_every_factor() -> void:
	near(Formulas.raw_yield(cfg, 50.0, 30.0, 0.5, 2.0, 1.5, 1.2), 80.0 * 1.5 * 2.0 * 1.5 * 1.2, "product")
	var c: RulesConfig = RulesConfig.from_text(JSON.stringify(cfg.data))
	c.data["yield"]["cabinet_mult"] = 2.0
	c.data["yield"]["audit_tax"] = 0.25
	near(Formulas.raw_yield(c, 50.0, 0.0, 0.0, 1.0, 1.0), 75.0, "cabinet and audit tax")


func test_carry_matches_worked_example() -> void:
	near(Formulas.carry(cfg, 4.0, 0.5), 3.125, "4x")
	near(Formulas.carry(cfg, 7.2, 0.5), 5.125, "7.2x")
	near(Formulas.carry(cfg, 1.0, 0.5), 1.25, "1x")
	near(Formulas.carry(cfg, 0.2, 0.5), 1.25, "below 1x is treated as 1x")
	near(Formulas.carry(cfg, 4.0, 0.7), 3.875, "with the relic")


func test_shards() -> void:
	eq(Formulas.shards(cfg, orb("a", 100), "shatter"), 8, "100 AC")
	eq(Formulas.shards(cfg, orb("a", 1000), "shatter"), 28, "1000 AC")
	eq(Formulas.shards(cfg, orb("a", 10000), "shatter"), 101, "10000 AC")
	eq(Formulas.shards(cfg, orb("a", 100), "furnace"), 6, "furnace")
	eq(Formulas.shards(cfg, orb("a", 1), "furnace"), 1, "never below 1")
	eq(Formulas.shards(cfg, orb("a", 10000, true), "shatter"), 0, "loaner")


func test_heat_tax_bands() -> void:
	eq(Formulas.heat_tax(cfg, 0), 0, "zero")
	eq(Formulas.heat_tax(cfg, 2500), 0, "at the soft cap")
	eq(Formulas.heat_tax(cfg, 2600), 15, "just over")
	eq(Formulas.heat_tax(cfg, 6250), 563, "top of the 15% band")
	eq(Formulas.heat_tax(cfg, 12500), roundi(562.5 + 1875.0), "top of the 30% band")
	eq(Formulas.heat_tax(cfg, 22500), roundi(562.5 + 1875.0 + 4500.0), "45% band")
	var last: int = -1
	for g: int in range(0, 40000, 37):
		var net: int = g - Formulas.heat_tax(cfg, g)
		ok(net >= last, "earning more never nets less at %d" % g)
		last = net


func test_float_value_curve() -> void:
	near(Formulas.float_value_mult(0.0), 12.0, "perfect")
	near(Formulas.float_value_mult(0.0001), 6.0, "0.0001")
	near(Formulas.float_value_mult(0.001), 2.5, "0.001")
	near(Formulas.float_value_mult(0.01), 1.45, "0.01")
	near(Formulas.float_value_mult(0.1), 1.08, "0.1")
	near(Formulas.float_value_mult(0.85), 0.9, "0.85")
	near(Formulas.float_value_mult(0.99), 2.2, "0.99")
	near(Formulas.float_value_mult(1.0), 4.5, "1.0")


func test_streams_are_separate_and_repeatable() -> void:
	eq(SeedStream.derive(5, "shop/0/0"), SeedStream.derive(5, "shop/0/0"), "same key")
	ok(SeedStream.derive(5, "shop/0/0") != SeedStream.derive(5, "draft/0"), "different key")
	ok(SeedStream.derive(5, "shop/0/0") != SeedStream.derive(6, "shop/0/0"), "different seed")


func test_minting() -> void:
	var materials: Dictionary = {}
	for i: int in 3000:
		var o: OwnedOrb = OwnedOrb.mint(cfg, 99, i)
		materials[o.material] = true
		var f: Dictionary = cfg.section("finishes")[o.finish]
		if not f["suits"].has(o.material):
			ok(false, "%s does not suit %s" % [o.finish, o.material])
		if o.pattern_seed < 0 or o.pattern_seed > 999 or o.value < 1 or o.surface_float < f["float_min"] or o.surface_float > f["float_max"]:
			ok(false, "bad orb %s" % o.to_dict())
	eq(materials.size(), 3, "all materials appear")
	eq(OwnedOrb.mint(cfg, 99, 5).to_dict(), OwnedOrb.mint(cfg, 99, 5).to_dict(), "same seed and serial")
	eq(OwnedOrb.mint_loaner(cfg, 1).value, 40, "loaner value")
	ok(OwnedOrb.mint_loaner(cfg, 1).loaner, "loaner flag")
