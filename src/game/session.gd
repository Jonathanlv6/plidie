class_name Session
extends RefCounted
## What the player has: the game in progress, unlocked balls and tips already seen.
## Saved together after every change.

signal save_failed(message: String)

var store: SaveStore
var game: GameState          ## Null when no game is going.
var games_won := 0
var best_level := 0          ## Most levels finished in one game.
var skin := "brass"
var seen: Array[String] = [] ## Tips the player has read.
var load_status := ""
## True the first time this version starts next to a save of the full version.
var after_old_game := false

func _init(save_store: SaveStore) -> void:
	store = save_store

func open(old_game: String = "") -> void:
	var got := store.read(_acceptable)
	load_status = got.status
	after_old_game = load_status == SaveStore.EMPTY and old_game != "" and FileAccess.file_exists(old_game)
	if not got.data.is_empty():
		_take(got.data)
	save()

func _acceptable(d: Dictionary) -> bool:
	return d.get("games_won") is int and d.games_won >= 0 and d.get("best_level") is int and d.best_level >= 0 and d.get("seen") is Array

## A game that no longer fits the levels is dropped. Unlocked balls always stay.
func _take(d: Dictionary) -> void:
	games_won = d.games_won
	best_level = d.best_level
	for s: Variant in d.seen:
		seen.append(str(s))
	skin = str(d.get("skin", ""))
	if skin not in open_skins():
		skin = Skins.all()[0].id
	if d.get("game") is Dictionary:
		game = GameState.from_dict(d.game)

func to_dict() -> Dictionary:
	return {"games_won": games_won, "best_level": best_level, "skin": skin, "seen": seen.duplicate(),
		"game": game.to_dict() if game != null else null}

func save() -> bool:
	var ok := store.write(to_dict())
	if not ok:
		save_failed.emit(store.last_error)
	return ok

func open_skins() -> Array[String]:
	return Skins.open_ids(best_level, games_won)

func new_game(new_seed: int) -> void:
	game = GameState.create(new_seed)
	save()

## Call once when a level is finished. Returns the balls this unlocked.
func level_done() -> Array[String]:
	var before := open_skins()
	best_level = maxi(best_level, game.level + 1)
	if game.last_level():
		games_won += 1
	return open_skins().filter(func(id: String) -> bool: return id not in before)

func mark_seen(id: String) -> void:
	if id not in seen:
		seen.append(id)
