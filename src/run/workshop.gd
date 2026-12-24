class_name Workshop
extends RefCounted
## Offers and purchases between floors. Works on a RunState in WORKSHOP.


static func open(run: RunState) -> Dictionary:
	var pegs: Array[String] = _peg_pool(run)
	var r: RandomNumberGenerator = SeedStream.rng(run.run_seed, "draft/%d" % run.floor_index)
	var w: Dictionary = {
		"draft": SeedStream.pick_distinct(r, pegs, run.cfg.whole("workshop", "draft_size"), run.cfg.section("pegs")),
		"draft_done": false, "rerolls": 0,
	}
	if pegs.is_empty():
		w["draft_done"] = true
	_stock(run, w)
	return w


static func _peg_pool(run: RunState) -> Array[String]:
	return run.cfg.available("pegs", run.capabilities).filter(
			func(id: String) -> bool: return float(run.cfg.section("pegs")[id]["weight"]) > 0.0)


static func _stock(run: RunState, w: Dictionary) -> void:
	var r: RandomNumberGenerator = SeedStream.rng(run.run_seed, "shop/%d/%d" % [run.floor_index, w["rerolls"]])
	w["pegs"] = SeedStream.pick_distinct(r, _peg_pool(run), run.cfg.whole("workshop", "peg_slots"), run.cfg.section("pegs"))
	# Pick from the full lists so what the player owns cannot shift other offers.
	var relics: Array[String] = SeedStream.pick_distinct(r, run.cfg.available("relics", run.capabilities), 99)
	var fresh: Array[String] = relics.filter(func(id: String) -> bool: return not run.relics.has(id))
	w["relics"] = fresh.slice(0, run.cfg.whole("workshop", "relic_slots"))
	w["consumables"] = SeedStream.pick_distinct(r, run.cfg.available("consumables", run.capabilities), run.cfg.whole("workshop", "consumable_slots"))


static func cost(run: RunState, service: String) -> int:
	var c: RulesConfig = run.cfg
	if service == "reroll":
		return c.whole("workshop", "reroll_cost") + c.whole("workshop", "reroll_step") * int(run.workshop.get("rerolls", 0))
	return c.whole("workshop", service + "_cost") + c.whole("workshop", service + "_step") * int(run.bought[service])


## "swap" when the socket holds a peg, "add" when it is empty.
static func service_for(run: RunState, socket: String) -> String:
	return "add" if run.sockets.get(socket, "") == "" else "swap"


static func take_draft(run: RunState, index: int, socket: String) -> String:
	var why: String = _check(run, 0)
	if why.is_empty() and run.workshop["draft_done"]:
		why = "the free peg is already taken"
	if why.is_empty():
		why = _check_place(run, run.workshop["draft"], index, socket)
	if not why.is_empty():
		return why
	run.sockets[socket] = run.workshop["draft"][index]
	run.workshop["draft_done"] = true
	return ""


static func buy_peg(run: RunState, index: int, socket: String) -> String:
	var why: String = _check(run, 0)
	if why.is_empty():
		why = _check_place(run, run.workshop["pegs"], index, socket)
	if not why.is_empty():
		return why
	var service: String = service_for(run, socket)
	why = _pay(run, cost(run, service))
	if not why.is_empty():
		return why
	run.bought[service] += 1
	run.sockets[socket] = run.workshop["pegs"][index]
	run.workshop["pegs"][index] = ""
	return ""


static func remove_peg(run: RunState, socket: String) -> String:
	var why: String = _check(run, 0)
	if why.is_empty() and not run.capabilities.has("peg_remove"):
		why = "pegs cannot be removed from this board"
	if why.is_empty() and run.sockets.get(socket, "") == "":
		why = "there is no peg there"
	if why.is_empty():
		why = _pay(run, cost(run, "remove"))
	if not why.is_empty():
		return why
	run.bought["remove"] += 1
	run.sockets[socket] = ""
	return ""


static func reroll(run: RunState) -> String:
	var why: String = _check(run, 0)
	if why.is_empty():
		why = _pay(run, cost(run, "reroll"))
	if not why.is_empty():
		return why
	run.workshop["rerolls"] += 1
	_stock(run, run.workshop)
	return ""


static func buy_relic(run: RunState, index: int) -> String:
	return _buy_item(run, "relics", index, run.relics, run.cfg.whole("workshop", "relic_max"))


static func buy_consumable(run: RunState, index: int) -> String:
	return _buy_item(run, "consumables", index, run.belt, run.cfg.whole("workshop", "consumable_max"))


static func _buy_item(run: RunState, kind: String, index: int, owned: Array[String], limit: int) -> String:
	var why: String = _check(run, 0)
	if why.is_empty():
		why = _check_offer(run.workshop[kind], index)
	if why.is_empty() and owned.size() >= limit:
		why = "no room, the limit is %d" % limit
	if why.is_empty():
		why = _pay(run, int(run.cfg.section(kind)[run.workshop[kind][index]]["cost"]))
	if not why.is_empty():
		return why
	owned.append(run.workshop[kind][index])
	run.workshop[kind][index] = ""
	return ""


static func _check(run: RunState, price: int) -> String:
	if run.state != RunState.WORKSHOP:
		return "the workshop is closed"
	return "" if run.ledger >= price else "not enough credits"


static func _check_offer(offers: Array, index: int) -> String:
	if index < 0 or index >= offers.size() or offers[index] == "":
		return "that offer is gone"
	return ""


static func _check_place(run: RunState, offers: Array, index: int, socket: String) -> String:
	var why: String = _check_offer(offers, index)
	if not why.is_empty():
		return why
	if not run.sockets.has(socket):
		return "no such socket"
	if service_for(run, socket) == "add" and not run.capabilities.has("peg_add"):
		return "this board has no open studs"
	if run.sockets[socket] == offers[index]:
		return "that peg is already there"
	return ""


static func _pay(run: RunState, price: int) -> String:
	var why: String = _check(run, price)
	if why.is_empty():
		run.ledger -= price
		run.total_spent += price
	return why
